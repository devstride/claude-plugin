#!/bin/bash
# scripts/tests/headless-session.sh — skills/run-workflow/scripts/headless_session.py, the one place a
# headless Claude Code command line is built and its pipes are touched, against a fake `claude`
# (scripts/tests/fixtures/fake-claude.py). No real session is started.
#
#   bash scripts/tests/headless-session.sh
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
export HOME="$WORK/home" XDG_CACHE_HOME="$WORK/cache" PYTHONDONTWRITEBYTECODE=1 DEVSTRIDE_PRESENCE=0
mkdir -p "$HOME"
python3 - "$ROOT" "$WORK" <<'PY'
import json, os, sys, time

ROOT, WORK = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(ROOT, "skills/run-workflow/scripts"))
import headless_session as H  # noqa: E402

FAKE = os.path.join(WORK, "claude")
open(FAKE, "w").write('#!/bin/sh\nexec python3 "%s" "$@"\n' % os.path.join(ROOT, "scripts/tests/fixtures/fake-claude.py"))
os.chmod(FAKE, 0o755)
FAIL = []


def check(label, good, detail=""):
    print(("ok   " if good else "FAIL ") + label + ("" if good else " -> %s" % (detail,)))
    if not good:
        FAIL.append(label)


def script(document):
    path = os.path.join(WORK, "script-%d.json" % time.monotonic_ns())
    json.dump(document, open(path, "w"))
    return path


def env(document):
    return dict(os.environ, FAKE_CLAUDE_SCRIPT=script(document), FAKE_CLAUDE_LOG=os.path.join(WORK, "log"))


# --- the command line ------------------------------------------------------------------------
s = H.HeadlessSession(WORK, session_id="11111111-2222-3333-4444-555555555555", name="I1 Build",
                      allowed_tools=["Edit", "Bash(git status *)"], max_turns=10, max_budget_usd=5, model="opus",
                      effort="high", append_system_prompt="Be brief.", plugin_dir="/p", extra_args=["--strict-mcp-config"])
argv = s.command()
check("headless, stream in and out, every prompt refused, in manual mode",
      argv[:11] == ["claude", "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
                    "--permission-prompts", "none", "--permission-mode", "manual"], argv)
check("each value is passed as --flag=value; extra arguments next; the allow rules last",
      argv[11:] == ["--session-id=11111111-2222-3333-4444-555555555555", "--name=I1 Build", "--max-turns=10",
                    "--max-budget-usd=5", "--model=opus", "--effort=high", "--append-system-prompt=Be brief.",
                    "--plugin-dir=/p", "--strict-mcp-config", "--allowedTools", "Edit", "Bash(git status *)"], argv[11:])
bare = H.HeadlessSession(WORK).command()
check("a limit, model, effort, schema or rule left as None is left out, and a session id is made",
      not any(a.startswith(("--max-", "--model", "--effort", "--json-schema", "--name", "--allowedTools", "--disallowedTools"))
              for a in bare)
      and any(a.startswith("--session-id=") and len(a) == len("--session-id=") + 36 for a in bare), bare)
denied = H.HeadlessSession(WORK, allowed_tools=["Bash(git push *)"], denied_tools=["Bash(git push --force *)", "Edit(//r/.claude/**)"],
                           extra_args=["--strict-mcp-config"]).command()
check("deny rules come after the extra arguments and before the allow rules, each a value of its own",
      denied[-6:] == ["--strict-mcp-config", "--disallowedTools", "Bash(git push --force *)", "Edit(//r/.claude/**)",
                      "--allowedTools", "Bash(git push *)"], denied[-6:])
routed = H.HeadlessSession(WORK, prompts="host", resume="11111111-2222-3333-4444-555555555555",
                           answer_schema={"type": "object"}).command()
check("routed prompts use the host route; resume takes the place of a new session id; a schema is JSON text",
      "--permission-prompt-tool" in routed and "manual" not in routed and "--resume=11111111-2222-3333-4444-555555555555" in routed
      and not any(a.startswith("--session-id") for a in routed) and '--json-schema={"type": "object"}' in routed, routed)
