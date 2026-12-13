#!/usr/bin/env python3
"""A stand-in for skills/run-workflow/scripts/unattended.py, for scripts/tests/machine-runs.sh: the
launcher's lines and signals only, never a session.

  fake-launcher.py run --workflow build --item <item> --cwd <dir> --session-id <uuid> [--resume-session <uuid>] --control-stdin
  fake-launcher.py settle --session-id <uuid> --item <item> --cwd <dir>

Every start appends one JSON line to FAKE_LAUNCHER_LOG: its arguments, its process group, and the few
variables the supervisor sets (the key only as present or not). FAKE_LAUNCHER_MODE says what it does:
  finish | waiting | failed   a started line, then ended with that outcome
  refuse                      the launcher's refusal line on standard error, exit 2, no started line
  resume-fail                 an ended line saying resumeFailed, no started line
  unconfirmed                 an ended line saying organizationUnconfirmed, no started line
  hang                        a started line (naming a stand-in session in a process group of its own),
                              then waits: a terminate signal or the end of its input ends it, stopped
                              when a person's stop is on record, else waiting
  ignore                      as hang, but ignores a terminate signal and starts a grandchild in its group
  die                         a started line, then exits with no ended line
  steer                       as hang, but answers each control on its input as the launcher does:
                              interrupt with interrupted, message with message-delivered (`when` from
                              FAKE_LAUNCHER_WHEN, default now); FAKE_LAUNCHER_REFUSE=<reason> answers
                              control-refused instead. It logs each control's kind and text length.
  ask                         as hang, and holds a routed permission request: a permission-request line
                              (FAKE_LAUNCHER_REQUEST names its id), then each permission-answer control on
                              its input is logged as {"control": ...} and answered with permission-answered
                              for the request it holds (once) or permission-not-waiting for any other;
                              the answer refuse ends it as a refusal does; an interrupt control is answered
                              interrupted and withdraws the request it holds (permission-withdrawn)
  ask-timeout                 a started line and a permission-request line, then permission-timed-out and
                              an ended line saying waiting
Each launch writes its result as the real launcher does (run_result.py): running, then its ending
(the ask modes too: their started and ended lines write it).
`settle` appends {"settle": <session>} and prints an ended line: stopped with a stop on record, else waiting.
"""
import json
import os
import signal
import subprocess
import sys
import threading
import time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))))
sys.path.insert(0, os.path.join(ROOT, "skills/build-item/scripts"))
sys.path.insert(0, os.path.join(ROOT, "skills/run-workflow/scripts"))
import run_result  # noqa: E402
import session_stop  # noqa: E402

RESULT = {}


def log(entry):
    with open(os.environ["FAKE_LAUNCHER_LOG"], "a", encoding="utf-8") as handle:
        handle.write(json.dumps(entry) + "\n")


def emit(event, **fields):
    """The launcher's line, and the same news in the launch's result, as the real launcher writes both."""
    if RESULT and event == "started":
        RESULT.update(launched=True, sessionPid=fields.get("pid"))
        run_result.write(RESULT)
    elif RESULT and event == "ended":
        RESULT.update(state="ended", outcome=fields.get("outcome"), reason=fields.get("reason"), run=fields.get("run"),
                      resumeFailed=bool(fields.get("resumeFailed")),
                      organizationUnconfirmed=bool(fields.get("organizationUnconfirmed")))
        run_result.write(RESULT)
    if os.environ.get("FAKE_LAUNCHER_QUIET") == "1":
        return  # the result alone says how the launch went
    sys.stdout.write(json.dumps(dict({"event": event, "at": "2026-12-07T00:00:00.000Z"}, **fields)) + "\n")
    sys.stdout.flush()


def flag(args, name):
    return args[args.index(name) + 1] if name in args else None


def ended_by_stop(sid):
    return "stopped" if session_stop.read(sid) else "waiting"


