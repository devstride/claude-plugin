#!/usr/bin/env python3
"""skills/machine/scripts/machine.py — enroll this computer in a DevStride organization, say where it
is enrolled, and remove it: python3 and the standard library only.

A person types /devstride:machine enroll. The presence hook (hooks/presence.py) sees that typed line,
and in a session a person is at it calls `begin_enrollment` here: the machine's id is made if it has
none, a 32-byte secret is made and kept in the owner-only pending file (reporter_credential.py), and
the link the person approves in their browser is built from the secret's SHA-256. The hook then
starts `enroll --wait` as a detached process and shows the person the link and its check code. The
waiting process opens the browser, asks DevStride every 5 seconds for at most 10 minutes whether the
enrollment was approved (the public collect route, which answers only to the secret), and on
approval keeps the credential and leaves the line the next hook event shows. Nothing secret is ever
printed, logged, put on a command line or in an environment variable, or given to the agent: the
secret goes only into the pending and credential files and to the DevStride API host.

  enroll --wait    the detached waiting process (the hook starts it; nothing to run by hand). Once
                   approved, it also installs the supervisor (supervisor install,
                   below) where none is or the plugin's own is not running, and leaves one line for both.
  enroll           from a terminal (stdin and stdout a terminal) only, what the hook does: start an
                   enrollment and print its line. Anywhere else it refuses: in Claude Code the typed
                   /devstride:machine enroll starts it.
  status [--check] no network: MACHINE: <name>, then ENROLLED: <slug> (owner <username>) per
                   organization, or NOT ENROLLED, and WAITING: <link> (code <code>, <n> minute(s) left)
                   for an enrollment still waiting. --check also asks DevStride once per enrollment
                   whether it still knows the machine (GET …/agent-machines/self) and refreshes what it
                   stored. Never a key or a secret.
  unenroll [--organization <slug>] [--notify]
                   remove this machine's record (DELETE …/agent-machines/<id>, with its own key) and its
                   credential. With more than one enrollment the slug is needed. --notify (the hook's)
                   also leaves the line for the next hook event.
  refresh          the keeper's once-a-day GET …/self per enrollment, quietly.
  health           no network: MACHINE HEALTH: <word> (machine_health.py: ok, not-enrolled, other-owner,
                   waiting, no-supervisor, supervisor-stopped or not-connected), then SAYS: the reminder's
                   words and FIX: the command to type, for doctor and setup. Enrolled in more than one
                   organization, it also prints ENROLLED: <slug> (owner <username>) for each.
  supervisor install [--dry-run [--platform darwin|linux|windows]] [--notify]
                   keep this machine connected to DevStride with no session open (supervisor.py): copy
                   supervisor-launcher.py and write supervisor.json (this copy and this Python) in the
                   configuration folder, write a per-user LaunchAgent
                   (~/Library/LaunchAgents/com.devstride.plugin.supervisor.plist) on macOS or a systemd
                   user unit (${XDG_CONFIG_HOME:-~/.config}/systemd/user/devstride-plugin-supervisor.service)
                   on Linux, load it, wait up to 15 seconds for the supervisor's status file and say in
                   one line how the machine is connected. Safe to run again: it rewrites and reloads.
                   On Linux it prints `loginctl enable-linger <user>` and never runs it. On Windows,
                   with no administrator rights: the task definition
                   (%APPDATA%\\devstride-plugin\\devstride-plugin-supervisor.task.xml) registered as the
                   scheduled task DevStridePluginSupervisor-<user> (started at the person's sign-in, with
                   their own rights), else, where Windows refuses a task, a start-at-sign-in entry
                   (HKCU\\...\\Run, DevStridePluginSupervisor) and a start now (from a terminal run as
                   administrator, no start: it waits for the next sign-in), else one line saying it
                   could not be set up and a declined marker; every Windows outcome exits 0. --dry-run
                   prints every file it would write and every command it would run and changes nothing
                   (--platform picks the system it prints for). --notify (the hook's) also leaves the line for the next hook event.
  supervisor remove [--notify]
                   unload and delete the service file and the launcher, each only while it still carries
                   its managed marker, and the supervisor's install record and status file.
  supervisor status
                   no network: the supervisor's status file in plain lines (SUPERVISOR:, then CONNECTION:
                   per enrollment).

Exit 0 on success, 1 when DevStride could not be asked, 2 for a refusal (one line, never a value).
The link: <app host>/oauth/enroll-machine?fingerprint&uid&name&platform&version, the app host made
from the API host by devstride_connection.app_base. DEVSTRIDE_ENROLL_POLL (seconds between asks)
exists for the tests only.
"""
import os
import re
import subprocess
import sys
import time
import urllib.parse

sys.dont_write_bytecode = True  # never leave compiled files in the installed plugin
SCRIPT = os.path.realpath(__file__)
PLUGIN_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(SCRIPT))))
sys.path.insert(0, os.path.join(PLUGIN_ROOT, "skills/build-item/scripts"))
import devstride_connection as connection  # noqa: E402  the one way the plugin calls DevStride
import portable  # noqa: E402  the calls that differ on Windows
import machine_health  # noqa: E402  whether this machine is enrolled and its supervisor connected, from its files
import reporter_credential as store  # noqa: E402  the machine's own files

COLLECT = "/v1/agent-machines/enrollments/collect"
ENROLL_PAGE = "/oauth/enroll-machine"
REMOVE_HINT = "Remove it any time on Agents → Fleet, or with /devstride:machine unenroll."
try:
    POLL = max(0.05, float(os.environ.get("DEVSTRIDE_ENROLL_POLL") or 5))  # tests shorten it
except ValueError:
    POLL = 5.0


def platform():
    if sys.platform.startswith("win"):
        return "windows"
    if sys.platform == "darwin":
        return "darwin"
    return "linux" if sys.platform.startswith("linux") else sys.platform[:32]


def plugin_version():
    try:
        import json
        with open(os.path.join(PLUGIN_ROOT, ".claude-plugin", "plugin.json"), encoding="utf-8") as handle:
            version = json.load(handle).get("version")
        return version if isinstance(version, str) and 0 < len(version) <= 32 else ""
    except Exception:
        return ""


def link(digest, uid, name, environ):
    """The approval page's address for this enrollment: only the secret's SHA-256 is in it."""
    base = connection.api_base(environ)["base"]
    query = urllib.parse.urlencode([("fingerprint", digest), ("uid", uid), ("name", name), ("platform", platform()),
                                    ("version", plugin_version())])
    return connection.app_base(base, environ) + ENROLL_PAGE + "?" + query


