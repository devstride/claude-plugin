#!/usr/bin/env python3
"""A fake DevStride MCP server for scripts/tests/clearance-devstride.sh, presence.sh,
presence-report.sh and unattended.sh: the six claim tools, `report_session_presence`,
`get_workflow_for_item` and `sync_session_stop` over HTTP
on 127.0.0.1, with the claims kept in <state dir>/claims.json. Usage: fake-devstride.py <state dir>; it writes its
port to <state dir>/port once it listens and serves until killed.

`report_session_presence` refuses what the real operation refuses (an unknown key, a bad event,
state or session id, a control character, an over-long text, an interval outside 1 to 60, a stamp
that is not a whole number, an `unattended` that is not true or false) and appends each accepted call's arguments to <state dir>/presence.jsonl
with `_keyDigest`, the digest of the API key header it arrived with (never the key). It answers
{outcome: recorded}, or `ended` for an end, or the word in the control file `presence-outcome`; a
recorded answer also carries `rename`, the JSON object in the control file `presence-rename`, as
the real server does, until a report sends that object's `at` back as `renameApplied`, and
`recordActivity`, true or false as the control file `record-activity` says (without that file the
answer has no such key, as a server from before it). A report's `activity` is checked as the real
operation checks it: at most 60 entries of {at, kind, tool?, text?, count?} and nothing else.

`get_workflow_for_item` appends its arguments to <state dir>/workflow-for-item.jsonl and answers
the JSON object in the control file `workflow-for-item`, else {match: null}.

`get_item` appends its arguments to <state dir>/get-item.jsonl and answers {number, title}, the
title being the text of the control file `item-title`; without that file, a tool error (not found).

`sync_session_stop` takes {sessionId, acknowledged?} and nothing else, and answers {stop: null}, or
{stop: <the JSON object in the control file `stop`>} while that file is there (a stop a person asked
for, open for every session that asks); a recorded presence answer carries the same `stop`. Each
call's arguments go to <state dir>/stop-sync.jsonl with `_at` (when it arrived, epoch seconds) and
`_open` (the open stop's id, or null).

Control files in the state dir (any may be absent):
  now        an ISO instant used as the server's clock (default: the real one)
  mode       unknown-tool | tool401 | toolgateway | http403 | http401 | http500 | http429 | bad-json | forbidden |
             redirect (a 302 to /followed, which marks the file `followed` when anything asks for it) |
             echo-key (a tool error whose text repeats the key and secret that arrived) — every call
             answers that way (consumed by nothing)
  delay      seconds every call waits before it is answered
  stop-delay seconds a `sync_session_stop` call waits before it is answered (its arrival is
             written down at once)
  any-key    its presence accepts any API key (the digest in presence.jsonl says which one arrived)
  fail-once  the file's presence makes the next call answer HTTP 500, then removes it
  fail-times "<n> <status>": the next n calls answer that HTTP status, one fewer each call
  fail-tool "<tool> <n> <status>": the next n calls of that one tool answer that HTTP status
  tool-error-times "<n>|<text>": the next n calls answer as a tool error carrying that text
  lose-release "once" | "retake": the next release lands and answers 503; with retake, another
    holder's claim is in its place by the time the caller looks again
  sse        its presence answers as text/event-stream instead of JSON
  version    text sent as the X-DevStride-Version response header
Expected credentials: headers must equal FAKE_DS_KEY / FAKE_DS_SECRET / FAKE_DS_ORG (defaults
test-key / test-secret / org-1), or name a machine key in <state dir>/machine-keys.json (below), which
the MCP address takes only for `report_session_presence` and `sync_session_stop`, as the real server
does; a machine key's report whose machineUid is not its record's is answered `wrong-machine` and
recorded nowhere.

The machine routes, as the API serves them (the key as `Authorization: Basic key:secret`):
  POST /v1/agent-machines/enrollments/collect  public: {secret: 64 lowercase hex, machineUid}, HTTP 400
             for anything else; always HTTP 200 with {data: {status}}. An approval is the JSON object
             (or list of them) in the control file `approved.json`: {fingerprint, machineUid,
             organizationId, organizationSlug, organizationName, username, machineName,
             ownerHasOtherOrganizations}. No approval for sha256(secret): pending (a wrong secret reads
             as one never approved); the control file `collect-expired`: expired; an approval for
             another machineUid: refused "This approval is for another computer."; else enrolled,
             with a new key whose secret IS the posted secret, kept in machine-keys.json; a second
             collect answers the same enrolled answer. enroll.jsonl gets {fingerprint, machineUid,
             status} per call, never the secret.
  GET /v1/organizations/{org}/agent-machines/self     the key's own machine record; 401 for an unknown key.
  DELETE /v1/organizations/{org}/agent-machines/{id}  the key's own machine only (403 otherwise): removed,
             so its key is refused from then on; {data: {success: true}}.
machine-keys.json maps a key id to {secret, organizationId, organizationSlug, username, machineId,
machineUid, name, ownerHasOtherOrganizations}; a test may write one by hand. machine-calls.log gets
{method, path, key} per machine route call (the key's public id, never its secret). calls.log gets one line per call: tool, kind, key, the holder as
its digest, any takeover digest, the machine, and the session name and identity — never a credential or a
raw holder.
"""
import base64, hashlib, json, os, re, sys, time
from datetime import datetime, timedelta, timezone
import socketserver
from http.server import BaseHTTPRequestHandler, HTTPServer

