"""skills/machine/scripts/runs.py — the runs this machine's supervisor starts for DevStride: python3 and
the standard library only. macOS, Linux and Windows, wherever the supervisor runs.

A run is one start-run command DevStride sent this machine: an item, a repository and, for an
organization's own workflow, the limits it set for unattended runs, nothing else.
For it the supervisor starts one child, the plugin's own launcher (skills/run-workflow/scripts/
unattended.py), in a directory its owner set aside for runs (run_places.py), and nothing else ever
starts or restarts one.

A start-run that arrives:
  1. machine-updating while the supervisor waits to leave for a plugin update; repository-not-allowed
     for a repository not on this machine's own list, whatever DevStride believed.
  2. a run record of the same repository, item and organization that did not finish: its child still
     alive is already-running; otherwise this start carries that run on, in the same session and
     directory.
  3. a new run takes the first listed directory no live child or unfinished run of another item or
     organization holds, whose connection passes step 4 (checked before it is leased), and that the
     repository's own pool.checkout command (its .claude/ds-config.json) leases, run with
     the session identity the child will have (CLAUDE_CODE_SESSION_ID, DEVSTRIDE_SESSION); exit 2 or any
     other exit means the next one. No pool command: one run per directory. None: no-free-checkout.
  4. the organization the child's own DevStride connection in that directory can be bound to must be
     the command's (a key for it; or, with no key, an owner who belongs to no other organization on
     a machine account that holds exactly one enrollment): otherwise organization-unconfirmed, and
     nothing is leased. The run is started with the one connection
     that confirmed it and no other: --key-connection-only, or --sign-in-connection-only.
  5. the run record is written, the command acknowledged naming the session, and only then the child
     started: its own process group, its input a pipe held open, its output a log file, its
     environment this one's plus DEVSTRIDE_COMMAND_ID, DEVSTRIDE_SUPERVISED_ORG_ID and, when the owner
     put one in run_places.KEY_NAME, ANTHROPIC_API_KEY (never logged, never written), and the
     command's limits as DEVSTRIDE_RUN_UNATTENDED, which the launcher checks and uses when it cannot
     fetch the organization's workflow itself.

On every pass (tick): a child whose own whoami named another organization is ended as a terminate
signal ends it and its command fails organization-unconfirmed; a child that has ended is settled from
the result its launch left (skills/run-workflow/scripts/run_result.py), the one record of how a run
ended, never from a line it printed: the result's outcome (finished, waiting, stopped, failed) settles
the command done with that word; a result that never came up settles it launch-failed (resume-failed
when the session to carry on was not found); a result still running (the process died) hands the step
back through the launcher's own `settle`, which writes the ending, and fails the command child-exited. A finished run's record is removed; any other is kept,
so starting the item again carries it on, until a person's `runs remove` of its directory forgets it
(its pool checkout is then handed back on the next pass). A result DevStride did not take is sent again
later: the record holds what is still owed.

A child's permission requests: every child is started with --route-prompts, so a tool call nothing
allows waits in its launcher for a person. The launcher's `permission-request` line is filed with
DevStride (the tool's name, a one-line summary, whether it is whole, and a rule's label;
permission_requests.py), tried again
every few seconds while it fails; a filing refused because machine commands are off there is never
tried again: the launcher is sent the answer `refuse` and ends its step as a refused call always did.
A person's answer arrives as an answer-permission-request command: `answer` writes it to the launcher's
input as {"control": "permission-answer", "requestId", "answer"} and waits up to 10 seconds for the
launcher's line (applied, or not-waiting). A request the launcher timed out is closed timed-out, and
one a child still had open when it ended is closed session-ended.

Stop (stop-session for a child): the local stop record is written by the caller, the stop-session
command acknowledged, the launcher signalled, and anything of its own or its session's process groups
still there 20 seconds later killed. When it is gone the start-run settles done stopped, the stop-session
done kept, and DevStride is told the machine heard the stop.

When the supervisor starts (recover): a record still starting or running belongs to a supervisor that is
gone; its child saw its input close. After up to 30 seconds for that process to go, a result with no
ending has its step handed back, and the command fails supervisor-restarted. An acknowledged run DevStride
names that this machine has no child for is failed supervisor-restarted too (settle_open).

Files, in ${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/supervisor/runs/ (owner-only): <session id>.json,
the run record, and <session id>.<n>.log, the launcher's output for launch n, removed after 14 days.
The launch's result is the launcher's own file, ${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/run-results/.
"""
import json
import os
import re
import shlex
import subprocess
import sys
import threading
import time
import urllib.parse
import uuid

HERE = os.path.dirname(os.path.abspath(__file__))
PLUGIN_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
sys.path.insert(0, os.path.join(PLUGIN_ROOT, "skills/build-item/scripts"))
sys.path.insert(0, os.path.join(PLUGIN_ROOT, "skills/run-workflow/scripts"))
sys.path.insert(0, HERE)
import devstride_connection as connection  # noqa: E402
import permission_requests  # noqa: E402
import portable  # noqa: E402
import reporter_credential as store  # noqa: E402
import run_places  # noqa: E402
import run_result  # noqa: E402  the result every launch leaves: the one thing a run is settled from

