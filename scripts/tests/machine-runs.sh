#!/bin/bash
# scripts/tests/machine-runs.sh — runs a machine's supervisor starts for DevStride (skills/machine/
# scripts/runs.py and run_places.py): where a run may happen, picking and leasing a directory, the
# organization check, the child and its environment, its end, a stop, a restart, and a pending update.
# Against a stand-in launcher (scripts/tests/fixtures/runs/fake-launcher.py) and a recorded DevStride.
# A throwaway HOME, config and cache: a maintainer's real files are never read.
#
#   bash scripts/tests/machine-runs.sh
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"
cleanup() { pkill -f "$WORK" 2>/dev/null; rm -rf "$WORK"; }
trap cleanup EXIT
export HOME="$WORK/home" XDG_CACHE_HOME="$WORK/cache" XDG_CONFIG_HOME="$WORK/config" CLAUDE_CONFIG_DIR="$WORK/claude"
export APPDATA="$XDG_CONFIG_HOME" PYTHONDONTWRITEBYTECODE=1
export GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$CLAUDE_CONFIG_DIR"
printf '[user]\n\tname = t\n\temail = t@t\n' > "$GIT_CONFIG_GLOBAL"
unset DEVSTRIDE_API_KEY DEVSTRIDE_API_SECRET DEVSTRIDE_ORG_ID DEVSTRIDE_ORG_SLUG DEVSTRIDE_BASE_URL ANTHROPIC_API_KEY \
      DEVSTRIDE_SESSION DEVSTRIDE_UNATTENDED CLAUDE_CODE_SESSION_ID DEVSTRIDE_COMMAND_ID DEVSTRIDE_SUPERVISED_ORG_ID

python3 - "$ROOT" "$WORK" <<'PY'
import json, os, signal, stat, subprocess, sys, time

ROOT, WORK = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(ROOT, "skills/machine/scripts"))
sys.path.insert(0, os.path.join(ROOT, "skills/build-item/scripts"))
sys.path.insert(0, os.path.join(ROOT, "skills/run-workflow/scripts"))
import commands  # noqa: E402
import devstride_connection as connection  # noqa: E402
import reporter_credential as store  # noqa: E402
import run_places  # noqa: E402
import run_result  # noqa: E402
import runs  # noqa: E402
import session_stop  # noqa: E402

FAKE = os.path.join(ROOT, "scripts/tests/fixtures/runs/fake-launcher.py")
LAUNCHES = os.path.join(WORK, "launches.log")
POOL_LOG = os.path.join(WORK, "pool.log")
FAIL = []
made = [0]
runs.STOP_GRACE = 1
# The organizations this machine is enrolled in, as a result still owed is checked against them.
REAL_READ_ALL = runs.store.read_all
runs.store.read_all = lambda environ=None, strict=False: [{"organizationId": "org-1"}, {"organizationId": "org-2"}]


def check(label, good, detail=""):
    print(("ok   " if good else "FAIL ") + label + ("" if good else " -> %s" % (detail,)))
    if not good:
        FAIL.append(label)


def repo(remote="https://github.com/acme/widgets.git", pool=False):
    made[0] += 1
    path = os.path.realpath(os.path.join(WORK, "repo-%d" % made[0]))
    os.makedirs(path)
    subprocess.run(["git", "init", "-q", path], check=True)
    if remote:
        subprocess.run(["git", "-C", path, "remote", "add", "origin", remote], check=True)
    if pool:
        os.makedirs(os.path.join(path, ".claude"))
        json.dump({"pool": {"checkout": "sh %s/pool.sh checkout <member> <purpose>" % WORK,
                            "checkin": "sh %s/pool.sh checkin <member>" % WORK}},
                  open(os.path.join(path, ".claude", "ds-config.json"), "w"))
    return path


open(os.path.join(WORK, "pool.sh"), "w").write(
    '#!/bin/sh\n'
    'echo "$1 $2 $3 session=$CLAUDE_CODE_SESSION_ID name=$DEVSTRIDE_SESSION" >> "%s"\n'
    'code=$(cat "%s/pool-exit-$2" 2>/dev/null || echo 0)\n'
    'echo "pool says $code"\n'
    'exit $code\n' % (POOL_LOG, WORK))


def launches():
    return [json.loads(line) for line in open(LAUNCHES)] if os.path.exists(LAUNCHES) else []


def starts():
    return [entry for entry in launches() if "argv" in entry]


def new_start(ident, timeout=10):
    """The launch the start of command `ident` made: the stand-in writes its line once it is running."""
    deadline = time.time() + timeout
    while time.time() < deadline:
        found = [entry for entry in starts() if entry["env"]["DEVSTRIDE_COMMAND_ID"] == ident]
        if found:
            return found[-1]
        time.sleep(0.05)
    raise AssertionError("command %s started nothing" % ident)


calls, said = [], []
ack_fails = [False]


def call(org, method, path, body):
    calls.append({"org": org, "method": method, "path": path, "body": body, "launched": len(launches())})
    if ack_fails[0] and path.endswith("/acknowledge"):
        raise connection.Unavailable("DevStride could not be reached", unreachable=True)
    return {}


def results(ident):
    return [c["body"] for c in calls if c["path"].endswith("/%s/result" % ident)]


ENV = dict(os.environ, DEVSTRIDE_API_KEY="k", DEVSTRIDE_API_SECRET="s", DEVSTRIDE_ORG_ID="org-1",
           FAKE_LAUNCHER_LOG=LAUNCHES)
supervisor = runs.Runs(dict(ENV), call, said.append, launcher=FAKE)
ENROLLED = {"organizationId": "org-1", "ownerHasOtherOrganizations": False}
number = [0]


def command(item="I7", repository="github.com/acme/widgets", org="org-1"):
    number[0] += 1
    return {"id": "cmd-%d" % number[0], "organizationId": org, "machineId": "machine-1", "type": "start-run"}


def start(mode="finish", item="I7", repository="github.com/acme/widgets", org="org-1", enrollment=None,
          unattended=None, **env):
    supervisor.environ = dict(ENV, FAKE_LAUNCHER_MODE=mode, **env)
    ran = command(item, repository, org)
    payload = dict({"itemNumber": item, "repository": repository}, **({"unattended": unattended} if unattended else {}))
    answer = supervisor.start(ran, payload, enrollment or ENROLLED)
    return ran["id"], answer


