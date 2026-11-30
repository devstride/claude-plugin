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
import session_rename  # noqa: E402
import session_stop  # noqa: E402

SEQUENCE_NAME = "sequence-%s.json"
MACHINE_ID = re.compile(r"^[A-Za-z0-9_-]{1,128}$")
KEY = re.compile(r"^[0-9a-f]{64}$")
STOP, RENAME = "stop-session", "rename-session"
KEPT, UNKNOWN_SESSION = "kept", "unknown-session"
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


def stop_session(payload, environ):
    sid = payload.get("sessionId")
    if not own_session(sid, environ):
        return "failed", UNKNOWN_SESSION
    stop = session_stop.stop_of({"id": payload.get("stopId"), "by": payload.get("by"), "at": payload.get("at"),
                                 "reason": payload.get("reason"), "scope": payload.get("scope")})
    if stop is None:
        return "failed", UNKNOWN_SESSION
    kept = session_stop.read(sid, environ)
    already = isinstance(kept, dict) and kept.get("id") == stop["id"] and kept.get("acknowledged") is True
    session_stop.write(sid, stop, acknowledged=already, environ=environ)
    return "done", KEPT


def rename_session(payload, environ):
    sid = payload.get("sessionId")
    if not own_session(sid, environ):
        return "failed", UNKNOWN_SESSION
    name, at = session_rename.clean(payload.get("name")), session_rename.stamp(payload.get("at"))
    if name and at:
        session_rename.write(sid, name, at)
    return "done", KEPT


HANDLERS = {STOP: stop_session, RENAME: rename_session}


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


def run(command, key, acted, environ=None, now=None):
    """What to settle `command` with, as (status, code, handled): `handled` True when a handler ran
    now, so the caller writes it as acted on before it posts the result. `acted` is `last_acted`."""
    environ = os.environ if environ is None else environ
    now = time.time() if now is None else now
    if not signed(command, key):
        return "failed", BAD_SIGNATURE, False
    if command["id"] == acted.get("id") and acted.get("status") in ("done", "failed"):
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
    status, code = handler(payload, environ)
    return status, code, True
