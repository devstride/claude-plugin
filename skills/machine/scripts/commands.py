"""skills/machine/scripts/commands.py — the commands DevStride sends this machine, and the checks each one
passes before anything acts on it: python3 and the standard library only.

DevStride never sends a command on the socket. The socket says "look"; the supervisor (supervisor.py)
then fetches the machine's commands over HTTPS with the machine's own key, and for each one:

  1. the signature: the canonical command is rebuilt from what was handed out and its HMAC-SHA256,
     under the machine key the check-in gave (kept in memory only), compared in constant time.
     The payload is parsed only after this (bad-signature).
  2. a command this machine already acted on (the supervisor died between acting and settling):
     its stored result is posted again, and nothing runs twice.
  3. the expiry, against this machine's own clock (expired).
  4. the order: the sequence is above the last one this machine acted on (replayed).
  5. the type is one this machine knows (unsupported-command).

A command that fails a check is settled failed with that code; no handler runs. A handler's result is
written to sequence-<machine record id>.json (owner-only, in the supervisor's folder) before it is
posted.

The canonical command is seven lines joined by "\\n": the command id, the organization id, the machine
record id, the sequence in decimal, the type, the expiry in epoch milliseconds and the SHA-256 (hex) of
the payload text as received. The server's command-signing.ts pins the same known answer as the tests.

The handlers:
  stop-session    the session must be one of this machine's (its presence record exists), else
                  failed unknown-session; the stop is kept with session_stop.write, so the stop gate
                  refuses the session's every tool call and prompt from that moment; done kept.
  rename-session  the same session test, then session_rename.write; the title hook applies the name
                  at the session's next prompt; done kept.
  start-run       an item and a repository: the supervisor's runs (runs.py) start a child for it, or
                  answer why not (repository-not-allowed, no-free-checkout, machine-updating,
                  already-running, organization-unconfirmed). Once the child starts the command is
                  acknowledged naming its session and settled later, when the child ends (deferred).
                  With no runs to hand (supervisor.py run --once) it answers machine-updating.
  A command naming a session that is one of the supervisor's runs is carried out only for that run's
  own organization: from any other, a stop fails unknown-session (no stop record is written), an
  interrupt or a message not-running, and an answer not-waiting.
  stop-session    for a session that is one of the supervisor's children, also: the stop record is
                  written first, as for any session, then the child is ended (runs.Runs.stop) and the
                  command settled once it is gone (deferred).
  interrupt-session  only for a session that is one of the supervisor's children (else failed
                  not-running): the child's launcher is asked over its input (runs.Runs.control) to
                  interrupt the turn and hold the session for its person's message; done interrupted,
                  or failed not-supported when the launcher could not, or did not answer in time.
  send-message    the same test, then the message is handed to the child's launcher the same way:
                  done delivered (the session takes it now) or queued (it takes it when its turn ends),
                  else failed not-running or not-supported. The text is never written to a log or file.

  answer-permission-request   a person's Approve or Deny of a permission request ({requestId,
                  sessionId, answer}). For a session that is one of the supervisor's children, the
                  answer is written to its launcher's input and settled when the launcher says what
                  became of it, within 10 seconds (runs.Runs.answer). For any other session of this
                  machine, the answer record is written for the session's waiting hook
                  (permission_requests.py) and settled done applied once the hook took it; one nothing
                  took within 5 seconds is removed, and the command fails not-waiting.

A handler answers (status, code); `deferred` means the command is not settled now: the supervisor's
runs settle it later, and a command handed out again meanwhile is left alone.
"""
import hashlib
import hmac
import json
import os
import re
import sys
import time

# The stop and rename helpers live with the build loop's scripts; the supervisor puts that folder on
# the path, and this does too, so the file also loads when it is started by itself.
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "build-item/scripts"))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import permission_requests  # noqa: E402
import session_rename  # noqa: E402
import session_stop  # noqa: E402

SEQUENCE_NAME = "sequence-%s.json"
MACHINE_ID = re.compile(r"^[A-Za-z0-9_-]{1,128}$")
KEY = re.compile(r"^[0-9a-f]{64}$")
STOP, RENAME, START, ANSWER = "stop-session", "rename-session", "start-run", "answer-permission-request"
INTERRUPT, MESSAGE = "interrupt-session", "send-message"
NOT_RUNNING, NOT_SUPPORTED = "not-running", "not-supported"
KEPT, UNKNOWN_SESSION = "kept", "unknown-session"
APPLIED, NOT_WAITING = "applied", "not-waiting"
TAKE_WAIT = 5  # seconds a waiting hook has to take an answer record
DEFERRED, UPDATING = "deferred", "machine-updating"
BAD_SIGNATURE, EXPIRED, REPLAYED, UNSUPPORTED = "bad-signature", "expired", "replayed", "unsupported-command"


