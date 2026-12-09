#!/usr/bin/env python3
"""hooks/permission-request.py — a permission prompt left unanswered at a terminal also waits in
DevStride, where the session's person can Approve or Deny it.

A PermissionRequest hook: Claude Code runs it when it is about to ask a person for permission to
use a tool. The prompt stays open at the terminal while this runs, and an answer there always
stands. It exits 0 with no output, at once, unless ALL of these hold (each a local read, none
touches the network):

  - the payload names no agent_id: the request is the main conversation's, not a helper agent's;
  - the session's live-status record exists (hooks/presence.py keeps it) and does not say the
    session runs with nobody at it: such a session is answered through its launcher, never here,
    and a machine with live status switched off sends nothing;
  - this machine's supervisor is running, the machine is enrolled in the session's organization,
    and the supervisor's status file says machine commands are on there.

Then, in order:
  1. it waits, at most 15 seconds, until the live-status record says the session is waiting on its
     person (Claude Code tells the presence hook so once the prompt has gone unanswered for a few
     seconds). A prompt answered before then never leaves the machine.
  2. it finds the call in the session's transcript: the latest call of that tool with that input.
     The payload carries no call id, and without the call it could never learn that the terminal
     answered; when it cannot find it, it files nothing.
  3. it files the request with DevStride (skills/machine/scripts/permission_requests.py: the tool's
     name, a one-line summary, whether that summary is the whole of the call, and the rule "for the
     rest of this run" would add; never a file's content). A request that is not whole can only be
     denied in DevStride; it can still be answered here.
     A filing that fails or is refused ends the hook silently.
  4. it then looks once a second for the first of:
       - an answer record for this session and request, which it takes and prints as its decision:
         {"hookSpecificOutput": {"hookEventName": "PermissionRequest", "decision": {"behavior":
         "allow"}}}, with "updatedPermissions" (the allow rules Claude Code suggested, each with
         destination session) for the rest of the run, or {"behavior": "deny", "message": ...};
       - the call's result in the transcript, a terminate signal, or the process that started the
         hook gone: the terminal answered; the request is closed as answered at the terminal,
         nothing is printed;
       - the session's process is gone: closed as session ended;
       - two minutes: the same request is filed once more, which is when DevStride notifies;
       - thirty minutes: closed as timed out, nothing printed. The prompt simply stays.

FAILS OPEN on everything: any error, a helper that cannot load, no session id. It never prints
anything but a decision a person gave. DEVSTRIDE_PERMISSION_WAIT, DEVSTRIDE_PERMISSION_NOTIFY_AFTER
and DEVSTRIDE_PERMISSION_PROMPT_WAIT (seconds) exist for the tests only. The contract:
skills/setup/references/session-presence.md. python3 and the standard library only.
"""
import importlib.util
import json
import os
import signal
import sys
import time
import uuid

sys.dont_write_bytecode = True  # never leave compiled files in the installed plugin
PLUGIN_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PAYLOAD_LIMIT = 4 * 1048576
TRANSCRIPT_TAIL = 8 * 1048576
STATUS_FRESH = 120   # the supervisor rewrites its status file every ten seconds
PROMPT_WAIT = 15     # how long it waits for the prompt to go unanswered
# The longest it can run: PROMPT_WAIT, one filing, the 30-minute wait and one close, each call at
# most CALL_TIMEOUT seconds. hooks/hooks.json gives it 1,900 seconds, a margin above that
# (scripts/tests/permission-request.sh checks it), so Claude Code never ends it mid-close.


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def seconds(name, default):
    try:
        return max(0.05, float(os.environ.get(name) or default))
    except ValueError:
        return float(default)


def supervisor_row(store, portable, org):
    """The running supervisor's row for `org` with machine commands on, or None."""
    try:
        status = store.load(os.path.join(store.cache_folder(), "supervisor", "status.json"), "supervisor")
    except Exception:
        return None
    if not isinstance(status, dict) or not isinstance(status.get("pid"), int) or not portable.alive(status["pid"]):
        return None
    if not isinstance(status.get("updatedAt"), (int, float)) or time.time() - status["updatedAt"] > STATUS_FRESH:
        return None
    for row in status.get("enrollments") or []:
        if (isinstance(row, dict) and row.get("organizationId") == org and row.get("commandsEnabled") is True
                and row.get("state") in ("connected", "checking-in") and isinstance(row.get("machineId"), str)):
            return row
    return None


def parts_of(line):
    try:
        row = json.loads(line)
    except ValueError:
        return []
    content = ((row.get("message") or {}).get("content") if isinstance(row, dict) else None)
    return [part for part in content if isinstance(part, dict)] if isinstance(content, list) else []


def find_call(transcript, tool, tool_input):
    """(the call's id, the transcript's size when read) for the latest unanswered call of `tool`
    with `tool_input`; (None, 0) when there is none."""
    try:
        size = os.path.getsize(transcript)
        with open(transcript, "rb") as handle:
            handle.seek(max(0, size - TRANSCRIPT_TAIL))
            text = handle.read().decode("utf-8", "replace")
    except OSError:
        return None, 0
    found, answered = None, set()
    for line in text.splitlines():
        for part in parts_of(line):
            if part.get("type") == "tool_use" and part.get("name") == tool and part.get("input") == tool_input:
                found = part.get("id")
            elif part.get("type") == "tool_result":
                answered.add(part.get("tool_use_id"))
    if not isinstance(found, str) or found in answered:
        return None, 0
    return found, size


