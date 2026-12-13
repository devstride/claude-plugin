#!/usr/bin/env python3
"""skills/run-workflow/scripts/run_result.py — the result an unattended run leaves on this machine:
python3 and the standard library only.

One file per session, ${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/run-results/<session id>.json
(owner-only), written by the launcher (unattended.py) and by nothing else: first as `running`, with
the launcher's process id and when that process started, then once more at the ending, whatever it
was. A launch that carries a session on writes over the result of the launch before it. A result
still `running` whose process is gone means the launcher was interrupted before it could write its
ending; `workflow.py result` reads that from the step runner's own saved state.

The fields, and what a program that starts runs may rely on, are in
skills/run-workflow/references/unattended.md ("The result a run leaves").
"""
import os
import re
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(HERE)), "build-item/scripts"))
import portable  # noqa: E402
import reporter_credential as store  # noqa: E402

VERSION = 1
KEEP_DAYS = 14
SESSION = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
ENDINGS = ("finished", "waiting", "stopped", "failed")
ACTIONS = ("none", "resume", "rerun-step", "needs-person")
# Why the launcher ended a session, and whether starting the item again is safe with nobody there.
RETRY_SAFE = ("turns", "budget", "minutes", "error", "exited", "stopped", "gone")
NEXT = {
    "finished": "The run finished",
    "stop": "A person stopped this session; a person lets it continue",
    "refused": "The session met something it may not do with nobody to ask; a person allows it or does the step",
    "open": "The session ended its turn with the step open; a person reads what it said",
    "question": "The step asked a person a question",
    "handed-back": "The step was handed back and every step is safe to run again; starting the item again carries the same run on",
    "interrupted": "The step was issued and never answered, and every step is safe to run again",
    "between": "No step was open; starting the item again carries the same run on",
    "no-run": "No run was opened; starting the item again is safe",
    "unknown-run": "This machine holds no saved run for it; starting the item again is safe, and carries on a run DevStride holds",
    "new-session": "The session to carry on was not found on this machine; starting the item again begins a new one",
    "launch": "The launcher refused to start; a person fixes what it named",
    "failed": "The run stopped on a failure; a person reads the reason",
    "waiting": ("The run waits in DevStride for a person to answer an approval or do a step by hand; "
                "starting the item again after that carries the run on"),
}


def folder(environ=None):
    return os.path.join(store.cache_folder(environ), "run-results")


def path(sid, environ=None):
    if not SESSION.match(sid or ""):
        raise ValueError("not a session id")
    return os.path.join(folder(environ), sid + ".json")


def read(sid, environ=None):
    try:
        values = store.load(path(sid, environ), "run result")
    except Exception:
        return None
    return values if isinstance(values, dict) and values.get("sessionId") == sid else None


def write(result, environ=None):
    store.private_folder(store.cache_folder(environ))
    store.private_folder(folder(environ))
    store.write_private(path(result["sessionId"], environ), result)
    return result


def every(environ=None):
    """Every result on this machine, newest launch first."""
    try:
        names = os.listdir(folder(environ))
    except OSError:
        return []
    found = [read(name[:-5], environ) for name in names if name.endswith(".json") and SESSION.match(name[:-5])]
    return sorted((one for one in found if one), key=lambda one: str(one.get("startedAt") or ""), reverse=True)


def find(environ=None, session=None, item=None, run=None):
    """The newest result for a session, an item or a run id, or None."""
    if session:
        return read(session, environ) if SESSION.match(session) else None
    for one in every(environ):
        if (run and one.get("run") == run) or (item and not run and one.get("item") == item):
            return one
    return None


def alive(result):
    """Whether the launcher that wrote a running result still runs, told from a reused process id
    by when the process started."""
    pid = result.get("pid")
    if not isinstance(pid, int) or isinstance(pid, bool) or not portable.alive(pid):
        return False
    known = result.get("pidStarted")
    return not known or portable.started(pid) in (0, known)


