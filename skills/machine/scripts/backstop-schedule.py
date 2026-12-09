#!/usr/bin/env python3
"""skills/machine/scripts/backstop-schedule.py — the release backstop on a clock, with no session open:
python3 and the standard library only.

A person adds a repository on a machine once (`add`); the machine's supervisor
(skills/machine/scripts/supervisor.py) then runs `tick` every few minutes. Each tick, for each
repository added on this machine:

  1. a release session this schedule started there that is still running → nothing more;
  2. `backstop.py due --json` in the repository (git and the release's own reads, no model);
     anything but START or HOLDS, or any answer in shadow mode (whose HOLDS comes before its
     SHADOW) → recorded, nothing more (a shadow record in the claim store needs a session, and the
     schedule starts none for it);
  3. the same waiting work (its backstop key) already given a session here → wait before the next:
     the backstop window after the first launch, doubling after each later one, at most 4 hours,
     so work a hold keeps waiting, or a release that keeps stopping, never starts a session every
     few minutes;
  4. with the repository's claims in DevStride (`claims.provider` `devstride`) and a DevStride key
     on this machine: the release-train claim held, or the backstop key's claim held, by anyone →
     nothing more (a release is running, or another machine's session is already on it). A claim
     that cannot be read starts the session anyway: the session's own claims decide;
  5. otherwise one unattended session runs `/devstride:release backstop` in the repository
     (skills/run-workflow/scripts/unattended.py run --workflow release), with the release
     workflow's own allowed tools and limits. That session's claims, never this script, decide
     which machine releases: two machines that both launch start one release.

  add [<dir>]        add the repository holding <dir> (default: the current folder)
  remove [<dir>]     remove it
  list               each repository added here, its last check and its last session
  tick [--now ISO]   one round over every repository (what the supervisor runs)

Files, in ${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/backstop/ (owner-only):
  schedule.json      {"schema": 1, "repositories": {<path>: {addedAt, checkedAt, verdict, reason,
                     key, launch: {pid, started, at, key, log}, tries: {key, count, nextAt}}}}
  schedule.lock      held by one tick or one change at a time
  launch-<id>.jsonl  the launcher's output for the last session started for that repository
No file holds a key or a secret. Times are epoch seconds.

DEVSTRIDE_BACKSTOP_LAUNCHER (a command run in place of the launcher) and DEVSTRIDE_BACKSTOP_CHECK (one
run in place of `backstop.py due --json`) exist for the tests only.
"""
import datetime
import hashlib
import importlib.util
import json
import os
import shlex
import subprocess
import sys
import time

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.realpath(__file__))
PLUGIN_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
HELPERS = os.path.join(PLUGIN_ROOT, "skills/build-item/scripts")
if HELPERS not in sys.path:  # the supervisor loads this file again every round
    sys.path.insert(0, HELPERS)
import devstride_connection as connection  # noqa: E402  the one way the plugin calls DevStride
import portable  # noqa: E402  the calls that differ on Windows
import reporter_credential as store  # noqa: E402  owner-only files

BACKSTOP = os.path.join(PLUGIN_ROOT, "skills/release/scripts/backstop.py")
LAUNCHER = os.path.join(PLUGIN_ROOT, "skills/run-workflow/scripts/unattended.py")
FOLDER, SCHEDULE, LOCK = "backstop", "schedule.json", "schedule.lock"
LAUNCH_VERDICTS = ("START", "HOLDS")
CHECK_SECONDS = 300
MAX_BACKOFF_MINUTES = 240
# The launcher's refusals, each raised before Claude Code runs (anything else, `failed` included,
# may come after it ran, so it is counted)
REFUSALS = ("bad-request", "bad-unattended-block", "cannot-report", "claude-too-old", "nested", "no-claude",
            "no-unattended-block", "no-workflow", "organization-unconfirmed")
MAX_SESSIONS = 6  # for one piece of waiting work; then it waits for a person or more landed work
_LOADED = {}


def folder(environ=None):
    return os.path.join(store.cache_folder(environ), FOLDER)