def minutes_left(started):
    return max(1, int((store.ENROLL_SECONDS - (time.time() - started)) // 60) + 1)


def enroll_line(digest, uid, name, environ):
    return ("DevStride: to enroll this machine (%s), open %s and approve it in your browser within 10 minutes. "
            "Check code %s: the page shows the same one." % (name, link(digest, uid, name, environ), store.check_code(digest)))


def spawn(*args):
    portable.spawn_detached([sys.executable, SCRIPT] + list(args), stdin=subprocess.DEVNULL,
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, close_fds=True)


def begin_enrollment(environ=None):
    """Start an enrollment and its waiting process; the one line for the person. Raises store.Refused,
    connection.Problem or OSError (the caller says the enrollment could not start)."""
    environ = os.environ if environ is None else environ
    connection.api_base(environ)  # a bad address refuses before any file is written
    store.remove(enroll_declined_path(environ))  # enrolling again: a typed setup or doctor may look after it once more
    started = store.start_pending(environ)
    line = enroll_line(started["fingerprint"], started["machineUid"], started["machine"], environ)
    spawn("enroll", "--wait")
    return line


def begin_unenroll(slug=None, environ=None):
    """Start removing this machine from one organization; the one line for the person. With more
    than one enrollment and no slug, nothing starts and the line says how to choose."""
    environ = os.environ if environ is None else environ
    enrollments = store.read_all(environ)
    chosen, refusal = choose(enrollments, slug)
    if refusal:
        return refusal
    spawn("unenroll", "--organization", chosen["organizationSlug"], "--notify")
    return "DevStride: removing this machine from %s. Type /devstride:machine status to see it is done." % chosen["organizationSlug"]


def choose(enrollments, slug):
    """(the enrollment to remove, None) or (None, the line that says why none can be)."""
    if slug:
        for enrollment in enrollments:
            if enrollment["organizationSlug"] == slug:
                return enrollment, None
        return None, "DevStride: this machine is not enrolled in %s." % slug
    if not enrollments:
        return None, "DevStride: this machine is not enrolled in any organization."
    if len(enrollments) > 1:
        return None, ("DevStride: this machine is enrolled in %s. Type /devstride:machine unenroll --organization <slug> "
                      "to choose one." % ", ".join(e["organizationSlug"] for e in enrollments))
    return enrollments[0], None


def creds_for(enrollment, environ):
    target = connection.api_base(environ)
    values = connection.machine_values(enrollment, target["base"])
    values.update(target, source="machine")
    return values


def self_path(enrollment):
    return "/v1/organizations/%s/agent-machines/self" % urllib.parse.quote(enrollment["organizationId"], safe="")


def ask_self(enrollment, environ):
    """GET …/self with the machine's own key, the answer kept in its credential. Returns the answer;
    raises connection.Problem."""
    answer = connection.call_api("GET", self_path(enrollment), creds=creds_for(enrollment, environ), timeout=10)
    if not isinstance(answer, dict) or not isinstance(answer.get("id"), str):
        raise connection.Unavailable("DevStride returned an answer this plugin does not know")
    kept = dict(enrollment, machineId=answer["id"], checkedAt=int(time.time()))
    if isinstance(answer.get("ownerHasOtherOrganizations"), bool):
        kept["ownerHasOtherOrganizations"] = answer["ownerHasOtherOrganizations"]
    if isinstance(answer.get("username"), str) and store.VALUE_RULE.match(answer["username"]):
        kept["username"] = answer["username"]  # a username can change; the owner's sessions name the new one
    store.write(kept, environ)
    return answer


# ── the waiting process ──────────────────────────────────────────────────────────────────────────

def enrolled_values(answer, pending):
    """The credential to keep from an `enrolled` answer and the machine's own secret, or None."""
    got = answer.get("enrolled") if isinstance(answer, dict) else None
    if not isinstance(got, dict):
        return None
    values = {"apiKey": got.get("apiKey"), "secret": pending["secret"], "organizationId": got.get("organizationId"),
              "organizationSlug": got.get("organizationSlug"), "username": got.get("username"),
              "machine": got.get("machineName") or pending["machine"], "machineId": got.get("machineId"),
              "organizationName": got.get("organizationName"), "checkedAt": int(time.time())}
    if isinstance(got.get("ownerHasOtherOrganizations"), bool):
        values["ownerHasOtherOrganizations"] = got["ownerHasOtherOrganizations"]
    found = store.valid(values)
    return values if found and found["machineId"] else None


def wait(environ=None):
    """Open the browser, then ask DevStride until the enrollment is approved, refused or expired, or
    until another enrollment replaces this one. Leaves one line for the next hook event."""
    environ = os.environ if environ is None else environ
    try:
        pending = store.read_pending(environ)
    except connection.Problem:
        return 2
    if not pending:
        return 0
    ident, deadline = pending["id"], pending["startedAt"] + store.ENROLL_SECONDS
    digest = store.fingerprint(pending["secret"])
    if not environ.get(connection.TEST_ENV):  # the tests never open a browser
        try:
            import webbrowser
            webbrowser.open(link(digest, pending["machineUid"], pending["machine"], environ))
        except Exception:
            pass  # the person has the link from the hook's line and from status
    body = {"secret": pending["secret"], "machineUid": pending["machineUid"]}
    while time.time() < deadline:
        try:
            current = store.read_pending(environ)
        except connection.Problem:
            current = None
        if not current or current["id"] != ident:
            return 0  # replaced by a newer enrollment, or ended
        try:
            answer = connection.call_api("POST", COLLECT, body, creds=None, timeout=10, environ=environ)
        except connection.Problem:
            answer = None  # unreachable or busy: ask again
        status = answer.get("status") if isinstance(answer, dict) else None
        if status == "enrolled":
            values = enrolled_values(answer, pending)
            store.end_pending(ident, environ)
            if not values:
                store.leave_notice("DevStride: the enrollment was approved, but DevStride's answer is one this plugin "
                                   "does not know. Update the plugin, then type /devstride:machine enroll again.", environ)
                return 2
            store.write(values, environ)
            store.refusal_cleared(values["organizationId"], environ)  # an old key's refusals are not the new key's
            store.drop_legacy(environ)
            line = "DevStride: this machine is now enrolled in %s as %s, for %s. %s" % (
                organization_words(values), values["machine"], values["username"], REMOVE_HINT)
            store.leave_notice(with_supervisor(line, environ), environ)
            return 0
        elif status == "refused":
            reason = connection.scrub(answer.get("reason") if isinstance(answer.get("reason"), str) else "") or "no reason given"
            store.end_pending(ident, environ)
            store.leave_notice("DevStride: this machine was not enrolled: %s" % reason, environ)
            return 2
        elif status == "expired":
            break
        time.sleep(POLL)
    store.end_pending(ident, environ)
    store.leave_notice("DevStride: the enrollment link expired before it was approved. Type /devstride:machine enroll "
                       "to try again.", environ)
    return 2


def with_supervisor(line, environ):
    """The enrolled line, and the supervisor's install right after it, as ONE notice
    (the notice is one slot: a second writer would replace the first). Installed where there is no
    service file and the person did not remove one, or where the plugin's own is installed but not
    running; never over the person's own service file, and never again where one runs (it finds the
    new enrollment within a minute by itself)."""
    if platform() not in SYSTEMS:
        return line
    if environ.get(connection.TEST_ENV) and not environ.get(TEST_MANAGERS):
        return line  # a test without stand-in service managers never loads a real service
    word = machine_health.state(environ)[0]
    if word == "no-supervisor" and os.path.lexists(declined_path(environ)):
        return line  # the person removed it: their own typed install sets it up again
    if word not in ("no-supervisor", "supervisor-stopped"):
        return line
    try:
        more = supervisor_install(environ=environ)[0]
    except Exception:  # the enrolled line is left whatever the install did
        more = "DevStride: the supervisor could not be set up. Type /devstride:machine supervisor install."
    joined = "%s %s" % (line, more)
    return joined if len(joined) <= 1000 else "%s The supervisor's install ran: type /devstride:machine supervisor status." % line


def organization_words(values):
    name = values.get("organizationName")
    return "%s (%s)" % (name, values["organizationSlug"]) if name and name != values["organizationSlug"] else values["organizationSlug"]


# ── the commands ─────────────────────────────────────────────────────────────────────────────────

def status(check=False, environ=None):
    environ = os.environ if environ is None else environ
    print("MACHINE: %s" % (store.machine(environ) or "unknown"))
    try:
        enrollments = store.read_all(environ)
        pending = store.read_pending(environ)
    except connection.UnsafeFile as error:
        print("MACHINE FILES: cannot be read safely (%s: %s)" % (error.path, error.reason))
        print("Fix: %s" % store.fix_for(error))
        return 2
    for enrollment in enrollments:
        print("ENROLLED: %s (owner %s)" % (enrollment["organizationSlug"], enrollment["username"]))
    if not enrollments:
        print("NOT ENROLLED")
    if pending:
        digest = store.fingerprint(pending["secret"])
        try:
            where = link(digest, pending["machineUid"], pending["machine"], environ)
        except connection.Problem:
            where = "(the DevStride address is not usable)"
        print("WAITING: %s (code %s, %d minute(s) left)" % (where, store.check_code(digest), minutes_left(pending["startedAt"])))
    code = 0
    for enrollment in enrollments if check else ():
        try:
            answer = ask_self(enrollment, environ)
            print("CHECK: %s: DevStride knows this machine (%s)" % (enrollment["organizationSlug"], connection.scrub(answer.get("name") or "")))
        except connection.Refused:
            print("CHECK: %s: DevStride no longer takes this machine's key. Type /devstride:machine enroll to enroll it again."
                  % enrollment["organizationSlug"])
            code = 2
        except connection.Problem:
            print("CHECK: %s: DevStride could not be asked" % enrollment["organizationSlug"])
            code = max(code, 1)
        except (store.Refused, OSError):
            print("CHECK: %s: the answer could not be kept" % enrollment["organizationSlug"])
            code = max(code, 1)
    return code


def unenroll(slug=None, notify=False, environ=None):
    environ = os.environ if environ is None else environ
    line, code = unenroll_line(slug, environ)
    print(line)
    if notify:
        store.leave_notice(line, environ)
    return code


def unenroll_line(slug, environ):
    try:
        enrollments = store.read_all(environ)
    except connection.UnsafeFile as error:
        return "DevStride: this machine's files cannot be read safely (%s). Fix: %s" % (error.reason, store.fix_for(error)), 2
    chosen, refusal = choose(enrollments, slug)
    if refusal:
        return refusal, 2
    refused = False
    try:
        machine_id = chosen["machineId"] or ask_self(chosen, environ)["id"]
        path = "/v1/organizations/%s/agent-machines/%s" % (urllib.parse.quote(chosen["organizationId"], safe=""),
                                                          urllib.parse.quote(machine_id, safe=""))
        connection.call_api("DELETE", path, creds=creds_for(chosen, environ), timeout=10)
    except connection.Refused:
        # removed there already, most often; the gateway also refuses this way through a passing failure
        refused = True
    except connection.Problem:
        return "DevStride: %s could not be reached, so this machine is still enrolled there. Try again." % chosen["organizationSlug"], 1
    store.forget(chosen["organizationId"], environ)
    store.drop_legacy(environ)
    # The person chose this: a typed setup or doctor never enrolls the machine again by itself.
    store.private_folder(store.folder(environ))
    store.write_private(enroll_declined_path(environ), {"unenrolledAt": int(time.time())})
    if refused:
        return ("DevStride: %s no longer accepts this machine's key, so it is removed from this computer. If "
                "Agents \u2192 Fleet still lists it, remove it there." % chosen["organizationSlug"]), 0
    return "DevStride: this machine is no longer enrolled in %s." % chosen["organizationSlug"], 0


def refresh(environ=None):
    """Once a day per enrollment, quietly: what DevStride now says about the machine's owner."""
    environ = os.environ if environ is None else environ
    try:
        enrollments = store.read_all(environ)
    except connection.Problem:
        return 0
    for enrollment in enrollments:
        if not store.refresh_due(enrollment):
            continue
        try:
            ask_self(enrollment, environ)
        except connection.Refused:
            pass  # the reporter sets a refused credential aside
        except (connection.Problem, store.Refused, OSError):
            try:  # unreachable: try again in an hour, not at every check
                store.write(dict(enrollment, checkedAt=int(time.time()) - store.CHECK_EVERY + 3600), environ)
            except (store.Refused, OSError):
                pass
    return 0


def terminal_enroll():
    if not (sys.stdin.isatty() and sys.stdout.isatty()):
        print("Type /devstride:machine enroll in Claude Code: the plugin starts the enrollment itself.", file=sys.stderr)
        return 2
    try:
        print(begin_enrollment())
    except (store.Refused, connection.Problem, OSError) as error:
        print("DevStride: the enrollment could not start: %s" % (getattr(error, "text", None) or str(error) or "the files cannot be written"),
              file=sys.stderr)
        return 2
    return 0


# ── the supervisor's service ─────────────────────────────────────────────────────────────────────

LABEL = "com.devstride.plugin.supervisor"
UNIT = "devstride-plugin-supervisor.service"
SERVICE_MARK = "devstride-plugin supervisor: managed"
LAUNCHER_MARK = "# devstride-plugin supervisor launcher: managed"
LAUNCHER_NAME = "supervisor-launcher.py"
RECORD_NAME = "supervisor.json"
# Left by a supervisor removal and cleared by an install: a typed setup or doctor then never sets up
# again a supervisor the person took away.
DECLINED_NAME = "supervisor.declined.json"
ENROLL_DECLINED_NAME = "enroll.declined.json"
# What the service must see as a session does. PATH too: the release backstop it runs starts git,
# gh and Claude Code, which a service manager's own short search path does not reach.
SERVICE_ENV = ("XDG_CONFIG_HOME", "XDG_CACHE_HOME", "CLAUDE_CONFIG_DIR", "DEVSTRIDE_BASE_URL", "PATH")
try:
    INSTALL_WAIT = max(0.1, float(os.environ.get("DEVSTRIDE_SUPERVISOR_INSTALL_WAIT") or 15))  # tests shorten it
except ValueError:
    INSTALL_WAIT = 15.0
TASK_START_WAIT = 10.0  # how long Windows gets to start a newly registered task before the plugin starts it
# Set by the tests that put stand-ins for launchctl and systemctl first on PATH: only then may a test
# enrollment set up a supervisor after its approval.
TEST_MANAGERS = "DEVSTRIDE_TEST_SERVICE_MANAGERS"
# Windows: a per-user scheduled task, and a start-at-sign-in entry where Windows refuses the task.
TASK_PREFIX = "DevStridePluginSupervisor"
RUN_VALUE = "DevStridePluginSupervisor"
RUN_KEY = "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run"
TASK_FILE = "devstride-plugin-supervisor.task.xml"
TASK_ENCODING = "utf-16"  # machine_health.TASK_ENCODING reads the task file the same way
WATCHDOG = ("PT5M", None)  # the task's repetition: (interval, duration or None for as long as the person is signed in)
# The clock trigger's start: a fixed day long past, so the repetition runs from the moment the task is
# registered. A repetition on the sign-in trigger alone begins only at the next sign-in, so a launcher
# that ended before then was never started again (seen on a real Windows machine). Fixed, so the
# definition is the same text on every install.
WATCHDOG_START = "2000-01-01T00:00:00"
# Set beside TEST_MANAGERS only: stand-ins for schtasks, reg and pythonw.exe (on real Windows schtasks
# and reg are run by their full path in the system folder, so a stand-in on the path is never reached).
TEST_PROGRAMS = {"schtasks": "DEVSTRIDE_TEST_SCHTASKS", "reg": "DEVSTRIDE_TEST_REG"}
TEST_PYTHONW = "DEVSTRIDE_TEST_PYTHONW"
# What a launcher the plugin starts itself takes from this session (launcher_env): Windows' own per-sign-in
# values (folders, the computer and the person's names, PATH) and the folders SERVICE_ENV records; then
# every value a sign-in gives from the registry (saved_environment), a proxy or certificates the person
# saved included, never one set only in this terminal. Names are compared in capitals, as Windows treats them.
LAUNCHER_ENV = frozenset((
    "ALLUSERSPROFILE", "APPDATA", "COMMONPROGRAMFILES", "COMMONPROGRAMFILES(X86)", "COMMONPROGRAMW6432",
    "COMPUTERNAME", "COMSPEC", "HOME", "HOMEDRIVE", "HOMEPATH", "LOCALAPPDATA", "LOGONSERVER",
    "NUMBER_OF_PROCESSORS", "OS", "PATH", "PATHEXT", "PROCESSOR_ARCHITECTURE", "PROCESSOR_IDENTIFIER",
    "PROCESSOR_LEVEL", "PROCESSOR_REVISION", "PROGRAMDATA", "PROGRAMFILES", "PROGRAMFILES(X86)", "PROGRAMW6432",
    "PSMODULEPATH", "PUBLIC", "SYSTEMDRIVE", "SYSTEMROOT", "TEMP", "TMP", "USERDOMAIN", "USERDOMAIN_ROAMINGPROFILE",
    "USERNAME", "USERPROFILE", "WINDIR", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "CLAUDE_CONFIG_DIR"))
# The folders install records (SERVICE_ENV): the session's win over saved ones, so the launcher keeps its
# files where the record, and `supervisor remove`, look for them
RECORDED_FOLDERS = ("XDG_CONFIG_HOME", "XDG_CACHE_HOME", "CLAUDE_CONFIG_DIR")
# Never handed on, even when saved: this session's own values (unattended.FOREIGN's list), a DevStride key or
# address set for one project (the address DevStride uses comes from supervisor.json, as for the scheduled
# task), and the plugin's test and override values.
LAUNCHER_DROPS = frozenset(("CLAUDE_CODE_SESSION_ID", "CLAUDE_PID", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_PROJECT_DIR",
                            "CLAUDE_PLUGIN_ROOT", "CLAUDE_ENV_FILE", "CLAUDECODE", "CODEX_THREAD_ID")
                           + connection.CREDENTIAL_NAMES)
LAUNCHER_DROP_PREFIXES = ("DEVSTRIDE_PLUGIN_TEST", "DEVSTRIDE_TEST_")
SYSTEMS = ("darwin", "linux", "windows")
ELEVATED = ("DevStride: the supervisor is set up and starts with your ordinary rights, at your next sign-in at the "
            "latest. This terminal was run as "
            "administrator, so the plugin did not start it itself, which would have given it administrator rights; to start it now, type /devstride:machine supervisor install again in a "
            "terminal not run as administrator.")
REFUSED = ("DevStride: the supervisor could not be set up on this computer (Windows or its security settings refused "
           "it), so it connects to DevStride only while a session runs; nothing else is affected.")
NO_PYTHONW = ("DevStride: the supervisor needs Python from python.org (pythonw.exe was not found beside the Python "
              "running this); install it and type /devstride:machine supervisor install again.")
RUN_ENTRY = (" Windows would not take a scheduled task, so it starts when you sign in instead; Windows will not "
             "restart it if it stops.")
STARTED_BY = {"task": "STARTED BY: a scheduled task (Windows starts it again after each sign-in)",
              "run-entry": "STARTED BY: a start-at-sign-in entry (Windows refused a scheduled task, so only its own "
                           "launcher restarts it)"}


def supervisor_module():
    import importlib.util
    spec = importlib.util.spec_from_file_location("devstride_supervisor", os.path.join(os.path.dirname(SCRIPT), "supervisor.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def service_path(system, environ):
    if system == "windows":
        return os.path.join(store.folder(environ), TASK_FILE)
    if system == "darwin":
        return os.path.join(os.path.expanduser("~"), "Library", "LaunchAgents", LABEL + ".plist")
    base = environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return os.path.join(base, "systemd", "user", UNIT)


def launcher_path(environ):
    return os.path.join(store.folder(environ), LAUNCHER_NAME)


def record_path(environ):
    return os.path.join(store.folder(environ), RECORD_NAME)


def declined_path(environ):
    return os.path.join(store.folder(environ), DECLINED_NAME)


def enroll_declined_path(environ):
    return os.path.join(store.folder(environ), ENROLL_DECLINED_NAME)


def service_env(environ):
    return [(name, environ[name]) for name in SERVICE_ENV if environ.get(name)]


def recorded_env(environ):
    """What a scheduled task cannot carry, kept in supervisor.json for the launcher: the folders and
    DevStride's address only, never PATH (a sign-in gives it) and never an address DevStride does not use."""
    return {name: value for name, value in service_env(environ) if name != "PATH"
            and (name != "DEVSTRIDE_BASE_URL" or connection.BASE_URL_RULE.match(value))}


def task_name(environ):
    """DevStridePluginSupervisor-<user>: one task per Windows user, the name made of safe characters;
    a user name that needed changing also gets 8 characters of its own digest, so no two collide."""
    import hashlib
    import re
    user = environ.get("USERNAME") or user_name()
    safe = re.sub(r"[^A-Za-z0-9._-]", "_", user)
    if safe != user:
        safe += "-" + hashlib.sha256(user.encode("utf-8")).hexdigest()[:8]
    return "%s-%s" % (TASK_PREFIX, safe)


def task_user(environ):
    """DOMAIN\\user, the one person the task starts for; None when Windows did not say who."""
    domain, user = environ.get("USERDOMAIN"), environ.get("USERNAME")
    return "%s\\%s" % (domain, user) if domain and user else None


def pythonw_for(python, environ):
    """pythonw.exe beside this Python, or None where there is none or it is the Microsoft Store's stand-in."""
    if environ.get(TEST_PYTHONW) and environ.get(TEST_MANAGERS):
        return environ[TEST_PYTHONW]
    path = pythonw_path(python)
    return None if "windowsapps" in path.lower() or not os.path.isfile(path) else path


def run_entry_command(pythonw, launcher):
    return '"%s" "%s" start' % (pythonw, launcher)


def xml(text):
    return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")


def plist_text(python, launcher, env):
    strings = lambda values: "".join("\n    <string>%s</string>" % xml(v) for v in values)  # noqa: E731
    variables = ""
    if env:
        variables = ("\n  <key>EnvironmentVariables</key>\n  <dict>%s\n  </dict>"
                     % "".join("\n    <key>%s</key>\n    <string>%s</string>" % (xml(n), xml(v)) for n, v in env))
    return ('<?xml version="1.0" encoding="UTF-8"?>\n'
            '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n'
            "<!-- %s. Written by /devstride:machine supervisor install; /devstride:machine supervisor remove deletes it. -->\n"
            '<plist version="1.0">\n<dict>\n'
            "  <key>Label</key>\n  <string>%s</string>\n"
            "  <key>ProgramArguments</key>\n  <array>%s\n  </array>%s\n"
            "  <key>RunAtLoad</key>\n  <true/>\n"
            "  <key>KeepAlive</key>\n  <true/>\n"
            "  <key>ThrottleInterval</key>\n  <integer>10</integer>\n"
            "  <key>ProcessType</key>\n  <string>Background</string>\n"
            "  <key>StandardOutPath</key>\n  <string>/dev/null</string>\n"
            "  <key>StandardErrorPath</key>\n  <string>/dev/null</string>\n"
            "</dict>\n</plist>\n") % (SERVICE_MARK, LABEL, strings([python, launcher, "start"]), variables)


def task_text(python, launcher, user):
    """The scheduled task's definition (Windows): started at the person's own sign-in, with their own
    rights and no stored password, hidden, and started again when it is not running by a repetition on
    two triggers: the sign-in's, and a clock trigger's that runs from the moment the task is registered
    (a sign-in trigger's repetition starts only at the next sign-in). While the person is signed out the
    clock trigger starts nothing: the task runs only with their own sign-in."""
    interval, duration = WATCHDOG
    repetition = "<Interval>%s</Interval>" % xml(interval) + ("<Duration>%s</Duration>" % xml(duration) if duration else "")
    return ('<?xml version="1.0" encoding="%s"?>\n'
            "<!-- %s. Written by /devstride:machine supervisor install; /devstride:machine supervisor remove deletes it. -->\n"
            '<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">\n'
            "  <RegistrationInfo>\n    <Description>Keeps this computer connected to DevStride while you are signed in "
            "(the DevStride plugin's supervisor).</Description>\n  </RegistrationInfo>\n"
            "  <Triggers>\n    <LogonTrigger>\n      <Repetition>%s</Repetition>\n      <Enabled>true</Enabled>\n"
            "      <UserId>%s</UserId>\n    </LogonTrigger>\n"
            "    <TimeTrigger>\n      <Repetition>%s</Repetition>\n      <StartBoundary>%s</StartBoundary>\n"
            "      <Enabled>true</Enabled>\n    </TimeTrigger>\n  </Triggers>\n"
            '  <Principals>\n    <Principal id="Author">\n      <UserId>%s</UserId>\n'
            "      <LogonType>InteractiveToken</LogonType>\n      <RunLevel>LeastPrivilege</RunLevel>\n"
            "    </Principal>\n  </Principals>\n"
            "  <Settings>\n    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>\n"
            "    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>\n"
            "    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>\n    <AllowHardTerminate>true</AllowHardTerminate>\n"
            "    <StartWhenAvailable>true</StartWhenAvailable>\n    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>\n"
            "    <AllowStartOnDemand>true</AllowStartOnDemand>\n    <Enabled>true</Enabled>\n    <Hidden>true</Hidden>\n"
            "    <ExecutionTimeLimit>PT0S</ExecutionTimeLimit>\n  </Settings>\n"
            '  <Actions Context="Author">\n    <Exec>\n      <Command>%s</Command>\n      <Arguments>%s</Arguments>\n'
            "    </Exec>\n  </Actions>\n</Task>\n") % (
        TASK_ENCODING.upper(), SERVICE_MARK, repetition, xml(user), repetition, WATCHDOG_START, xml(user), xml(pythonw_path(python)),
        xml('"%s" start' % launcher))


def pythonw_path(python):
    """pythonw.exe beside the Python running this (Windows paths, whatever system builds the text)."""
    import ntpath
    return ntpath.join(ntpath.dirname(python), "pythonw.exe")


def unit_quote(text):
    return '"%s"' % text.replace("\\", "\\\\").replace('"', '\\"').replace("%", "%%")


def unit_text(python, launcher, env):
    lines = ["# %s. Written by /devstride:machine supervisor install; /devstride:machine supervisor remove deletes it." % SERVICE_MARK,
             "[Unit]", "Description=DevStride plugin supervisor (keeps this machine connected to DevStride)",
             "Wants=network-online.target", "After=network-online.target", "", "[Service]", "Type=simple",
             "ExecStart=%s %s start" % (unit_quote(python), unit_quote(launcher)), "Restart=always", "RestartSec=5",
             # a restart (a plugin update) stops the supervisor alone, never a release session it started
             "KillMode=process"]
    lines += ["Environment=%s" % unit_quote("%s=%s" % (n, v)) for n, v in env]
    lines += ["", "[Install]", "WantedBy=default.target", ""]
    return "\n".join(lines)


def load_commands(system, path, environ):
    if system == "windows":
        name = task_name(environ)
        return [(["schtasks", "/End", "/TN", name], False), (["schtasks", "/Create", "/TN", name, "/XML", path, "/F"], True),
                (["schtasks", "/Run", "/TN", name], True)]
    if system == "darwin":
        domain = "gui/%d" % portable.uid()
        return [(["launchctl", "bootout", "%s/%s" % (domain, LABEL)], False), (["launchctl", "bootstrap", domain, path], True)]
    return [(["systemctl", "--user", "daemon-reload"], True), (["systemctl", "--user", "enable", "--now", UNIT], True),
            (["systemctl", "--user", "restart", UNIT], True)]


def unload_commands(system, environ):
    if system == "windows":
        name = task_name(environ)
        return [(["schtasks", "/End", "/TN", name], False), (["schtasks", "/Delete", "/TN", name, "/F"], False),
                (["reg", "delete", RUN_KEY, "/v", RUN_VALUE, "/f"], False)]
    if system == "darwin":
        return [(["launchctl", "bootout", "gui/%d/%s" % (portable.uid(), LABEL)], False)]
    return [(["systemctl", "--user", "disable", "--now", UNIT], False), (["systemctl", "--user", "daemon-reload"], False)]


def program(argv):
    """The command as run: a test's stand-in for schtasks or reg, only beside TEST_MANAGERS; else
    Windows' own schtasks or reg by its full path, never a file of that name in the current folder."""
    test = TEST_PROGRAMS.get(argv[0])
    if test and os.environ.get(test) and os.environ.get(TEST_MANAGERS):
        return [os.environ[test]] + argv[1:]
    return [portable.system_program(argv[0])] + argv[1:] if test else argv


def run_commands(commands):
    """None when every command that must succeed did, else the failing command's words."""
    hidden = {"creationflags": 0x08000000} if portable.IS_WINDOWS else {}  # schtasks and reg never flash a console
    for argv, needed in commands:
        try:
            done = subprocess.run(program(argv), stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                  stderr=subprocess.DEVNULL, timeout=30, **hidden)
            failed = done.returncode != 0
        except (OSError, subprocess.SubprocessError):
            failed = True
        if failed and needed:
            return " ".join(argv[:3])
    return None


def marked(path, mark):
    """Whether the file at `path` still carries the managed marker (False when there is none)."""
    try:
        if os.path.islink(path):
            return False
        encoding = TASK_ENCODING if path.endswith(TASK_FILE) else "utf-8"
        with open(path, encoding=encoding, errors="replace") as handle:
            return mark in handle.read(4096)
    except OSError:
        return False


def write_plain(path, text, mode, encoding="utf-8"):
    """Write a file whole, through a new temporary file replaced into place (never through a link)."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    temporary = "%s.%d.tmp" % (path, os.getpid())
    fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL | portable.flags("O_NOFOLLOW"), mode)
    try:
        os.write(fd, text.encode(encoding))
    finally:
        os.close(fd)
    portable.replace(temporary, path)


def ago(seconds):
    seconds = max(0, int(seconds))
    if seconds < 120:
        return "%d s ago" % seconds
    if seconds < 7200:
        return "%d min ago" % (seconds // 60)
    return "%d h ago" % (seconds // 3600)


def command_line(row, now):
    """The last command this machine acted on, as one line, or None."""
    last = row.get("lastCommand")
    if not isinstance(last, dict) or not isinstance(last.get("at"), (int, float)):
        return None
    words = {"stop-session": "a stop", "rename-session": "a rename"}.get(last.get("type"), "a command")
    result = "done" if last.get("status") == "done" else "not done (%s)" % connection.scrub(str(last.get("code")))
    return "COMMAND: %s: last command %s, %s, %s" % (row.get("organizationSlug") or "?", words, ago(now - last["at"]), result)


def connection_line(row, now):
    slug = row.get("organizationSlug") or "?"
    state = row.get("state")
    checked = row.get("lastCheckIn")
    since = (", last check-in %s" % ago(now - checked)) if isinstance(checked, (int, float)) else ""
    if state == "connected":
        pong = row.get("lastPong")
        return "CONNECTION: %s: connected%s%s" % (slug, (", last pong %s" % ago(now - pong)) if isinstance(pong, (int, float)) else "", since)
    if state == "off":
        return "CONNECTION: %s: checking in, machine commands are off for this organization%s" % (slug, since)
    if state == "removed":
        return ("CONNECTION: %s: removed, DevStride no longer takes this machine's key. Type /devstride:machine enroll "
                "to enroll it again." % slug)
    error = row.get("lastError")
    return "CONNECTION: %s: checking in%s%s" % (slug, since, (" (%s)" % connection.scrub(error)) if isinstance(error, str) and error else "")


def supervisor_running(values, now):
    pid = values.get("pid") if isinstance(values, dict) else None
    updated = values.get("updatedAt") if isinstance(values, dict) else None
    return (isinstance(pid, int) and not isinstance(pid, bool) and portable.alive(pid) and isinstance(updated, (int, float))
            and now - updated < 3 * 10)


def supervisor_lines(environ, system=None):
    """The status file in plain lines: SUPERVISOR:, then CONNECTION: per enrollment (and NOTE:)."""
    system = system or platform()
    if system not in SYSTEMS:
        return ["SUPERVISOR: not available on this system in this version"]
    now = time.time()
    installed = marked(service_path(system, environ), SERVICE_MARK)
    values = supervisor_module().read_status(environ)
    running = supervisor_running(values, now)
    if running:
        first = "SUPERVISOR: %s (pid %d, plugin %s)" % ("installed, running" if installed else "running, not installed as a service",
                                                       values["pid"], values.get("version") or "unknown")
    elif installed:
        first = "SUPERVISOR: installed, not running. Fix: type /devstride:machine supervisor install"
    else:
        return ["SUPERVISOR: not installed"]
    lines = [first]
    if system == "windows":
        tier = read_record(record_path(environ)).get("tier")
        if tier in STARTED_BY:
            lines.append(STARTED_BY[tier])
    rows = values.get("enrollments") if running and isinstance(values.get("enrollments"), list) else []
    for row in rows:
        if isinstance(row, dict):
            lines.append(connection_line(row, now))
            command = command_line(row, now)
            if command:
                lines.append(command)
    if running and isinstance(values.get("note"), str) and values["note"]:
        lines.append("NOTE: %s" % connection.scrub(values["note"]))
    return lines


def outcome(values):
    """The one line `install` ends with, from a fresh status file."""
    rows = [row for row in (values.get("enrollments") or []) if isinstance(row, dict)]
    if not rows:
        return ("DevStride: the supervisor is installed, and this machine is not enrolled in any organization yet: type "
                "/devstride:machine enroll. It connects on its own once it is.")
    words = []
    for row in rows:
        state = row.get("state")
        words.append("%s: %s" % (row.get("organizationSlug"), {
            "connected": "connected", "off": "checking in every minute, machine commands are off for this organization",
            "removed": "DevStride no longer takes this machine's key, type /devstride:machine enroll"}.get(state, "checking in")))
    return "DevStride: the supervisor is installed and keeps this machine connected (%s)." % "; ".join(words)


def settled(values, started):
    if not isinstance(values, dict) or not isinstance(values.get("startedAt"), (int, float)) or values["startedAt"] < started - 1:
        return False
    rows = [row for row in (values.get("enrollments") or []) if isinstance(row, dict)]
    return all(row.get("state") in ("connected", "off", "removed") or row.get("lastError") for row in rows) and (rows or values.get("note"))


def supervisor_install(dry_run=False, system=None, environ=None):
    """(the one line, exit code). With dry_run, the lines it would write and run, and changes nothing."""
    environ = os.environ if environ is None else environ
    system = system or platform()
    if system not in SYSTEMS:
        return "DevStride: the supervisor is not available on this system.", 0
    if system == "windows":
        return windows_install(dry_run, environ)
    python, launcher, record = sys.executable, launcher_path(environ), record_path(environ)
    template = os.path.join(os.path.dirname(SCRIPT), LAUNCHER_NAME)
    path, env = service_path(system, environ), service_env(environ)
    text = plist_text(python, launcher, env) if system == "darwin" else unit_text(python, launcher, env)
    commands = load_commands(system, path, environ)
    if dry_run:
        out = ["WOULD WRITE: %s (from %s)" % (launcher, template),
               "WOULD WRITE: %s (root %s, python %s)" % (record, PLUGIN_ROOT, python), "WOULD WRITE: %s" % path]
        out += text.rstrip("\n").split("\n") + ["END: %s" % path]
        out += ["WOULD RUN: %s" % " ".join(argv) for argv, _ in commands]
        if system == "linux":
            out.append("TO STAY CONNECTED WITH NOBODY LOGGED IN, RUN YOURSELF: loginctl enable-linger %s" % user_name())
        return "\n".join(out), 0
    if os.path.lexists(path) and not marked(path, SERVICE_MARK):  # before anything is written
        return "DevStride: %s is not the plugin's own (it has no managed marker), so it was left as it is." % path, 2
    store.private_folder(store.folder(environ))
    store.remove(declined_path(environ))  # the person sets it up again: a typed setup or doctor may once more
    if os.path.lexists(launcher) and not marked(launcher, LAUNCHER_MARK):
        kept = True  # the person took ownership of it: never replaced
    else:
        kept = False
        with open(template, encoding="utf-8") as handle:
            write_plain(launcher, handle.read(), 0o600)
    store.write_private(record, {"root": PLUGIN_ROOT, "python": python, "installedAt": int(time.time())})
    write_plain(path, text, 0o644)
    started = time.time()
    failed = run_commands(commands)
    if failed:
        return "DevStride: the supervisor's service file is written, but `%s` failed, so it is not running." % failed, 1
    line, code = reported(started, environ)
    if kept:
        line += " (Your own %s was kept as it is.)" % launcher
    if system == "linux":
        line += (" To keep it connected while nobody is logged in, run `loginctl enable-linger %s` yourself." % user_name())
    return line, code


def reported(started, environ, wait=None):
    """(the line, exit code) once the supervisor started after `started` has written its status, or
    `wait` (INSTALL_WAIT) has passed."""
    status = supervisor_module()
    values = None
    deadline = started + (INSTALL_WAIT if wait is None else wait)
    while time.time() < deadline:
        values = status.read_status(environ)
        if settled(values, started):
            break
        time.sleep(0.25)
    if not (isinstance(values, dict) and isinstance(values.get("startedAt"), (int, float)) and values["startedAt"] >= started - 1):
        return ("DevStride: the supervisor is installed but did not report within %g seconds. Type /devstride:machine "
                "supervisor status, or read %s." % (INSTALL_WAIT, status.log_path(environ))), 1
    return outcome(values), 0


def elevated():
    """True when this session runs on Windows from a terminal run as administrator: its token is the full one
    Windows' administrator prompt gives (TokenElevationTypeFull). An account whose every process has full
    rights (the prompt switched off) is not refused, since a sign-in gives it the same rights; a check Windows
    cannot answer counts as not elevated."""
    if not portable.IS_WINDOWS:
        return False
    try:
        import ctypes
        from ctypes import wintypes
    except ImportError:
        return False
    try:
        advapi32, kernel32 = ctypes.WinDLL("advapi32"), ctypes.WinDLL("kernel32")
        # Every handle typed, so a 64-bit handle is never squeezed through a 32-bit C long
        kernel32.GetCurrentProcess.restype = wintypes.HANDLE
        kernel32.GetCurrentProcess.argtypes = ()
        kernel32.CloseHandle.argtypes = (wintypes.HANDLE,)
        advapi32.OpenProcessToken.argtypes = (wintypes.HANDLE, wintypes.DWORD, ctypes.POINTER(wintypes.HANDLE))
        advapi32.GetTokenInformation.argtypes = (wintypes.HANDLE, ctypes.c_int, ctypes.c_void_p, wintypes.DWORD,
                                                 ctypes.POINTER(wintypes.DWORD))
        token = wintypes.HANDLE()
        if not advapi32.OpenProcessToken(kernel32.GetCurrentProcess(), 0x0008, ctypes.byref(token)):  # TOKEN_QUERY
            return False
        try:
            kind, size = wintypes.DWORD(), wintypes.DWORD()
            got = advapi32.GetTokenInformation(token, 18, ctypes.byref(kind), ctypes.sizeof(kind), ctypes.byref(size))
            return bool(got) and kind.value == 2  # TokenElevationType; TokenElevationTypeFull
        finally:
            kernel32.CloseHandle(token)
    except (AttributeError, OSError, ValueError, TypeError, ctypes.ArgumentError):
        return False


# In the order a sign-in applies them: the values Windows sets for this sign-in (the person's name, folders
# and domain, so the lists after can name them), the computer's, the person's own, then this sign-in's again,
# which the computer's own list would otherwise name SYSTEM
VOLATILE = ("HKEY_CURRENT_USER", "Volatile Environment")
SAVED_KEYS = (VOLATILE, ("HKEY_LOCAL_MACHINE", r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment"),
              ("HKEY_CURRENT_USER", "Environment"), VOLATILE)


def expand_saved(value, saved, environ):
    """`value` with each %NAME% filled in as a sign-in fills it: from the values gathered so far, else, for
    Windows' own values the registry does not list (SystemRoot and the like), this session's. A name
    neither holds stays as written, and its closing % may open the next name, as Windows reads it."""
    def lookup(name):
        upper = name.upper()
        found = next((saved[have] for have in saved if have.upper() == upper), None)
        if found is None and upper in LAUNCHER_ENV and upper != "PATH" and upper not in RECORDED_FOLDERS:
            found = next((environ[have] for have in environ if have.upper() == upper), None)
        return found
    out, start = [], 0
    while True:
        opening = value.find("%", start)
        closing = value.find("%", opening + 1) if opening >= 0 else -1
        if closing < 0:
            out.append(value[start:])
            return "".join(out)
        found = lookup(value[opening + 1:closing]) if closing > opening + 1 else None
        if found is None:
            out.append(value[start:closing])  # the closing % is read again as a possible opening
            start = closing
        else:
            out.append(value[start:opening] + found)
            start = closing + 1


def saved_environment():
    """The values a sign-in gives the person, from the registry (SAVED_KEYS, in order, each later one winning,
    except PATH, where the person's own is added after the computer's); values Windows stores to be expanded
    are expanded against those gathered so far. {} off Windows or where the registry cannot be read."""
    if not portable.IS_WINDOWS:
        return {}
    try:
        import winreg
    except ImportError:
        return {}
    saved = {}

    def put(name, value):
        known = next((have for have in saved if have.upper() == name.upper()), None)
        if known and name.upper() == "PATH":
            saved[known] = saved[known].rstrip(";") + ";" + value
        else:
            if known:
                saved.pop(known)
            saved[name] = value
    for hive, path in SAVED_KEYS:
        try:
            with winreg.OpenKey(getattr(winreg, hive), path) as key:
                plain, expanded, index = [], [], 0
                while True:
                    try:
                        name, value, kind = winreg.EnumValue(key, index)
                    except OSError:
                        break
                    index += 1
                    if isinstance(value, str):
                        (expanded if kind == winreg.REG_EXPAND_SZ else plain).append((name, value))
        except OSError:
            continue
        if hive == "HKEY_LOCAL_MACHINE":  # the computer's own USERNAME is SYSTEM; a sign-in always names the person
            plain = [(name, value) for name, value in plain if name.upper() != "USERNAME"]
            expanded = [(name, value) for name, value in expanded if name.upper() != "USERNAME"]
        for name, value in plain:  # as a sign-in does: a list's plain values first, then those it expands
            put(name, value)
        for name, value in expanded:
            put(name, expand_saved(value, saved, os.environ))
    return saved


def launcher_env(environ, saved=None):
    """The launcher's environment, what a sign-in gives the person: the LAUNCHER_ENV values of `environ`,
    then every value they saved (`saved`, else saved_environment()), never a LAUNCHER_DROPS name or one with
    a LAUNCHER_DROP_PREFIXES prefix."""
    saved = saved_environment() if saved is None else saved
    env = {key: value for key, value in environ.items() if key.upper() in LAUNCHER_ENV}
    for name, value in saved.items():
        if name.upper() in RECORDED_FOLDERS and any(key.upper() == name.upper() for key in env):
            continue
        for have in [key for key in env if key.upper() == name.upper()]:
            env.pop(have)
        env[name] = value
    return {key: value for key, value in env.items()
            if key.upper() not in LAUNCHER_DROPS and not key.upper().startswith(LAUNCHER_DROP_PREFIXES)}


def start_launcher(pythonw, launcher):
    """The resident launcher, started now and detached, with no window and no console of its own, as
    the task would start it: in the person's home folder, never the project this session works in, and
    with the values a sign-in gives (launcher_env), so the computer uses its own enrollment and DevStride's
    own address in every repository, and a test or override value set in this session never reaches it.
    False, starting nothing, from a terminal run as administrator: the launcher would inherit those rights,
    and every run it starts with it."""
    if elevated():
        return False
    portable.spawn_detached([pythonw, launcher, "start"], cwd=os.path.expanduser("~"), env=launcher_env(os.environ),
                            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                            close_fds=True)
    return True


def windows_install(dry_run, environ):
    """Windows, without administrator rights, in three tiers, each failing soft and every outcome exit 0:
    a scheduled task of the person's own; where Windows refuses it, a start-at-sign-in entry and a start
    now; where both are refused, nothing (a declined marker, so nothing tries again by itself). From a
    terminal run as administrator the plugin never starts or ends the launcher directly: the scheduled task is
    still ended and run, with the person's ordinary rights, else the next sign-in starts it (ELEVATED)."""
    python, launcher, record = sys.executable, launcher_path(environ), record_path(environ)
    template = os.path.join(os.path.dirname(SCRIPT), LAUNCHER_NAME)
    path, env, user = service_path("windows", environ), recorded_env(environ), task_user(environ)
    pythonw = pythonw_for(python, environ) if not dry_run else pythonw_path(python)
    commands = load_commands("windows", path, environ)
    entry = run_entry_command(pythonw or pythonw_path(python), launcher)
    if dry_run:
        out = ["WOULD WRITE: %s (from %s)" % (launcher, template),
               "WOULD WRITE: %s (root %s, python %s)" % (record, PLUGIN_ROOT, python)]
        out += ["WOULD RECORD ENVIRONMENT: %s=%s" % pair for pair in sorted(env.items())]
        out += ["WOULD WRITE: %s" % path] + task_text(python, launcher, user or "<DOMAIN>\\<user>").rstrip("\n").split("\n")
        out += ["END: %s" % path] + ["WOULD RUN: %s" % " ".join(argv) for argv, _ in commands]
        out.append("IF WINDOWS REFUSES THE TASK, WOULD RUN: reg add %s /v %s /t REG_SZ /d %s /f" % (RUN_KEY, RUN_VALUE, entry))
        out.append("IF WINDOWS REFUSES THE TASK, WOULD START (not from a terminal run as administrator): %s" % entry)
        return "\n".join(out), 0
    if os.path.lexists(path) and not marked(path, SERVICE_MARK):  # before anything is written
        return "DevStride: %s is not the plugin's own (it has no managed marker), so it was left as it is." % path, 0
    if not pythonw:
        return NO_PYTHONW, 0
    store.private_folder(store.folder(environ))
    store.remove(declined_path(environ))  # the person sets it up again: a typed setup or doctor may once more
    if os.path.lexists(launcher) and not marked(launcher, LAUNCHER_MARK):
        kept = True  # the person took ownership of it: never replaced
    else:
        kept = False
        with open(template, encoding="utf-8") as handle:
            write_plain(launcher, handle.read(), 0o600)
    values = {"root": PLUGIN_ROOT, "python": python, "installedAt": int(time.time()), "task": task_name(environ), "env": env}
    if not elevated():  # from an administrator terminal no launcher is started directly, so none is ended directly
        end_windows_supervisor(environ)  # the old one would keep its place, so the new one would leave at once
    started = time.time()
    tier = None
    if user:
        write_plain(path, task_text(python, launcher, user), 0o644, TASK_ENCODING)
        if run_commands(commands) is None:
            tier = "task"
        else:
            run_commands([(["schtasks", "/Delete", "/TN", task_name(environ), "/F"], False)])  # never two things starting it
    started_now = True
    if tier is None and len(entry) <= 255:
        if run_commands([(["reg", "add", RUN_KEY, "/v", RUN_VALUE, "/t", "REG_SZ", "/d", entry, "/f"], True)]) is None:
            try:
                started_now = start_launcher(pythonw, launcher)
                tier = "run-entry"
            except OSError:
                run_commands(unload_commands("windows", environ)[2:])
    if tier is None:
        if not user or marked(path, SERVICE_MARK):
            store.remove(path)
        if not kept:
            store.remove(launcher)
        store.remove(record)
        store.write_private(declined_path(environ), {"refusedAt": int(time.time()), "reason": "refused"})
        return REFUSED, 0
    if not user:  # the record that the plugin set this up, written whatever tier took it
        write_plain(path, task_text(python, launcher, "<DOMAIN>\\<user>"), 0o644, TASK_ENCODING)
    store.write_private(record, dict(values, tier=tier))
    if started_now:
        line, code = reported(started, environ, wait=min(TASK_START_WAIT, INSTALL_WAIT) if tier == "task" else None)
    else:
        line, code = ELEVATED, 0
    if code and tier == "task":
        # Windows took the task but did not start it now (no signed-in desktop, as over a remote session):
        # the plugin starts the launcher itself; the task still starts it at every sign-in, and the
        # launcher's lock keeps one running if the task starts late.
        try:
            line = reported(time.time(), environ)[0] if start_launcher(pythonw, launcher) else ELEVATED
        except OSError:
            pass
    if tier == "run-entry":
        line += RUN_ENTRY
    if kept:
        line += " (Your own %s was kept as it is.)" % launcher
    return line, 0


def read_record(path):
    """A small JSON object the plugin wrote (supervisor.json, launcher.json), or {}."""
    try:
        import json
        with open(path, encoding="utf-8") as handle:
            values = json.load(handle)
        return values if isinstance(values, dict) else {}
    except (OSError, ValueError):
        return {}


def end_recorded(values):
    """End the process a {pid, started} record names, only while that id still has that start time."""
    pid, begun = values.get("pid"), values.get("started")
    if isinstance(pid, int) and not isinstance(pid, bool) and begun and portable.alive(pid) and portable.started(pid) == begun:
        portable.end_one(pid)


def end_windows_supervisor(environ):
    """End the launcher (first: it would start the supervisor again) and the supervisor it started. Ending
    the task ends only the launcher, and a supervisor left running keeps its lock, so a new one leaves at once."""
    status = supervisor_module()
    end_recorded(read_record(os.path.join(status.folder(environ), "launcher.json")))
    values = status.read_status(environ) or {}
    end_recorded({"pid": values.get("pid"), "started": values.get("pidStarted")})
    return status


def windows_remove(environ):
    path, launcher, record = service_path("windows", environ), launcher_path(environ), record_path(environ)
    recorded = read_record(record)
    ours = marked(path, SERVICE_MARK)
    removed, kept = [], []
    if ours or recorded.get("tier") == "run-entry":
        commands = unload_commands("windows", environ)
        run_commands(commands if ours else commands[2:])  # a value of that name with none of our files is the person's
        removed.append("service")
    if ours:
        store.remove(path)
    elif os.path.lexists(path):
        kept.append(path)
    status = end_windows_supervisor(environ)
    if marked(launcher, LAUNCHER_MARK):
        store.remove(launcher)
    elif os.path.lexists(launcher):
        kept.append(launcher)
    store.remove(record)
    store.remove(status.status_path(environ))
    if removed:
        store.private_folder(store.folder(environ))
        store.write_private(declined_path(environ), {"removedAt": int(time.time()), "reason": "removed"})
    if not removed and not kept:
        return "DevStride: the supervisor was not installed on this machine.", 0
    line = "DevStride: the supervisor is removed; this machine connects to DevStride only while its sessions run." if removed else \
        "DevStride: the supervisor's service file is not the plugin's own, so it was left as it is."
    if kept:
        line += " Left as they are (no managed marker): %s." % ", ".join(kept)
    return line, 0


def supervisor_remove(environ=None, system=None):
    environ = os.environ if environ is None else environ
    system = system or platform()
    if system not in SYSTEMS:
        return "DevStride: the supervisor is not available on this system.", 0
    if system == "windows":
        return windows_remove(environ)
    path, launcher = service_path(system, environ), launcher_path(environ)
    removed, kept = [], []
    if marked(path, SERVICE_MARK):
        run_commands(unload_commands(system, environ))
        store.remove(path)
        removed.append("service")
    elif os.path.lexists(path):
        kept.append(path)
    if marked(launcher, LAUNCHER_MARK):
        store.remove(launcher)
    elif os.path.lexists(launcher):
        kept.append(launcher)
    store.remove(record_path(environ))
    store.remove(supervisor_module().status_path(environ))
    if removed:
        store.private_folder(store.folder(environ))
        store.write_private(declined_path(environ), {"removedAt": int(time.time())})
    if not removed and not kept:
        return "DevStride: the supervisor was not installed on this machine.", 0
    line = "DevStride: the supervisor is removed; this machine connects to DevStride only while its sessions run." if removed else \
        "DevStride: the supervisor's service file is not the plugin's own, so it was left as it is."
    if kept:
        line += " Left as they are (no managed marker): %s." % ", ".join(kept)
    return line, 0 if removed else 2


def user_name():
    try:
        import getpass
        return getpass.getuser()
    except Exception:
        return "<your user name>"


def run_modules():
    """run_places.py and runs.py, beside this file (the hook loads this file by its path)."""
    here = os.path.dirname(SCRIPT)
    if here not in sys.path:
        sys.path.insert(0, here)
    import run_places
    import runs
    return run_places, runs


def begin_runs(action, directory, environ=None):
    """A person's typed `runs allow <directory>` or `runs remove <directory>`: the change to this
    machine's run places, made here (a file of the plugin's own, written in milliseconds), never by an
    agent; the one line for the person. The supervisor sends DevStride the repository names on its
    next pass."""
    run_places, runs = run_modules()
    environ = os.environ if environ is None else environ
    directory = (directory or "").strip()
    if not directory:
        return "DevStride: type /devstride:machine runs %s <directory>." % action
    if action == "allow":
        return run_places.allow(directory, environ)
    return run_places.remove(directory, lambda path: runs.busy_in(path, environ), environ,
                             forget=lambda path: runs.forget_in(path, environ))


def runs_command(rest, environ=None):
    """`runs list` (the skill's read) and `runs check` (doctor's): allow and remove are typed by a person."""
    run_places, runs = run_modules()
    environ = os.environ if environ is None else environ
    if rest == ["check"]:
        lines = run_places.check_lines(environ)
        if portable.IS_WINDOWS:  # said before anyone tries: a start would be refused for the same reason
            reason = portable.native_claude()[1]
            if not reason and portable.bash() == "bash":
                reason = "Git for Windows was not found; unattended runs need its bash: install Git for Windows"
            if reason:
                lines.append("RUNS: %s" % reason)
        print("\n".join(lines))
        return 0
    if rest != ["list"]:
        print("usage: machine.py runs list | runs check  (type /devstride:machine runs allow <directory> or runs "
              "remove <directory> to change the list)", file=sys.stderr)
        return 2
    print("\n".join(run_places.list_lines(lambda path: runs.doing_in(path, environ), environ)))
    return 0


def begin_supervisor(action, environ=None):
    """Start `supervisor install` or `remove`, detached; the one line for the person (the hook's)."""
    if platform() not in SYSTEMS:
        return "DevStride: the supervisor is not available on this system."
    spawn("supervisor", action, "--notify")
    if action == "install":
        return ("DevStride: setting up the supervisor that keeps this machine connected to DevStride. Your next prompt "
                "shows how it went, or type /devstride:machine supervisor status.")
    return "DevStride: removing the supervisor. Your next prompt shows how it went."


def supervisor_command(rest, environ=None):
    environ = os.environ if environ is None else environ
    action, flags = (rest[0], rest[1:]) if rest else (None, [])
    if action == "status" and not flags:
        print("\n".join(supervisor_lines(environ)))
        return 0
    notify = "--notify" in flags
    flags = [flag for flag in flags if flag != "--notify"]
    if action == "install":
        dry_run, system = False, None
        while flags:
            flag = flags.pop(0)
            if flag == "--dry-run":
                dry_run = True
            elif flag == "--platform" and flags and flags[0] in SYSTEMS:
                system = flags.pop(0)
            else:
                return usage()
        if system and not dry_run:
            return usage()
        line, code = supervisor_install(dry_run, system, environ)
    elif action == "remove" and not flags:
        line, code = supervisor_remove(environ)
    else:
        return usage()
    print(line)
    if notify:
        store.leave_notice(line, environ)
    return code


def main(argv):
    try:
        if argv[:1] == ["supervisor"]:
            return supervisor_command(argv[1:])
        if argv[:1] == ["runs"]:
            return runs_command(argv[1:])
        if argv == ["enroll", "--wait"]:
            return wait()
        if argv == ["enroll"]:
            return terminal_enroll()
        if argv in (["status"], ["status", "--check"]):
            return status(check=argv[1:] == ["--check"])
        if argv[:1] == ["unenroll"]:
            rest, slug, notify = argv[1:], None, False
            while rest:
                flag = rest.pop(0)
                if flag == "--organization" and rest:
                    slug = rest.pop(0)
                elif flag == "--notify":
                    notify = True
                else:
                    raise SystemExit(usage())
            return unenroll(slug, notify)
        if argv == ["refresh"]:
            return refresh()
        if argv == ["health"]:
            return health()
        return usage()
    except (store.Refused, OSError) as error:
        print("machine: %s" % (str(error) or "the plugin's folder cannot be written"), file=sys.stderr)
        return 2


def key_organization(environ, cwd):
    """(organization id, slug) of this folder's personal key, or None: the session's organization
    when its whoami has not named one."""
    top, here = None, os.path.realpath(cwd)
    while True:
        if os.path.exists(os.path.join(here, ".git")):
            top = here
            break
        parent = os.path.dirname(here)
        if parent == here:
            break
        here = parent
    try:
        creds = connection.credentials(environ, connection.config_file(environ),
                                       connection.project_places(top, os.path.realpath(cwd)))
    except Exception:
        return None
    return creds.get("DEVSTRIDE_ORG_ID"), creds.get("DEVSTRIDE_ORG_SLUG")


def health(environ=None):
    """MACHINE HEALTH: <word> [(<organization>)], then FIX: the one command to type: whether this
    machine is enrolled in the session's organization (a personal key does not count) and, where a
    service manager runs it, its supervisor installed, running and connected. No network."""
    environ = os.environ if environ is None else environ
    sid = environ.get("CLAUDE_CODE_SESSION_ID") or None
    word, info = machine_health.state(environ, sid, key_org=lambda: key_organization(environ, os.getcwd()))
    print("MACHINE HEALTH: %s%s" % (word, (" (%s)" % info["organization"]) if info.get("organization") else ""))
    enrollments = machine_health.enrollments(environ)
    if len(enrollments) > 1:
        for enrollment in enrollments:
            print("ENROLLED: %s (owner %s)" % (enrollment["organizationSlug"] or "unknown", enrollment["username"] or "unknown"))
    sentence = machine_health.line(word, info)
    if sentence:
        print("SAYS: %s" % sentence[len("DevStride: "):])
    if info.get("fix"):
        print("FIX: type %s" % info["fix"])
    return 0


def usage():
    print("usage: machine.py status [--check] | health | unenroll [--organization <slug>] | enroll | supervisor install "
          "[--dry-run] | supervisor remove | supervisor status | runs list | runs check", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
