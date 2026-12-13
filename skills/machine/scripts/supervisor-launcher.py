# devstride-plugin supervisor launcher: managed v1. DELETE THIS LINE to take ownership: /devstride:machine supervisor install only ever replaces, and remove only ever deletes, a file that still carries it.
"""supervisor-launcher.py — what the service manager runs to keep this machine connected to DevStride:
python3 and the standard library only.

`/devstride:machine supervisor install` copies this file into the plugin's configuration folder
(beside supervisor.json) and points a per-user LaunchAgent (macOS), systemd user unit (Linux) or
scheduled task (Windows, else a start-at-sign-in entry) at it. It lives outside the plugin, because
the plugin's own folder is versioned and an update moves it.

  start    start the supervisor of the plugin copy this machine's sessions last loaded: the newest
           session record the plugin's session-start hook writes in
           ${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/sessions/, read only when that folder and the
           file are this user's own, are not links and are writable by nobody else, and only when its
           `root` holds skills/machine/scripts/supervisor.py and is an installed copy (inside Claude
           Code's plugin cache) or the copy recorded at install: a `claude --plugin-dir` trial of a
           working copy never moves the service onto it. With no usable record, the copy recorded
           at install (supervisor.json). With neither, one line in the supervisor's log, a five-minute
           wait, and exit: the service manager tries again.

           On macOS and Linux it becomes the supervisor (the service manager restarts it). On Windows,
           where nothing restarts a program that ends, it stays running, hidden (pythonw.exe), holding
           launcher.lock beside the supervisor's log so only one runs: it starts the supervisor with the
           Python recorded at install (python.exe, so its children share one hidden console) and the
           folders and address recorded with it, waits for it to end, and starts it again after 10
           seconds, doubling to 60 while it keeps ending within a minute; with no copy found it waits
           five minutes and looks again, never ending by itself.

The supervisor imports this file to ask `choose` once a minute, and leaves when the answer is a
different copy, so a plugin update restarts it without any command. DEVSTRIDE_SUPERVISOR_LAUNCH_WAIT
(seconds to wait when no copy is found), DEVSTRIDE_SUPERVISOR_LAUNCH_THROTTLE (the shortest wait
between two starts) and DEVSTRIDE_SUPERVISOR_LAUNCH_RESIDENT (the Windows way, on macOS or Linux,
only beside DEVSTRIDE_TEST_SERVICE_MANAGERS) exist for the tests only.
"""
import json
import os
import stat
import subprocess
import sys
import time

REL = "skills/machine/scripts/supervisor.py"
RECORD_LIMIT = 16384
WAIT = 300
THROTTLE, THROTTLE_MAX, QUICK = 10, 60, 60  # seconds: between starts, at most, and a run that ended too soon
WINDOWS = os.name == "nt"
NO_WINDOW = 0x08000000  # CREATE_NO_WINDOW: a console of its own that is never shown
RECORDED_ENV = ("XDG_CONFIG_HOME", "XDG_CACHE_HOME", "CLAUDE_CONFIG_DIR", "DEVSTRIDE_BASE_URL")