def settle_all(timeout=30):
    deadline = time.time() + timeout
    while supervisor.children and time.time() < deadline:
        supervisor.tick()
        time.sleep(0.1)
    supervisor.tick()
    return not supervisor.children


def record_of(sid):
    return runs.load_record(sid, supervisor.environ)


# --- where a run may happen ---------------------------------------------------------------------
plain = repo()
sub = os.path.join(plain, "nested")
os.makedirs(sub)
nameless = repo(remote=None)
for path, why in ((os.path.join(WORK, "nowhere"), "is not a directory"), (sub, "is not the top of a git checkout"),
                  (nameless, "has no remote")):
    line = run_places.allow(path)
    check("runs allow refuses a path that %s" % why, why in line and not os.path.exists(run_places.places_path()), line)
first = repo(pool=True)
second = repo(pool=True)
check("runs allow adds a checkout under its repository, owner-only",
      "set aside for runs of github.com/acme/widgets" in run_places.allow(first)
      and stat.S_IMODE(os.stat(run_places.places_path()).st_mode) == 0o600, run_places.read())
check("... and refuses one already listed", "already set aside" in run_places.allow(first))
run_places.allow(second)
check("the repository names are what leave the machine", run_places.repositories() == ["github.com/acme/widgets"])

# --- a start-run ---------------------------------------------------------------------------------
ident, answer = start(repository="github.com/acme/other")
check("a repository not on this machine's list fails repository-not-allowed, whatever DevStride believed",
      answer == ("failed", "repository-not-allowed") and not starts(), answer)

open(os.path.join(WORK, "pool-exit-" + os.path.basename(first)), "w").write("2")
ident, answer = start(mode="finish")
launch = new_start(ident)
sid = launch["argv"][launch["argv"].index("--session-id") + 1]
check("the pool refused the first directory (exit 2), so the second was used",
      answer == ("deferred", None) and launch["argv"][launch["argv"].index("--cwd") + 1] == second, (answer, launch))
pool_lines = open(POOL_LOG).read().splitlines()
check("the pool command ran with the child's session id and name in its environment",
      any(line.startswith("checkout %s I7 session=%s name=I7 " % (os.path.basename(second), sid)) for line in pool_lines), pool_lines)
ack = [c for c in calls if c["path"].endswith("/%s/acknowledge" % ident)]
check("the command is acknowledged naming the session, before the child starts",
      ack and ack[0]["body"] == {"sessionId": sid} and ack[0]["launched"] == len(launches()) - 1, ack)
check("a run its directory's key confirmed is started with --key-connection-only",
      "--key-connection-only" in launch["argv"] and "--sign-in-connection-only" not in launch["argv"], launch["argv"])
check("the child is started in its own process group, with --control-stdin and no --resume-session",
      launch["pgid"] == launch["pid"] and "--control-stdin" in launch["argv"] and "--resume-session" not in launch["argv"]
      and launch["argv"][:3] == ["run", "--workflow", "build"], launch)
check("its environment names the command and the organization of the enrollment that fetched it, and has no key file to pass",
      launch["env"] == {"DEVSTRIDE_COMMAND_ID": ident, "DEVSTRIDE_SUPERVISED_ORG_ID": "org-1", "ANTHROPIC_API_KEY": False},
      launch["env"])
settle_all()
check("a launcher that prints finished settles done finished, and its record is removed",
      results(ident) == [{"status": "done", "code": "finished", "sessionId": sid}] and record_of(sid) is None, results(ident))

open(os.path.join(WORK, "pool-exit-" + os.path.basename(second)), "w").write("2")
ident, answer = start()
check("every directory busy: no-free-checkout, and nothing started",
      answer == ("failed", "no-free-checkout") and len(starts()) == 1, answer)
for path in (first, second):
    os.unlink(os.path.join(WORK, "pool-exit-" + os.path.basename(path)))

# the API key file, only when it is there, and never in a log or a record
key = os.path.join(store.folder(), run_places.KEY_NAME)
fd = os.open(key, os.O_WRONLY | os.O_CREAT, 0o600)
os.write(fd, b"sk-ant-test-key-0000\n")
os.close(fd)
ident, answer = start(mode="waiting")
launch = new_start(ident)
sid = launch["argv"][launch["argv"].index("--session-id") + 1]
settle_all()
logs = "".join(open(os.path.join(runs.folder(supervisor.environ), name)).read()
               for name in os.listdir(runs.folder(supervisor.environ)))
check("the owner's key file reaches the child's environment, and no log or record holds it",
      launch["env"]["ANTHROPIC_API_KEY"] is True and "sk-ant-test-key" not in logs and "sk-ant" not in json.dumps(said), logs[:200])
os.chmod(key, 0o644)
check("a key file others can read is refused, and doctor says so", run_places.key_state().startswith("refused"),
      run_places.key_state())
os.unlink(key)
check("a launcher that prints waiting settles done waiting and keeps its record",
      results(ident) == [{"status": "done", "code": "waiting", "sessionId": sid}]
      and (record_of(sid) or {}).get("outcome") == "waiting", (results(ident), record_of(sid)))
held_dir = record_of(sid)["directory"]
check("runs list says the directory is held by the unfinished run", runs.doing_in(held_dir, supervisor.environ) == "held by an unfinished run of I7")
again, answer = start(mode="finish")
launch = new_start(again)
check("starting the item again carries the run on: the same session, the same directory, --resume-session",
      answer == ("deferred", None) and launch["argv"][launch["argv"].index("--session-id") + 1] == sid
      and launch["argv"][launch["argv"].index("--resume-session") + 1] == sid
      and launch["argv"][launch["argv"].index("--cwd") + 1] == held_dir, launch["argv"])
settle_all()

# the organization's limits a start-run carries reach the launcher, and only that run's
limits = {"workflowId": "wf-1", "name": "Build", "version": 3,
          "block": {"allowedTools": ["Read"], "maxTurns": 9, "maxBudgetUsd": 2, "maxMinutes": 30}}
ident, answer = start(mode="finish", item="I39", unattended=limits)
launch = new_start(ident)
check("the limits a start-run carries reach the launcher's environment as they came",
      json.loads(launch["env"].get("DEVSTRIDE_RUN_UNATTENDED") or "null") == limits, launch["env"])
settle_all()
ident, answer = start(mode="finish", item="I39", DEVSTRIDE_RUN_UNATTENDED=json.dumps(limits))
launch = new_start(ident)
check("... and a start-run without them gives the launcher none, whatever the supervisor's own environment holds",
      "DEVSTRIDE_RUN_UNATTENDED" not in launch["env"], launch["env"])
