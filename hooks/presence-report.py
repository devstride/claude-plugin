#!/usr/bin/env python3
"""hooks/presence-report.py — the built-in session reporter: one report to DevStride, with the API
key the machine's DevStride connection already carries, or with the credential of the organization
this machine is enrolled in, chosen by the organization rule (skills/build-item/scripts/
devstride_connection.py, reporter_credential.py). hooks/presence.py runs it for every session
whose repository names no presence command of its own, and its `stop-sync` for every session,
whichever reporter it has (skills/setup/references/session-presence.md).

  (no argument)  send the report the PRESENCE_* variables describe: one call of the tool
                 `report_session_presence`, one attempt, 15 seconds at most. Prints nothing.
                 Exit 0: sent (the answers recorded, ended, stale and not-owner are all ordinary),
                 or nothing to send (no session id, an unknown event). Exit 3: refused for now (the
                 server has no such tool, HTTP 401 or 403, an address that is not DevStride's): the
                 hook waits 30 minutes. Exit 4: a failure that may pass (unreachable, a timeout,
                 HTTP 429 or 5xx, a redirect, any other error answer, no key found just now, a
                 machine credential DevStride no longer knows or answered `wrong-machine` for (sent
                 from another computer than its record's), now set aside so the session-start line
                 says the machine is not enrolled there, or anything unexpected): the hook waits 2
                 minutes.
  check          no network, never a value. Line 1: `AGENT CONNECTION: READY (key from …)`,
                 `AGENT CONNECTION: READY (enrolled machine, <organization slug>, owner <username>)` or
                 `AGENT CONNECTION: NOT READY (…)`, the latter followed by a `Fix: …` line. Then
                 `PRESENCE: ON (built-in reporter | repository command)` or `PRESENCE: OFF (<reason>)`,
                 then `INTERVAL: <n> minute(s)` (`INTERVAL: none` when off). Always exit 0.
  prove          sends a start then an end for a throwaway session and prints one `PROOF: …` line.
                 Run only after the person's typed yes. Exit 0 only for `PROOF: ok`.
  stop-sync      ask once whether a person stopped the session PRESENCE_SESSION_ID names: one call
                 of the tool `sync_session_stop`, one attempt, 10 seconds at most. Prints nothing.
                 The answer is kept on this machine (skills/build-item/scripts/session_stop.py),
                 where hooks/stop-gate.py and the step runner read it: no stop removes the record;
                 a stop this machine does not hold is kept, and one more call at once tells the
                 server this machine heard it (`acknowledged`, the stop's id); a kept stop not yet
                 acknowledged is acknowledged by this call. Only a definite answer changes the
                 record: an error, a timeout or an answer this plugin does not know keeps it as it
                 is, so an unreachable server never stops a session and never lets one go on.
                 Exit codes as for a report: 0, 3 refused for now, 4 a failure that may pass.
  identity       prints `KEY USER: <username>`, the DevStride member the reporting key belongs to: for
                 a machine credential, the owner stored with it (no network); for any
                 other key, the username one `whoami` call made with that key answers. `KEY USER:
                 unknown (<reason>)` when it cannot be told. Never a key or secret. Exit 0.

What is sent, and nothing else: event, sessionId, state, machine, machineUid (the id the computer
made for itself), machineId (the machine record, only with a machine credential), label (the
session's own name), branch, checkout (the folder's base name, never a path), item, pluginVersion,
pluginSource (where the plugin comes from: one fixed word, github, devstride or other; absent when
the registration cannot be read),
intervalMinutes, reportedAt, activeAt, busySince, unattended (true on a start or beat of a session nobody
is at, else absent), endReason, renameApplied, waiting (what the session waits for under this machine's
budget, skills/build-item/scripts/machine_budget.py, while it waits) and machineBudget (that budget's
limits, its running and waiting heavy checks and expectedWaitSeconds, when the machine has one; neither
on an end), and `activity`: what the session did since its last report, only once DevStride has answered
that it keeps this session's activity (below). Never a prompt, a reply, a command line, a tool's output,
a file's content, a path outside the checkout or the machine's address.

What the session did: a recorded answer carries `recordActivity: true` only while the organization keeps
agent conversations. The reporter then switches noting on for the session
(skills/build-item/scripts/session_activity.py: the presence hook notes each tool call that finished,
each message the person sent and each turn that ended, by that file's fixed rules), and each later
report carries at most 60 of the notes as `activity`, the newest, with credentials and e-mail addresses
withheld from each text by the rule a kept conversation goes through
(skills/run-workflow/scripts/workflow.py); a text that rule could not be loaded for is not sent.
Noting is switched on for the organization whose answer said so, and its notes go to no other: a
report made with another organization's key (the session moved to a checkout of another one) removes
them unsent and carries none, until that organization answers for itself. Notes
are removed once DevStride answers the report was recorded, so a report that did not arrive sends them
again; a report DevStride answered with an error drops the notes it carried, so one bad note never keeps
the session off the Fleet. A recorded answer without `recordActivity: true` (an organization that keeps
none, or a server from before this), an answer that the session is another member's, and an end each
switch noting off and remove what was noted. None of this changes the exit code.

A rename someone asked for on the Agent Fleet comes back on a recorded answer as `rename` (the name
and when it was asked for). The reporter keeps it on this machine
(skills/build-item/scripts/session_rename.py), where hooks/session-title.py sets it as the session's
own title at the next prompt; once the session's name is the one asked for, or the title hook has
set it, every report carries the request's time as `renameApplied`, so the server stops asking. A recorded answer with no request
removes the kept one, and so does an end; any other answer keeps it. Keeping it never changes the
exit code. A recorded answer may also carry `stop`, a stop a person asked for on the Agent Fleet:
it is kept as the stop check keeps one, and only the stop check acknowledges or removes it.
A recorded report naming the item the session leased a checkout or claimed a story for
(skills/build-item/scripts/session_item.py) reads that item's title once, with one `get_item` call of
3 seconds at most, and keeps it beside the item for the title hook; an end forgets the session's item.
The key is found by skills/build-item/scripts/devstride_connection.py and
goes only to a DevStride API host; a secret is never printed, logged, or taken from or put on a
command line (a key's public id alone opens nothing). python3 and the standard library only.
"""
import os
import re
import secrets
import sys
import time