STATE = sys.argv[1]
KEY, SECRET, ORG = (os.environ.get("FAKE_DS_KEY", "test-key"), os.environ.get("FAKE_DS_SECRET", "test-secret"),
                    os.environ.get("FAKE_DS_ORG", "org-1"))


class LostReply(Exception):
    """The call landed and its answer never reached the caller."""


def control(name):
    try:
        with open(os.path.join(STATE, name)) as handle:
            return handle.read().strip()
    except OSError:
        return None


def now():
    forced = control("now")
    if forced:
        return datetime.fromisoformat(forced.replace("Z", "+00:00"))
    return datetime.now(timezone.utc).replace(microsecond=0)


def iso(value):
    return value.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")


def load():
    try:
        with open(os.path.join(STATE, "claims.json")) as handle:
            return json.load(handle)
    except (OSError, ValueError):
        return {}


def save(rows):
    with open(os.path.join(STATE, "claims.json"), "w") as handle:
        json.dump(rows, handle)


def digest(holder):
    return hashlib.sha256(holder.encode()).hexdigest()


def live(row):
    return row is not None and not row.get("releasedAt")


def expired(row):
    return datetime.fromisoformat(row["expiresAt"].replace("Z", "+00:00")) <= now()


def stamp(row, a, holder_digest=None):
    at = now()
    minutes = a.get("expiryMinutes") or 240
    if a.get("phase") and a["phase"] != row.get("phase"):
        row["phaseStartedAt"] = iso(at)
    for field in ("purpose", "phase", "payload"):
        if a.get(field) is not None:
            row[field] = a[field]
    row["heartbeatAt"] = iso(at)
    row["expiresAt"] = iso(at + timedelta(minutes=minutes))
    if holder_digest:
        row["holderDigest"] = holder_digest


def fresh(a):
    at = iso(now())
    row = {"kind": a["kind"], "key": a["key"], "holderDigest": digest(a["holder"]), "machine": a.get("machine"),
           "sessionName": a.get("sessionName"), "purpose": a.get("purpose"), "phase": a.get("phase"),
           "payload": a.get("payload"), "claimedAt": at, "heartbeatAt": at, "phaseStartedAt": at,
           "expiresAt": iso(now() + timedelta(minutes=a.get("expiryMinutes") or 240)), "releasedAt": None, "outcome": None}
    return row


PRESENCE_TEXT = {"machine": 200, "label": 200, "branch": 500, "checkout": 500, "item": 64, "pluginVersion": 64, "endReason": 64,
                 "renameApplied": 64}
PRESENCE_STAMPS = ("reportedAt", "activeAt", "busySince")
PRESENCE_KEYS = set(PRESENCE_TEXT) | set(PRESENCE_STAMPS) | {"event", "sessionId", "state", "intervalMinutes", "machineUid",
                                                              "machineId", "unattended", "pluginSource", "activity"}