settle_all()

# an unfinished run is carried on only for its own organization
ident, answer = start(mode="waiting", item="I40")
mine = new_start(ident)
mine_sid = mine["argv"][mine["argv"].index("--session-id") + 1]
mine_dir = mine["argv"][mine["argv"].index("--cwd") + 1]
settle_all()
ident, answer = start(mode="finish", item="I40", org="org-2", DEVSTRIDE_ORG_ID="org-2")
theirs = new_start(ident)
check("another organization's start of an item numbered the same is a new run, never this one carried on",
      answer == ("deferred", None) and theirs["argv"][theirs["argv"].index("--session-id") + 1] != mine_sid
      and "--resume-session" not in theirs["argv"], theirs["argv"])
check("... in another directory: the unfinished run of the other organization holds its own",
      theirs["argv"][theirs["argv"].index("--cwd") + 1] != mine_dir, theirs["argv"])
settle_all()
leases = len([line for line in open(POOL_LOG).read().splitlines() if line.startswith("checkout")])
_, answer = start(mode="finish", item="I41", org="org-2")
check("a start whose organization no free directory's connection can serve leases nothing: organization-unconfirmed",
      answer == ("failed", "organization-unconfirmed")
      and len([line for line in open(POOL_LOG).read().splitlines() if line.startswith("checkout")]) == leases, answer)
runs.drop_record(mine_sid, supervisor.environ)

# already running, and remove refusing while it runs
ident, answer = start(mode="hang", item="I8")
hang_launch = new_start(ident)
hang_sid = hang_launch["argv"][hang_launch["argv"].index("--session-id") + 1]
hang_dir = record_of(hang_sid)["directory"]
check("a second start for an item whose child is alive answers already-running",
      start(mode="finish", item="I8")[1] == ("failed", "already-running"))
check("runs remove refuses while a run is going there",
      "a run is going" in run_places.remove(hang_dir, lambda path: runs.busy_in(path, supervisor.environ)))
check("the supervisor counts as busy while a child runs (a plugin update waits)", supervisor.busy())
supervisor.updating = True
check("with an update pending, a new start answers machine-updating", start(item="I9")[1] == ("failed", "machine-updating"))
supervisor.updating = False
supervisor.children[hang_sid].process.stdin.close()
settle_all()
check("closing a child's input ends it, and its command settles done with its last word",
      results(ident)[-1:] == [{"status": "done", "code": "waiting", "sessionId": hang_sid}] and not supervisor.busy(), results(ident))

# a launcher that refuses, and a carried-on session Claude Code cannot find
checkins = len([line for line in open(POOL_LOG).read().splitlines() if line.startswith("checkin")])
ident, answer = start(mode="refuse", item="I10")
settle_all()
refused_sid = results(ident)[0]["sessionId"] if results(ident) else None
handed = [line for line in open(POOL_LOG).read().splitlines() if line.startswith("checkin")]
check("a launcher that ends before its started line settles launch-failed and hands the new lease back",
      results(ident) == [{"status": "failed", "code": "launch-failed", "sessionId": refused_sid}]
      and len(handed) == checkins + 1 and any("no-claude" in line for line in said), (results(ident), said[-2:]))
check("... as the session it was leased to, so a pool that answers only its holder takes it back",
      handed[-1:] and " session=%s name=I10 " % refused_sid in handed[-1], handed[-1:])
checkins = len([line for line in open(POOL_LOG).read().splitlines() if line.startswith("checkin")])
ident, answer = start(mode="unconfirmed", item="I8")
settle_all()
handed = [line for line in open(POOL_LOG).read().splitlines() if line.startswith("checkin")]
kept = record_of(hang_sid) or {}
check("a carried-on run whose sign-in could not be confirmed settles organization-unconfirmed, hands its checkout "
      "back to its pool as its session, and keeps its record for the next start to carry on",
      results(ident) and results(ident)[0]["code"] == "organization-unconfirmed" and len(handed) == checkins + 1
      and handed[-1].startswith("checkin %s " % os.path.basename(hang_dir)) and " session=%s " % hang_sid in handed[-1]
      and kept.get("directory") == hang_dir and kept.get("leased") is False and runs.unfinished(kept),
      (results(ident), handed[-1:], kept))
ident, answer = start(mode="resume-fail", item="I8")
settle_all()
check("a session to carry on that cannot be found settles resume-failed and drops the record, so the next start is new",
      results(ident) and results(ident)[0]["code"] == "resume-failed" and record_of(hang_sid) is None, results(ident))
handed = [line for line in open(POOL_LOG).read().splitlines() if line.startswith("checkin")]
check("... and the checkout leased for that run is handed back to its pool, as its session",
      handed[-1:] and handed[-1].startswith("checkin %s " % os.path.basename(hang_dir))
      and " session=%s " % hang_sid in handed[-1], handed[-1:])

# a child that dies, and one whose organization turns out to be another
ident, answer = start(mode="die", item="I11")
die_launch = new_start(ident)
die_sid = die_launch["argv"][die_launch["argv"].index("--session-id") + 1]
settle_all()
check("a child that dies has its step handed back and its command failed child-exited, the record kept",
      any(entry.get("settle") == die_sid for entry in launches())
      and results(ident) == [{"status": "failed", "code": "child-exited", "sessionId": die_sid}]
      and (record_of(die_sid) or {}).get("state") == "ended", (results(ident), record_of(die_sid)))

ident, answer = start(mode="finish", item="I13", FAKE_LAUNCHER_QUIET="1")
quiet_launch = new_start(ident)
quiet_sid = quiet_launch["argv"][quiet_launch["argv"].index("--session-id") + 1]
settle_all()
left = run_result.read(quiet_sid, supervisor.environ) or {}
check("a run is settled from the result its launch left, never from a line it printed",
      results(ident) == [{"status": "done", "code": "finished", "sessionId": quiet_sid}]
      and left.get("state") == "ended" and left.get("outcome") == "finished" and record_of(quiet_sid) is None,
      (results(ident), left))
died = run_result.read(die_sid, supervisor.environ) or {}
check("a child that died leaves a result its settle ended, written by no other launch",
      died.get("state") == "ended" and died.get("outcome") == "waiting", died)

ident, answer = start(mode="hang", item="I12")
org_launch = new_start(ident)
org_sid = org_launch["argv"][org_launch["argv"].index("--session-id") + 1]
deadline = time.time() + 10
while supervisor.children[org_sid].session_pid is None and time.time() < deadline:  # a session's whoami follows its start
    supervisor.tick()
    time.sleep(0.05)