def private_folder(environ=None):
    store.private_folder(store.cache_folder(environ))
    return store.private_folder(folder(environ))


def backstop_module():
    if "backstop" not in _LOADED:
        spec = importlib.util.spec_from_file_location("devstride_backstop", BACKSTOP)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        _LOADED["backstop"] = module
    return _LOADED["backstop"]


def repository_top(directory):
    try:
        done = subprocess.run(["git", "rev-parse", "--show-toplevel"], cwd=directory, capture_output=True, text=True)
    except OSError:  # a folder that is gone
        return None
    top = done.stdout.strip()
    return os.path.realpath(top) if done.returncode == 0 and top else None


def read_schedule(environ=None):
    values = store.load(os.path.join(folder(environ), SCHEDULE), "backstop schedule")
    if not isinstance(values, dict) or not isinstance(values.get("repositories"), dict):
        values = {"schema": 1, "repositories": {}}
    return values


def write_schedule(values, environ=None):
    store.write_private(os.path.join(private_folder(environ), SCHEDULE), values)


class Locked:
    """The schedule's lock, held for one tick or one change; `held` is False when another has it."""

    def __init__(self, environ, block):
        self.environ, self.block, self.fd, self.held = environ, block, None, False

    def __enter__(self):
        path = os.path.join(private_folder(self.environ), LOCK)
        self.fd = os.open(path, os.O_RDWR | os.O_CREAT | portable.flags("O_NOFOLLOW"), 0o600)
        try:
            self.held = portable.lock(self.fd, self.block)
        except OSError:
            self.held = False
        return self

    def __exit__(self, *_):
        os.close(self.fd)


def read_config(top):
    try:
        with open(os.path.join(top, ".claude", "ds-config.json"), encoding="utf-8") as handle:
            values = json.load(handle)
        return values if isinstance(values, dict) else {}
    except (OSError, ValueError):
        return {}


def window_minutes(config):
    block = ((config.get("release") or {}).get("backstop") or {}) if isinstance(config.get("release"), dict) else {}
    wait = block.get("maxWaitMinutes") if isinstance(block, dict) else None
    if isinstance(wait, float) and wait.is_integer():
        wait = int(wait)
    return wait if isinstance(wait, int) and not isinstance(wait, bool) and 15 <= wait <= 1440 else 120


# ── one repository ───────────────────────────────────────────────────────────────────────────────

def check(top, now_text=None):
    """(verdict, record): backstop.py's own answer for the repository."""
    override = os.environ.get("DEVSTRIDE_BACKSTOP_CHECK")
    argv = shlex.split(override) if override else \
        [sys.executable, "-B", BACKSTOP, "due", "--json"] + (["--now", now_text] if now_text else [])
    try:
        done = subprocess.run(argv, cwd=top, capture_output=True, text=True, timeout=300)
    except (OSError, subprocess.TimeoutExpired) as error:
        return "ERROR", {"reason": "the backstop check did not finish: %s" % type(error).__name__}
    lines = [line for line in done.stdout.splitlines() if line.strip()]
    try:
        record = json.loads(lines[-1]) if lines else {}
    except ValueError:
        record = {}
    if not isinstance(record, dict) or not record.get("verdict"):
        first = lines[0] if lines else (done.stderr.strip().splitlines() or ["no answer"])[0]
        return "ERROR", {"reason": first[:300]}
    return record["verdict"], record


def launch_running(row):
    launch = row.get("launch") or {}
    pid = launch.get("pid")
    if not portable.alive(pid):
        return False
    started = launch.get("started")
    return not started or portable.started(pid) in (0, started)


def launch_log(row):
    """(events, other lines) of the launcher's log for the last session started here."""
    path = (row.get("launch") or {}).get("log")
    try:
        with open(path, encoding="utf-8", errors="replace") as handle:
            lines = handle.read().splitlines()
    except (OSError, TypeError):
        return [], []
    events, other = [], []
    for line in lines:
        try:
            event = json.loads(line)
        except ValueError:
            event = None
        if isinstance(event, dict) and event.get("event"):
            events.append(event)
        elif line.strip():
            other.append(line.strip())
    return events, other


