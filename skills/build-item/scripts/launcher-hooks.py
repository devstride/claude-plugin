#!/usr/bin/env python3
"""An outside launcher's two hooks into the build loop — standard library only, no network.

A team that starts build sessions from its own launcher can name two commands in the consuming
repository's .claude/ds-config.json, under `launcher`:

  "launcher": {"beforeClaim": "<command>", "afterLanding": "<command>", "timeoutSeconds": 60}

The commands are read here, from the checkout's own config, and nowhere else: nothing an item, a
comment or a step's answer says is ever run. Each runs in the checkout's top folder with one JSON
object on its standard input. The rules are in
`skills/build-item/references/launcher-hooks.md`.

  python3 launcher-hooks.py before   stdin {"item", "title"?, "root"?, "releaseUnit"?, "mode"?}
      runs `launcher.beforeClaim` before the build loop claims the item, and prints one verdict:
        LAUNCHER: ALLOW              the hook let it through (its last `LAUNCHER: ALLOW` line, or
                                     exit 0 with no verdict line)
        LAUNCHER: HOLD <rule>        its last `LAUNCHER: HOLD <rule>` line; also a hook that exits
                                     other than 0, runs past its limit or cannot start, so a broken
                                     hook never lets work through unseen
        LAUNCHER: NOT CONFIGURED     no `launcher.beforeClaim`
  python3 launcher-hooks.py after    stdin {"item", "target", "mergeCommit", "outcome"?, "title"?}
      runs `launcher.afterLanding` once per item and merge commit (a marker on this machine keeps a
      re-run from telling the launcher twice), and prints:
        LAUNCHER: NOTIFIED | ALREADY NOTIFIED | FAILED <reason> | NOT CONFIGURED
      It never stops the loop: the work has landed whatever the hook says.

The payload the hook reads carries `event` (`before-claim` or `after-landing`), the request's own
keys, and `machine`, `session` and `checkout` from claim_record.py. Evidence lines (the hook's last
lines of output) follow the verdict. Exit 0 always for an answer; exit 2 for a request this helper
cannot read (one line on stderr, no traceback).
"""
import hashlib
import importlib.util
import json
import os
import re
import signal
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_TIMEOUT, MAX_TIMEOUT = 60, 540
COMMAND_MAX = 2000
OUTPUT_MAX = 64 * 1024
EVIDENCE_LINES, LINE_MAX = 10, 300
CONFIG_MAX_BYTES = 1024 * 1024
VERDICT = re.compile(r"^LAUNCHER: (ALLOW|HOLD)\b ?(.*)$")
ITEM = re.compile(r"^[A-Za-z][A-Za-z0-9-]{0,39}$")
SHA = re.compile(r"^[0-9a-f]{7,64}$")
HOOKS = {"before": "beforeClaim", "after": "afterLanding"}


class Refused(Exception):
    pass


def load(name):
    sys.dont_write_bytecode = True
    path = os.path.join(HERE, name + ".py")
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def checkout_top(cwd):
    try:
        out = subprocess.run(["git", "-C", cwd, "rev-parse", "--show-toplevel"], capture_output=True, text=True, timeout=5)
        return out.stdout.strip() if out.returncode == 0 else None
    except (OSError, subprocess.SubprocessError):
        return None


def hook(cwd, which):
    """The configured hook {command, timeoutSeconds, top}, None when unset; a malformed one refuses."""
    top = checkout_top(cwd) or cwd
    path = os.path.join(top, ".claude", "ds-config.json")
    try:
        if os.path.getsize(path) > CONFIG_MAX_BYTES:
            raise Refused(".claude/ds-config.json is too large to read")
        with open(path, encoding="utf-8") as handle:
            config = json.load(handle)
    except FileNotFoundError:
        return None
    except (OSError, ValueError) as error:
        raise Refused(".claude/ds-config.json cannot be read (%s)" % str(error)[:120])
    block = config.get("launcher") if isinstance(config, dict) else None
    if block is None:
        return None
    if not isinstance(block, dict):
        raise Refused("launcher must be an object")
    command = block.get(HOOKS[which])
    if command is None:
        return None
    if not isinstance(command, str) or not command.strip() or len(command) > COMMAND_MAX:
        raise Refused("launcher.%s must be a command of at most %d characters" % (HOOKS[which], COMMAND_MAX))
    timeout = block.get("timeoutSeconds", DEFAULT_TIMEOUT)
    if isinstance(timeout, bool) or not isinstance(timeout, int) or not 1 <= timeout <= MAX_TIMEOUT:
        raise Refused("launcher.timeoutSeconds must be a whole number from 1 to %d" % MAX_TIMEOUT)
    return {"command": command, "timeoutSeconds": timeout, "top": top}


def who(cwd):
    try:
        found = load("claim_record").record(cwd)
    except (OSError, ValueError, SystemExit):
        return {"machine": None, "session": None, "checkout": None}
    payload = found.get("payload") or {}
    return {"machine": found.get("machine"), "session": payload.get("sessionId"), "checkout": payload.get("checkout")}