ACTIVITY_KEYS = {"at", "kind", "tool", "text", "count"}
PLUGIN_SOURCES = ("github", "devstride", "other")  # the server that ships with the reported source knows these
UID_RULE = re.compile(r"^[A-Za-z0-9_-]{16,64}$")
SECRET_RULE = re.compile(r"^[0-9a-f]{64}$")


def machine_keys():
    try:
        with open(os.path.join(STATE, "machine-keys.json")) as handle:
            found = json.load(handle)
        return found if isinstance(found, dict) else {}
    except (OSError, ValueError):
        return {}


def save_machine_keys(keys):
    with open(os.path.join(STATE, "machine-keys.json"), "w") as handle:
        json.dump(keys, handle)


def machine_key(key, secret, org=None):
    """The machine key record these credentials name, or None."""
    found = machine_keys().get(key or "")
    if found and found.get("secret") == secret and (org is None or found.get("organizationId") == org):
        return found
    return None


def approvals():
    text = control("approved.json")
    if not text:
        return []
    found = json.loads(text)
    return found if isinstance(found, list) else [found]


def whole(value):
    return isinstance(value, int) and not isinstance(value, bool)


def presence_problem(a):
    """Why the real operation would refuse this report, or None."""
    if set(a) - PRESENCE_KEYS:
        return "unknown keys: %s" % ", ".join(sorted(set(a) - PRESENCE_KEYS))
    if a.get("event") not in ("start", "beat", "end"):
        return "event"
    if "unattended" in a and not isinstance(a["unattended"], bool):
        return "unattended"
    if "pluginSource" in a and a["pluginSource"] not in PLUGIN_SOURCES:
        return "pluginSource"
    if not isinstance(a.get("sessionId"), str) or not re.match(r"^[A-Za-z0-9][A-Za-z0-9._:-]{0,199}$", a["sessionId"]):
        return "sessionId"
    if "state" in a and a["state"] not in ("starting", "working", "waiting", "idle"):
        return "state"
    if not isinstance(a.get("machine"), str):
        return "machine"
    for name, limit in PRESENCE_TEXT.items():
        if name in a and (not isinstance(a[name], str) or not a[name] or len(a[name]) > limit or re.search(r"[\x00-\x1f\x7f]", a[name])):
            return name
    if "machineUid" in a and (not isinstance(a["machineUid"], str) or not UID_RULE.match(a["machineUid"])):
        return "machineUid"
    if "machineId" in a and (not isinstance(a["machineId"], str) or not a["machineId"] or len(a["machineId"]) > 64):
        return "machineId"
    if "intervalMinutes" in a and (not whole(a["intervalMinutes"]) or not 1 <= a["intervalMinutes"] <= 60):
        return "intervalMinutes"
    for name in PRESENCE_STAMPS:
        if name in a and (not whole(a[name]) or not 0 < a[name] < 10 ** 16):
            return name
    if "activity" in a and (not isinstance(a["activity"], list) or len(a["activity"]) > 60
                            or any(activity_problem(entry) for entry in a["activity"])):
        return "activity"
    return None