def last_ended(row):
    """The launcher's `ended` event for the last session started here, or None."""
    ended = [event for event in launch_log(row)[0] if event.get("event") == "ended"]
    return ended[-1] if ended else None


def refused(row):
    """The launcher's own line when the last launch refused before Claude Code ever ran (no claude,
    no reporting, ...), or None: a session that ran, even briefly (the launcher wrote an event), one
    still running, or a log that cannot be read (counted, to be safe)."""
    if not row.get("launch") or launch_running(row):
        return None
    path = row["launch"].get("log")
    if not path or not os.path.isfile(path):
        return None
    events, other = launch_log(row)
    if events or not other:
        return None
    code = other[-1].split(":")[1].strip() if other[-1].startswith("unattended:") and other[-1].count(":") >= 2 else None
    return other[-1][:300] if code in REFUSALS else None


def claimed(config, top, record, environ):
    """Why no session should start because a claim is live, or None (free, or unreadable)."""
    claims = config.get("claims") if isinstance(config.get("claims"), dict) else {}
    if claims.get("provider") != "devstride":
        return None
    try:
        creds = connection.credentials(environ, connection.config_file(environ),
                                       connection.project_places(top, top), reporter=False)
    except Exception:
        return None
    decide = backstop_module().decide_claim
    stamp = datetime.datetime.now(datetime.timezone.utc).isoformat()
    for label, wanted in (("a release holds the train", record.get("trainClaim")),
                          ("another session already took this waiting work", record.get("claim"))):
        if not isinstance(wanted, dict) or not wanted.get("key"):
            continue
        try:
            answer = connection.call_tool("get_claim", {"kind": wanted.get("kind") or "release-train",
                                                        "key": wanted["key"]}, creds, timeout=30, attempts=2)
        except Exception:
            return None
        if isinstance(answer, dict) and isinstance(answer.get("data"), dict):
            answer = answer["data"]
        if decide({"stage": "before", "response": answer, "now": stamp}).get("action") == "skip":
            return label
    return None


def launch(top, environ, now):
    """Start one unattended release session in `top`; its launch record."""
    name = hashlib.sha256(top.encode("utf-8")).hexdigest()[:12]
    log = os.path.join(private_folder(environ), "launch-%s.jsonl" % name)
    fd = os.open(log, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | portable.flags("O_NOFOLLOW"), 0o600)
    override = environ.get("DEVSTRIDE_BACKSTOP_LAUNCHER")
    argv = shlex.split(override) if override else [sys.executable, "-B", LAUNCHER, "run", "--workflow", "release",
                                                   "--cwd", top]
    try:
        process = portable.spawn_detached(argv, cwd=top, stdin=subprocess.DEVNULL, stdout=fd, stderr=fd)
    finally:
        os.close(fd)
    return {"pid": process.pid, "started": portable.started(process.pid), "at": now, "log": log}


