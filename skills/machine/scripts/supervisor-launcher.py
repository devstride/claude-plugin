# devstride-plugin supervisor launcher: managed v1. DELETE THIS LINE to take ownership: /devstride:machine supervisor install only ever replaces, and remove only ever deletes, a file that still carries it.
"""supervisor-launcher.py — what the service manager runs to keep this machine connected to DevStride:
python3 and the standard library only.

`/devstride:machine supervisor install` copies this file into the plugin's configuration folder
(beside supervisor.json) and points a per-user LaunchAgent (macOS) or systemd user unit (Linux) at it.
It lives outside the plugin, because the plugin's own folder is versioned and an update moves it.

  start    start the supervisor of the plugin copy this machine's sessions last loaded: the newest
           session record the plugin's session-start hook writes in
           ${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/sessions/, read only when that folder and the
           file are this user's own, are not links and are writable by nobody else, and only when its
           `root` holds skills/machine/scripts/supervisor.py and is an installed copy (inside Claude
           Code's plugin cache) or the copy recorded at install: a `claude --plugin-dir` trial of a
           working copy never moves the service onto it. With no usable record, the copy recorded
           at install (supervisor.json). With neither, one line in the supervisor's log, a five-minute
           wait, and exit: the service manager tries again.

The supervisor imports this file to ask `choose` once a minute, and leaves when the answer is a
different copy, so a plugin update restarts it without any command. DEVSTRIDE_SUPERVISOR_LAUNCH_WAIT
(seconds to wait when no copy is found) exists for the tests only.
"""
import json
import os
import stat
import sys
import time

REL = "skills/machine/scripts/supervisor.py"
RECORD_LIMIT = 16384
WAIT = 300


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


def plugin_cache(environ):
    """Claude Code's plugin cache, where every installed copy lives, ending in a separator."""
    home = environ.get("CLAUDE_CONFIG_DIR") or os.path.join(os.path.expanduser("~"), ".claude")
    return os.path.join(os.path.realpath(home), "plugins", "cache", "")


def followable(root, environ, kept):
    """An installed copy, or the very copy recorded at install (`kept`)."""
    real = os.path.realpath(root)
    return real.startswith(plugin_cache(environ)) or (isinstance(kept, str) and real == os.path.realpath(kept))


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


def main(argv, environ=None):
    environ = os.environ if environ is None else environ
    if argv != ["start"]:
        print("usage: supervisor-launcher.py start  (run by the service /devstride:machine supervisor install sets up)", file=sys.stderr)
        return 2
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