sys.dont_write_bytecode = True  # never leave compiled files in the installed plugin
HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "skills/build-item/scripts"))
sys.path.insert(0, HERE)
try:
    import claim_record  # noqa: E402
    import devstride_connection as connection  # noqa: E402
    import presence  # noqa: E402  hooks/presence.py: the owner-checking reader and the checkout's root
    import presence_settings  # noqa: E402
    import session_rename  # noqa: E402  the rename asked for on the Agent Fleet, kept for the title hook
    import session_stop  # noqa: E402  the stop asked for on the Agent Fleet, kept for the gate and the step runner
    import session_item  # noqa: E402  the item the session leased a checkout or claimed a story for, and its title
    import session_activity  # noqa: E402  what the session did, noted by the presence hook for the next report
    UNLOADED = None
except Exception as error:  # a helper this system cannot run: main() says so in its own words
    UNLOADED = type(error).__name__
try:
    import machine_budget  # noqa: E402  this machine's capacity budget and the session's waiting reason
except Exception:  # a report goes out without it
    machine_budget = None

TOOL = "report_session_presence"
STOP_TOOL = "sync_session_stop"
ITEM_TOOL = "get_item"
# Seconds one call may take. Tests shorten it; nothing else sets DEVSTRIDE_PRESENCE_TIMEOUT.
try:
    TIMEOUT = min(15.0, max(0.1, float(os.environ.get("DEVSTRIDE_PRESENCE_TIMEOUT") or 15)))
except ValueError:
    TIMEOUT = 15.0
STOP_TIMEOUT = min(10.0, TIMEOUT)  # seconds one stop check's call may take
# seconds the item's title read may take, after a report of up to 15: the hook gives the reporter 20
# in all, and one it has to cut short reads as a failed report and quiets the session for 2 minutes
ITEM_TIMEOUT = min(3.0, TIMEOUT)
STARTED = time.monotonic()
# seconds into the run after which the title read waits for the next report: its 3-second limit holds for
# each of the connection, the handshake and the answer, so 8 + 3 x 3 stays inside the hook's 20
ITEM_BUDGET = 8.0
EVENTS = ("start", "beat", "end")
PLUGIN_SOURCES = ("github", "devstride", "other")
STATES = ("starting", "working", "waiting", "idle")
OUTCOMES = ("recorded", "ended", "stale", "not-owner")
WRONG_MACHINE = "wrong-machine"  # a machine key sent from another computer than its record's: nothing recorded
UID_RULE = re.compile(r"^[A-Za-z0-9_-]{16,64}\Z")
SESSION_ID = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._:-]{0,199}$")
STAMP = re.compile(r"^[0-9]{1,16}$")
CONTROL = re.compile(r"[\x00-\x1f\x7f]")
LONG, NAME, SHORT = 500, 200, 64
FIX = "Fix: /devstride:machine enroll"
SOURCES = {"environment": "key from the environment", "connection-project": "key from the devstride connection, this project",
           "connection-user": "key from the devstride connection, user level", "machine": "enrolled machine"}