LAUNCHER = os.path.join(PLUGIN_ROOT, "skills/run-workflow/scripts/unattended.py")
WORKFLOW = "build"
RUN_UNATTENDED = "DEVSTRIDE_RUN_UNATTENDED"  # the organization's limits a start-run carried, for the launcher
ITEM = re.compile(r"^I[1-9][0-9]{0,15}$")
SESSION = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
COMMAND = re.compile(r"^[A-Za-z0-9_-]{1,64}$")
ENDINGS = ("finished", "waiting", "stopped", "failed")
FAILED, DONE, DEFERRED = "failed", "done", "deferred"
STOP_GRACE, RECOVER_WAIT, RETRY_EVERY, REPORT_EVERY, LOG_DAYS = 20, 30, 10, 5, 14
REPORT_RETRY = 60  # seconds before a list DevStride did not take is sent again
CONTROL_WAIT = 20  # seconds a child's launcher has to answer a control on its input
CONTROL_ANSWERS = ("interrupted", "message-delivered", "control-refused")
FILE_RETRY, APPLY_WAIT = 5, 10  # seconds before a request is filed again; seconds an answer may take to apply
APPLIED, NOT_WAITING = "applied", "not-waiting"
TIDY_EVERY = 86400


def folder(environ=None):
    return os.path.join(store.cache_folder(environ), "supervisor", "runs")


def private(environ=None):
    store.private_folder(store.cache_folder(environ))
    store.private_folder(os.path.join(store.cache_folder(environ), "supervisor"))
    return store.private_folder(folder(environ))


def record_path(sid, environ=None):
    if not SESSION.match(sid or ""):
        raise ValueError("not a session id")
    return os.path.join(folder(environ), sid + ".json")


def load_record(sid, environ=None):
    try:
        values = store.load(record_path(sid, environ), "run record")
    except Exception:
        return None
    return values if isinstance(values, dict) else None


def save_record(record, environ=None):
    private(environ)
    store.write_private(record_path(record["sessionId"], environ), record)


def drop_record(sid, environ=None):
    try:
        os.remove(record_path(sid, environ))
    except (OSError, ValueError):
        pass


def records(environ=None):
    """Every run record on this machine."""
    try:
        names = os.listdir(folder(environ))
    except OSError:
        return []
    found = []
    for name in sorted(names):
        if name.endswith(".json") and SESSION.match(name[:-5]):
            record = load_record(name[:-5], environ)
            if record:
                found.append(record)
    return found


def process_alive(record):
    """Whether the record's process still runs, told apart from a reused id by its start time."""
    pid = record.get("pid")
    if not isinstance(pid, int) or isinstance(pid, bool) or not portable.alive(pid):
        return False
    known = record.get("pidStarted")
    return not known or portable.started(pid) in (0, known)


def unfinished(record):
    """Whether a record's run did not finish and was not forgotten (`runs remove`): it holds its
    directory, and starting its item again carries it on there."""
    return record.get("outcome") != "finished" and not record.get("released")


def doing_in(path, environ=None):
    """What a listed directory is doing, for `runs list`."""
    for record in records(environ):
        if record.get("directory") != path:
            continue
        if record.get("state") in ("starting", "running") and process_alive(record):
            return "running %s" % record.get("itemNumber")
        if unfinished(record):
            return "held by an unfinished run of %s" % record.get("itemNumber")
        if record.get("leaseHeld"):
            return ("still leased by its pool to a forgotten run of %s: tidy the checkout, then runs remove and runs "
                    "allow it again" % record.get("itemNumber"))
    return "free"


def busy_in(path, environ=None):
    """Whether a run of this machine is going in `path` (runs remove refuses then)."""
    return any(record.get("directory") == path and record.get("state") in ("starting", "running")
               and process_alive(record) for record in records(environ))


def forget_in(path, environ=None):
    """A person's `runs remove`: forget the runs that ended unfinished in `path`, so they hold it no
    longer and starting their item again begins a new session. A checkout such a run still leases is
    handed back to its pool, as that run's session, by the supervisor's next pass (`handBack`; the
    pool's command may take longer than a hook may), and a result DevStride has not taken yet is still
    sent: the record stays until both are done. A hand-back the pool refused (`leaseHeld`, its checkout
    not clean, say) keeps the record and is tried again here. One still starting or running is left for
    the supervisor. The items forgotten."""
    items = []
    for record in records(environ):
        if (record.get("directory") != path or not (unfinished(record) or record.get("leaseHeld"))
                or record.get("state") in ("starting", "running")):
            continue
        items.append(record.get("itemNumber"))
        if record.get("owed") or record.get("leased"):
            # A hand-back the pool refused before (leaseHeld) is tried again.
            record.update(released=True, finished=True, handBack=bool(record.get("leased")))
            save_record(record, environ)
        else:
            drop_record(record.get("sessionId"), environ)
    return items


def result_of(sid, pid, environ=None):
    """The result the launch with process id `pid` left for the session (run_result.py), or None: a
    result another launch wrote says nothing about this one."""
    found = run_result.read(sid, environ)
    return found if found and found.get("pid") == pid else None


def refusal_line(log):
    """The launcher's own refusal line in a log (`unattended: <code>: <message>`), for the supervisor's log."""
    try:
        with open(log, encoding="utf-8", errors="replace") as handle:
            lines = [line.strip() for line in handle if line.startswith("unattended: ")]
    except OSError:
        return None
    return lines[-1] if lines else None


def answer_in(log, offset, control_id):
    """The launcher's answer to the control `control_id` in its log, read from `offset`: its fields, or None."""
    try:
        with open(log, "rb") as handle:
            handle.seek(offset)
            text = handle.read().decode("utf-8", "replace")
    except OSError:
        return None
    for line in text.split("\n")[:-1]:  # whole lines only: the last may still be being written
        try:
            event = json.loads(line)
        except ValueError:
            continue
        if isinstance(event, dict) and event.get("event") in CONTROL_ANSWERS and event.get("id") == control_id:
            return event
    return None


def tidy_logs(environ=None, now=None):
    """Remove run logs older than 14 days."""
    now = time.time() if now is None else now
    try:
        names = os.listdir(folder(environ))
    except OSError:
        return
    for name in names:
        path = os.path.join(folder(environ), name)
        try:
            if name.endswith(".log") and now - os.path.getmtime(path) > LOG_DAYS * 86400:
                os.remove(path)
        except OSError:
            pass