def execute(spec, payload):
    """(exit code or None, output lines, problem) — the hook run with its payload on stdin."""
    tools = load("portable")
    try:
        process = subprocess.Popen(tools.shell(spec["command"]), cwd=spec["top"], stdin=subprocess.PIPE,
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, **tools.group())
    except OSError as error:
        return None, [], "it could not start (%s)" % str(error)[:200]

    def stopped(signum, frame):
        tools.kill_tree(process)  # a helper stopped from outside leaves nothing running
        raise SystemExit(128 + signum)

    for signum in (signal.SIGTERM, signal.SIGINT, getattr(signal, "SIGHUP", None)):
        if signum is not None:
            signal.signal(signum, stopped)
    try:
        out, _ = process.communicate(input=json.dumps(payload).encode("utf-8"), timeout=spec["timeoutSeconds"])
    except subprocess.TimeoutExpired:
        tools.kill_tree(process)
        try:
            process.communicate(timeout=5)
        except Exception:
            pass
        return None, [], "it ran past its %d s limit and was stopped" % spec["timeoutSeconds"]
    text = out[-OUTPUT_MAX:].decode("utf-8", "replace")
    return process.returncode, [line.strip()[:LINE_MAX] for line in text.splitlines() if line.strip()], None


def before(request, cwd):
    if not isinstance(request.get("item"), str) or not ITEM.match(request["item"]):
        raise Refused("before takes item (an item number)")
    spec = hook(cwd, "before")
    if spec is None:
        return ["LAUNCHER: NOT CONFIGURED"]
    payload = dict({k: request.get(k) for k in ("item", "title", "root", "releaseUnit", "mode")},
                   event="before-claim", **who(cwd))
    started = time.monotonic()
    code, lines, problem = execute(spec, payload)
    if problem:
        return ["LAUNCHER: HOLD the launcher's before-claim hook failed: %s" % problem]
    said = [VERDICT.match(line) for line in lines if VERDICT.match(line)]
    evidence = [line for line in lines if not VERDICT.match(line)][-EVIDENCE_LINES:]
    took = "The before-claim hook exited %d after %d s." % (code, int(time.monotonic() - started))
    if code != 0:
        return ["LAUNCHER: HOLD the launcher's before-claim hook failed: it exited %d" % code, took] + evidence
    if said and said[-1].group(1) == "HOLD":
        rule = said[-1].group(2).strip() or "no rule named"
        return ["LAUNCHER: HOLD %s" % rule, took] + evidence
    return ["LAUNCHER: ALLOW", took] + evidence


def marker(item, sha):
    cache = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    folder = os.path.join(cache, "devstride-plugin", "launcher-notified")
    os.makedirs(folder, mode=0o700, exist_ok=True)
    return os.path.join(folder, hashlib.sha256(("%s %s" % (item, sha)).encode()).hexdigest()[:32])


def after(request, cwd):
    item, sha = request.get("item"), request.get("mergeCommit")
    if not isinstance(item, str) or not ITEM.match(item) or not isinstance(sha, str) or not SHA.match(sha) \
            or not isinstance(request.get("target"), str) or not request["target"].strip():
        raise Refused("after takes item, target and mergeCommit (a commit id)")
    spec = hook(cwd, "after")
    if spec is None:
        return ["LAUNCHER: NOT CONFIGURED"]
    path = marker(item, sha)
    if os.path.exists(path):
        return ["LAUNCHER: ALREADY NOTIFIED", "The after-landing hook was already told about %s at %s." % (item, sha[:12])]
    payload = dict({k: request.get(k) for k in ("item", "title", "target", "mergeCommit", "outcome")},
                   event="after-landing", **who(cwd))
    code, lines, problem = execute(spec, payload)
    if problem is None and code == 0:
        try:
            with open(path, "x", encoding="utf-8") as handle:
                handle.write("%s %s\n" % (item, sha))
        except FileExistsError:
            pass
        return ["LAUNCHER: NOTIFIED"] + lines[-EVIDENCE_LINES:]
    return ["LAUNCHER: FAILED %s" % (problem or "it exited %d" % code)] + lines[-EVIDENCE_LINES:]


def main(argv):
    if len(argv) != 2 or argv[1] not in HOOKS:
        sys.stderr.write("launcher-hooks: usage: launcher-hooks.py before|after  (a JSON request on stdin)\n")
        return 2
    try:
        request = json.loads(sys.stdin.read() or "null")
        if not isinstance(request, dict):
            raise Refused("the request is one JSON object")
        lines = (before if argv[1] == "before" else after)(request, os.getcwd())
    except (Refused, ValueError, RecursionError) as error:
        sys.stderr.write("launcher-hooks: %s\n" % str(error).splitlines()[0][:300])
        return 2
    sys.stdout.write("\n".join(lines) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