def main(args):
    sid = flag(args, "--session-id")
    if args[:1] == ["settle"]:
        log({"settle": sid})
        RESULT.update(run_result.read(sid) or {})
        emit("ended", outcome=ended_by_stop(sid), run=None, step=None, reason="settled")
        return 0
    mode = os.environ.get("FAKE_LAUNCHER_MODE", "finish")
    log({"argv": args, "pid": os.getpid(), "pgid": os.getpgid(0) if hasattr(os, "getpgid") else None, "env": {
        "DEVSTRIDE_COMMAND_ID": os.environ.get("DEVSTRIDE_COMMAND_ID"),
        "DEVSTRIDE_SUPERVISED_ORG_ID": os.environ.get("DEVSTRIDE_SUPERVISED_ORG_ID"),
        "ANTHROPIC_API_KEY": "ANTHROPIC_API_KEY" in os.environ,
        **({"DEVSTRIDE_RUN_UNATTENDED": os.environ["DEVSTRIDE_RUN_UNATTENDED"]}
           if "DEVSTRIDE_RUN_UNATTENDED" in os.environ else {})}})
    if mode != "no-result":
        RESULT.update(run_result.begin(sid, flag(args, "--workflow"), flag(args, "--item"), flag(args, "--cwd"),
                                       "2026-12-07T00:00:00.000Z", "--leased" in args))
    if mode == "refuse":
        RESULT.update(state="ended", outcome="failed", reason="no-claude: Claude Code (claude) is not on the search path")
        run_result.write(RESULT)
        sys.stderr.write("unattended: no-claude: Claude Code (claude) is not on the search path\n")
        return 2
    if mode == "resume-fail":
        emit("ended", outcome="failed", run=None, step=None, reason="The session ended before it started", resumeFailed=True)
        return 0
    if mode == "unconfirmed":
        emit("ended", outcome="failed", run=None, step=None, reason="The sign-in did not name this organization",
             organizationUnconfirmed=True)
        return 0
    if mode in ("finish", "waiting", "failed"):
        emit("started", sessionId=sid, pid=os.getpid())
        emit("ended", outcome="finished" if mode == "finish" else mode, run="r1", step=None, reason=None)
        return 0
    request = os.environ.get("FAKE_LAUNCHER_REQUEST")
    if mode == "ask-timeout":
        emit("started", sessionId=sid, pid=os.getpid())
        emit("permission-request", requestId=request, tool="Bash", summary="npm run build", summaryComplete=True, ruleLabel=None)
        time.sleep(float(os.environ.get("FAKE_LAUNCHER_WAIT") or 0.5))
        emit("permission-timed-out", requestId=request)
        emit("ended", outcome="waiting", run="r1", step="build", reason="Nobody answered a permission request in 30 minutes: Bash")
        return 0
    if mode == "die":
        emit("started", sessionId=sid, pid=os.getpid())
        time.sleep(0.3)
        os._exit(9)
    # hang or ignore: a stand-in session in a group of its own, as Claude Code is
    session = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(600)"], start_new_session=True)
    extra = {}
    if mode == "ignore":
        grandchild = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(600)"])
        extra = {"grandchild": grandchild.pid}
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
    log(dict({"session": session.pid}, **extra))
    emit("started", sessionId=sid, pid=session.pid)
    ending = threading.Event()
    if mode == "steer":
        signal.signal(signal.SIGTERM, lambda *_: ending.set())
        def answer():
            for line in sys.stdin:
                control = json.loads(line)
                log({"control": control.get("control"), "length": len(control.get("text") or "")})
                refuse = os.environ.get("FAKE_LAUNCHER_REFUSE")
                if refuse:
                    emit("control-refused", id=control.get("id"), control=control.get("control"), reason=refuse)
                elif control.get("control") == "interrupt":
                    emit("interrupted", id=control.get("id"))
                else:
                    emit("message-delivered", id=control.get("id"), when=os.environ.get("FAKE_LAUNCHER_WHEN") or "now")
            ending.set()
        threading.Thread(target=answer, daemon=True).start()
    if mode == "ask":
        emit("permission-request", requestId=request, tool="Bash", summary="npm run build", summaryComplete=True,
             ruleLabel="Bash(npm run *)")
    if mode in ("hang", "ask"):
        signal.signal(signal.SIGTERM, lambda *_: ending.set())
        held = [request]

        def read():
            for line in sys.stdin:
                if mode != "ask":
                    continue
                try:
                    control = json.loads(line)
                except ValueError:
                    continue
                log({"control": control})
                if control.get("control") == "interrupt":
                    emit("interrupted", id=control.get("id"))
                    for withdrawn in held:
                        emit("permission-withdrawn", requestId=withdrawn)
                    del held[:]
                elif control.get("requestId") in held:
                    held.remove(control["requestId"])
                    if control.get("answer") == "refuse":
                        emit("denied", tool="Bash", subagent=False)
                        break
                    emit("permission-answered", requestId=control["requestId"], answer=control.get("answer"))
                else:
                    emit("permission-not-waiting", requestId=control.get("requestId"))
            ending.set()
        threading.Thread(target=read, daemon=True).start()
    while not ending.wait(0.1):
        pass
    session.kill()
    emit("ended", outcome=ended_by_stop(sid), run="r1", step="build", reason="ended")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