def pool_commands(directory):
    """The repository's own (checkout, checkin) command lines, or (None, None) when it has no pool."""
    try:
        with open(os.path.join(directory, ".claude", "ds-config.json"), encoding="utf-8") as handle:
            pool = (json.load(handle) or {}).get("pool") or {}
    except (OSError, ValueError, AttributeError):
        return None, None
    checkout, checkin = pool.get("checkout"), pool.get("checkin")
    if isinstance(checkout, str) and checkout.strip() and isinstance(checkin, str) and checkin.strip():
        return checkout, checkin
    return None, None


def workflow_name():
    try:
        with open(os.path.join(PLUGIN_ROOT, "workflows", WORKFLOW + ".json"), encoding="utf-8") as handle:
            return json.load(handle).get("name") or WORKFLOW
    except (OSError, ValueError, AttributeError):
        return WORKFLOW


class Child:
    def __init__(self, process, record, log):
        self.process, self.sid, self.log, self.record = process, record["sessionId"], log, dict(record)
        self.command, self.org, self.machine = record["commandId"], record["organizationId"], record["machineId"]
        self.carried, self.offset, self.buffer = record.get("carried", False), 0, ""
        self.session_pid, self.session_started = None, 0
        self.terminated_at, self.stop, self.wrong_org = None, None, False
        # Its permission requests: the ones its launcher holds ({request id: {tool, summary, whole,
        # label, filed, next}}), what the launcher said of each answer it was sent, and the closes owed.
        self.requests, self.answers, self.closing = {}, {}, []
        self.writing = threading.Lock()


def windows_missing():
    """On Windows, why an unattended run cannot start here (no claude.exe, no Git for Windows), else None."""
    if not portable.IS_WINDOWS:
        return None
    reason = portable.native_claude()[1]
    if reason:
        return reason
    if portable.bash() == "bash":
        return "Git for Windows was not found; unattended runs need its bash: install Git for Windows"
    return None