store.note_session_org(org_sid, "org-2", "other", "pat")
settle_all()
check("a child whose own whoami names another organization is ended with no stop record and fails organization-unconfirmed",
      results(ident) == [{"status": "failed", "code": "organization-unconfirmed", "sessionId": org_sid}]
      and session_stop.read(org_sid) is None and (record_of(org_sid) or {}).get("outcome") == "waiting",
      (results(ident), record_of(org_sid)))

# the organization check before start
plainer = repo(remote="https://github.com/acme/tools.git")
run_places.allow(plainer)
before = len(starts())
_, answer = start(item="I13", repository="github.com/acme/tools", DEVSTRIDE_ORG_ID="org-2")
check("a key for another organization fails organization-unconfirmed before any acknowledgement",
      answer == ("failed", "organization-unconfirmed") and len(starts()) == before
      and not [c for c in calls if c["path"].endswith("/cmd-%d/acknowledge" % number[0])], answer)
nokey = {name: None for name in ("DEVSTRIDE_API_KEY", "DEVSTRIDE_API_SECRET", "DEVSTRIDE_ORG_ID")}
supervisor_env = dict(ENV)
for name in nokey:
    ENV.pop(name)
read_all = runs.store.read_all
runs.store.read_all = lambda environ=None, strict=False: [{"organizationId": "org-1"}]
nokey_id, answer = start(mode="finish", item="I14", repository="github.com/acme/tools",
                         enrollment={"organizationId": "org-1", "ownerHasOtherOrganizations": False})
nokey_launch = new_start(nokey_id)
settle_all()
check("no key, and an owner in no other organization: confirmed, the run starts", answer == ("deferred", None), answer)
check("a run no key confirmed is started with --sign-in-connection-only, never --key-connection-only",
      "--sign-in-connection-only" in nokey_launch["argv"] and "--key-connection-only" not in nokey_launch["argv"],
      nokey_launch["argv"])
check("... and its organization is told of that repository",
      "github.com/acme/tools" in supervisor.runnable("org-1", {"organizationId": "org-1", "ownerHasOtherOrganizations": False}))
both = [{"organizationId": "org-1"}, {"organizationId": "org-2"}]
runs.store.read_all = lambda environ=None, strict=False: both
_, answer = start(mode="finish", item="I17", repository="github.com/acme/tools",
                  enrollment={"organizationId": "org-1", "ownerHasOtherOrganizations": False})
check("no key, on a machine account enrolled twice: organization-unconfirmed, whoever owns each enrollment",
      answer == ("failed", "organization-unconfirmed"), answer)
check("and neither organization is told of a repository only a sign-in could confirm",
      supervisor.runnable("org-1", {"organizationId": "org-1", "ownerHasOtherOrganizations": False}) == [],
      supervisor.runnable("org-1", {"organizationId": "org-1", "ownerHasOtherOrganizations": False}))


def unreadable(environ=None, strict=False):
    raise connection.UnsafeFile("machine", "x", "not yours")


runs.store.read_all = lambda environ=None, strict=False: []
_, answer = start(mode="finish", item="I19", repository="github.com/acme/tools",
                  enrollment={"organizationId": "org-1", "ownerHasOtherOrganizations": False})
check("no key, and no enrollment that can be counted: organization-unconfirmed",
      answer == ("failed", "organization-unconfirmed"), answer)
runs.store.read_all = unreadable
_, answer = start(mode="finish", item="I18", repository="github.com/acme/tools",
                  enrollment={"organizationId": "org-1", "ownerHasOtherOrganizations": False})
check("no key, and enrollments that cannot be read safely: organization-unconfirmed",
      answer == ("failed", "organization-unconfirmed"), answer)
runs.store.read_all = read_all
_, answer = start(mode="finish", item="I15", repository="github.com/acme/tools",
                  enrollment={"organizationId": "org-1", "ownerHasOtherOrganizations": True})
check("no key, and an owner in other organizations: organization-unconfirmed", answer == ("failed", "organization-unconfirmed"), answer)
config = os.path.join(os.environ["CLAUDE_CONFIG_DIR"], ".claude.json")
open(config, "w").write('{"mcpServers": {}}')
os.chmod(config, 0o644)
_, answer = start(mode="finish", item="I16", repository="github.com/acme/tools")
check("an unreadable or unsafe configuration: organization-unconfirmed", answer == ("failed", "organization-unconfirmed"), answer)
os.unlink(config)
ENV.update(supervisor_env)

# --- stop ---------------------------------------------------------------------------------------
stoppable = repo(remote="https://github.com/acme/stoppable.git")
run_places.allow(stoppable)
ident, answer = start(mode="ignore", item="I17", repository="github.com/acme/stoppable")
stop_launch = new_start(ident)
stop_sid = stop_launch["argv"][stop_launch["argv"].index("--session-id") + 1]
deadline = time.time() + 10
while not any("session" in entry for entry in launches()[-2:]) and time.time() < deadline:
    time.sleep(0.05)
supervisor.tick()
extra = next(entry for entry in reversed(launches()) if "session" in entry)
payload = {"sessionId": stop_sid, "stopId": "stop-9", "by": "Pat Lee", "at": "2026-12-07T10:00:00.000Z", "reason": None,
           "scope": "session"}
stop_cmd = {"id": "stop-cmd-1", "organizationId": "org-1", "machineId": "machine-1", "type": "stop-session",
            "payload": json.dumps(payload)}
foreign_cmd = dict(stop_cmd, id="stop-cmd-foreign", organizationId="org-2")
check("a stop from another organization than the run's fails unknown-session and writes no stop record",
      commands.stop_session(payload, supervisor.environ, {"runs": supervisor, "command": foreign_cmd})
      == ("failed", "unknown-session") and session_stop.read(stop_sid) is None and supervisor.is_child(stop_sid))
check("... a message from it reaches nothing: not-running",
      commands.send_message({"sessionId": stop_sid, "text": "hello"}, supervisor.environ,
                            {"runs": supervisor, "command": dict(foreign_cmd, type="send-message")}) == ("failed", "not-running"))
check("... nor an interrupt",
      commands.interrupt_session({"sessionId": stop_sid}, supervisor.environ,
                                 {"runs": supervisor, "command": dict(foreign_cmd, type="interrupt-session")})
      == ("failed", "not-running"))