for label, options in (("a rule that starts with -", {"allowed_tools": ["--dangerously-skip-permissions"]}),
                       ("a rule with a line break", {"allowed_tools": ["Bash(ls)\nBash(rm *)"]}),
                       ("an empty rule", {"allowed_tools": [""]}),
                       ("a deny rule that starts with -", {"denied_tools": ["--allowedTools"]}),
                       ("a deny rule with a line break", {"denied_tools": ["Bash(ls)\nBash(rm *)"]}),
                       ("a name with a control character", {"name": "a\x07b"}),
                       ("a model that starts with -", {"model": "-x"}),
                       ("an effort that starts with -", {"effort": "--x"}),
                       ("a turn limit of 0", {"max_turns": 0}),
                       ("an unknown prompt route", {"prompts": "auto"})):
    try:
        H.HeadlessSession(WORK, **options)
        check("refused before any process: %s" % label, False, "accepted")
    except ValueError:
        check("refused before any process: %s" % label, True)

# --- the pipes ------------------------------------------------------------------------------
s = H.HeadlessSession(WORK, claude=FAKE, env=env({"turns": [[{"raw": "not json"}, {"raw": "[1, 2]"}, {"text": "hi"},
                                                             {"result": {}}], [{"result": {"num_turns": 5}}]]}))
s.start()
check("start returns once the process runs, with its pid", isinstance(s.pid, int) and s.pid > 1, s.pid)
s.send("first")
seen = []
for event in s.events(timeout=10):
    if event is None:
        break
    seen.append(event)
    if event.get("type") == "result":
        break
check("events are the JSON objects only, in order; other lines are skipped; init is kept",
      [e.get("type") for e in seen] == ["system", "assistant", "result"] and s.init and s.init.get("subtype") == "init", seen)
check("the session id given to Claude Code is the one the session reports", s.init.get("session_id") == s.session_id, s.init)
check("an interrupt over the input is acknowledged", s.interrupt(wait=5) is True)
s.send("second")
second = next(e for e in s.events(timeout=10) if e is None or e.get("type") == "result")
check("a second message gets a second result", second and second.get("num_turns") == 5, second)
check("closing the input ends the session with exit code 0", s.end() == 0 and s.returncode == 0, s.returncode)
try:
    s.send("late")
    check("a write after the end raises SessionClosed", False, "no error")
except H.SessionClosed:
    check("a write after the end raises SessionClosed", True)

s = H.HeadlessSession(WORK, claude=FAKE, env=env({"turns": [[{"exit": 4}]]}))
s.start()
s.send("go")
rest = list(e for e in s.events(timeout=10) if e is not None)
time.sleep(0.2)
try:
    for _ in range(50):
        s.send("again")
        time.sleep(0.02)
    check("a child that exits first never crashes its caller: a write raises SessionClosed", False, "no error")
except H.SessionClosed:
    check("a child that exits first never crashes its caller: a write raises SessionClosed", True)
check("the exit code of a child that ended by itself is kept", s.returncode == 4, s.returncode)

s = H.HeadlessSession(WORK, claude=FAKE, env=env({"turns": [[{"hang": True}]]}))
s.start()
s.send("go")
time.sleep(1)
began = time.monotonic()
code = s.end(now=True, grace=10)
check("end(now) asks the process to end: exit code 143, at once", code == 143 and time.monotonic() - began < 5, code)

s = H.HeadlessSession(WORK, claude=FAKE, env=env({"init": False}))
s.start()
list(e for e in s.events(timeout=10) if e is not None)
check("error_text is the tail of the child's error output", "boom: no sign-in" in s.error_text(), s.error_text())
check("signal_interrupt is false once the process is gone", s.signal_interrupt() is False)
try:
    H.HeadlessSession(WORK, claude="no-such-claude-program").start()
    check("a program not on the search path is a FileNotFoundError", False, "started")
except FileNotFoundError:
    check("a program not on the search path is a FileNotFoundError", True)

print("headless-session: %s" % ("FAIL" if FAIL else "ok"))
sys.exit(1 if FAIL else 0)
PY