class Follow:
    """The transcript from `offset` on, read as it grows."""

    def __init__(self, transcript, offset):
        self.transcript, self.offset, self.rest = transcript, offset, b""

    def answered(self, call):
        try:
            with open(self.transcript, "rb") as handle:
                handle.seek(self.offset)
                chunk = handle.read()
                self.offset = handle.tell()
        except OSError:
            return False
        lines = (self.rest + chunk).split(b"\n")
        self.rest = lines.pop()
        return any(part.get("type") == "tool_result" and part.get("tool_use_id") == call
                   for line in lines for part in parts_of(line.decode("utf-8", "replace")))


def decision(answer, rules):
    if answer == "deny":
        said = {"behavior": "deny", "message": "Denied from DevStride."}
    else:
        said = {"behavior": "allow"}
        if answer == "approve-for-run" and rules:
            said["updatedPermissions"] = rules
    return {"hookSpecificOutput": {"hookEventName": "PermissionRequest", "decision": said}}


def run():
    scripts = os.path.join(PLUGIN_ROOT, "skills/build-item/scripts")
    sys.path.insert(0, scripts)
    import portable
    try:
        payload = json.loads(portable.stdin_text(PAYLOAD_LIMIT) or "{}")
    except Exception:
        return None
    if not isinstance(payload, dict) or payload.get("agent_id"):
        return None
    session, tool, tool_input = payload.get("session_id"), payload.get("tool_name"), payload.get("tool_input")
    transcript = payload.get("transcript_path")
    if not (isinstance(session, str) and isinstance(tool, str) and tool and isinstance(transcript, str)):
        return None
    presence = _load("devstride_presence", os.path.join(PLUGIN_ROOT, "hooks", "presence.py"))
    record = presence.load(session)
    if not record or record.get("unattended") is True:
        return None
    requests = _load("devstride_permission_requests",
                     os.path.join(PLUGIN_ROOT, "skills/machine/scripts/permission_requests.py"))
    store = requests.store
    cwd = payload.get("cwd") if isinstance(payload.get("cwd"), str) and payload.get("cwd") else None
    enrollment = requests.enrollment_for(session, cwd=cwd, top=presence.repo_top(cwd) if cwd else None)
    if not enrollment:
        return None
    org = enrollment["organizationId"]
    row = supervisor_row(store, portable, org)
    if not row:
        return None
    machine = row["machineId"]

    signalled = []
    parent = os.getppid()

    def left():
        """Claude Code no longer waits for this hook: it signalled it, or what started it is gone."""
        return bool(signalled) or os.getppid() != parent
    for name in ("SIGTERM", "SIGINT", "SIGHUP"):
        number = getattr(signal, name, None)
        if number is not None:
            try:
                signal.signal(number, lambda *_: signalled.append(True))
            except (OSError, ValueError):
                pass

    # 1. the prompt has gone unanswered
    deadline = time.monotonic() + seconds("DEVSTRIDE_PERMISSION_PROMPT_WAIT", PROMPT_WAIT)
    while (presence.load(session) or {}).get("state") != "waiting":
        if left() or time.monotonic() >= deadline:
            return None
        time.sleep(0.5)
    # 2. the call
    call_id, offset = find_call(transcript, tool, tool_input)
    if not call_id:
        return None
    # 3. file it
    call = requests.machine_call(enrollment)
    request = str(uuid.uuid4())
    suggestions = payload.get("permission_suggestions")
    (summary, whole), label = requests.describe(tool, tool_input), requests.rule_label(suggestions)

    def file():
        return requests.file_request(call, org, machine, request, session, "terminal", tool, summary, whole, label)[0]
    if file() != "filed":
        return None
    # 4. the first of an answer, the terminal, the session's end, and the clock
    follow = Follow(transcript, offset)
    filed = time.monotonic()
    again = filed + seconds("DEVSTRIDE_PERMISSION_NOTIFY_AFTER", 120)
    limit = filed + requests.wait_seconds()
    owner = record.get("owner")
    while True:
        answer = requests.take_answer(session, request)
        if answer:
            return decision(answer, requests.session_rules(suggestions))
        if left() or follow.answered(call_id):
            requests.close_request(call, org, machine, request, "answered-at-terminal")
            return None
        if isinstance(owner, int) and owner > 0 and not portable.alive(owner):
            requests.close_request(call, org, machine, request, "session-ended")
            return None
        now = time.monotonic()
        if again and now >= again:
            again = None
            file()
        if now >= limit:
            requests.close_request(call, org, machine, request, "timed-out")
            return None
        time.sleep(1 if limit - now > 1 else max(0.05, limit - now))


def main(argv):
    try:
        said = run()
    except Exception:
        said = None
    if said:
        sys.stdout.write(json.dumps(said) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