check("... and an answer from it is not waiting",
      commands.answer_permission({"sessionId": stop_sid, "requestId": "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee", "answer": "approve"},
                                 supervisor.environ, {"runs": supervisor, "command": dict(foreign_cmd, type="answer")})
      == ("failed", "not-waiting"))
answer = commands.stop_session(payload, supervisor.environ, {"runs": supervisor, "command": stop_cmd})
check("Stop for a child writes the local stop record first, then defers the command",
      answer == ("deferred", None) and (session_stop.read(stop_sid) or {}).get("id") == "stop-9", answer)
check("the stop-session command is acknowledged at once",
      [c["body"] for c in calls if c["path"].endswith("/stop-cmd-1/acknowledge")] == [{"sessionId": stop_sid}])
settle_all(timeout=20)
alive = lambda pid: subprocess.run(["ps", "-p", str(pid)], capture_output=True).returncode == 0
time.sleep(0.5)
check("a launcher that ignores the signal is killed with its whole group: its grandchild and its session are gone too",
      not alive(stop_launch["pid"]) and not alive(extra.get("grandchild", 1)) and not alive(extra.get("session", 1)), extra)
check("both commands settle: the start-run done stopped, the stop-session done kept",
      results(ident) == [{"status": "done", "code": "stopped", "sessionId": stop_sid}]
      and results("stop-cmd-1") == [{"status": "done", "code": "kept"}], (results(ident), results("stop-cmd-1")))
check("the machine tells DevStride it heard the stop, and the stop record says DevStride knows",
      [c["body"] for c in calls if c["path"].endswith("/claims/presence/stop")] == [{"sessionId": stop_sid, "acknowledged": "stop-9"}]
      and (session_stop.read(stop_sid) or {}).get("acknowledged") is True,
      ([c["body"] for c in calls if c["path"].endswith("/claims/presence/stop")], session_stop.read(stop_sid)))
check("nothing is handed back for a stopped child (the launcher records nothing over the stop)",
      not any(entry.get("settle") == stop_sid for entry in launches()) or session_stop.read(stop_sid))

# --- a restart ----------------------------------------------------------------------------------
gone = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"
runs.save_record({"sessionId": gone, "repository": "github.com/acme/widgets", "itemNumber": "I20", "directory": first,
                  "commandId": "cmd-gone", "organizationId": "org-1", "machineId": "machine-1", "pid": 999999,
                  "pidStarted": 1, "state": "running", "outcome": None, "launches": 1}, supervisor.environ)
def left_result(sid, pid, **fields):
    """A result as a launch with process id `pid` left it, for a supervisor that starts after it."""
    left = run_result.begin(sid, "build", "I20", first, "2026-12-07T00:00:00.000Z", environ=supervisor.environ)
    run_result.write(dict(left, pid=pid, pidStarted=1, launched=True, **fields), supervisor.environ)


left_result(gone, 999999)
ended = "bbbbbbbb-bbbb-4ccc-8ddd-eeeeeeeeeeee"
runs.save_record({"sessionId": ended, "repository": "github.com/acme/widgets", "itemNumber": "I21", "directory": second,
                  "commandId": "cmd-ended", "organizationId": "org-1", "machineId": "machine-1", "pid": 999998,
                  "pidStarted": 1, "state": "running", "outcome": None, "launches": 1}, supervisor.environ)
left_result(ended, 999998, state="ended", outcome="waiting")
supervisor.recover(wait=1)
check("after a restart, a run whose result has no ending has its step handed back; both settle supervisor-restarted, records kept",
      any(entry.get("settle") == gone for entry in launches()) and not any(entry.get("settle") == ended for entry in launches())
      and results("cmd-gone") == [{"status": "failed", "code": "supervisor-restarted", "sessionId": gone}]
      and results("cmd-ended") == [{"status": "failed", "code": "supervisor-restarted", "sessionId": ended}]
      and record_of(ended)["outcome"] == "waiting" and record_of(gone)["state"] == "ended",
      (results("cmd-gone"), results("cmd-ended")))
supervisor.settle_open("org-1", "machine-1", [{"id": "cmd-lost", "sessionId": gone}])
check("an open run DevStride names that this machine holds nothing for is settled supervisor-restarted",
      results("cmd-lost") == [{"status": "failed", "code": "supervisor-restarted"}], results("cmd-lost"))

# --- the repository names, sent after a change --------------------------------------------------
supervisor.report("org-1", "machine-1")
supervisor.report("org-1", "machine-1")
puts = [c for c in calls if c["method"] == "PUT"]
check("the repository names are sent once, and again only after a change",
      len(puts) == 1 and puts[0]["body"] == {"repositories": ["github.com/acme/stoppable", "github.com/acme/tools",
                                                               "github.com/acme/widgets"]}
      and puts[0]["path"] == "/v1/organizations/org-1/agent-machines/machine-1/repositories", puts)
supervisor.report("org-2", "machine-2", {"organizationId": "org-2", "ownerHasOtherOrganizations": False})
puts = [c for c in calls if c["method"] == "PUT"]
check("another organization the machine is enrolled in is told none of them: their directories' key is for org-1",
      len(puts) == 2 and puts[1]["org"] == "org-2" and puts[1]["body"] == {"repositories": []}, puts[1:])
supervisor.report("org-1", "machine-again")
puts = [c for c in calls if c["method"] == "PUT"]
check("a machine enrolled again (a new record in the same organization) is sent the list too",
      len(puts) == 3 and puts[2]["path"] == "/v1/organizations/org-1/agent-machines/machine-again/repositories"
      and puts[2]["body"] == puts[0]["body"], puts[2:])

# --- the typed line: only a person, in a session they are at, changes the list -------------------
typed_dir = repo(remote="https://github.com/acme/typed.git")


def hook(prompt, **change):
    event = json.dumps({"hook_event_name": "UserPromptSubmit", "session_id": "s-typed", "cwd": WORK, "prompt": prompt})
    env = dict(os.environ, **change)
    env.pop("CLAUDE_CODE_ENTRYPOINT", None)
    return subprocess.run([sys.executable, os.path.join(ROOT, "hooks/presence.py"), "hook"], input=event,
                          capture_output=True, text=True, env=env, timeout=60).stdout


out = hook("/devstride:machine runs allow %s" % typed_dir, DEVSTRIDE_UNATTENDED="1")
check("a typed runs allow in a session nobody is at changes nothing and says so",
      "nothing was changed" in out and "github.com/acme/typed" not in run_places.read(), out)
