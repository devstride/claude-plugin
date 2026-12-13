#!/usr/bin/env python3
"""skills/build-item/scripts/machine_health.py — whether this computer is enrolled in the session's
DevStride organization and whether its supervisor is installed, running and
connected: one word, from this machine's own files only. No network, and nothing but the standard
library, so it is cheap enough for every prompt and every status-line redraw (the status line
compiles this file in its own process, never importing it).

Read by hooks/presence.py (the reminder at every prompt a person types), the status line's Machine
segment (skills/setup/references/statusline.sh) and `machine.py health` (doctor and setup). The
person's own unenroll or supervisor remove never changes the answer: only switching reporting off
silences what is said about it, and that is each caller's to check.

  ok                  enrolled, and the supervisor running and connected where a service manager runs it
  not-enrolled        no enrollment in the session's organization (a personal key does not count)
  other-owner         enrolled in the session's organization, but for another member than the one the
                      session's own whoami named
  waiting             an enrollment started here is waiting for the person's approval in the browser
  no-supervisor       enrolled, and no supervisor service is installed
  supervisor-stopped  enrolled, and the plugin's supervisor service is installed but not running
  not-connected       enrolled, and the supervisor runs but is not connected for the organization
                      (DevStride no longer takes the key, or it has not checked in for minutes)

The session's organization is the one its own whoami named, else the one a personal key names (the
caller passes it), else unknown: then any enrollment counts as enrolled. A service file without the
plugin's managed marker is the person's own, never judged stopped or not connected. A Linux system not
run by systemd (a container, WSL without systemd), or an account whose systemd user manager is not
running (no login session), has nothing to run a supervisor, so only the enrollment half applies
there. On Windows the service file is the scheduled task's definition the plugin keeps; where Windows
refused the supervisor, no file and a declined marker read ok, so nobody is reminded at every prompt
of what they cannot change; a supervisor the person removed is reminded of, as on macOS and Linux. The files are read the way the
plugin writes them (skills/build-item/scripts/reporter_credential.py, skills/machine/scripts/
machine.py and supervisor.py); one that cannot be read counts as absent.
"""
import json
import os
import sys
import time

ENROLL_SECONDS = 600     # reporter_credential.ENROLL_SECONDS: an approval left longer has lapsed
STALE = 120              # a running supervisor rewrites its status every 10 s; this long without is stopped
GRACE = 90               # just installed, started or enrolled: not judged yet
CHECK_IN_STALE = 180     # a supervisor checks in every minute; this long without is not connected
SERVICE_MARK = "devstride-plugin supervisor: managed"  # machine.SERVICE_MARK
TASK_FILE = "devstride-plugin-supervisor.task.xml"   # machine.TASK_FILE: Windows keeps its task's definition here
TASK_ENCODING = "utf-16"                              # machine.TASK_ENCODING: the one encoding that file is read in
LABEL = "com.devstride.plugin.supervisor"
UNIT = "devstride-plugin-supervisor.service"
ENROLL = "/devstride:machine enroll"
INSTALL = "/devstride:machine supervisor install"
UNHEALTHY = ("not-enrolled", "other-owner", "waiting", "no-supervisor", "supervisor-stopped", "not-connected")


def system():
    if sys.platform.startswith("win"):
        return "windows"
    if sys.platform == "darwin":
        return "darwin"
    return "linux" if sys.platform.startswith("linux") else sys.platform[:32]