def begin(sid, workflow, item, cwd, at, leased=False, environ=None):
    """The result as a launch starts: `running`, naming this process. A session carried on keeps
    when it first started and counts its launches."""
    earlier = read(sid, environ) or {}
    tidy(environ)
    result = {
        "version": VERSION, "sessionId": sid, "workflow": workflow, "item": item, "cwd": cwd,
        "state": "running", "pid": os.getpid(), "pidStarted": portable.started(os.getpid()),
        "startedAt": at, "firstStartedAt": earlier.get("firstStartedAt") or earlier.get("startedAt") or at,
        "launches": int(earlier.get("launches") or 0) + 1, "endedAt": None, "launched": False, "sessionPid": None,
        "outcome": None, "reason": None, "run": None, "lastCompletedStep": None, "openStep": None,
        "holds": {"claims": None, "checkout": checkout_of(cwd, leased, None)},
        "next": None, "turns": None, "costUsd": None, "minutes": None,
        "takeover": {"cwd": cwd, "command": "claude --resume %s" % sid},
    }
    return write(result, environ)


def tidy(environ=None):
    """Remove results last written more than 14 days ago."""
    try:
        names = os.listdir(folder(environ))
    except OSError:
        return
    for name in names:
        target = os.path.join(folder(environ), name)
        try:
            if name.endswith(".json") and time.time() - os.lstat(target).st_mtime > KEEP_DAYS * 86400:
                os.remove(target)
        except OSError:
            pass


def checkout_of(cwd, leased, outcome):
    """What is known of the folder's lease. Only the program that leased it for the run can say it
    is held (`--leased`): it stays held for a session that started and did not finish, so the run
    is carried on there. Anything else is the repository's own pool to say."""
    return {"path": cwd, "lease": "held" if leased and outcome != "finished" else "unknown"}


def claim_rows(rows, sid):
    """The claims a session took, from DevStride's rows: each `kind`, `key`, `state` (`held` while
    live, `released`, or `expired`) and when a held one lapses unless a session renews it."""
    words = {"live": "held", "released": "released", "expired": "expired"}
    found = []
    for row in rows if isinstance(rows, list) else []:
        if not isinstance(row, dict) or row.get("kind") == "presence":
            continue
        payload = row.get("payload") if isinstance(row.get("payload"), dict) else {}
        session = row.get("session") if isinstance(row.get("session"), dict) else {}
        named = session.get("sessionId").get("value") if isinstance(session.get("sessionId"), dict) else None
        if sid not in (payload.get("sessionId"), named) or row.get("state") not in words:
            continue
        found.append({"kind": row.get("kind"), "key": row.get("key"), "state": words[row["state"]],
                      "expiresAt": row.get("expiresAt") if row["state"] == "live" else None})
    return found


def step(action, why, step_id=None):
    return {"action": action, "step": step_id, "reason": NEXT[why]}


def next_for(outcome, cause, described, handed_back=False, launched=True, resume_failed=False):
    """What is safe to do next. `outcome` is the launcher's (None for a launcher that was
    interrupted), `cause` why it ended its session, `described` the run as the step runner holds it
    (`run`, `runState`, `openStep`, `stopKind`)."""
    described = described or {}
    state, open_step = described.get("runState"), (described.get("openStep") or {}).get("id")
    if outcome == "finished" or state == "finished":
        return step("none", "finished")
    if outcome == "stopped":
        return step("needs-person", "stop")
    if resume_failed:
        return step("resume", "new-session")
    if outcome is not None and not launched and cause == "launch":
        return step("needs-person", "launch")
    if cause == "refused":  # the same call would be refused again, run or no run
        return step("needs-person", "refused", open_step)
    if state == "waiting":  # DevStride holds the run for a person: nothing here moves it on first
        return step("needs-person", "waiting", open_step)
    if not described.get("run"):
        return step("resume", "no-run" if outcome is not None else "unknown-run")
    if outcome is None:  # interrupted: the launcher wrote no ending
        if state == "running" and open_step:
            return step("rerun-step", "interrupted", open_step)
        if state == "stopped":
            return step("needs-person", "question" if described.get("stopKind") == "needs-person" else "failed", open_step)
        return step("resume", "between")
    if handed_back:
        if cause in RETRY_SAFE:
            return step("resume", "handed-back", open_step)
        return step("needs-person", "refused" if cause == "refused" else "open", open_step)
    if state == "stopped":
        return step("needs-person", "question" if described.get("stopKind") == "needs-person" else "failed", open_step)
    return step("resume", "between")