class Runs:
    """The supervisor's children. `call(org, method, path, body)` calls DevStride with that
    organization's machine credential (raises connection.Problem); `say(line)` writes the log."""

    def __init__(self, environ, call, say, launcher=LAUNCHER):
        self.environ, self.call, self.say, self.launcher = environ, call, say, launcher
        self.lock = threading.RLock()
        self.children = {}
        self.updating = False
        self.sent = {}
        self.report_at = {}
        self.next_retry = self.next_report = 0.0
        self.next_tidy = time.time() + TIDY_EVERY

    # ── DevStride ───────────────────────────────────────────────────────────────────────────────
    def command_path(self, org, machine, command, suffix):
        return "/v1/organizations/%s/agent-machines/%s/commands/%s/%s" % (
            urllib.parse.quote(org, safe=""), urllib.parse.quote(machine, safe=""),
            urllib.parse.quote(command, safe=""), suffix)

    def post_result(self, owed):
        """Post one result; True when DevStride took it, or it says the command already ended."""
        body = {"status": owed["status"], "code": owed["code"]}
        if owed.get("sessionId"):
            body["sessionId"] = owed["sessionId"]
        try:
            self.call(owed["organizationId"], "POST",
                      self.command_path(owed["organizationId"], owed["machineId"], owed["commandId"], "result"), body)
        except connection.Problem as error:
            if getattr(error, "code", None) == 409:
                return True  # it ended another way (expired, settled): nothing more to send
            self.say("run %s: the result %s %s was not taken (%s); it is sent again"
                     % (owed["commandId"], owed["status"], owed["code"], getattr(error, "text", type(error).__name__)))
            return False
        self.say("run %s: %s %s" % (owed["commandId"], owed["status"], owed["code"]))
        return True

    def owe(self, record, owed):
        """Post `owed` now; what DevStride did not take stays in the record, sent again later."""
        if not self.post_result(owed):
            record.setdefault("owed", []).append(owed)
        return record

    def acknowledge(self, org, machine, command, sid):
        self.call(org, "POST", self.command_path(org, machine, command, "acknowledge"), {"sessionId": sid})

    # ── a start-run ─────────────────────────────────────────────────────────────────────────────
    def start(self, command, payload, enrollment):
        """(status, code) to settle the command with now, or (DEFERRED, None) once acknowledged and
        its child is started: the child's end settles it."""
        org, machine, ident = command.get("organizationId"), command.get("machineId"), command.get("id")
        item, repository = payload.get("itemNumber"), payload.get("repository")
        if not (isinstance(item, str) and ITEM.match(item) and isinstance(repository, str) and COMMAND.match(ident or "")):
            return FAILED, "launch-failed"
        if self.updating:
            return FAILED, "machine-updating"
        try:
            places = run_places.read(self.environ)
        except connection.UnsafeFile:
            places = {}
        if repository not in places:
            return FAILED, "repository-not-allowed"
        missing = windows_missing()
        if missing:  # before anything is leased or written: the person reads why in the log and the runs check
            self.say("a run of %s could not start: %s" % (item, missing))
            return FAILED, "launch-failed"
        unattended = payload.get("unattended")
        with self.lock:
            # Only this organization's unfinished run of the item is carried on: another
            # organization's run of an item numbered the same is another run, and holds its directory.
            earlier = next((r for r in records(self.environ) if r.get("repository") == repository
                            and r.get("itemNumber") == item and r.get("organizationId") == org and unfinished(r)), None)
            if earlier and (earlier["sessionId"] in self.children or process_alive(earlier)):
                return FAILED, "already-running"
            name = "%s %s" % (item, workflow_name())
            env = self.child_environment(org, ident, unattended)
            if earlier:
                sid, directory, carried = earlier["sessionId"], earlier["directory"], True
                bound = self.connection_of(directory, org, enrollment, env)
                if bound is None:
                    return FAILED, "organization-unconfirmed"
                leased = self.lease(directory, sid, name, item)
                if leased is None:
                    return FAILED, "no-free-checkout"
            else:
                sid, carried = str(uuid.uuid4()), False
                directory, leased, bound = self.pick(places[repository], sid, name, item, org, enrollment, env)
                if directory is None:
                    return FAILED, "organization-unconfirmed" if bound == "unconfirmed" else "no-free-checkout"
            record = dict(earlier or {}, repository=repository, itemNumber=item, sessionId=sid, directory=directory,
                          commandId=ident, organizationId=org, machineId=machine, pid=None, pidStarted=0,
                          state="starting", outcome=None, leased=bool(leased) or bool((earlier or {}).get("leased")),
                          carried=carried, startedAt=time.time(), endedAt=None,
                          launches=int((earlier or {}).get("launches") or 0) + 1)
            save_record(record, self.environ)
            try:
                self.acknowledge(org, machine, ident, sid)
            except connection.Problem as error:
                self.say("run %s: the acknowledgement failed (%s); nothing started"
                         % (ident, getattr(error, "text", type(error).__name__)))
                self.undo(record, earlier, leased, carried)
                return FAILED, "launch-failed"
            log = os.path.join(folder(self.environ), "%s.%d.log" % (sid, record["launches"]))
            try:
                process = self.spawn(item, directory, sid, carried, env, log, record["leased"], bound)
            except OSError as error:
                self.say("run %s: the launcher could not start (%s)" % (ident, type(error).__name__))
                self.undo(record, earlier, leased, carried)
                return FAILED, "launch-failed"
            record.update(pid=process.pid, pidStarted=portable.started(process.pid), state="running")
            save_record(record, self.environ)
            self.children[sid] = Child(process, record, log)
            self.say("run %s: started %s in %s" % (ident, item, os.path.basename(directory)))
            return DEFERRED, None

    def undo(self, record, earlier, leased, carried):
        if carried and earlier:
            save_record(earlier, self.environ)
        else:
            drop_record(record["sessionId"], self.environ)
            if leased:
                self.checkin(record["directory"], record["sessionId"], record.get("itemNumber"))

    def held(self, path, item, org):
        """Whether a live child, or an unfinished run of another item or of another organization,
        holds `path`."""
        if any(child.process.poll() is None and load_record(sid, self.environ) and
               load_record(sid, self.environ).get("directory") == path for sid, child in self.children.items()):
            return True
        return any(r.get("directory") == path and unfinished(r)
                   and (r.get("itemNumber") != item or r.get("organizationId") != org)
                   for r in records(self.environ))

    def pick(self, paths, sid, name, item, org, enrollment, env):
        """(directory, leased, bound) for a new run: a directory whose DevStride connection can only
        be bound to `org`, checked before it is leased; else (None, False, "unconfirmed") when every
        free directory failed that, or (None, False, None) when none was free."""
        unconfirmed = False
        for path in paths:
            if not os.path.isdir(path) or self.held(path, item, org):
                continue
            bound = self.connection_of(path, org, enrollment, env)
            if bound is None:
                unconfirmed = True
                continue
            leased = self.lease(path, sid, name, item)
            if leased is not None:
                return path, leased, bound
        return None, False, "unconfirmed" if unconfirmed else None

    def lease(self, path, sid, name, item):
        """True when the repository's pool.checkout leased `path` to the session, False when there is
        no pool (the supervisor's own one-run-per-directory rule is the whole rule), None when refused."""
        checkout, _ = pool_commands(path)
        if not checkout:
            return False
        line = checkout.replace("<member>", shlex.quote(os.path.basename(path))).replace("<purpose>", shlex.quote(item))
        env = dict(self.environ, CLAUDE_CODE_SESSION_ID=sid, DEVSTRIDE_SESSION=name)
        try:
            done = subprocess.run(portable.shell(line), cwd=path, env=env, capture_output=True, text=True,
                                  encoding="utf-8", errors="replace", timeout=120)
        except (OSError, subprocess.TimeoutExpired) as error:
            self.say("run: the pool would not lease %s (%s)" % (os.path.basename(path), type(error).__name__))
            return None
        if done.returncode == 0:
            return True
        first = (done.stdout or done.stderr or "").strip().splitlines()
        self.say("run: the pool would not lease %s (exit %d): %s"
                 % (os.path.basename(path), done.returncode, (first[0] if first else "no output")[:200]))
        return None

    def checkin(self, path, sid, item):
        """Hand `path` back to its pool as the session it was leased to (a pool may refuse anyone else).
        True when it is back, or there is nothing to hand back; False when the pool would not take it."""
        if not path:
            return True
        _, checkin = pool_commands(path)
        if not checkin:
            return True
        line = checkin.replace("<member>", shlex.quote(os.path.basename(path)))
        env = dict(self.environ, CLAUDE_CODE_SESSION_ID=sid, DEVSTRIDE_SESSION="%s %s" % (item, workflow_name()))
        try:
            done = subprocess.run(portable.shell(line), cwd=path, env=env, capture_output=True, text=True,
                                  encoding="utf-8", errors="replace", timeout=120)
        except (OSError, subprocess.TimeoutExpired):
            self.say("run: %s could not be handed back to its pool" % os.path.basename(path))
            return False
        if done.returncode != 0:
            first = (done.stdout or done.stderr or "").strip().splitlines()
            self.say("run: the pool would not take %s back (exit %d): %s"
                     % (os.path.basename(path), done.returncode, (first[0] if first else "no output")[:200]))
            return False
        return True

    def child_environment(self, org, command, unattended=None):
        env = dict(self.environ, DEVSTRIDE_COMMAND_ID=command, DEVSTRIDE_SUPERVISED_ORG_ID=org)
        env.pop("ANTHROPIC_API_KEY", None)
        env.pop(RUN_UNATTENDED, None)
        if isinstance(unattended, dict):
            # The organization's limits for the run, as the signed command carried them: the launcher
            # checks them as it checks a block it fetched, and uses them when it cannot fetch one.
            env[RUN_UNATTENDED] = json.dumps(unattended, separators=(",", ":"))
        try:
            key = run_places.api_key(self.environ)
        except connection.UnsafeFile as error:
            self.say("run: the unattended API key file is refused (%s); the run signs in as this machine does"
                     % error.reason)
            key = None
        if key:
            env["ANTHROPIC_API_KEY"] = key
        return env

    def connection_of(self, directory, org, enrollment, env):
        """Which DevStride connection binds a child in `directory` to `org` alone: "key" (the
        directory's own connection holds a key for `org`), "sign-in" (it holds none, so the child
        has only the plugin's own signed-in connection: bound when this machine holds one enrollment
        and its owner belongs to no other organization), or None when neither is certain."""
        try:
            values = connection.credentials(env, connection.config_file(env),
                                            connection.project_places(directory, directory))
        except connection.Missing as missing:
            if getattr(missing, "unsafe", None) or enrollment.get("ownerHasOtherOrganizations") is not False:
                return None
            return "sign-in" if self.sole_enrollment() else None
        except connection.Problem:
            return None
        return "key" if values.get("DEVSTRIDE_ORG_ID") == org else None

    def sole_enrollment(self):
        """Whether this machine account holds exactly one enrollment. With two, enrolled by two
        people, each says its owner belongs to no other organization, and nothing here can tell whose
        sign-in a child without a key would use."""
        try:
            return len(store.read_all(self.environ)) == 1
        except (connection.Problem, OSError):
            return False

    def organization_confirmed(self, directory, org, enrollment, env):
        """Whether the DevStride connection the child will have in `directory` can only be bound to `org`."""
        return self.connection_of(directory, org, enrollment, env) is not None

    def spawn(self, item, directory, sid, carried, env, log, leased=False, bound=None):
        # `bound`: the one DevStride connection that tied the run to its organization ("key" or
        # "sign-in"). The child gets that connection alone: the other could reach another organization.
        argv = [sys.executable, "-B", self.launcher, "run", "--workflow", WORKFLOW, "--item", item, "--cwd", directory,
                "--session-id", sid, "--control-stdin", "--route-prompts"] + (["--resume-session", sid] if carried else []) + (
                    ["--leased"] if leased else []) + (["--%s-connection-only" % bound] if bound else [])
        fd = os.open(log, os.O_WRONLY | os.O_CREAT | os.O_APPEND | portable.flags("O_NOFOLLOW"), 0o600)
        try:
            # Out of the supervisor's job where Windows allows it, so a run outlives the supervisor and its
            # scheduled task, as on Linux (KillMode=process); a job that refuses it: started inside.
            try:
                return subprocess.Popen(argv, cwd=directory, env=env, stdin=subprocess.PIPE, stdout=fd, stderr=fd,
                                        close_fds=True, **portable.group(breakaway=True))
            except OSError:
                if not portable.IS_WINDOWS:
                    raise
                return subprocess.Popen(argv, cwd=directory, env=env, stdin=subprocess.PIPE, stdout=fd, stderr=fd,
                                        close_fds=True, **portable.group())
        finally:
            os.close(fd)

    # ── stop ────────────────────────────────────────────────────────────────────────────────────
    def is_child(self, sid, org=None):
        """Whether `sid` is a live child, of `org` when one is named."""
        with self.lock:
            child = self.children.get(sid)
            return bool(child) and child.process.poll() is None and (org is None or child.org == org)

    def owner_of(self, sid):
        """The organization a run of `sid` belongs to (its child's, else its run record's), or None
        when no run of this supervisor is that session. A command from any other organization is
        never carried out for it: not a stop, a message or an answer."""
        with self.lock:
            child = self.children.get(sid)
            if child:
                return child.org
        if not isinstance(sid, str) or not SESSION.match(sid):
            return None
        return (load_record(sid, self.environ) or {}).get("organizationId")

    def stop(self, command, payload):
        """A stop-session for one of this supervisor's children, its stop record already written:
        acknowledged now, the launcher signalled, settled when the child is gone."""
        sid = payload.get("sessionId")
        with self.lock:
            child = self.children.get(sid)
            if not child or child.org != command.get("organizationId"):
                return None
            try:
                self.call(command["organizationId"], "POST", self.command_path(
                    command["organizationId"], command["machineId"], command["id"], "acknowledge"), {"sessionId": sid})
            except connection.Problem:
                pass  # the stop still ends the child; its settle is what DevStride waits for
            child.stop = {"commandId": command["id"], "organizationId": command["organizationId"],
                          "machineId": command["machineId"], "stopId": payload.get("stopId"), "command": command}
            self.terminate(child)
            return DEFERRED, None

    def control(self, sid, line, wait=None):
        """Hand one control (a dict with an "id") to a child's launcher on its input, and wait up to
        `wait` seconds for the launcher's answer naming that id in its log: the answer, or None when
        the child is gone or did not answer. The line is never written anywhere else."""
        with self.lock:
            child = self.children.get(sid)
            if not child or child.process.poll() is not None:
                return None
            try:
                offset = os.path.getsize(child.log)
            except OSError:
                offset = 0
            if not self.write_control(child, line):
                return None
        deadline = time.monotonic() + (CONTROL_WAIT if wait is None else wait)
        while True:
            answer = answer_in(child.log, offset, line.get("id"))
            if answer is not None or child.process.poll() is not None or time.monotonic() >= deadline:
                return answer if answer is not None else answer_in(child.log, offset, line.get("id"))
            time.sleep(0.2)

    def terminate(self, child):
        if child.terminated_at is None:
            child.terminated_at = time.time()
            if portable.IS_WINDOWS:
                # Windows has no signal a program can handle: closing its input makes the launcher end its
                # session as a terminate signal would and write its own ending; kill follows after STOP_GRACE.
                try:
                    child.process.stdin.close()
                except (OSError, ValueError, AttributeError):
                    pass
            else:
                portable.terminate(child.process.pid)

    def kill(self, child):
        portable.kill_tree(child.process)
        if child.session_pid and portable.started(child.session_pid) in (0, child.session_started):
            try:
                import signal
                os.killpg(child.session_pid, signal.SIGKILL)
            except (OSError, AttributeError):
                pass

    # ── every pass ──────────────────────────────────────────────────────────────────────────────
    def read(self, child):
        """What the launcher says of its permission requests, and the session's own process, once the
        launch's result names it: what a stop that is ignored kills."""
        self.read_log(child)
        if child.session_pid:
            return
        result = result_of(child.sid, child.process.pid, self.environ) or {}
        if isinstance(result.get("sessionPid"), int) and not isinstance(result["sessionPid"], bool):
            child.session_pid = result["sessionPid"]
            child.session_started = portable.started(child.session_pid)

    def read_log(self, child, ended=False):
        """The launcher's new lines in its log, for its permission requests (the rest of its ending is
        in its result). `ended`: the child has exited, so a last line with no line break is read too."""
        try:
            with open(child.log, encoding="utf-8", errors="replace") as handle:
                handle.seek(child.offset)
                chunk = handle.read()
                child.offset = handle.tell()
        except OSError:
            chunk = ""
        lines = (child.buffer + chunk).split("\n")
        child.buffer = "" if ended else lines.pop()
        for line in lines:
            self.see_permission(child, line)

    # ── a child's permission requests ───────────────────────────────────────────────────────────
    def see_permission(self, child, line):
        """One line of a child's log: what its launcher says of a permission request."""
        if '"permission-' not in line:
            return
        try:
            event = json.loads(line)
        except ValueError:
            return
        ident = event.get("requestId") if isinstance(event, dict) else None
        if not isinstance(ident, str) or not permission_requests.REQUEST.match(ident):
            return
        kind = event.get("event")
        if kind == "permission-request" and ident not in child.requests and ident not in child.answers:
            child.requests[ident] = {"tool": event.get("tool"), "summary": event.get("summary"),
                                     "whole": event.get("summaryComplete") is True,
                                     "label": event.get("ruleLabel"), "filed": False, "next": 0.0}
        elif kind == "permission-answered":
            child.requests.pop(ident, None)
            child.answers[ident] = APPLIED
        elif kind == "permission-not-waiting":
            child.answers.setdefault(ident, NOT_WAITING)
        elif kind == "permission-withdrawn":
            # Its turn was interrupted from DevStride: closed as nothing answered, as for a session that ended.
            if child.requests.pop(ident, {}).get("filed"):
                child.closing.append((ident, "session-ended"))
            child.answers[ident] = NOT_WAITING
        elif kind == "permission-timed-out":
            if child.requests.pop(ident, {}).get("filed"):
                child.closing.append((ident, "timed-out"))
            child.answers[ident] = NOT_WAITING

    def write_control(self, child, control):
        """One line on the launcher's input; False when it is closed."""
        try:
            with child.writing:
                child.process.stdin.write((json.dumps(control) + "\n").encode("utf-8"))
                child.process.stdin.flush()
            return True
        except (OSError, ValueError, AttributeError):
            return False

    def file_requests(self, child, now):
        """File what the child's launcher holds and DevStride has not taken; close what it timed out."""
        call = lambda method, path, body: self.call(child.org, method, path, body)  # noqa: E731
        for ident, request in list(child.requests.items()):
            if request["filed"] or now < request["next"]:
                continue
            outcome, _ = permission_requests.file_request(
                call, child.org, child.machine, ident, child.sid, "supervised", request["tool"],
                request["summary"] if isinstance(request["summary"], str) else None, request["whole"],
                request["label"] if isinstance(request["label"], str) else None)
            if outcome == "filed":
                request["filed"] = True
            elif outcome == "off":
                # Machine commands are off there: nobody could answer, so the step ends as a refusal does.
                del child.requests[ident]
                self.write_control(child, {"control": "permission-answer", "requestId": ident, "answer": "refuse"})
                self.say("run %s: DevStride takes no permission requests there; the call is refused" % child.command)
            else:
                request["next"] = now + FILE_RETRY
        self.close_requests(child)

    def close_requests(self, child, ended=False):
        """Close what the launcher timed out and, once the child has `ended`, what it still had open."""
        call = lambda method, path, body: self.call(child.org, method, path, body)  # noqa: E731
        closing, child.closing = child.closing, []
        if ended:
            closing += [(ident, "session-ended") for ident, request in child.requests.items() if request["filed"]]
            child.requests = {}
        for ident, reason in closing:
            if not permission_requests.close_request(call, child.org, child.machine, ident, reason) and not ended:
                child.closing.append((ident, reason))  # tried again on the next pass, and once more at its end

    def answer(self, sid, request, answer, wait=None, org=None):
        """A person's answer for a request one of the children holds: (status, code) once its launcher
        said what became of it, or None when `sid` is not a live child. An answer from another
        organization than the child's is not waiting. The lock is not held while waiting: every pass
        reads the launcher's line."""
        with self.lock:
            child = self.children.get(sid)
            if not child or child.process.poll() is not None:
                return None
            if org is not None and child.org != org:
                return FAILED, NOT_WAITING
            if child.answers.get(request) == APPLIED:
                return DONE, APPLIED  # the same answer, handed out again
            child.answers.pop(request, None)
            if not self.write_control(child, {"control": "permission-answer", "requestId": request, "answer": answer}):
                return FAILED, NOT_WAITING
        deadline = time.monotonic() + (APPLY_WAIT if wait is None else wait)
        while time.monotonic() < deadline:
            with self.lock:
                said = child.answers.get(request)
                gone = self.children.get(sid) is not child
            if said or gone:
                return (DONE, APPLIED) if said == APPLIED else (FAILED, NOT_WAITING)
            time.sleep(0.1)
        return FAILED, NOT_WAITING

    def tick(self, now=None):
        now = time.time() if now is None else now
        with self.lock:
            for sid, child in list(self.children.items()):
                self.read(child)
                if child.process.poll() is None:
                    self.file_requests(child, now)
                    seen = store.session_org(sid, self.environ)
                    if seen and seen.get("organizationId") != child.org and not child.wrong_org:
                        child.wrong_org = True
                        self.say("run %s: its session's own connection named another organization; ending it"
                                 % child.command)
                        self.terminate(child)
                    if child.terminated_at and now - child.terminated_at > STOP_GRACE:
                        self.kill(child)
                    continue
                # It ended: read again, for a permission line written after the read above.
                self.read_log(child, ended=True)
                self.finish(child)
                del self.children[sid]
            if now >= self.next_retry:
                self.next_retry = now + RETRY_EVERY
                self.retry()
            if now >= self.next_tidy:
                self.next_tidy = now + TIDY_EVERY
                tidy_logs(self.environ, now)

    def finish(self, child):
        """Settle a child that has ended, and what its stop is waiting for."""
        # The record as the child started, should its file be gone (a cache someone cleared).
        record = load_record(child.sid, self.environ) or dict(child.record)
        record.update(state="ended", endedAt=time.time(), pid=None)
        # The launch's own result: how it ended, or still `running` when its process died first.
        result = result_of(child.sid, child.process.pid, self.environ) or {}
        ended = result if result.get("state") == "ended" else None
        owed = {"commandId": child.command, "organizationId": child.org, "machineId": child.machine,
                "sessionId": child.sid}
        keep = True
        if child.stop:
            if not ended:
                self.hand_back(record)  # the stop is on record: this records nothing
            record["outcome"] = "stopped"
            owed.update(status=DONE, code="stopped")
        elif not result.get("launched"):
            code = ("resume-failed" if (ended or {}).get("resumeFailed") else "organization-unconfirmed"
                    if (ended or {}).get("organizationUnconfirmed") else "launch-failed")
            owed.update(status=FAILED, code=code)
            if code == "resume-failed" or not child.carried:
                keep = False
                # Nothing carries this run on, so a checkout leased for it (now, or when it first
                # started) goes back to its pool; one the pool would not take keeps the record.
                if record.get("leased") and not self.checkin(record.get("directory"), child.sid,
                                                              record.get("itemNumber")):
                    keep = True
                    record.update(released=True, handBack=False, leaseHeld=True)  # as a refused runs remove leaves it
            elif code == "organization-unconfirmed" and record.get("leased"):
                # A carried-on run refused before its session took any work: the record stays to carry
                # it on later, but its checkout goes back to the pool meanwhile, so it holds none.
                if self.checkin(record.get("directory"), child.sid, record.get("itemNumber")):
                    record["leased"] = False
            refusal = refusal_line(child.log) or (ended or {}).get("reason")
            self.say("run %s: the launcher ended before its run started%s"
                     % (child.command, (": " + refusal[:200]) if refusal else ""))
        elif child.wrong_org:
            if not ended:
                self.hand_back(record)
            record["outcome"] = (ended or {}).get("outcome")
            owed.update(status=FAILED, code="organization-unconfirmed")
        elif ended:
            outcome = ended.get("outcome")
            outcome = outcome if outcome in ENDINGS else "failed"
            record["outcome"] = outcome
            owed.update(status=DONE, code=outcome)
            keep = outcome != "finished"
        else:
            self.hand_back(record)
            owed.update(status=FAILED, code="child-exited")
        if not self.post_result(owed):
            record.setdefault("owed", []).append(owed)
        if child.stop:
            self.settle_stop(child, record)
        self.close_requests(child, ended=True)
        if keep or record.get("owed"):
            record["finished"] = not keep or bool(record.get("leaseHeld"))
            save_record(record, self.environ)
        else:
            drop_record(child.sid, self.environ)
        try:
            child.process.stdin.close()
        except (OSError, AttributeError):
            pass

    def settle_stop(self, child, record):
        stop = child.stop
        owed = {"commandId": stop["commandId"], "organizationId": stop["organizationId"],
                "machineId": stop["machineId"], "status": DONE, "code": "kept"}
        if not self.post_result(owed):
            record.setdefault("owed", []).append(owed)
        if isinstance(stop.get("stopId"), str):
            try:
                self.call(stop["organizationId"], "POST", "/v1/organizations/%s/claims/presence/stop"
                          % urllib.parse.quote(stop["organizationId"], safe=""),
                          {"sessionId": child.sid, "acknowledged": stop["stopId"]})
            except connection.Problem:
                pass  # the settle already told DevStride; this is the same news by the session's own route
        try:
            import commands
            commands.after_settled(stop["command"], (DONE, "kept"), self.environ)
        except Exception:
            pass

    def hand_back(self, record):
        """The launcher's own `settle`: the step handed back unless a person's stop is on record."""
        if not (record.get("itemNumber") and record.get("directory") and os.path.isdir(record["directory"])):
            return
        argv = [sys.executable, "-B", self.launcher, "settle", "--session-id", record["sessionId"],
                "--item", record["itemNumber"], "--cwd", record["directory"]]
        try:
            subprocess.run(argv, cwd=record["directory"], env=self.child_environment(
                record["organizationId"], record["commandId"]), capture_output=True, timeout=300)
        except (OSError, subprocess.TimeoutExpired):
            self.say("run %s: its step could not be handed back" % record.get("commandId"))

    def retry(self):
        """Send the results DevStride did not take, and hand back the checkouts of runs a person's
        `runs remove` forgot (as each run's own session, so a pool that answers only its holder takes
        it; a refusal is logged once). A result owed to an organization this machine has left is
        dropped, once logged: nothing there would take it, ever."""
        try:
            enrolled = {one["organizationId"] for one in store.read_all(self.environ, strict=True)}
        except (connection.Problem, OSError):
            enrolled = None  # unreadable: nothing is dropped on a guess
        for record in records(self.environ):
            owed = record.get("owed") or []
            left = [one for one in owed if enrolled is not None and one.get("organizationId") not in enrolled]
            for one in left:
                self.say("run %s: its result %s %s is dropped: this machine is no longer enrolled in that "
                         "organization" % (one.get("commandId"), one.get("status"), one.get("code")))
            owed = [one for one in owed if one not in left]
            hand_back = bool(record.get("handBack"))
            if not owed and not hand_back and not left:
                continue
            back = hand_back and self.checkin(record.get("directory"), record["sessionId"], record.get("itemNumber"))
            if hand_back and not back:
                self.say("run: %s stays leased to the forgotten run of %s; tidy it, then runs remove and runs allow "
                         "it again" % (os.path.basename(record.get("directory") or "?"), record.get("itemNumber")))
            remaining = [one for one in owed if not self.post_result(one)]
            # Read it again: a person's runs remove, in another process, may have changed it meanwhile.
            fresh = load_record(record["sessionId"], self.environ) or record
            fresh["owed"] = remaining
            if back:
                fresh.update(handBack=False, leased=False, leaseHeld=False)
            elif hand_back:
                fresh.update(handBack=False, leaseHeld=True)  # tried once; the person's next runs remove tries again
            if (not remaining and fresh.get("finished") and not fresh.get("handBack")
                    and not fresh.get("leaseHeld")):
                drop_record(record["sessionId"], self.environ)
            else:
                save_record(fresh, self.environ)

    # ── the supervisor's start, and what DevStride says is open ─────────────────────────────────
    def recover(self, wait=RECOVER_WAIT):
        """Settle every run a supervisor that is gone left starting or running."""
        tidy_logs(self.environ)
        for record in records(self.environ):
            if record.get("state") not in ("starting", "running"):
                continue
            deadline = time.time() + wait
            while process_alive(record) and time.time() < deadline:
                time.sleep(0.5)
            ended = result_of(record["sessionId"], record.get("pid"), self.environ) or {}
            ended = ended if ended.get("state") == "ended" else None
            if not ended:
                self.hand_back(record)
            record.update(state="ended", endedAt=time.time(), pid=None,
                          outcome=(ended or {}).get("outcome") if (ended or {}).get("outcome") in ENDINGS else None)
            owed = {"commandId": record["commandId"], "organizationId": record["organizationId"],
                    "machineId": record["machineId"], "sessionId": record["sessionId"], "status": FAILED,
                    "code": "supervisor-restarted"}
            if not self.post_result(owed):
                record.setdefault("owed", []).append(owed)
            save_record(record, self.environ)

    def settle_open(self, org, machine, open_runs):
        """Fail every acknowledged run DevStride names that this machine holds nothing for."""
        if not isinstance(open_runs, list):
            return
        with self.lock:
            live = {child.command for child in self.children.values()}
            owed = {one.get("commandId") for record in records(self.environ) for one in record.get("owed") or []}
            for run in open_runs:
                ident = run.get("id") if isinstance(run, dict) else None
                if not isinstance(ident, str) or not COMMAND.match(ident) or ident in live or ident in owed:
                    continue
                self.post_result({"commandId": ident, "organizationId": org, "machineId": machine,
                                  "status": FAILED, "code": "supervisor-restarted"})

    def busy(self):
        with self.lock:
            return any(child.process.poll() is None for child in self.children.values())

    def runnable(self, org, enrollment):
        """The repository names `org` is told: each with a listed directory whose DevStride connection can
        only be bound to `org` (the check a start makes). A repository another organization's runs use,
        or one a run from `org` would be refused, never leaves for `org`."""
        try:
            places = run_places.read(self.environ)
        except connection.UnsafeFile:
            return []
        env = dict(self.environ, DEVSTRIDE_SUPERVISED_ORG_ID=org)
        return sorted(name for name, paths in places.items()
                      if any(os.path.isdir(path) and self.organization_confirmed(path, org, enrollment, env)
                             for path in paths))

    def report(self, org, machine, enrollment=None, now=None):
        """Send `org` the repository names it may start runs of (runnable) when they changed since the
        last send to that machine record (and once at the start: a machine enrolled again is a new record)."""
        names = self.runnable(org, enrollment or {})
        now = time.time() if now is None else now
        target = (org, machine)
        if self.sent.get(target) == names or now < self.report_at.get(target, 0):
            return
        try:
            self.call(org, "PUT", "/v1/organizations/%s/agent-machines/%s/repositories" % (
                urllib.parse.quote(org, safe=""), urllib.parse.quote(machine, safe="")), {"repositories": names})
        except connection.Problem as error:
            self.report_at[target] = now + REPORT_RETRY
            self.say("the repositories this machine may run were not sent (%s); sent again in a minute"
                     % getattr(error, "text", type(error).__name__))
            return
        self.sent[target] = names