def config_folder(environ):
    if system() == "windows" and environ.get("APPDATA"):
        return os.path.join(environ["APPDATA"], "devstride-plugin")
    return os.path.join(environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config"), "devstride-plugin")


def cache_folder(environ):
    return os.path.join(environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache"), "devstride-plugin")


def service_path(name, environ):
    if name == "windows":
        return os.path.join(config_folder(environ), TASK_FILE)
    if name == "darwin":
        return os.path.join(os.path.expanduser("~"), "Library", "LaunchAgents", LABEL + ".plist")
    base = environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return os.path.join(base, "systemd", "user", UNIT)


def read(path, limit=65536):
    """A small JSON object from a regular file (never through a link), or None."""
    try:
        if os.path.islink(path) or not os.path.isfile(path):
            return None
        with open(path, encoding="utf-8") as handle:
            values = json.loads(handle.read(limit))
        return values if isinstance(values, dict) else None
    except (OSError, ValueError):
        return None


def text(value):
    return value if isinstance(value, str) and value else None


def number(value):
    return value if isinstance(value, (int, float)) and not isinstance(value, bool) else None


def enrollments(environ):
    """[{organizationId, organizationSlug, username, at}] for each organization this machine is enrolled in."""
    where = os.path.join(config_folder(environ), "machines")
    try:
        names = sorted(name for name in os.listdir(where) if name.endswith(".json"))
    except OSError:
        return []
    found = []
    for name in names:
        path = os.path.join(where, name)
        values = read(path)
        if values and text(values.get("organizationId")) and text(values.get("apiKey")) and text(values.get("secret")):
            try:
                at = os.lstat(path).st_mtime
            except OSError:
                at = 0
            found.append({"organizationId": values["organizationId"], "organizationSlug": text(values.get("organizationSlug")),
                          "username": text(values.get("username")), "at": at})
    return found


def waiting(environ, now):
    values = read(os.path.join(config_folder(environ), "enroll.pending.json"))
    started = number(values.get("startedAt")) if values else None
    return started is not None and now - started <= ENROLL_SECONDS


def session_org(sid, environ):
    if not (isinstance(sid, str) and sid and "/" not in sid and "\\" not in sid and not sid.startswith(".")):
        return None
    values = read(os.path.join(cache_folder(environ), "session-org", sid + ".json"))
    if values and text(values.get("organizationId")):
        return (values["organizationId"], text(values.get("organizationSlug")), text(values.get("username")))
    return None


def supervised(name, environ):
    """Whether this account has a service manager the plugin's supervisor can be installed under: on
    Linux, systemd running the system and this account's own user manager running. macOS and
    Windows (a scheduled task of the person's own) always have one."""
    if name in ("darwin", "windows"):
        return True
    if name != "linux":
        return False
    if environ.get("DEVSTRIDE_TEST_SERVICE_MANAGERS"):
        return True  # a test with stand-ins for the service managers (machine.TEST_MANAGERS)
    # `systemctl --user` reaches the user manager only through this account's XDG_RUNTIME_DIR.
    runtime = environ.get("XDG_RUNTIME_DIR") or ""
    try:
        owned = bool(runtime) and os.stat(runtime).st_uid == os.getuid()
    except (OSError, AttributeError):
        owned = False
    return owned and os.path.isdir("/run/systemd/system") and os.path.isdir(os.path.join(runtime, "systemd"))


def managed(path):
    try:
        if os.path.islink(path):
            return False
        encoding = TASK_ENCODING if path.endswith(TASK_FILE) else "utf-8"
        with open(path, encoding=encoding, errors="replace") as handle:
            return SERVICE_MARK in handle.read(4096)
    except OSError:
        return False


def alive(pid):
    if not isinstance(pid, int) or isinstance(pid, bool) or pid <= 1:
        return False
    if system() == "windows":
        return windows_alive(pid)
    try:
        os.kill(pid, 0)
        return True
    except PermissionError:
        return True
    except OSError:
        return False


def windows_alive(pid):
    """Asked of the system directly (portable.alive's logic, written here because the status line
    compiles this file alone): on Windows os.kill(pid, 0) would send a Ctrl+C instead."""
    try:
        import ctypes
        from ctypes import wintypes
        k32 = ctypes.WinDLL("kernel32", use_last_error=True)
        k32.OpenProcess.restype = wintypes.HANDLE
        k32.OpenProcess.argtypes = (wintypes.DWORD, wintypes.BOOL, wintypes.DWORD)
        k32.CloseHandle.argtypes = (wintypes.HANDLE,)
        handle = k32.OpenProcess(0x1000, False, pid)  # PROCESS_QUERY_LIMITED_INFORMATION
        if not handle:
            return ctypes.get_last_error() == 5  # access denied: it exists
        try:
            code = wintypes.DWORD()
            return bool(k32.GetExitCodeProcess(handle, ctypes.byref(code))) and code.value == 259  # STILL_ACTIVE
        finally:
            k32.CloseHandle(handle)
    except Exception:
        return False


def age(path, now):
    try:
        return now - os.lstat(path).st_mtime
    except OSError:
        return None


def state(environ=None, sid=None, key_org=None, now=None):
    """(word, {"organization": slug or None, "fix": the one command to type, or None})."""
    environ = os.environ if environ is None else environ
    now = time.time() if now is None else now
    seen = session_org(sid, environ)
    org_id = slug = user = None
    if seen:
        org_id, slug, user = seen
    elif key_org:
        try:
            key = key_org()  # (organization id, slug) of a personal key: asked only when it matters
        except Exception:
            key = None
        if key and text(key[0]):
            org_id, slug = key[0], text(key[1])
    rows = enrollments(environ)
    if org_id:
        mine = [row for row in rows if row["organizationId"] == org_id]
    else:
        mine = rows  # the organization is not known yet: any enrollment counts
    if user and mine and mine[0]["username"] != user:
        return "other-owner", other_owner(mine[0]["organizationSlug"] or slug, mine[0]["username"], user)
    if not mine:
        if waiting(environ, now):
            return "waiting", {"organization": slug, "fix": None}
        return "not-enrolled", {"organization": slug, "fix": ENROLL}
    slug = slug or (mine[0]["organizationSlug"] if len(mine) == 1 else None)
    name = system()
    if not supervised(name, environ):
        return "ok", {"organization": slug, "fix": None}  # no service manager here to run a supervisor
    path = service_path(name, environ)
    if not os.path.lexists(path):
        declined = read(os.path.join(config_folder(environ), "supervisor.declined.json")) or {}
        if name == "windows" and declined.get("reason") == "refused":
            # Windows refused it (no tier was allowed): nothing the person can do, so no reminder at every
            # prompt; doctor reads it as N/A. A removal is reminded of, as on macOS and Linux.
            return "ok", {"organization": slug, "fix": None}
        return "no-supervisor", {"organization": slug, "fix": INSTALL}
    own = not managed(path)  # the person's own service: never judged stopped or not connected, never touched
    status = read(os.path.join(cache_folder(environ), "supervisor", "status.json"), limit=1048576) or {}
    updated, started = number(status.get("updatedAt")), number(status.get("startedAt")) or 0
    if not (alive(status.get("pid")) and updated is not None and now - updated < STALE):
        if own:
            return "ok", {"organization": slug, "fix": None}
        installed = age(path, now)
        if installed is not None and installed < GRACE:
            return "ok", {"organization": slug, "fix": None}  # just installed
        return "supervisor-stopped", {"organization": slug, "fix": INSTALL}
    reports = [row for row in (status.get("enrollments") or []) if isinstance(row, dict)]
    for enrollment in mine:
        if now - started < GRACE or now - enrollment["at"] < GRACE + 60:
            continue  # the supervisor finds a new or renewed enrollment within a minute
        row = next((r for r in reports if r.get("organizationId") == enrollment["organizationId"]), None)
        where = enrollment["organizationSlug"] or slug
        if row is None:
            if own:
                continue
            return "not-connected", {"organization": where, "fix": INSTALL}
        if row.get("state") == "removed":
            if waiting(environ, now):
                return "waiting", {"organization": where, "fix": None}  # enrolled again: its approval waits
            return "not-connected", {"organization": where, "fix": ENROLL}
        if row.get("state") in ("connected", "off"):
            continue
        # The last answer of either kind: a check-in (every minute while not connected) or a pong (every
        # 10 s while connected, kept when the connection drops), so a dropped connection is not stale.
        answers = [value for value in (number(row.get("lastCheckIn")), number(row.get("lastPong"))) if value is not None]
        if own or (answers and now - max(answers) < CHECK_IN_STALE) or now - started < CHECK_IN_STALE:
            continue
        return "not-connected", {"organization": where, "fix": INSTALL}
    return "ok", {"organization": slug, "fix": None}


def other_owner(organization, owner, user):
    """What the other-owner word reports: the organization, its enrollment's owner, the session's member and the fix."""
    return {"organization": organization, "owner": owner, "user": user,
            "fix": "/devstride:machine unenroll --organization %s, then %s" % (organization, ENROLL)}


def line(word, info):
    """The person's one line for an unhealthy word, naming the one command to type; None for ok."""
    where = (" in %s" % info["organization"]) if info.get("organization") else ""
    if word == "not-enrolled":
        return ("DevStride: this machine is not enrolled%s, so it is not on the Fleet as one of your machines. "
                "Type %s to enroll it." % (where, ENROLL))
    if word == "other-owner":
        return ("DevStride: this machine is enrolled%s for %s, not for %s, the member this session is signed in as. "
                "Type %s." % (where, info.get("owner") or "another member", info.get("user") or "you", info["fix"]))
    if word == "waiting":
        return ("DevStride: this machine's enrollment is waiting for your approval in the browser. Type "
                "/devstride:machine status to see its link and check code again.")
    if word == "no-supervisor":
        return ("DevStride: this machine has no supervisor, so it is connected to DevStride only while a session runs. "
                "Type %s to keep it connected." % INSTALL)
    if word == "supervisor-stopped":
        return ("DevStride: this machine's supervisor is installed but not running, so it is not connected to DevStride. "
                "Type %s to start it again." % INSTALL)
    if word == "not-connected" and info.get("fix") == ENROLL:
        return "DevStride: DevStride no longer takes this machine's key%s. Type %s to enroll it again." % (where, ENROLL)
    if word == "not-connected":
        return ("DevStride: this machine's supervisor runs but has not checked in with DevStride%s for minutes. Type %s "
                "to restart it (/devstride:machine supervisor status says why)." % (where, INSTALL))
    return None


if __name__ == "__main__":
    print(state(sid=sys.argv[1] if len(sys.argv) > 1 else None)[0])