def tick_one(top, row, environ, now, now_text=None, save=None):
    """Update `row` for one repository; returns its one-line outcome."""
    row["checkedAt"] = now
    if not os.path.isdir(top) or repository_top(top) != top:
        row.update(verdict="ERROR", reason="no longer a repository's top folder")
        return row["reason"]
    if not os.path.isfile(os.path.join(top, ".claude", "ds-config.json")):
        # never the configuration of a checkout this folder sits inside
        row.update(verdict="OFF", reason="no .claude/ds-config.json here: the backstop is off")
        return row["reason"]
    if launch_running(row):
        row.update(verdict="RUNNING", reason="the release session started here at %s is still running"
                   % stamp_of((row.get("launch") or {}).get("at")))
        return row["reason"]
    gone = row.get("launch") or {}
    if gone and not gone.get("goneAt") and not last_ended(row) and not refused(row):
        gone["goneAt"] = now  # ended with no word (a reboot, a kill): its wait runs from here
    verdict, record = check(top, now_text)
    key = (record.get("claim") or {}).get("key") if isinstance(record.get("claim"), dict) else None
    row.update(verdict=verdict, reason=record.get("reason"), key=key)
    if verdict not in LAUNCH_VERDICTS or not key:
        return "%s %s" % (verdict, record.get("reason") or "")
    if record.get("mode") != "live" or key.endswith(":shadow"):
        # shadow mode answers HOLDS before it reaches SHADOW: it never starts a session either
        row["reason"] = "%s in shadow mode: recorded, no session started" % verdict
        return row["reason"]
    config = read_config(top)
    tries = row.get("tries") if isinstance(row.get("tries"), dict) and row["tries"].get("key") == key else {"key": key, "count": 0}
    launched = row.get("launch") or {}
    if launched.get("counted") and launched.get("key") == key:
        why = refused(row)
        if why:
            # a launcher that refused to start (no claude, no reporting) spends no session
            # (its wait still doubles, so a broken machine retries ever more rarely)
            tries["count"] = max(0, tries.get("count", 0) - 1)
            tries["refusals"] = tries.get("refusals", 0) + 1
            launched.update(counted=False, refused=why)
        elif not launch_running(row) and launch_log(row)[0]:
            tries.pop("refusals", None)  # a session ran: the machine works again
    landings = record.get("landings") if isinstance(record.get("landings"), int) else None
    if landings is not None and isinstance(tries.get("landings"), int) and landings > tries["landings"]:
        # more work landed: the six start again, but never the wait: a release that keeps stopping
        # is not started again at every landing
        tries = {"key": key, "count": 0, "nextAt": tries.get("nextAt"), "refusals": tries.get("refusals", 0)}
    if landings is not None:
        tries["landings"] = landings
    if tries.get("count", 0) >= MAX_SESSIONS:
        row["reason"] = ("%d sessions started for this waiting work without releasing it; no more until more work "
                         "lands or a person releases it" % tries["count"])
        row["tries"] = tries
        return row["reason"]
    ended = (ended_at(row) or launched.get("goneAt")) if launched.get("key") == key else None
    if ended:
        # the wait runs from when the last session ended, not when it started: a long session
        # that stops is not followed by another at once, and keeps the wait it was launched with
        waited = max(launched.get("waitMinutes") or 0, wait_minutes(config, tries.get("count", 0)))
        tries["nextAt"] = max(tries.get("nextAt") or 0, ended + waited * 60)
    if tries.get("nextAt") and now < tries["nextAt"]:
        row["reason"] = "waiting until %s before another session for the same waiting work" % stamp_of(tries["nextAt"])
        row["tries"] = tries
        return row["reason"]
    busy = claimed(config, top, record, environ)
    if busy:
        row["reason"] = busy
        return busy
    try:
        started = launch(top, environ, now)
    except (OSError, store.Refused) as error:
        row["reason"] = "the release session could not be started: %s" % type(error).__name__
        return row["reason"]
    count = tries.get("count", 0) + 1
    waited = wait_minutes(config, count + tries.get("refusals", 0))
    row["launch"] = dict(started, key=key, counted=True, waitMinutes=waited)
    row["tries"] = dict(tries, key=key, count=count, nextAt=now + waited * 60)
    row["reason"] = "started a release session (process %d) for %s" % (row["launch"]["pid"], key)
    if save:
        try:
            save()  # on disk at once, launch and tries together: a lost record could start a second session
        except OSError:
            pass  # the round's own write at its end tries again
    if count == MAX_SESSIONS:
        row["reason"] += "; the last of %d for this waiting work" % MAX_SESSIONS
    return row["reason"]


def wait_minutes(config, count):
    """The wait after the count-th session for one piece of waiting work: the backstop window,
    doubling each time, never over MAX_BACKOFF_MINUTES."""
    return min(MAX_BACKOFF_MINUTES, window_minutes(config) * (2 ** (max(1, count) - 1)))


def ended_at(row):
    """When the last session started here ended (epoch seconds), from the launcher's `ended` line."""
    event = last_ended(row)
    try:
        return datetime.datetime.fromisoformat(event["at"].replace("Z", "+00:00")).timestamp()
    except (TypeError, KeyError, ValueError):
        return None