out = hook("/devstride:machine runs allow %s" % typed_dir)
check("a person's typed runs allow is made by the hook itself",
      "set aside for runs of github.com/acme/typed" in out and run_places.read().get("github.com/acme/typed") == [typed_dir], out)
out = hook("/devstride:machine runs remove %s" % typed_dir)
check("... and runs remove takes it off", "no longer set aside" in out and "github.com/acme/typed" not in run_places.read(), out)
out = hook("please /devstride:machine runs allow %s" % typed_dir)
check("a mention in a sentence changes nothing", "github.com/acme/typed" not in run_places.read(), out)

# --- a directory a run left unfinished: runs remove forgets the run, so another item can use it --
_, answer = start(mode="finish", item="I22")
check("with every widgets directory held by a run that did not finish, another item gets no-free-checkout",
      answer == ("failed", "no-free-checkout"), answer)
owed = {"commandId": "cmd-owed", "organizationId": "org-1", "machineId": "machine-1", "sessionId": gone,
        "status": "failed", "code": "supervisor-restarted"}
runs.save_record(dict(record_of(gone), owed=[owed]), supervisor.environ)
for path in (first, second):
    out = hook("/devstride:machine runs remove %s" % path)
    check("a typed runs remove of a held directory says it forgot the unfinished run there", "is forgotten" in out, out)
    hook("/devstride:machine runs allow %s" % path)
check("the forgotten runs hold nothing; one that still owes DevStride a result is kept only to send it",
      runs.doing_in(first, supervisor.environ) == "free" and runs.doing_in(second, supervisor.environ) == "free"
      and (record_of(gone) or {}).get("released") is True and record_of(ended) is None, (record_of(gone), record_of(ended)))
supervisor.retry()
check("... and once DevStride takes that result, its record goes",
      record_of(gone) is None and results("cmd-owed") == [{"status": "failed", "code": "supervisor-restarted",
                                                           "sessionId": gone}], results("cmd-owed"))
ident, answer = start(mode="finish", item="I22")
launch = new_start(ident)
check("after runs remove and allow, another item starts there, as a new session",
      answer == ("deferred", None) and "--resume-session" not in launch["argv"], (answer, launch.get("argv")))
settle_all()

# a run whose record file is gone while it runs (a cleared cache) still settles, and the supervisor carries on
ident, answer = start(mode="hang", item="I23")
vanish_launch = new_start(ident)
vanish_sid = vanish_launch["argv"][vanish_launch["argv"].index("--session-id") + 1]
runs.drop_record(vanish_sid, supervisor.environ)
supervisor.children[vanish_sid].process.stdin.close()
try:
    settled = settle_all()
    problem = None
except Exception as error:  # the supervisor's loop would end here
    settled, problem = False, error
check("a run whose record file vanished still settles with its last word, and nothing raises",
      settled and problem is None and results(ident)[-1:] == [{"status": "done", "code": "waiting", "sessionId": vanish_sid}],
      (problem, results(ident)))

# a pool that answers only its holder: runs remove forgets the run, and the supervisor hands its checkout back as it
open(os.path.join(WORK, "pool-holder.sh"), "w").write(
    '#!/bin/sh\n'
    'lease="%s/lease-$2"\n'
    'if [ "$1" = checkout ]; then\n'
    '  if [ -f "$lease" ] && [ "$(cat "$lease")" != "$CLAUDE_CODE_SESSION_ID" ]; then echo "BUSY held by $(cat "$lease")"; exit 2; fi\n'
    '  printf %%s "$CLAUDE_CODE_SESSION_ID" > "$lease"; exit 0\n'
    'fi\n'
    'echo "holder-checkin $2 session=$CLAUDE_CODE_SESSION_ID" >> "%s"\n'
    'if [ "$(cat "$lease" 2>/dev/null)" != "$CLAUDE_CODE_SESSION_ID" ]; then echo "refused: not the holder"; exit 1; fi\n'
    'if [ -f DIRTY ]; then echo "refused: has uncommitted changes"; exit 1; fi\n'
    'rm -f "$lease"; exit 0\n' % (WORK, POOL_LOG))
pooled = repo(remote="https://github.com/acme/pooled.git")
os.makedirs(os.path.join(pooled, ".claude"))
json.dump({"pool": {"checkout": "sh %s/pool-holder.sh checkout <member> <purpose>" % WORK,
                    "checkin": "sh %s/pool-holder.sh checkin <member>" % WORK}},
          open(os.path.join(pooled, ".claude", "ds-config.json"), "w"))
run_places.allow(pooled)
lease_file = os.path.join(WORK, "lease-" + os.path.basename(pooled))
ident, answer = start(mode="waiting", item="I25", repository="github.com/acme/pooled")
pooled_sid = new_start(ident)["argv"][new_start(ident)["argv"].index("--session-id") + 1]
settle_all()
check("a run in a holder-checking pool that stops to wait keeps its lease and its record",
      open(lease_file).read() == pooled_sid and (record_of(pooled_sid) or {}).get("leased") is True, record_of(pooled_sid))
hook("/devstride:machine runs remove %s" % pooled)
hook("/devstride:machine runs allow %s" % pooled)
supervisor.retry()
check("after runs remove, the supervisor's next pass hands the checkout back as the run's session, then forgets it",
      not os.path.exists(lease_file) and record_of(pooled_sid) is None, (os.path.exists(lease_file), record_of(pooled_sid)))
ident, answer = start(mode="finish", item="I26", repository="github.com/acme/pooled")
check("... so another item leases it and starts there", answer == ("deferred", None), answer)
settle_all()
os.unlink(lease_file)  # a finished run's own workflow hands its checkout back; the stand-in does not


def hand_backs():
    return len([line for line in open(POOL_LOG).read().splitlines() if line.startswith("holder-checkin")])


ident, answer = start(mode="waiting", item="I28", repository="github.com/acme/pooled")
untidy_sid = new_start(ident)["argv"][new_start(ident)["argv"].index("--session-id") + 1]
settle_all()
open(os.path.join(pooled, "DIRTY"), "w").write("x")
hook("/devstride:machine runs remove %s" % pooled)
hook("/devstride:machine runs allow %s" % pooled)
heard = len(said)
supervisor.retry()
check("a hand-back the pool refuses keeps the lease and the record, says once what to do, and runs list says so",
      open(lease_file).read() == untidy_sid and (record_of(untidy_sid) or {}).get("leaseHeld") is True
      and not (record_of(untidy_sid) or {}).get("handBack")
      and runs.doing_in(pooled, supervisor.environ).startswith("still leased by its pool")
      and sum("stays leased" in line for line in said[heard:]) == 1, (record_of(untidy_sid), said[heard:]))