def activity_problem(e):
    """Whether the real operation would refuse this activity entry."""
    if not isinstance(e, dict) or set(e) - ACTIVITY_KEYS or e.get("kind") not in ("tool", "prompt", "turn-end"):
        return True
    if not whole(e.get("at")) or e["at"] < 0:
        return True
    if "tool" in e and (not isinstance(e["tool"], str) or not re.match(r"^[A-Za-z0-9_.:-]{1,128}$", e["tool"])):
        return True
    if "text" in e and (not isinstance(e["text"], str) or not e["text"] or re.search(r"[\x00-\x1f\x7f]", e["text"])
                        or len(e["text"].encode("utf-16-le")) // 2 > 160):
        return True
    return "count" in e and (not whole(e["count"]) or not 1 <= e["count"] <= 100000)


def open_stop():
    """The stop a person asked for (the control file `stop`), or None."""
    text = control("stop")
    return json.loads(text) if text else None


def stop_problem(a):
    """Why the real operation would refuse this stop check, or None."""
    if set(a) - {"sessionId", "acknowledged"}:
        return "unknown keys: %s" % ", ".join(sorted(set(a) - {"sessionId", "acknowledged"}))
    if not isinstance(a.get("sessionId"), str) or not re.match(r"^[A-Za-z0-9][A-Za-z0-9._:-]{0,199}$", a["sessionId"]):
        return "sessionId"
    if "acknowledged" in a and (not isinstance(a["acknowledged"], str) or not a["acknowledged"]):
        return "acknowledged"
    return None


def call(tool, a):
    rows = load()
    slot = "%s|%s" % (a.get("kind"), a.get("key"))
    row = rows.get(slot)
    me = digest(a["holder"]) if a.get("holder") else None
    if tool == "get_claim":
        return row if live(row) or (a.get("includeReleased") and row) else None
    if tool == "list_claims":
        if a.get("state") == "all":  # as the real server answers it: every row, each saying which it is
            return [dict(r, state="released" if r.get("releasedAt") else "expired" if expired(r) else "live")
                    for r in rows.values()]
        return [r for r in rows.values() if live(r)]
    if tool == "claim_work":
        take = (a.get("takeover") or {}).get("expectedHolderDigest")
        if not live(row):
            rows[slot] = fresh(a); save(rows)
            return {"won": True, "expired": False, "final": False, "takenOver": False, "renewed": False, "claim": rows[slot]}
        if row["holderDigest"] == me:
            stamp(row, a)
            if a.get("sessionName"):  # the real server renames a renewing holder's claim
                row["sessionName"] = a["sessionName"]
            save(rows)
            return {"won": True, "expired": False, "final": False, "takenOver": False, "renewed": True, "claim": row}
        if expired(row) and take == row["holderDigest"]:
            rows[slot] = fresh(a); save(rows)
            return {"won": True, "expired": True, "final": False, "takenOver": True, "renewed": False, "claim": rows[slot]}
        return {"won": False, "expired": expired(row), "final": False, "takenOver": False, "renewed": False, "claim": row}
    if not live(row):
        return {"outcome": "NOT_HOLDER", "current": None}
    if tool == "heartbeat_claim":
        if row["holderDigest"] != me:  # the real server renews its holder's lapsed claim too
            return {"outcome": "NOT_HOLDER", "current": row}
        stamp(row, a); save(rows)
        return row
    if tool == "release_claim":
        if row["holderDigest"] != me and not a.get("force"):
            return {"outcome": "NOT_HOLDER", "current": row}
        row["releasedAt"] = iso(now()); row["outcome"] = a.get("outcome")
        lose = control("lose-release")
        if lose:
            # The release lands, its answer is lost; with "retake", another release holds it by then.
            os.remove(os.path.join(STATE, "lose-release"))
            if lose == "retake":
                rows[slot] = fresh({"kind": row["kind"], "key": row["key"], "holder": "claude:someone-else",
                                    "machine": "m5-other", "purpose": "release", "phase": "claimed",
                                    "payload": {"v": 1, "repo": row["key"], "takenAt": iso(now()), "user": "bob"}})
            save(rows)
            raise LostReply()
        save(rows)
        return {"released": True, "claim": row}
    if tool == "adopt_claim":
        if row["holderDigest"] != a.get("expectedHolderDigest"):
            return {"outcome": "NOT_HOLDER", "current": row}
        row["machine"] = a.get("machine")
        row["sessionName"] = a.get("sessionName")
        stamp(row, dict(a, expiryMinutes=20), holder_digest=me)  # adopt takes no expiry: the kind's default
        save(rows)
        return row
    raise KeyError(tool)


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def reply(self, code, body, headers=None, kind="application/json"):
        data = body.encode()
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        for name, value in (headers or {}).items():
            self.send_header(name, value)
        if control("version"):
            self.send_header("X-DevStride-Version", control("version"))
        self.end_headers()
        self.wfile.write(data)

    def rpc(self, result=None, error=None):
        message = {"jsonrpc": "2.0", "id": 1}
        message.update({"error": error} if error else {"result": result})
        if control("sse") is not None:
            return self.reply(200, "event: message\ndata: %s\n\n" % json.dumps(message), kind="text/event-stream")
        return self.reply(200, json.dumps(message))

    def text(self, text, is_error=False):
        return self.rpc({"content": [{"type": "text", "text": text}], "isError": is_error})

    def do_GET(self):  # only a client that follows the redirect ever asks, and the machine's own record
        if self.path.startswith("/v1/"):
            return self.machine_route("GET", None)
        if self.path == "/followed":
            open(os.path.join(STATE, "followed"), "w").close()
        return self.reply(200 if self.path == "/followed" else 404, "{}")

    def do_DELETE(self):
        return self.machine_route("DELETE", None)

    def basic(self):
        """(key, secret) from `Authorization: Basic`, or (None, None)."""
        value = self.headers.get("Authorization") or ""
        if not value.startswith("Basic "):
            return None, None
        try:
            key, secret = base64.b64decode(value[6:]).decode().split(":", 1)
        except Exception:
            return None, None
        return key, secret

    def machine_route(self, method, body):
        key, secret = self.basic()
        with open(os.path.join(STATE, "machine-calls.log"), "a") as handle:
            handle.write(json.dumps({"method": method, "path": self.path, "key": key}) + "\n")
        if control("mode") == "redirect":
            self.send_response(302)
            self.send_header("Location", "/followed")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return None
        if control("mode") in ("http500", "http429"):
            return self.reply(int(control("mode")[4:]), "{}")
        if method == "POST" and self.path == "/v1/agent-machines/enrollments/collect":
            return self.collect(body)
        found = re.match(r"^/v1/organizations/([^/]+)/agent-machines/([^/]+)$", self.path)
        if not found:
            return self.reply(404, '{"message":"no such route"}')
        mine = machine_key(key, secret, found.group(1))
        if not mine:
            return self.reply(401, '{"message":"Unauthorized"}')
        if method == "GET" and found.group(2) == "self":
            return self.reply(200, json.dumps({"data": {
                "id": mine["machineId"], "name": mine["name"], "machineUid": mine["machineUid"],
                "organizationId": mine["organizationId"], "organizationSlug": mine["organizationSlug"],
                "username": mine["username"], "ownerHasOtherOrganizations": bool(mine.get("ownerHasOtherOrganizations"))}}))
        if method == "DELETE":
            if found.group(2) != mine["machineId"]:
                return self.reply(403, '{"message":"You may remove only your own machines."}')
            keys = machine_keys()
            keys.pop(key, None)
            save_machine_keys(keys)
            return self.reply(200, json.dumps({"data": {"success": True}}))
        return self.reply(404, '{"message":"no such route"}')

    def collect(self, body):
        secret, uid = (body or {}).get("secret"), (body or {}).get("machineUid")
        if set(body or {}) - {"secret", "machineUid"} or not isinstance(secret, str) or not SECRET_RULE.match(secret) \
                or not isinstance(uid, str) or not UID_RULE.match(uid):
            return self.reply(400, '{"message":"Invalid request"}')
        fingerprint = hashlib.sha256(secret.encode("utf-8")).hexdigest()
        approval = next((a for a in approvals() if a.get("fingerprint") == fingerprint), None)
        if control("collect-expired") is not None:
            answer = {"status": "expired"}
        elif approval is None:
            answer = {"status": "pending"}
        elif approval.get("machineUid") != uid:
            answer = {"status": "refused", "reason": "This approval is for another computer."}
        else:
            keys = machine_keys()
            key = "mk-" + fingerprint[:12]
            record = keys.get(key) or {
                "secret": secret, "organizationId": approval["organizationId"], "organizationSlug": approval["organizationSlug"],
                "username": approval["username"], "machineId": approval.get("machineId") or "machine-" + fingerprint[:8],
                "machineUid": uid, "name": approval.get("machineName") or "machine",
                "ownerHasOtherOrganizations": bool(approval.get("ownerHasOtherOrganizations"))}
            keys[key] = record
            save_machine_keys(keys)
            answer = {"status": "enrolled", "enrolled": {
                "apiKey": key, "organizationId": record["organizationId"], "organizationSlug": record["organizationSlug"],
                "organizationName": approval.get("organizationName") or record["organizationSlug"], "username": record["username"],
                "machineId": record["machineId"], "machineName": record["name"],
                "ownerHasOtherOrganizations": record["ownerHasOtherOrganizations"]}}
        with open(os.path.join(STATE, "enroll.jsonl"), "a") as handle:
            handle.write(json.dumps({"fingerprint": fingerprint, "machineUid": uid, "status": answer["status"]}) + "\n")
        return self.reply(200, json.dumps({"data": answer}))

    def do_POST(self):
        length = int(self.headers.get("Content-Length") or 0)
        body = json.loads(self.rfile.read(length) or b"{}")
        if self.path.startswith("/v1/"):
            return self.machine_route("POST", body)
        if self.path == "/followed":
            open(os.path.join(STATE, "followed"), "w").close()
            return self.reply(200, "{}")
        if self.path != "/mcp":
            return self.reply(404, "{}")
        if control("mode") == "redirect":
            self.send_response(302)
            self.send_header("Location", "/followed")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return None
        sent = (self.headers.get("X-DevStride-Api-Key"), self.headers.get("X-DevStride-Api-Secret"),
                self.headers.get("X-DevStride-Organization-Id"))
        mine = machine_key(*sent)
        if control("any-key") is None and sent != (KEY, SECRET, ORG) and not mine:
            return self.reply(401, '{"message":"bad credentials"}')
        if os.path.exists(os.path.join(STATE, "fail-once")):
            os.remove(os.path.join(STATE, "fail-once"))
            return self.reply(500, "{}")
        if control("fail-times"):
            count, status = control("fail-times").split()
            if int(count) > 0:
                with open(os.path.join(STATE, "fail-times"), "w") as handle:
                    handle.write("%d %s" % (int(count) - 1, status))
                with open(os.path.join(STATE, "calls.log"), "a") as handle:
                    handle.write(json.dumps({"tool": body["params"]["name"], "failed": int(status)}) + "\n")
                return self.reply(int(status), "{}")
        if control("fail-tool"):
            name, count, status = control("fail-tool").split()
            if name == body["params"]["name"] and int(count) > 0:
                with open(os.path.join(STATE, "fail-tool"), "w") as handle:
                    handle.write("%s %d %s" % (name, int(count) - 1, status))
                with open(os.path.join(STATE, "calls.log"), "a") as handle:
                    handle.write(json.dumps({"tool": name, "failed": int(status)}) + "\n")
                return self.reply(int(status), "{}")
        mode = control("mode")
        tool = body["params"]["name"]
        args = body["params"].get("arguments") or {}
        if control("delay"):
            time.sleep(float(control("delay")))
        if mode in ("http401", "http500", "http429"):
            with open(os.path.join(STATE, "calls.log"), "a") as handle:
                handle.write(json.dumps({"tool": tool}) + "\n")
            return self.reply(int(mode[4:]), "{}")
        if mode == "bad-json":
            with open(os.path.join(STATE, "calls.log"), "a") as handle:
                handle.write(json.dumps({"tool": tool}) + "\n")
            return self.reply(200, "this is not json")
        with open(os.path.join(STATE, "calls.log"), "a") as handle:
            handle.write(json.dumps({"tool": tool, "kind": args.get("kind"), "key": args.get("key"),
                                     "holder": digest(args["holder"]) if args.get("holder") else None,
                                     "takeover": (args.get("takeover") or {}).get("expectedHolderDigest"),
                                     "expectedHolderDigest": args.get("expectedHolderDigest"),
                                     "machine": args.get("machine"), "sessionName": args.get("sessionName"),
                                     "session": args.get("session")}) + "\n")
        if mode == "http403":
            return self.reply(403, '{"message":"forbidden"}')
        if mode == "echo-key":
            return self.text("Rejected: %s / %s" % (self.headers.get("X-DevStride-Api-Key"), self.headers.get("X-DevStride-Api-Secret")), is_error=True)
        if control("tool-error-times"):  # the tool answers, with the API's own error text inside
            count, text = control("tool-error-times").split("|", 1)
            if int(count) > 0:
                with open(os.path.join(STATE, "tool-error-times"), "w") as handle:
                    handle.write("%d|%s" % (int(count) - 1, text))
                return self.text(text, is_error=True)
        if mode == "unknown-tool":
            return self.text("Unknown tool: %s" % tool, is_error=True)
        if mode == "tool401":  # the hosted address passed the call on and the API did not know the key
            return self.text("DevStride 401 Unauthorized on http://127.0.0.1/v1/organizations/o/claims/presence"
                             " \u2014 this session sends every request to acme.", is_error=True)
        if mode == "toolgateway":  # the gateway's authorizer refused a key the API does not know
            return self.text("Forbidden \u2014 this session sends every request to acme. If that is not the"
                             " organization the user means, stop and tell them.", is_error=True)
        if mode == "forbidden":
            return self.text("Forbidden: missing permission MANAGE_AGENT_CLAIMS", is_error=True)
        if isinstance(args.get("payload"), dict) and "session" in args["payload"]:  # the real server's refusal
            return self.text("The payload key `session` is reserved: report the session with `session`", is_error=True)
        if mine and tool not in ("report_session_presence", "sync_session_stop"):
            return self.text("Forbidden \u2014 this session sends every request to acme.", is_error=True)
        if tool == "report_session_presence":
            problem = presence_problem(args)
            if problem:
                return self.text("Invalid arguments: %s" % problem, is_error=True)
            if mine and args.get("machineUid") != mine.get("machineUid"):
                return self.text(json.dumps({"data": {"outcome": "wrong-machine"}}))
            with open(os.path.join(STATE, "presence.jsonl"), "a") as handle:
                handle.write(json.dumps(dict(args, _keyDigest=digest(self.headers.get("X-DevStride-Api-Key") or ""))) + "\n")
            outcome = control("presence-outcome") or ("ended" if args["event"] == "end" else "recorded")
            answer = {"outcome": outcome}
            asked = control("presence-rename")
            if outcome == "recorded" and asked:
                asked = json.loads(asked)
                if args.get("renameApplied") == asked.get("at"):
                    os.unlink(os.path.join(STATE, "presence-rename"))  # taken: the server stops asking
                else:
                    answer["rename"] = asked
            if outcome == "recorded" and open_stop():
                answer["stop"] = open_stop()
            if outcome == "recorded" and control("record-activity") in ("true", "false"):
                answer["recordActivity"] = control("record-activity") == "true"
            return self.text(json.dumps({"data": answer}))
        if tool == "sync_session_stop":
            problem = stop_problem(args)
            if problem:
                return self.text("Invalid arguments: %s" % problem, is_error=True)
            stop = open_stop()
            with open(os.path.join(STATE, "stop-sync.jsonl"), "a") as handle:
                handle.write(json.dumps(dict(args, _at=time.time(), _open=stop.get("id") if isinstance(stop, dict) else None)) + "\n")
            if control("stop-delay"):
                time.sleep(float(control("stop-delay")))
            return self.text(json.dumps({"data": {"stop": stop}}))
        if tool == "get_workflow_for_item":  # the workflow a run would use: the control file's answer, else none
            with open(os.path.join(STATE, "workflow-for-item.jsonl"), "a") as handle:
                handle.write(json.dumps(args) + "\n")
            return self.text(json.dumps({"data": json.loads(control("workflow-for-item") or '{"match": null}')}))
        if tool == "get_item":  # one item's number and title; the control file `item-title` is the title
            with open(os.path.join(STATE, "get-item.jsonl"), "a") as handle:
                handle.write(json.dumps(args) + "\n")
            title = control("item-title")
            if title is None:
                return self.text("Item %s not found" % args.get("itemNumber"), is_error=True)
            return self.text(json.dumps({"data": {"number": args.get("itemNumber"), "title": title}}))
        if tool == "whoami":  # the one identity a key's own call answers with
            return self.text(json.dumps({"data": {"identity": {"username": control("username") or "keyholder"}}}))
        try:
            data = call(tool, args)
        except KeyError:
            return self.text("Unknown tool: %s" % tool, is_error=True)
        except LostReply:
            return self.reply(503, "{}")
        return self.text(json.dumps({"data": data}))


class LoopbackServer(HTTPServer):
    """Binds without HTTPServer's reverse lookup of its own address: on a machine whose resolver is
    slow to answer one (35 s seen), the port file came too late for every test that waits for it."""

    def server_bind(self):
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address[:2]


server = LoopbackServer(("127.0.0.1", 0), Handler)
with open(os.path.join(STATE, "port"), "w") as handle:
    handle.write(str(server.server_port))
server.serve_forever()