def stamp_of(epoch):
    if not isinstance(epoch, (int, float)):
        return "an unknown time"
    return datetime.datetime.fromtimestamp(epoch, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


# ── the commands ─────────────────────────────────────────────────────────────────────────────────

def tick(environ=None, now_text=None, say=print):
    environ = os.environ if environ is None else environ
    now = time.time()
    if now_text:
        now = backstop_module().parse_now(now_text).timestamp()
    with Locked(environ, False) as lock:
        if not lock.held:
            say("BACKSTOP: another check is running")
            return 0
        values = read_schedule(environ)
        for top in sorted(values["repositories"]):
            row = values["repositories"][top]
            try:
                said = tick_one(top, row, environ, now, now_text, save=lambda: write_schedule(values, environ))
            except Exception as error:  # one repository never stops the others
                row.update(checkedAt=now, verdict="ERROR", reason="the check failed: %s" % type(error).__name__)
                said = row["reason"]
            say("BACKSTOP: %s: %s" % (top, said))
        write_schedule(values, environ)
    return 0


def change(verb, directory, environ=None, say=print):
    environ = os.environ if environ is None else environ
    top = repository_top(directory)
    if not top and verb == "remove":
        top = os.path.realpath(directory)  # a folder that is gone can still be taken off the list
    if not top:
        say("BACKSTOP: %s is not inside a git repository" % directory)
        return 2
    with Locked(environ, True):
        values = read_schedule(environ)
        repositories = values["repositories"]
        if verb == "add":
            if top in repositories:
                say("BACKSTOP: %s is already checked on this machine" % top)
            else:
                repositories[top] = {"addedAt": time.time()}
                say("BACKSTOP: added %s; the supervisor checks it every %d minutes" % (top, CHECK_SECONDS // 60))
                say("BACKSTOP: a release started here switches and merges branches in this folder: add a checkout "
                    "nobody else works in")
            mode = ((read_config(top).get("release") or {}).get("backstop") or {}).get("mode", "off")
            if mode != "live":
                say("BACKSTOP: its release.backstop.mode is %s, so no release starts until it is live" % mode)
        elif repositories.pop(top, None) is None:
            say("BACKSTOP: %s was not checked on this machine" % top)
        else:
            say("BACKSTOP: removed %s" % top)
        write_schedule(values, environ)
    return 0


def listing(environ=None, say=print):
    values = read_schedule(environ)
    if not values["repositories"]:
        say("BACKSTOP: no repository is checked on this machine")
        return 0
    for top, row in sorted(values["repositories"].items()):
        say("BACKSTOP: %s: last check %s: %s %s" % (top, stamp_of(row.get("checkedAt")), row.get("verdict") or "never",
                                                    row.get("reason") or ""))
        ended = last_ended(row)
        if row.get("launch"):
            if launch_running(row):
                say("  session started %s is running" % stamp_of(row["launch"].get("at")))
            elif ended:
                say("  last session started %s ended: %s%s" % (stamp_of(row["launch"].get("at")), ended.get("outcome"),
                                                               ", " + ended["reason"] if ended.get("reason") else ""))
            elif refused(row):
                say("  last launch at %s started no session: %s" % (stamp_of(row["launch"].get("at")), refused(row)))
    return 0


def main(argv):
    verb = argv[0] if argv else None
    rest = argv[1:]
    try:
        if verb in ("add", "remove") and len(rest) <= 1:
            return change(verb, rest[0] if rest else os.getcwd())
        if verb == "list" and not rest:
            return listing()
        if verb == "tick" and (not rest or (len(rest) == 2 and rest[0] == "--now")):
            return tick(now_text=rest[1] if rest else None)
    except (connection.UnsafeFile, store.Refused) as error:
        print("BACKSTOP: the schedule's files cannot be used safely (%s)" % error, file=sys.stderr)
        return 2
    print("usage: backstop-schedule.py add [<dir>] | remove [<dir>] | list | tick [--now ISO]", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