tries = hand_backs()
supervisor.retry()
check("... and the next pass does not try again by itself", hand_backs() == tries, hand_backs())
os.unlink(os.path.join(pooled, "DIRTY"))
out = hook("/devstride:machine runs remove %s" % pooled)
hook("/devstride:machine runs allow %s" % pooled)
supervisor.retry()
check("once the checkout is tidy, runs remove again hands it back and forgets the run",
      "is forgotten" in out and not os.path.exists(lease_file) and record_of(untidy_sid) is None,
      (out, os.path.exists(lease_file), record_of(untidy_sid)))

# a runs remove landing while a leased run's owed result is being taken still hands its checkout back
owing_leased = "dddddddd-bbbb-4ccc-8ddd-eeeeeeeeeeee"
open(lease_file, "w").write(owing_leased)
runs.save_record({"sessionId": owing_leased, "repository": "github.com/acme/pooled", "itemNumber": "I29",
                  "directory": pooled, "commandId": "cmd-owing-leased", "organizationId": "org-1",
                  "machineId": "machine-1", "pid": None, "state": "ended", "outcome": "waiting", "launches": 1,
                  "leased": True, "owed": [{"commandId": "cmd-owing-leased", "organizationId": "org-1",
                                            "machineId": "machine-1", "sessionId": owing_leased, "status": "done",
                                            "code": "waiting"}]}, supervisor.environ)
plain_post = supervisor.post_result


def post_taken_while_removed(owed):
    runs.forget_in(pooled, supervisor.environ)
    return True


supervisor.post_result = post_taken_while_removed
supervisor.retry()
supervisor.post_result = plain_post
supervisor.retry()
check("a remove that lands while the run's last result is taken still hands its checkout back, on the next pass",
      not os.path.exists(lease_file) and record_of(owing_leased) is None, (os.path.exists(lease_file), record_of(owing_leased)))

# a runs remove typed while a pass is sending results (another process) is not undone by that pass
owing = "cccccccc-bbbb-4ccc-8ddd-eeeeeeeeeeee"
runs.save_record({"sessionId": owing, "repository": "github.com/acme/tools", "itemNumber": "I27", "directory": plainer,
                  "commandId": "cmd-owing", "organizationId": "org-1", "machineId": "machine-1", "pid": None,
                  "state": "ended", "outcome": "waiting", "launches": 1,
                  "owed": [{"commandId": "cmd-owing", "organizationId": "org-1", "machineId": "machine-1",
                            "sessionId": owing, "status": "done", "code": "waiting"}]}, supervisor.environ)
plain_post = supervisor.post_result


def post_while_removed(owed):
    runs.forget_in(plainer, supervisor.environ)  # the typed line lands while this result is on the wire
    return False


supervisor.post_result = post_while_removed
supervisor.retry()
supervisor.post_result = plain_post
check("a runs remove that lands while a pass sends a result stays done, and the result is still owed",
      (record_of(owing) or {}).get("released") is True and len((record_of(owing) or {}).get("owed") or []) == 1
      and runs.doing_in(plainer, supervisor.environ) == "free", record_of(owing))

# a result owed to an organization this machine has left is dropped, said once, never sent again
left_org = "eeeeeeee-bbbb-4ccc-8ddd-eeeeeeeeeeee"
runs.save_record({"sessionId": left_org, "repository": "github.com/acme/tools", "itemNumber": "I30", "directory": plainer,
                  "commandId": "cmd-left", "organizationId": "org-9", "machineId": "machine-9", "pid": None,
                  "state": "ended", "outcome": "waiting", "launches": 1, "finished": True, "released": True,
                  "owed": [{"commandId": "cmd-left", "organizationId": "org-9", "machineId": "machine-9",
                            "sessionId": left_org, "status": "done", "code": "waiting"}]}, supervisor.environ)
heard = len(said)
supervisor.retry()
supervisor.retry()
check("a result owed to an organization this machine is no longer enrolled in is dropped, logged once, never sent",
      results("cmd-left") == [] and record_of(left_org) is None
      and sum("no longer enrolled" in line for line in said[heard:]) == 1, (record_of(left_org), said[heard:]))
runs.store.read_all = unreadable
runs.save_record(dict({"sessionId": left_org, "repository": "github.com/acme/tools", "itemNumber": "I30",
                       "directory": plainer, "commandId": "cmd-left", "organizationId": "org-9", "machineId": "machine-9",
                       "pid": None, "state": "ended", "outcome": "waiting", "launches": 1, "finished": True,
                       "released": True},
                      owed=[{"commandId": "cmd-left", "organizationId": "org-9", "machineId": "machine-9",
                             "sessionId": left_org, "status": "done", "code": "waiting"}]), supervisor.environ)
supervisor.retry()
check("... but with enrollments that cannot be read, it is sent as before",
      len(results("cmd-left")) == 1, results("cmd-left"))
# The real reader: an enrollment folder that is there but cannot be listed is not "enrolled nowhere".
runs.store.read_all = REAL_READ_ALL
machines = runs.store.machines_folder(supervisor.environ)
os.makedirs(machines, mode=0o700, exist_ok=True)
runs.save_record(dict({"sessionId": left_org, "repository": "github.com/acme/tools", "itemNumber": "I30",
                       "directory": plainer, "commandId": "cmd-left", "organizationId": "org-9", "machineId": "machine-9",
                       "pid": None, "state": "ended", "outcome": "waiting", "launches": 1, "finished": True,
                       "released": True},
                      owed=[{"commandId": "cmd-left", "organizationId": "org-9", "machineId": "machine-9",
                             "sessionId": left_org, "status": "done", "code": "waiting"}]), supervisor.environ)
os.chmod(machines, 0)
try:
    supervisor.retry()
finally:
    os.chmod(machines, 0o700)
check("... nor when the enrollment folder cannot be listed: a read error never drops a result",
      len(results("cmd-left")) == 2, (results("cmd-left"), record_of(left_org), said[-3:]))
runs.store.read_all = lambda environ=None, strict=False: [{"organizationId": "org-1"}, {"organizationId": "org-2"}]

# a last line written after a pass read the log, by a launcher that then exits before the pass looks at it
ident, answer = start(mode="hang", item="I24")
race_launch = new_start(ident)
race_sid = race_launch["argv"][race_launch["argv"].index("--session-id") + 1]
racing = supervisor.children[race_sid]
supervisor.tick()
plain_read = supervisor.read


