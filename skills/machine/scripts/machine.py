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
                   approved, on macOS and Linux it also installs the supervisor (supervisor install,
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
  supervisor install [--dry-run [--platform darwin|linux]] [--notify]
                   keep this machine connected to DevStride with no session open (supervisor.py): copy
                   supervisor-launcher.py and write supervisor.json (this copy and this Python) in the
                   configuration folder, write a per-user LaunchAgent
                   (~/Library/LaunchAgents/com.devstride.plugin.supervisor.plist) on macOS or a systemd
                   user unit (${XDG_CONFIG_HOME:-~/.config}/systemd/user/devstride-plugin-supervisor.service)
                   on Linux, load it, wait up to 15 seconds for the supervisor's status file and say in
                   one line how the machine is connected. Safe to run again: it rewrites and reloads.
                   On Linux it prints `loginctl enable-linger <user>` and never runs it. On Windows: one
                   line saying it is not available there, exit 0. --dry-run prints every file it would
                   write and every command it would run and changes nothing (--platform picks the system
                   it prints for). --notify (the hook's) also leaves the line for the next hook event.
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
    """The enrolled line, and on macOS or Linux the supervisor's install right after it, as ONE notice
    (the notice is one slot: a second writer would replace the first). Installed where there is no
    service file and the person did not remove one, or where the plugin's own is installed but not
    running; never over the person's own service file, and never again where one runs (it finds the
    new enrollment within a minute by itself)."""
    if platform() not in ("darwin", "linux"):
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
# Set by the tests that put stand-ins for launchctl and systemctl first on PATH: only then may a test
# enrollment set up a supervisor after its approval.
TEST_MANAGERS = "DEVSTRIDE_TEST_SERVICE_MANAGERS"
NOT_ON_WINDOWS = ("DevStride: the supervisor is not available on Windows in this version. This machine still reports "
                  "its sessions while they run.")


def supervisor_module():
    import importlib.util
    spec = importlib.util.spec_from_file_location("devstride_supervisor", os.path.join(os.path.dirname(SCRIPT), "supervisor.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def service_path(system, environ):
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


def load_commands(system, path):
    if system == "darwin":
        domain = "gui/%d" % portable.uid()
        return [(["launchctl", "bootout", "%s/%s" % (domain, LABEL)], False), (["launchctl", "bootstrap", domain, path], True)]
    return [(["systemctl", "--user", "daemon-reload"], True), (["systemctl", "--user", "enable", "--now", UNIT], True),
            (["systemctl", "--user", "restart", UNIT], True)]


def unload_commands(system):
    if system == "darwin":
        return [(["launchctl", "bootout", "gui/%d/%s" % (portable.uid(), LABEL)], False)]
    return [(["systemctl", "--user", "disable", "--now", UNIT], False), (["systemctl", "--user", "daemon-reload"], False)]


def run_commands(commands):
    """None when every command that must succeed did, else the failing command's words."""
    for argv, needed in commands:
        try:
            done = subprocess.run(argv, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=30)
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
        with open(path, encoding="utf-8", errors="replace") as handle:
            return mark in handle.read(4096)
    except OSError:
        return False


def write_plain(path, text, mode):
    """Write a file whole, through a new temporary file replaced into place (never through a link)."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    temporary = "%s.%d.tmp" % (path, os.getpid())
    fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL | portable.flags("O_NOFOLLOW"), mode)
    try:
        os.write(fd, text.encode("utf-8"))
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
    if system not in ("darwin", "linux"):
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
    if system not in ("darwin", "linux"):
        return NOT_ON_WINDOWS if system == "windows" else "DevStride: the supervisor is not available on this system.", 0
    python, launcher, record = sys.executable, launcher_path(environ), record_path(environ)
    template = os.path.join(os.path.dirname(SCRIPT), LAUNCHER_NAME)
    path, env = service_path(system, environ), service_env(environ)
    text = plist_text(python, launcher, env) if system == "darwin" else unit_text(python, launcher, env)
    commands = load_commands(system, path)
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
    status = supervisor_module()
    values = None
    deadline = started + INSTALL_WAIT
    while time.time() < deadline:
        values = status.read_status(environ)
        if settled(values, started):
            break
        time.sleep(0.25)
    if not (isinstance(values, dict) and isinstance(values.get("startedAt"), (int, float)) and values["startedAt"] >= started - 1):
        line = ("DevStride: the supervisor is installed but did not report within %g seconds. Type /devstride:machine "
                "supervisor status, or read %s." % (INSTALL_WAIT, status.log_path(environ)))
        code = 1
    else:
        line, code = outcome(values), 0
    if kept:
        line += " (Your own %s was kept as it is.)" % launcher
    if system == "linux":
        line += (" To keep it connected while nobody is logged in, run `loginctl enable-linger %s` yourself." % user_name())
    return line, code


def supervisor_remove(environ=None, system=None):
    environ = os.environ if environ is None else environ
    system = system or platform()
    if system not in ("darwin", "linux"):
        return NOT_ON_WINDOWS if system == "windows" else "DevStride: the supervisor is not available on this system.", 0
    path, launcher = service_path(system, environ), launcher_path(environ)
    removed, kept = [], []
    if marked(path, SERVICE_MARK):
        run_commands(unload_commands(system))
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
        print("\n".join(run_places.check_lines(environ)))
        return 0
    if rest != ["list"]:
        print("usage: machine.py runs list | runs check  (type /devstride:machine runs allow <directory> or runs "
              "remove <directory> to change the list)", file=sys.stderr)
        return 2
    print("\n".join(run_places.list_lines(lambda path: runs.doing_in(path, environ), environ)))
    return 0


def begin_supervisor(action, environ=None):
    """Start `supervisor install` or `remove`, detached; the one line for the person (the hook's)."""
    if platform() not in ("darwin", "linux"):
        return NOT_ON_WINDOWS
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
            elif flag == "--platform" and flags and flags[0] in ("darwin", "linux"):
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
    machine is enrolled in the session's organization (a personal key does not count) and, on macOS
    and Linux, its supervisor installed, running and connected. No network."""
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