EXIT_REFUSED, EXIT_TRANSIENT = 3, 4


def clean(value, limit):
    """Control characters become spaces, trimmed, cut to `limit`; None when nothing is left."""
    if not isinstance(value, str):
        return None
    return CONTROL.sub(" ", value).strip()[:limit].strip() or None


def body_from(environ):
    """The report the PRESENCE_* variables describe, or None when there is nothing to send. Pure."""
    event = (environ.get("PRESENCE_EVENT") or "").strip()
    session = (environ.get("PRESENCE_SESSION_ID") or "").strip()
    if event not in EVENTS or not SESSION_ID.match(session):
        return None
    body = {"event": event, "sessionId": session}
    state = (environ.get("PRESENCE_STATE") or "").strip()
    if event != "end" and state in STATES:
        body["state"] = state
    checkout = clean(environ.get("PRESENCE_CHECKOUT"), 4096)
    texts = (("machine", environ.get("PRESENCE_MACHINE"), NAME), ("label", claim_record.session_name(environ), NAME),
             ("branch", environ.get("PRESENCE_BRANCH"), LONG),
             ("checkout", os.path.basename(checkout.rstrip("/")) if checkout else None, LONG),
             ("item", environ.get("PRESENCE_ITEM"), SHORT), ("pluginVersion", environ.get("PRESENCE_PLUGIN_VERSION"), SHORT),
             ("endReason", environ.get("PRESENCE_END_REASON") if event == "end" else None, SHORT))
    for name, value, limit in texts:
        value = clean(value, limit)
        if value:
            body[name] = value
    interval = (environ.get("PRESENCE_INTERVAL_MINUTES") or "").strip()
    if interval.isdigit() and 1 <= int(interval) <= 60:
        body["intervalMinutes"] = int(interval)
    uid = (environ.get("PRESENCE_MACHINE_UID") or "").strip()
    if UID_RULE.match(uid):
        body["machineUid"] = uid
    stamps = (("reportedAt", "PRESENCE_AT"), ("activeAt", "PRESENCE_ACTIVE_AT")) + (
        (("busySince", "PRESENCE_BUSY_SINCE"),) if event != "end" else ())
    for name, variable in stamps:
        value = (environ.get(variable) or "").strip()
        if STAMP.match(value):
            body[name] = int(value)
    source = (environ.get("PRESENCE_PLUGIN_SOURCE") or "").strip()
    if source in PLUGIN_SOURCES:
        body["pluginSource"] = source  # a fixed word, never an address or a path; `missing` sends nothing
    if event != "end" and (environ.get("PRESENCE_UNATTENDED") or "").strip() == "1":
        body["unattended"] = True  # nobody is at the session; sent only when true, never on an end
    if event != "end":
        body.update(budget_fields(session, environ))
    return body