def read_then_end(child):
    plain_read(child)
    if child is racing and not getattr(child, "raced", False):
        child.raced = True
        child.process.stdin.close()  # the launcher writes its last line and exits, after this read
        child.process.wait(timeout=10)


supervisor.read = read_then_end
settle_all()
supervisor.read = plain_read
check("a last line written between a pass's read and its look at the process still settles the run with it",
      results(ident)[-1:] == [{"status": "done", "code": "waiting", "sessionId": race_sid}], results(ident))

# --- Windows: a stop, the job breakaway, and what a run needs there ----------------------------
class Pipe:
    closed = False
    def close(self):
        self.closed = True


class Proc:
    def __init__(self):
        self.pid, self.stdin = 999999, Pipe()
    def poll(self):
        return None


real = runs.portable.IS_WINDOWS, runs.portable.terminate, runs.portable.kill_tree
signalled, killed = [], []
runs.portable.terminate = lambda pid: signalled.append(pid)
runs.portable.kill_tree = lambda process: killed.append(process.pid)
try:
    runs.portable.IS_WINDOWS = True
    child = runs.Child.__new__(runs.Child)
    child.terminated_at, child.process, child.session_pid = None, Proc(), None
    supervisor.terminate(child)
    check("(y) on Windows a stop closes the run's input and sends no signal",
          child.process.stdin.closed and signalled == [], (child.process.stdin.closed, signalled))
    child.process.stdin = None
    child.terminated_at = None
    supervisor.terminate(child)  # an input already gone is no error
    supervisor.kill(child)
    check("(y) ... and the kill after the grace ends the whole tree", killed == [999999], killed)
    runs.portable.IS_WINDOWS = False
    child = runs.Child.__new__(runs.Child)
    child.terminated_at, child.process, child.session_pid = None, Proc(), None
    supervisor.terminate(child)
    check("(y) on macOS and Linux a stop still sends the terminate signal", signalled == [999999] and not child.process.stdin.closed,
          signalled)
finally:
    runs.portable.IS_WINDOWS, runs.portable.terminate, runs.portable.kill_tree = real

# (z) the job breakaway: asked for first, started without it when Windows refuses
asked, real_popen, real_group = [], runs.subprocess.Popen, runs.portable.group
def popen(argv, **kw):
    asked.append(kw.get("breakaway"))
    if kw.get("breakaway"):
        raise OSError("access denied")
    return "started"
runs.subprocess.Popen = popen
runs.portable.group = lambda breakaway=False: {"breakaway": breakaway}
try:
    runs.portable.IS_WINDOWS = True
    got = supervisor.spawn("I1", WORK, "sid", False, {}, os.path.join(WORK, "spawn.log"))
    check("(z) on Windows a run asks to leave the supervisor's job, and starts inside it when refused",
          got == "started" and asked == [True, False], asked)
    runs.portable.IS_WINDOWS, asked[:] = False, []
    try:
        supervisor.spawn("I1", WORK, "sid", False, {}, os.path.join(WORK, "spawn.log"))
        check("(z) ... elsewhere a refused start is an error, never retried", False, asked)
    except OSError:
        check("(z) ... elsewhere a refused start is an error, never retried", asked == [True], asked)
finally:
    runs.subprocess.Popen, runs.portable.group = real_popen, real_group
    runs.portable.IS_WINDOWS = real[0]

# (z) no claude.exe (npm's claude.cmd only) or no Git for Windows: launch-failed before anything is leased
real_native, real_bash = runs.portable.native_claude, runs.portable.bash
try:
    runs.portable.IS_WINDOWS = True
    for label, native, bash_path, reason in (
            ("npm's claude.cmd only", (None, "npm's claude.cmd cannot start a run"), r"C:\Git\bin\bash.exe", "claude.cmd"),
            ("no Git for Windows", (r"C:\Users\p\.local\bin\claude.exe", None), "bash", "Git for Windows")):
        runs.portable.native_claude, runs.portable.bash = (lambda n=native: n), (lambda b=bash_path: b)
        pool = lambda: open(POOL_LOG).read() if os.path.exists(POOL_LOG) else ""
        records = lambda: sorted(os.listdir(runs.folder(supervisor.environ))) if os.path.isdir(runs.folder(supervisor.environ)) else []
        before = (len(starts()), pool(), records())
        before_said = len(said)
        ident, answer = start(item="I77")
        check("(z) on Windows with %s a start fails launch-failed before leasing, starting or recording anything" % label,
              answer == ("failed", "launch-failed") and (len(starts()), pool(), records()) == before, answer)
        check("(z) ... and the log says why in plain words", any(reason in line for line in said[before_said:]), said[before_said:])
    runs.portable.native_claude = lambda: (r"C:\Users\p\.local\bin\claude.exe", None)
    runs.portable.bash = lambda: r"C:\Program Files\Git\bin\bash.exe"
    check("(z) claude.exe and Git for Windows present: nothing is missing", runs.windows_missing() is None)
    # the lookup itself: npm's claude.cmd on the search path is passed over for the installer's claude.exe
    profile = os.path.join(WORK, "profile"); os.makedirs(os.path.join(profile, ".local", "bin"), exist_ok=True)
    real_which, real_profile = runs.portable.which, os.environ.get("USERPROFILE")
    runs.portable.native_claude = real_native
    runs.portable.which = lambda name, **kw: os.path.join(WORK, "npm", "claude.cmd")
    os.environ["USERPROFILE"] = profile
    try:
        refused = runs.portable.native_claude()
        open(os.path.join(profile, ".local", "bin", "claude.exe"), "w").close()
        found = runs.portable.native_claude()
    finally:
        runs.portable.which = real_which
        if real_profile is None:
            os.environ.pop("USERPROFILE", None)
        else:
            os.environ["USERPROFILE"] = real_profile
    check("(z) npm's claude.cmd alone is refused; the installer's claude.exe in .local\\bin is accepted",
          refused[0] is None and refused[1] and found == (os.path.join(profile, ".local", "bin", "claude.exe"), None), (refused, found))
finally:
    runs.portable.native_claude, runs.portable.bash = real_native, real_bash
    runs.portable.IS_WINDOWS = real[0]

print("machine-runs: %s" % ("FAIL" if FAIL else "ok"))
sys.exit(1 if FAIL else 0)
PY
