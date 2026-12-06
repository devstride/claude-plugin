#!/usr/bin/env python3
"""Run a workflow step through a command or another agent the repository approved by name.

A team's own step (contract custom@1) may name, as its `run`, a `command` or an `agent` from the
repository's allowlist: `workflowRunners` in its .claude/ds-config.json, each a name mapped to
{kind, command, timeoutSeconds?, summary?}. The workflow names the runner, never the command: the
command is read here, from the checkout's own config, so nothing a workflow or a step's answer
says is ever run. An agent runner is a command too (a call to another coding agent's command
line); the kind is what the run records as having run the step.

    python3 -B step_runner.py run    stdin {"name", "kind", "hash", "payload"}

runs it in the checkout's top folder, the step's payload as JSON on its standard input, and prints
the step's answer for `done`: the verdict line first (`STEP: PASS | FAIL | HOLD`), then what was
seen. The command's own last `STEP:` line, anywhere in its output, decides, except that a command that exits other than 0,
runs past its time limit or cannot start fails the step; with no such line, exit 0 passes. A
runner the config no longer approves, or approves with another command than the one the run was
issued with (`hash`), fails the step without running anything. On macOS and Linux a helper
stopped from outside stops the command and everything it started first. Exit 0 always: the verdict is the answer.
Exit 2: a request this helper cannot read.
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
KINDS = ("command", "agent")
NAME = re.compile(r"^[a-z][a-z0-9-]{0,39}$")
DEFAULT_TIMEOUT, MAX_TIMEOUT = 600, 3600
COMMAND_MAX, SUMMARY_MAX = 2000, 300
OUTPUT_MAX = 64 * 1024
EVIDENCE_LINES, LINE_MAX = 20, 300
CONFIG_MAX_BYTES = 1024 * 1024
VERDICT = re.compile(r"^STEP: (PASS|FAIL|HOLD)\b")


def spec_fault(spec):
    """Why one workflowRunners entry is not a runner, or None."""
    if not isinstance(spec, dict) or spec.get("kind") not in KINDS:
        return "kind is command or agent"
    if not isinstance(spec.get("command"), str) or not spec["command"].strip() or len(spec["command"]) > COMMAND_MAX:
        return "command is the text to run, at most %d characters" % COMMAND_MAX
    timeout = spec.get("timeoutSeconds", DEFAULT_TIMEOUT)
    if isinstance(timeout, bool) or not isinstance(timeout, int) or not 1 <= timeout <= MAX_TIMEOUT:
        return "timeoutSeconds is a whole number from 1 to %d" % MAX_TIMEOUT
    if "summary" in spec and not (isinstance(spec["summary"], str) and len(spec["summary"]) <= SUMMARY_MAX):
        return "summary is at most %d characters" % SUMMARY_MAX
    return None


def checkout_top(start):
    folder = os.path.realpath(start)
    while True:
        if os.path.exists(os.path.join(folder, ".git")):
            return folder
        parent = os.path.dirname(folder)
        if parent == folder:
            return None
        folder = parent


def runners(cwd):
    """The repository's approved runners, name -> spec; a malformed entry is not approved."""
    try:
        with open(os.path.join(checkout_top(cwd) or cwd, ".claude", "ds-config.json"), "rb") as handle:
            data = handle.read(CONFIG_MAX_BYTES + 1)
        found = json.loads(data.decode("utf-8")) if len(data) <= CONFIG_MAX_BYTES else None
    except (OSError, ValueError, UnicodeDecodeError, RecursionError, TypeError):
        return {}
    block = found.get("workflowRunners") if isinstance(found, dict) else None
    if not isinstance(block, dict):
        return {}
    return dict((name, spec) for name, spec in block.items()
                if isinstance(name, str) and NAME.match(name) and spec_fault(spec) is None)


def spec_hash(spec):
    """The fingerprint a run records for a runner: its kind, command and time limit."""
    text = json.dumps({"kind": spec["kind"], "command": spec["command"],
                       "timeoutSeconds": spec.get("timeoutSeconds", DEFAULT_TIMEOUT)}, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def portable():
    path = os.path.join(os.path.dirname(os.path.dirname(HERE)), "build-item/scripts/portable.py")
    spec = importlib.util.spec_from_file_location("portable", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def answer(verdict, lines):
    return "\n".join(["STEP: %s" % verdict] + [line[:LINE_MAX] for line in lines if line]) + "\n"


def run(request, cwd):
    name, kind = request.get("name"), request.get("kind")
    if not isinstance(name, str) or kind not in KINDS or not isinstance(request.get("payload"), (dict, type(None))):
        raise ValueError("run takes name, kind (command or agent), hash and payload")
    spec = runners(cwd).get(name)
    if spec is None or spec["kind"] != kind:
        return answer("FAIL", ["The %s %s is not approved in this repository's workflowRunners, so nothing ran." % (kind, name)])
    if request.get("hash") != spec_hash(spec):
        return answer("FAIL", ["The %s %s changed in the repository's config since the step was issued, so nothing ran; "
                               "resume the run to issue it again." % (kind, name)])
    tools = portable()
    timeout = spec.get("timeoutSeconds", DEFAULT_TIMEOUT)
    started = time.monotonic()
    try:
        process = subprocess.Popen(tools.shell(spec["command"]), cwd=checkout_top(cwd) or cwd, stdin=subprocess.PIPE,
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, **tools.group())
    except OSError as error:
        return answer("FAIL", ["The %s %s could not start (%s)." % (kind, name, str(error)[:200])])

    def stopped(signum, frame):
        tools.kill_tree(process)  # its own session: a helper stopped from outside leaves nothing running
        raise SystemExit(128 + signum)

    for signum in (signal.SIGTERM, signal.SIGINT, getattr(signal, "SIGHUP", None)):
        if signum is not None:
            signal.signal(signum, stopped)
    stdin = json.dumps(request.get("payload") or {}).encode("utf-8")
    try:
        out, _ = process.communicate(input=stdin, timeout=timeout)
    except subprocess.TimeoutExpired:
        tools.kill_tree(process)  # the shell and everything it started: nothing outlives its limit
        try:
            process.communicate(timeout=5)
        except Exception:
            pass
        return answer("FAIL", ["The %s %s ran past its %d s limit and was stopped." % (kind, name, timeout)])
    # The whole output, split the way the evidence is: a verdict before long logs, or after a
    # progress line's carriage return, still counts.
    said = [VERDICT.match(line).group(1) for line in (part.strip() for part in out.decode("utf-8", "replace").splitlines())
            if VERDICT.match(line)]
    text = out[-OUTPUT_MAX:].decode("utf-8", "replace")
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    others = [line for line in lines if not VERDICT.match(line)][-EVIDENCE_LINES:]
    took = "The %s %s exited %d after %d s." % (kind, name, process.returncode, int(time.monotonic() - started))
    if process.returncode != 0:
        return answer("FAIL", [took] + others)
    return answer(said[-1] if said else "PASS", [took] + others)


def main(argv):
    if len(argv) != 2 or argv[1] != "run":
        sys.stderr.write("usage: step_runner.py run  (a JSON request on stdin)\n")
        return 2
    try:
        request = json.loads(sys.stdin.read() or "null")
        if not isinstance(request, dict):
            raise ValueError("the request is one JSON object")
        sys.stdout.write(run(request, os.getcwd()))
    except (ValueError, RecursionError) as error:
        sys.stderr.write("step_runner: %s\n" % error)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