def payload_digest(payload):
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


def canonical(command):
    """The seven lines the signature covers, rebuilt from what was handed out."""
    return "\n".join([command["id"], command["organizationId"], command["machineId"], str(command["sequence"]),
                      command["type"], str(command["expiresAt"]), payload_digest(command["payload"])])


def signed(command, key):
    """Whether `command` carries DevStride's signature under this machine's `key` (hex)."""
    try:
        if not isinstance(key, str) or not KEY.match(key):
            return False
        for name in ("id", "organizationId", "machineId", "type", "payload", "signature"):
            if not isinstance(command.get(name), str):
                return False
        for name in ("sequence", "expiresAt"):
            value = command.get(name)
            if not isinstance(value, int) or isinstance(value, bool):
                return False
        expected = hmac.new(bytes.fromhex(key), canonical(command).encode("utf-8"), hashlib.sha256).hexdigest()
        return hmac.compare_digest(expected, command["signature"])
    except (AttributeError, TypeError, ValueError):
        return False


# ── the handlers ─────────────────────────────────────────────────────────────────────────────────

def own_session(sid, environ):
    """Whether the session is one of this machine's: the reporter keeps a presence record for it."""
    if not isinstance(sid, str) or not session_stop.SESSION_ID.match(sid):
        return False
    return os.path.isfile(session_stop.path(sid, environ, "presence"))


def org_of(context):
    """The organization the command came from."""
    return ((context or {}).get("command") or {}).get("organizationId")


def foreign(runs, sid, context):
    """Whether `sid` is a run of the supervisor's that belongs to another organization than the
    command's: such a command is refused, whatever its session would otherwise allow."""
    if runs is None or not isinstance(sid, str):
        return False
    owner = runs.owner_of(sid)
    return owner is not None and owner != org_of(context)


def stop_session(payload, environ, context=None):
    sid = payload.get("sessionId")
    runs = (context or {}).get("runs")
    if foreign(runs, sid, context):
        return "failed", UNKNOWN_SESSION  # no stop record either: the gate would obey it
    child = runs is not None and isinstance(sid, str) and runs.is_child(sid, org_of(context))
    if not child and not own_session(sid, environ):
        return "failed", UNKNOWN_SESSION
    stop = session_stop.stop_of({"id": payload.get("stopId"), "by": payload.get("by"), "at": payload.get("at"),
                                 "reason": payload.get("reason"), "scope": payload.get("scope")})
    if stop is None:
        return "failed", UNKNOWN_SESSION
    kept = session_stop.read(sid, environ)
    already = isinstance(kept, dict) and kept.get("id") == stop["id"] and kept.get("acknowledged") is True
    # Written first, for a child too: a person's stop wins everywhere on the machine from here on.
    session_stop.write(sid, stop, acknowledged=already, environ=environ)
    if child:
        ended = runs.stop(context["command"], payload)
        if ended is not None:
            return ended
    return "done", KEPT


def start_run(payload, environ, context=None):
    runs = (context or {}).get("runs")
    if runs is None:
        return "failed", UPDATING
    return runs.start(context["command"], payload, context.get("enrollment") or {})


def rename_session(payload, environ, context=None):
    sid = payload.get("sessionId")
    if not own_session(sid, environ):
        return "failed", UNKNOWN_SESSION
    name, at = session_rename.clean(payload.get("name")), session_rename.stamp(payload.get("at"))
    if name and at:
        session_rename.write(sid, name, at)
    return "done", KEPT


def steer(payload, context, control):
    """Hand `control` to the launcher of the supervisor's child running the payload's session."""
    runs, sid = (context or {}).get("runs"), payload.get("sessionId")
    if (runs is None or not isinstance(sid, str) or foreign(runs, sid, context)
            or not runs.is_child(sid, org_of(context))):
        return None, ("failed", NOT_RUNNING)
    answer = runs.control(sid, dict(control, id=context["command"]["id"]))
    if answer is None:
        return None, ("failed", NOT_SUPPORTED if runs.is_child(sid) else NOT_RUNNING)
    if answer.get("event") == "control-refused":
        return None, ("failed", NOT_RUNNING if answer.get("reason") == NOT_RUNNING else NOT_SUPPORTED)
    return answer, None


def interrupt_session(payload, environ, context=None):
    answer, refused = steer(payload, context, {"control": "interrupt"})
    if refused:
        return refused
    return ("done", "interrupted") if answer.get("event") == "interrupted" else ("failed", NOT_SUPPORTED)