def config_folder(environ):
    if os.name == "nt" and environ.get("APPDATA"):
        return os.path.join(environ["APPDATA"], "devstride-plugin")
    return os.path.join(environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config"), "devstride-plugin")


def cache_folder(environ):
    return os.path.join(environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache"), "devstride-plugin")


def trusted(path, folder=False):
    """This user's own, not a link, writable by nobody else (and a folder or a file, as asked)."""
    try:
        info = os.lstat(path)
    except OSError:
        return False
    if stat.S_ISLNK(info.st_mode) or not (stat.S_ISDIR(info.st_mode) if folder else stat.S_ISREG(info.st_mode)):
        return False
    if hasattr(os, "getuid") and info.st_uid != os.getuid():
        return False
    return os.name == "nt" or not info.st_mode & 0o022


def read_json(path):
    if not trusted(path):
        return None
    try:
        with open(path, "rb") as handle:
            values = json.loads(handle.read(RECORD_LIMIT + 1)[:RECORD_LIMIT].decode("utf-8"))
    except (OSError, ValueError):
        return None
    return values if isinstance(values, dict) else None


def usable(root):
    return isinstance(root, str) and os.path.isabs(root) and os.path.isfile(os.path.join(root, REL))


def same(path):
    """A path as compared: real, and in Windows' own case and slashes (nothing changes elsewhere)."""
    return os.path.normcase(os.path.realpath(path))


def plugin_cache(environ):
    """Claude Code's plugin cache, where every installed copy lives, ending in a separator."""
    home = environ.get("CLAUDE_CONFIG_DIR") or os.path.join(os.path.expanduser("~"), ".claude")
    return os.path.join(same(home), "plugins", "cache", "")


def followable(root, environ, kept):
    """An installed copy, or the very copy recorded at install (`kept`)."""
    real = same(root)
    return real.startswith(plugin_cache(environ)) or (isinstance(kept, str) and real == same(kept))


def newest_record(environ, kept=None):
    """The `root` of the newest session record whose copy ships the supervisor and may be followed, or None."""
    sessions = os.path.join(cache_folder(environ), "sessions")
    if not trusted(sessions, folder=True):
        return None
    try:
        names = os.listdir(sessions)
    except OSError:
        return None
    best = None
    for name in names:
        if not name.endswith(".json") or name.startswith("."):
            continue
        record = read_json(os.path.join(sessions, name))
        if not record or not usable(record.get("root")) or not followable(record["root"], environ, kept):
            continue
        at = record.get("at")
        at = at if isinstance(at, (int, float)) and not isinstance(at, bool) else 0
        if best is None or at > best[0]:
            best = (at, record["root"])
    return best[1] if best else None


def installed(environ):
    """supervisor.json, written at install: {"root", "python", "installedAt"}, or {}."""
    folder = config_folder(environ)
    if not trusted(folder, folder=True):
        return {}
    return read_json(os.path.join(folder, "supervisor.json")) or {}


def choose(environ=None):
    """The plugin copy to run: the newest session record's, else the one recorded at install, else None."""
    environ = os.environ if environ is None else environ
    root = installed(environ).get("root")
    found = newest_record(environ, root)
    if found:
        return found
    return root if usable(root) else None


def note(line, environ):
    try:
        folder = os.path.join(cache_folder(environ), "supervisor")
        os.makedirs(folder, mode=0o700, exist_ok=True)
        fd = os.open(os.path.join(folder, "supervisor.log"), os.O_WRONLY | os.O_CREAT | os.O_APPEND | getattr(os, "O_NOFOLLOW", 0), 0o600)
        try:
            os.write(fd, ("%s launcher: %s\n" % (time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), line)).encode("utf-8"))
        finally:
            os.close(fd)
    except OSError:
        pass


def started(pid):
    """A process's start time in whole epoch seconds; 0 when unknown (the plugin's portable.started,
    written here because this copy imports nothing from the plugin)."""
    if not WINDOWS:
        import calendar
        try:
            out = subprocess.run(["ps", "-o", "lstart=", "-p", str(pid)], capture_output=True, text=True,
                                 timeout=1, env=dict(os.environ, LC_ALL="C", TZ="UTC0"))
            return calendar.timegm(time.strptime(" ".join(out.stdout.split()), "%a %b %d %H:%M:%S %Y"))
        except Exception:
            return 0
    try:
        import ctypes
        from ctypes import wintypes
        k32 = ctypes.WinDLL("kernel32", use_last_error=True)
        k32.OpenProcess.restype = wintypes.HANDLE
        k32.OpenProcess.argtypes = (wintypes.DWORD, wintypes.BOOL, wintypes.DWORD)
        k32.CloseHandle.argtypes = (wintypes.HANDLE,)
        handle = k32.OpenProcess(0x1000, False, pid)
        if not handle:
            return 0
        try:
            times = [wintypes.FILETIME() for _ in range(4)]
            if not k32.GetProcessTimes(handle, *[ctypes.byref(t) for t in times]):
                return 0
            ticks = (times[0].dwHighDateTime << 32) | times[0].dwLowDateTime
            return int(ticks // 10000000 - 11644473600)
        finally:
            k32.CloseHandle(handle)
    except Exception:
        return 0


def hold(fd):
    """Take launcher.lock without waiting; False when another launcher holds it. Released when this
    process ends, however it ends."""
    try:
        import msvcrt
    except ImportError:
        import fcntl
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return True
        except OSError:
            return False
    try:
        os.lseek(fd, 0, os.SEEK_SET)
        msvcrt.locking(fd, msvcrt.LK_NBLCK, 1)
        return True
    except OSError:
        return False


def child_python(record):
    """The Python the supervisor runs under: the one recorded at install, and always python.exe, never
    pythonw.exe, so it owns a hidden console that git, bash and Claude Code share."""
    python = record.get("python")
    if not (isinstance(python, str) and os.path.isfile(python)):
        python = sys.executable
    folder, name = os.path.split(python)
    return os.path.join(folder, "python.exe") if name.lower() == "pythonw.exe" else python


def child_env(record, environ):
    """This process's environment and the folders and address recorded at install (what a scheduled
    task cannot carry itself)."""
    env = dict(environ)
    recorded = record.get("env")
    if isinstance(recorded, dict):
        env.update({name: value for name, value in recorded.items() if name in RECORDED_ENV and isinstance(value, str)})
    return env


def resident(environ, sleep=time.sleep, clock=time.monotonic, rounds=None):
    """The Windows launcher (see the module's text): it never returns while it holds the lock, unless
    `rounds` (the tests') counts its starts down to nothing."""
    if sys.stdout is None or sys.stderr is None:  # pythonw.exe gives none: nothing may print into the void
        null = open(os.devnull, "w")
        sys.stdout, sys.stderr = sys.stdout or null, sys.stderr or null
    folder = os.path.join(cache_folder(environ), "supervisor")
    try:
        os.makedirs(folder, mode=0o700, exist_ok=True)
        fd = os.open(os.path.join(folder, "launcher.lock"), os.O_RDWR | os.O_CREAT | getattr(os, "O_BINARY", 0), 0o600)
    except OSError:
        return 1
    if not hold(fd):
        os.close(fd)
        return 0  # another launcher runs: it looks after the supervisor
    try:
        with open(os.path.join(folder, "launcher.json"), "w", encoding="utf-8") as handle:
            json.dump({"pid": os.getpid(), "started": started(os.getpid())}, handle)
    except OSError:
        pass
    try:
        return keep_running(environ, sleep, clock, rounds)
    finally:
        os.close(fd)  # the lock goes with it


def keep_running(environ, sleep, clock, rounds):
    throttle = max(0.0, float(environ.get("DEVSTRIDE_SUPERVISOR_LAUNCH_THROTTLE") or THROTTLE))
    delay = throttle
    while rounds is None or rounds > 0:
        root = choose(environ)
        if not root:
            note("no plugin copy with a supervisor was found; looking again in five minutes", environ)
            sleep(float(environ.get("DEVSTRIDE_SUPERVISOR_LAUNCH_WAIT") or WAIT))
            if rounds is not None:
                rounds -= 1
            continue
        if rounds is not None:
            rounds -= 1
        record = installed(environ)
        begun = clock()
        try:
            child = subprocess.Popen([child_python(record), os.path.join(root, REL), "run"], env=child_env(record, environ),
                                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                     close_fds=True, **({"creationflags": NO_WINDOW} if WINDOWS else {}))
            child.wait()
        except OSError as error:
            note("the supervisor could not be started (%s)" % type(error).__name__, environ)
        if clock() - begun < QUICK:
            wait, delay = delay, min(throttle * THROTTLE_MAX / THROTTLE, delay * 2)  # 10, 20, 40, then 60
        else:
            wait, delay = throttle, throttle
        sleep(wait)
    return 0


def main(argv, environ=None):
    environ = os.environ if environ is None else environ
    if argv != ["start"]:
        print("usage: supervisor-launcher.py start  (run by the service /devstride:machine supervisor install sets up)", file=sys.stderr)
        return 2
    if WINDOWS or (environ.get("DEVSTRIDE_SUPERVISOR_LAUNCH_RESIDENT") == "1" and environ.get("DEVSTRIDE_TEST_SERVICE_MANAGERS")):
        return resident(environ)  # Windows has no execv that keeps the process: nothing would restart it
    root = choose(environ)
    if not root:
        note("no plugin copy with a supervisor was found; trying again in five minutes", environ)
        time.sleep(float(environ.get("DEVSTRIDE_SUPERVISOR_LAUNCH_WAIT") or WAIT))
        return 1
    script = os.path.join(root, REL)
    os.execv(sys.executable, [sys.executable, script, "run"])
    return 1  # not reached


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