def budget_fields(session, environ):
    """`waiting` (what this session waits for under the machine's budget) and `machineBudget` (the
    budget's snapshot), each only when there is one; local files only, and nothing on any error."""
    try:
        checkout = (environ.get("PRESENCE_CHECKOUT") or "").strip()
        snapshot = machine_budget.snapshot(checkout if checkout and os.path.isdir(checkout) else None, environ)
        waiting = clean(machine_budget.waiting_reason(session, environ), NAME // 2)  # the server counts UTF-16 units
    except Exception:
        return {}
    out = {"machineBudget": snapshot} if snapshot else {}
    if waiting:
        out["waiting"] = waiting
    return out


def places(environ):
    """(the repository root or None, the project keys to look under) for this process."""
    try:
        here = os.getcwd()
    except OSError:
        here = None  # the directory is gone
    start = environ.get("PRESENCE_CHECKOUT") or here
    top = presence.repo_top(start) if start else None
    return top, connection.project_places(top, here)


def credentials(environ):
    return connection.credentials(environ, connection.config_file(environ), places(environ)[1], reporter=True)


def machine_ids(body, creds, environ):
    """The report with this computer's own id (made once when the hook did not pass it) and, only for
    a machine credential, its machine record's id; a report that already names them is unchanged."""
    if "machineUid" not in body:
        try:
            import reporter_credential
            uid = reporter_credential.machine_uid(environ, create=True)
            if uid:
                body = dict(body, machineUid=uid)
        except Exception:
            pass  # an older server takes a report without it
    if creds.get("source") == "machine" and creds.get("machineId"):
        body = dict(body, machineId=clean(creds["machineId"], SHORT))
    return body


# The hosted MCP address takes the organization's slug from the reporter's headers, so it checks no
# credential before the tool runs: a refused key comes back as the tool's own error text
# (packages/mcp/src/describe-error.ts, registry.ts), not as an HTTP 401. The API's authorizer refuses a
# key it does not know with the gateway's bare body, "Unauthorized" or "Forbidden", which the tool error
# opens with, followed by the organization line; an API refusal of a known key names its reason instead.
# A machine key asks only for what its policy allows (presence reports, stop checks and its own record),
# so for it a bare gateway refusal means DevStride no longer accepts the key.
TOOL_UNAUTHORIZED = re.compile(r"^(DevStride 401\b|Unauthorized \u2014 this session sends every request to\b)")
TOOL_BARE_REFUSAL = re.compile(r"^Forbidden \u2014 this session sends every request to\b")


def unauthorized(error):
    """Whether DevStride said this key is not one it knows: HTTP 401 on the address, or the tool error a
    401 opens with. An HTTP 403, or a refusal that names its reason, is not: the key is known, and the
    refusal is about what it asked for."""
    if isinstance(error, connection.Refused):
        return error.code == 401
    return isinstance(error, connection.Unavailable) and bool(TOOL_UNAUTHORIZED.match(error.detail or ""))


def bare_refusal(error):
    """The gateway's refusal with no reason: it gives the same one for a key it does not know and for a
    passing failure of its own (an organization it could not read), and keeps it five minutes."""
    return isinstance(error, connection.Unavailable) and bool(TOOL_BARE_REFUSAL.match(error.detail or ""))


def set_aside(creds, environ):
    """Set a machine credential aside; True when one was."""
    if creds.get("source") != "machine":
        return False
    import reporter_credential
    return reporter_credential.set_aside(creds["DEVSTRIDE_ORG_ID"], environ)


def drop_refused_reporter(creds, error, environ):
    """Set a machine credential aside when DevStride no longer knows it; True when it was. A 401 says
    so at once; the gateway's bare refusal only once it has gone on for a quarter of an hour, so a
    passing outage never takes the machine off the Fleet until it is enrolled again."""
    if unauthorized(error):
        return set_aside(creds, environ)
    if not bare_refusal(error) or creds.get("source") != "machine":
        return False
    import reporter_credential
    return reporter_credential.refusal_lasted(creds["DEVSTRIDE_ORG_ID"], environ) and set_aside(creds, environ)


def refusal_ended(creds, environ):
    """A machine credential that was taken again: forget any refusals noted for it."""
    if creds.get("source") == "machine":
        import reporter_credential
        reporter_credential.refusal_cleared(creds["DEVSTRIDE_ORG_ID"], environ)


def deliver(body, creds, environ=None, problem=None):
    """Send one report; (the exit code the hook reads, the server's answer or None). A machine
    credential DevStride no longer knows, or one it says belongs to another computer, is set aside,
    so the session-start line tells the person the machine is not enrolled there instead of the
    machine staying off the Fleet with no word. A list given as `problem` receives the failure."""
    environ = os.environ if environ is None else environ
    try:
        answer = connection.call_tool(TOOL, body, creds, timeout=TIMEOUT, attempts=1)
    except connection.Problem as error:
        if problem is not None:
            problem.append(error)
        # a credential set aside is not a refusal to wait out: a key of the connection may report next,
        # and a 30-minute quiet would keep running sessions off the Fleet after the machine is enrolled again
        if drop_refused_reporter(creds, error, environ):
            return EXIT_TRANSIENT, None
        if isinstance(error, (connection.Absent, connection.Refused)):
            return EXIT_REFUSED, None
        return EXIT_TRANSIENT, None
    refusal_ended(creds, environ)
    outcome = answer.get("outcome") if isinstance(answer, dict) else None
    if outcome == WRONG_MACHINE:
        set_aside(creds, environ)
        return EXIT_TRANSIENT, None
    return (0, answer) if outcome in OUTCOMES else (EXIT_TRANSIENT, None)


def with_rename_applied(body):
    """The body, carrying `renameApplied` when the session already has the name a kept request asked for."""
    try:
        if body["event"] != "end":
            kept = session_rename.read(body["sessionId"])
            # taken: the session carries the name, or the title hook set it (a person may have renamed it since)
            if kept and (session_rename.same(body.get("label"), kept["name"])
                         or session_rename.applied(body["sessionId"]) == kept["at"]):
                return dict(body, renameApplied=kept["at"])
    except Exception:
        pass  # the report stands without it
    return body


def keep_rename(body, answer):
    """Keep, replace or drop the session's waiting rename after an answer; never raises."""
    try:
        sid = body["sessionId"]
        if body["event"] == "end":
            session_rename.remove(sid)
            return
        if not isinstance(answer, dict) or answer.get("outcome") != "recorded":
            return  # an answer that is not a renewal says nothing about the request
        asked = session_rename.request_of(answer)
        if asked:
            session_rename.write(sid, asked[0], asked[1])
        else:
            session_rename.remove(sid)
    except Exception:
        pass  # a convenience for the session's name; the report stands without it


def keep_stop(body, answer):
    """Keep a stop a recorded answer carries, for the gate and the step runner; never raises. The
    stop check acknowledges it, and only the stop check removes one."""
    try:
        if not isinstance(answer, dict) or answer.get("outcome") != "recorded":
            return
        sid, stop = body["sessionId"], session_stop.stop_of(answer.get("stop"))
        if not stop:
            return
        kept = session_stop.read(sid)
        heard = bool(kept) and kept.get("id") == stop["id"] and kept.get("acknowledged") is True
        if kept != dict(stop, acknowledged=heard):
            session_stop.write(sid, stop, heard)
    except Exception:
        pass  # the stop check hears of it within seconds


def keep_item(body, answer, creds):
    """After a report: an end forgets the session's kept item; a recorded report naming the session's
    kept item reads that item's title once (one `get_item` call; a refused or failed read is not
    asked again for that item), for the title hook. Never raises and never changes the exit code."""
    try:
        sid = body["sessionId"]
        if body["event"] == "end":
            session_item.remove(sid)
            return
        if not isinstance(answer, dict) or answer.get("outcome") != "recorded":
            return
        kept = session_item.read(sid)
        if not kept or kept.get("titleRead") == kept["item"] or body.get("item") != kept["item"]:
            return
        if time.monotonic() - STARTED > ITEM_BUDGET:
            return  # a slow report: the next one reads the title
        title = None
        try:
            found = connection.call_tool(ITEM_TOOL, {"itemNumber": kept["item"], "fields": ["number", "title"]},
                                         creds, timeout=ITEM_TIMEOUT, attempts=1)
            if isinstance(found, dict) and found.get("number") == kept["item"]:
                title = found.get("title")
        except connection.Problem:
            pass  # a key that may not read items (an enrolled machine's), or a passing failure: the bare number
        again = session_item.read(sid)
        if again and again["item"] == kept["item"]:  # the session moved to another item meanwhile: leave it
            session_item.write(sid, kept["item"], title, title_read=True)
    except Exception:
        pass  # a convenience for the session's name; the report stands without it


def utf16_cut(text, limit):
    """`text` cut to `limit` UTF-16 units, as the server counts them, with no half of a pair left."""
    out, used = [], 0
    for character in text:
        size = 2 if ord(character) > 0xFFFF else 1
        if used + size > limit:
            break
        out.append(character)
        used += size
    return "".join(out)


def activity_holder(creds):
    """What names the organization this report goes to, for the session's noting to be bound to: a
    digest of its id, never the id (no file of the notes holds one)."""
    return session_activity.holder_of(creds.get("DEVSTRIDE_ORG_ID"))


def with_activity(body, creds):
    """(the body carrying `activity`, what the session did since its last recorded report; how many
    noted lines that stands for). The body unchanged and 0 when noting is off for the session or
    nothing was noted, and when another organization's answer switched it on: what was noted is
    then removed unsent. Each text is scrubbed here; one that cannot be is left out. Never raises."""
    try:
        sid = body["sessionId"]
        if session_activity.recording(sid) and session_activity.granted_by(sid) != activity_holder(creds):
            session_activity.forget(sid)  # this organization has not said it keeps the session's activity
            return body, 0
        entries, lines = session_activity.take(sid)
        if not entries:
            return body, lines
        scrub = session_activity.scrubber() if any("text" in entry for entry in entries) else None
        out = []
        for entry in entries:
            entry = dict(entry)
            text = entry.pop("text", None)
            if text and scrub:
                text = clean(utf16_cut(scrub(text, session_activity.TEXT_MAX), session_activity.TEXT_MAX),
                             session_activity.TEXT_MAX)
                if text:
                    entry["text"] = text
            out.append(entry)
        return dict(body, activity=out), lines
    except Exception:
        return body, 0  # the report stands without it


def keep_activity(body, answer, lines, problem, creds):
    """After a report: switch the session's noting on or off as the answer says, and remove the
    notes the report carried once they are recorded. Never raises and never changes the exit code."""
    try:
        sid = body["sessionId"]
        outcome = answer.get("outcome") if isinstance(answer, dict) else None
        if body["event"] == "end" or outcome == "not-owner":
            session_activity.forget(sid)  # an ended session, or another member's, notes nothing more
        elif outcome == "recorded":
            if answer.get("recordActivity") is True:
                session_activity.switch_on(sid, activity_holder(creds))
                session_activity.sent(sid, lines)
            else:  # the organization keeps none, or a server from before this: nothing is noted or sent
                session_activity.forget(sid)
        elif answer is None and lines and any(
                isinstance(error, connection.Unavailable) and not error.unreachable and error.detail is not None
                for error in problem):
            # DevStride answered this report with an error: the same notes are never sent again, so
            # one it will not take cannot keep the session off the Fleet
            session_activity.sent(sid, lines)
    except Exception:
        pass  # what the Fleet shows the session did; the report stands without it


def report(environ):
    body = body_from(environ)
    if body is None:
        return 0
    try:
        creds = credentials(environ)
    except connection.BadAddress:
        return EXIT_REFUSED  # an address that is not DevStride's: nothing to try again soon
    except connection.Problem:
        return EXIT_TRANSIENT  # no key just now (a file being rewritten): the keeper leaves if it stays so
    body = machine_ids(with_rename_applied(body), creds, environ)
    body, noted = with_activity(body, creds)
    problem = []
    code, answer = deliver(body, creds, environ, problem)
    keep_activity(body, answer, noted, problem, creds)
    if code == 0 or body["event"] == "end":  # an ended session waits on no rename, whatever the answer
        keep_rename(body, answer)
    if code == 0:
        keep_stop(body, answer)
    if code == 0 or body["event"] == "end":
        keep_item(body, answer, creds)
    return code


def ask_stop(session, creds, acknowledged):
    """One `sync_session_stop` call. (0, the open stop or None) for a definite answer; otherwise
    (the exit code, None), and nothing may change."""
    body = {"sessionId": session}
    if acknowledged:
        body["acknowledged"] = acknowledged
    try:
        answer = connection.call_tool(STOP_TOOL, body, creds, timeout=STOP_TIMEOUT, attempts=1)
    except (connection.Absent, connection.Refused):
        return EXIT_REFUSED, None
    except connection.Problem:
        return EXIT_TRANSIENT, None
    if not isinstance(answer, dict) or "stop" not in answer:
        return EXIT_TRANSIENT, None
    if answer["stop"] is None:
        return 0, None
    stop = session_stop.stop_of(answer["stop"])
    return (0, stop) if stop else (EXIT_TRANSIENT, None)


def stop_sync(environ):
    """Ask whether a person stopped this session and keep the answer on this machine."""
    session = (environ.get("PRESENCE_SESSION_ID") or "").strip()
    if not session_stop.SESSION_ID.match(session):
        return 0  # no session a stop could be kept for
    try:
        creds = credentials(environ)
    except connection.BadAddress:
        return EXIT_REFUSED
    except connection.Problem:
        return EXIT_TRANSIENT
    kept = session_stop.read(session)
    known = kept.get("id") if kept else None  # an unreadable record names no stop
    heard = bool(known) and kept.get("acknowledged") is True
    for _ in range(2):  # a stop first heard of is kept, then acknowledged at once
        owed = known if known and not heard else None
        code, stop = ask_stop(session, creds, owed)
        if code:
            return code  # only a definite answer changes the record
        refusal_ended(creds, environ)  # DevStride took the key: refusals noted for it were passing
        if stop is None:
            if kept is not None:  # a person allowed it to continue: the gate tells the session's model
                session_stop.note_lifted(session)
            session_stop.remove(session)  # no stop, or a person allowed the session to continue
            return 0
        # the server took the acknowledgement only for the stop it still holds
        heard = stop["id"] == known and (heard or owed is not None)
        if kept != dict(stop, acknowledged=heard):
            session_stop.write(session, stop, heard)  # also puts back a record removed by hand
        if heard:
            return 0
        kept, known = dict(stop, acknowledged=False), stop["id"]
    return 0


def check(environ):
    top, where = places(environ)
    path = connection.config_file(environ)
    word = connection.readiness(environ, path, where, reporter=True)
    if word == "machine":
        creds = credentials(environ)
        print("AGENT CONNECTION: READY (enrolled machine, %s, owner %s)" % (
            clean(creds.get("DEVSTRIDE_ORG_SLUG"), NAME) or "unknown", clean(creds.get("username"), NAME) or "unknown"))
    elif word in SOURCES:
        print("AGENT CONNECTION: READY (%s)" % SOURCES[word])
    elif word == "bad-address":
        print("AGENT CONNECTION: NOT READY (DEVSTRIDE_BASE_URL is not a DevStride API address)")
        print("Fix: unset DEVSTRIDE_BASE_URL, or set it to https://api.devstride.com")
    elif word in connection.UNRESOLVED_WORDS:
        problem = connection.unresolved(environ, path, where)
        if word == "needs-organization":
            print("AGENT CONNECTION: NOT READY (this machine is enrolled in more than one organization, or its owner "
                  "belongs to more than one, and this session has not shown which one it works in)")
            print("Fix: run any DevStride skill in the session; its first one asks DevStride which organization it is")
        elif word == "not-enrolled-here":
            print("AGENT CONNECTION: NOT READY (this machine is not enrolled in %s)" % (problem.slug if problem else "this organization"))
            print(FIX)
        else:
            print("AGENT CONNECTION: NOT READY (this machine is enrolled for %s, and this session is signed in as %s)"
                  % ((problem.owner, problem.user) if problem else ("another person", "someone else")))
            if problem:
                import machine_health
                print("Fix: %s" % machine_health.other_owner(problem.slug, problem.owner, problem.user)["fix"])
            else:
                print(FIX)
    else:
        unsafe = connection.unsafe_reason(environ, path, where, reporter=True) if word == "unsafe-config" else None
        if unsafe is not None and unsafe.kind in ("machine", "reporter"):
            import reporter_credential
            print("AGENT CONNECTION: NOT READY (this machine's DevStride files cannot be read safely: %s)" % unsafe.reason)
            print("Fix: %s" % reporter_credential.fix_for(unsafe))
        elif unsafe is not None:
            print("AGENT CONNECTION: NOT READY (Claude Code's configuration file cannot be read safely: %s)" % unsafe.reason)
            print("Fix: /devstride:setup connect")
        else:
            print("AGENT CONNECTION: NOT READY (this machine is not enrolled, and its devstride connection carries no API key)")
            print(FIX)
    conf, reason = presence_settings.effective(top, presence.read_json, environ, lambda: word in SOURCES)
    if conf:
        print("PRESENCE: ON (%s)" % ("repository command" if conf["mode"] == "command" else "built-in reporter"))
        print("INTERVAL: %d minute(s)" % conf["intervalMinutes"])
    else:
        print("PRESENCE: OFF (%s)" % reason)
        print("INTERVAL: none")
    return 0


def prove(environ):
    try:
        creds = credentials(environ)
    except connection.Unresolved:
        print("PROOF: NOT READY (this machine is enrolled, but not in a way that reports this session: see check)")
        return 1
    except connection.Missing:
        print("PROOF: NOT READY (this machine is not enrolled, and its DevStride connection carries no API key)")
        return 1
    except connection.Problem as error:
        print("PROOF: FAILED (%s)" % connection.scrub(error.text))
        return 1
    hidden = [creds[name] for name in connection.CREDENTIAL_NAMES[:4] if creds.get(name)]
    hidden += [value.upper() for value in hidden] + [value.lower() for value in hidden]
    session = "setup-check-" + secrets.token_hex(4)
    base = machine_ids({"sessionId": session, "machine": clean(claim_record.machine_name(environ), NAME) or "unknown"},
                       creds, environ)
    try:
        for extra in ({"event": "start", "state": "starting"}, {"event": "end", "endReason": "setup-check"}):
            answer = connection.call_tool(TOOL, dict(base, **extra), creds, timeout=TIMEOUT, attempts=1)
            if isinstance(answer, dict) and answer.get("outcome") == WRONG_MACHINE:
                print("PROOF: REFUSED (DevStride says this machine's credential belongs to another computer)")
                return 1
            if not isinstance(answer, dict) or answer.get("outcome") not in OUTCOMES:
                print("PROOF: FAILED (the server gave an answer this plugin does not know)")
                return 1
    except connection.Absent:
        print("PROOF: NOT AVAILABLE (the server has no live status yet)")
        return 1
    except connection.Refused as error:
        print("PROOF: REFUSED (%s: the key, secret and organization id must belong together)" % error.text)
        return 1
    except connection.Unavailable as error:
        if error.unreachable:
            print("PROOF: UNREACHABLE")
        else:
            print("PROOF: FAILED (%s)" % connection.scrub(error.detail or error.text, hidden))
        return 1
    print("PROOF: ok")
    return 0


def identity(environ):
    """Who the reporting key belongs to: the owner stored with a machine credential, else one
    `whoami` call made with the key."""
    try:
        creds = credentials(environ)
    except connection.Problem:
        print("KEY USER: unknown (no key)")
        return 0
    if creds["source"] == "machine":
        print("KEY USER: %s" % (clean(creds.get("username"), NAME) or "unknown (the credential names no member)"))
        return 0
    try:
        answer = connection.call_tool("whoami", {"include": ["identity"]}, creds, timeout=TIMEOUT, attempts=1)
    except connection.Refused:
        print("KEY USER: unknown (the key was refused)")
        return 0
    except connection.Problem:
        print("KEY USER: unknown (DevStride could not be asked)")
        return 0
    who = answer.get("identity") if isinstance(answer, dict) else None
    name = clean(who.get("username"), NAME) if isinstance(who, dict) and isinstance(who.get("username"), str) else None
    print("KEY USER: %s" % (name or "unknown (the answer named no member)"))
    return 0


def unloaded(argv):
    """What each mode answers when the plugin's own helpers could not load on this system."""
    if argv == ["check"]:
        print("AGENT CONNECTION: NOT READY (the plugin's helpers could not load on this system: %s)" % UNLOADED)
        print("Fix: update the devstride plugin")
        print("PRESENCE: OFF (helpers-unavailable)")
        print("INTERVAL: none")
        return 0
    if argv == ["prove"]:
        print("PROOF: FAILED (the plugin's helpers could not load on this system: %s)" % UNLOADED)
        return 1
    if argv == ["identity"]:
        print("KEY USER: unknown (the plugin's helpers could not load on this system: %s)" % UNLOADED)
        return 0
    return EXIT_TRANSIENT if argv in ([], ["stop-sync"]) else 2


def main(argv):
    try:
        if UNLOADED:
            return unloaded(argv)
        if not argv:
            return report(os.environ)
        if argv == ["check"]:
            return check(os.environ)
        if argv == ["prove"]:
            return prove(os.environ)
        if argv == ["stop-sync"]:
            return stop_sync(os.environ)
        if argv == ["identity"]:
            return identity(os.environ)
        print("usage: presence-report.py [check|prove|stop-sync|identity]", file=sys.stderr)
        return 2
    except Exception:
        # nothing was sent: never recorded as a report that went, or as a stop check that answered
        return EXIT_TRANSIENT if argv in ([], ["stop-sync"]) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