def send_message(payload, environ, context=None):
    text = payload.get("text")
    if not isinstance(text, str) or not text.strip():
        return "failed", NOT_SUPPORTED
    answer, refused = steer(payload, context, {"control": "message", "text": text})
    if refused:
        return refused
    if answer.get("event") != "message-delivered":
        return "failed", NOT_SUPPORTED
    return "done", "delivered" if answer.get("when") == "now" else "queued"


def answer_permission(payload, environ, context=None):
    sid, request, answer = payload.get("sessionId"), payload.get("requestId"), payload.get("answer")
    if (not isinstance(sid, str) or not isinstance(request, str) or not permission_requests.REQUEST.match(request)
            or answer not in permission_requests.ANSWERS):
        return "failed", NOT_WAITING
    runs = (context or {}).get("runs")
    if foreign(runs, sid, context):
        return "failed", NOT_WAITING
    if runs is not None:
        settled = runs.answer(sid, request, answer, org=org_of(context))
        if settled is not None:
            return settled
    if not own_session(sid, environ):
        return "failed", NOT_WAITING
    try:
        permission_requests.write_answer(sid, request, answer, environ)
    except Exception:
        return "failed", NOT_WAITING
    deadline = time.monotonic() + (context or {}).get("takeWait", TAKE_WAIT)
    while time.monotonic() < deadline:
        if not permission_requests.answer_waits(sid, request, environ):
            return "done", APPLIED
        time.sleep(0.1)
    # Nothing took it. A record that is gone by now was taken in this very moment.
    return ("failed", NOT_WAITING) if permission_requests.remove_answer(sid, request, environ) else ("done", APPLIED)


HANDLERS = {STOP: stop_session, RENAME: rename_session, START: start_run, INTERRUPT: interrupt_session,
            MESSAGE: send_message, ANSWER: answer_permission}


def after_settled(command, result, environ):
    """Once DevStride has taken a kept stop, the record says so, so the session's own stop check does
    not tell DevStride again."""
    if command.get("type") != STOP or result != ("done", KEPT):
        return
    try:
        payload = json.loads(command["payload"])
        sid = payload.get("sessionId")
        kept = session_stop.read(sid, environ)
        if isinstance(kept, dict) and kept.get("id") == payload.get("stopId") and not kept.get("acknowledged"):
            session_stop.write(sid, kept, acknowledged=True, environ=environ)
    except (OSError, ValueError, AttributeError, TypeError):
        pass


# ── what this machine last acted on ──────────────────────────────────────────────────────────────

def sequence_path(folder, machine_id):
    if not MACHINE_ID.match(machine_id or ""):
        raise ValueError("not a machine record id")
    return os.path.join(folder, SEQUENCE_NAME % machine_id)


def last_acted(load, folder, machine_id):
    """{"sequence", "id", "status", "code"} of the last command this machine acted on, or a zero
    sequence. `load` is reporter_credential.load (it refuses a file that is not safely this user's);
    an unreadable file counts as none, so nothing is ever skipped because of it."""
    try:
        values = load(sequence_path(folder, machine_id), "command sequence")
    except Exception:
        values = None
    if not isinstance(values, dict) or not isinstance(values.get("sequence"), int):
        return {"sequence": 0, "id": None, "status": None, "code": None}
    return values


def run(command, key, acted, environ=None, now=None, context=None):
    """What to settle `command` with, as (status, code, handled): `handled` True when a handler ran
    now, so the caller writes it as acted on before it posts the result. `acted` is `last_acted`.
    `context` is what the supervisor hands a handler: {"runs", "enrollment"}; the command is added.
    A status of `deferred` is not posted: the supervisor's runs settle the command later."""
    environ = os.environ if environ is None else environ
    now = time.time() if now is None else now
    if not signed(command, key):
        return "failed", BAD_SIGNATURE, False
    if command["id"] == acted.get("id") and acted.get("status") in ("done", "failed", DEFERRED):
        return acted["status"], acted["code"], False
    if command["expiresAt"] <= now * 1000:
        return "failed", EXPIRED, False
    if command["sequence"] <= acted.get("sequence", 0):
        return "failed", REPLAYED, False
    handler = HANDLERS.get(command["type"])
    if handler is None:
        return "failed", UNSUPPORTED, False
    try:
        payload = json.loads(command["payload"])
    except ValueError:
        return "failed", UNSUPPORTED, False
    if not isinstance(payload, dict):
        return "failed", UNSUPPORTED, False
    status, code = handler(payload, environ, dict(context or {}, command=command))
    return status, code, True
