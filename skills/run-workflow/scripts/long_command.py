#!/usr/bin/env python3
"""One way to run a long check and wait for it, so nobody writes a wait loop of their own.

A step that runs a check lasting minutes or hours cannot hold one shell call open that long. This
helper starts the command once, detached, under a small supervisor, and each `run` call then waits
a short while and answers how it stands. The same call, repeated, attaches to the same command: it
is never started twice.

    python3 -B long_command.py run  < request.json    start it, or attach to it, then wait a while
    python3 -B long_command.py stop < request.json    stop that one command and everything it started
    python3 -B long_command.py log  < request.json    more of its log (`lines`, default 200)

The request is one JSON object:
  command          the shell line, exactly as the repository's config names it (required)
  runId, stepId, attempt   the workflow step this is for (optional; without a runId a finished
                   result is never replayed, only a running command is attached to)
  tree             what the check is checking (a commit or tree id): a changed tree is a new run
  deadlineSeconds  the whole run's limit (default 10800, at most 21600)
  waitSeconds      how long this call waits (default 100, at most 540)
  fresh            true: run again a command whose result a caller has already had (while it is
                   still running, or its result is not yet given, the call attaches as usual)
  releaseClass     a release's class, `light` or `full`: the command gets it as RELEASE_CLASS
  releaseCommit    a release's commit id: the command gets it as RELEASE_COMMIT (never a variable
                   typed in front of the line, which no allow rule matches past)

The first line of the answer is the verdict, and the exit code differs for each:
  RUNNING …   exit 3   not finished and not a failure: run the same line again
  EXITED <n>  exit 0 when n is 0, else 1: the command's own status, then the end of its log
  DEADLINE    exit 1   the limit passed; the command was stopped
  GONE        exit 1   the command ended without a status (its supervisor vanished)
  STOPPED     exit 1   a `stop` ended it, or nobody waited on it for twenty minutes

Only a command the repository's config names as a check is run: a `verify.*` value, a
`preShipChecks[].command` or a release deploy check (`release.devDeployVerification`,
`release.deployApproval`, `release.deployVerification`). With a machine budget set (build-item's machine_budget.py), the
supervisor runs it through that budget's `run`, so it waits for a heavy-check slot. The command's liveness is a lock its supervisor holds, never a search of
the process list: a lock ends with its process, and cannot be fooled by a reused process id or by
another process whose command line holds the same text.
"""
import hashlib
import importlib.util
import json
import os
import re
import signal
import stat
import subprocess
import sys
import time

sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
PLUGIN_ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
HELPERS = os.path.join(os.path.dirname(os.path.dirname(HERE)), "build-item/scripts")
MACHINE_BUDGET = os.path.join(HELPERS, "machine_budget.py")
CONFIG_PATH = os.path.join(".claude", "ds-config.json")
DEFAULT_DEADLINE, MAX_DEADLINE = 10800, 21600
DEFAULT_WAIT, MAX_WAIT = 100, 540
TAIL_LINES, TAIL_BYTES = 40, 6000
LOG_LINES, LOG_MOST_LINES, LOG_BYTES = 200, 2000, 400000
STOP_GRACE = 6  # seconds a stopped command has to clean up before everything it started is ended
IDLE_SECONDS = 1200  # twenty minutes with no caller: the session that started it is gone
KEEP_SECONDS = 7 * 24 * 3600
KEY = re.compile(r"^[0-9a-f]{32}\Z")
COMMIT = re.compile(r"^(?:[0-9a-f]{7,40}|[0-9a-f]{64})\Z")
RELEASE_FIELDS = (("releaseClass", "RELEASE_CLASS"), ("releaseCommit", "RELEASE_COMMIT"))
DEPLOY_CHECKS = ("devDeployVerification", "deployApproval", "deployVerification")
START_GRACE = 15  # seconds a supervisor has to say it started before it is taken as gone
USAGE = "usage: long_command.py run|stop|log < request.json   (see the header of this file)"

_PORTABLE = None


def portable():
    """The plugin's cross-platform helper, loaded once by file path."""
    global _PORTABLE
    if _PORTABLE is None:
        spec = importlib.util.spec_from_file_location("devstride_portable", os.path.join(HELPERS, "portable.py"))
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        _PORTABLE = module
    return _PORTABLE


class Refuse(Exception):
    pass


def checkout_top():
    try:
        out = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True, timeout=10)
        top = out.stdout.strip()
        return os.path.realpath(top) if out.returncode == 0 and top else os.path.realpath(os.getcwd())
    except Exception:
        return os.path.realpath(os.getcwd())


def named_commands(top):
    """The commands the repository's config names as checks: every string under `verify`, each
    `preShipChecks[].command`, and the release's three deploy checks. Notes and other prose in the
    config are never runnable."""
    try:
        with open(os.path.join(top, CONFIG_PATH), encoding="utf-8") as handle:
            config = json.load(handle)
    except (OSError, ValueError):
        return set()
    found = set()

    def walk(value):
        if isinstance(value, str):
            found.add(value)
        elif isinstance(value, list):
            for item in value:
                walk(item)
        elif isinstance(value, dict):
            for key, item in value.items():
                if not str(key).startswith("_"):
                    walk(item)

    if isinstance(config, dict):
        walk(config.get("verify"))
        for check in config.get("preShipChecks") or []:
            if isinstance(check, dict) and isinstance(check.get("command"), str):
                found.add(check["command"])
        found.update(deploy_checks(config))
    return found


def deploy_checks(config):
    """The release's deploy checks the config names. Each is a poll of a deploy, not a heavy check,
    so it never waits for a machine budget's slot."""
    release = config.get("release") if isinstance(config, dict) and isinstance(config.get("release"), dict) else {}
    return {release[name] for name in DEPLOY_CHECKS if isinstance(release.get(name), str)}


def config_deploy_checks(top):
    try:
        with open(os.path.join(top, CONFIG_PATH), encoding="utf-8") as handle:
            return deploy_checks(json.load(handle))
    except (OSError, ValueError):
        return set()


def state_dir():
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    path = os.path.join(base, "devstride-plugin", "long-commands")
    real = os.path.realpath(path)
    plugin = os.path.realpath(PLUGIN_ROOT)
    if ".git" in real.split(os.sep) or real == plugin or real.startswith(plugin + os.sep):
        raise Refuse("the state folder would be inside a repository's git folder or the plugin")
    try:
        os.makedirs(path, mode=0o700, exist_ok=True)
        info = os.lstat(path)
        if not stat.S_ISDIR(info.st_mode) or info.st_uid != portable().uid():
            raise OSError("not this user's own directory")
        if info.st_mode & 0o077:
            os.chmod(path, 0o700)
    except OSError as error:
        raise Refuse("the state folder cannot be used: %s" % (error.strerror or error))
    return path


def read_request():
    try:
        request = json.loads(portable().stdin_text(1 << 20) or "")
    except ValueError:
        raise Refuse("the request is not JSON")
    if not isinstance(request, dict) or not isinstance(request.get("command"), str) or not request["command"].strip():
        raise Refuse("the request names no command")
    if request.get("releaseClass") is not None and request["releaseClass"] not in ("light", "full"):
        raise Refuse("releaseClass must be light or full")
    if request.get("releaseCommit") is not None and not (isinstance(request["releaseCommit"], str)
                                                         and COMMIT.match(request["releaseCommit"])):
        raise Refuse("releaseCommit must be a commit id")
    return request


def release_env(request):
    """The environment the command runs in: the supervisor's own, with the release's class and
    commit from the request when it names them."""
    env = dict(os.environ)
    for field, name in RELEASE_FIELDS:
        if request.get(field) is not None:
            env[name] = request[field]
    return env


def bounded(request, name, default, most):
    value = request.get(name, default)
    if isinstance(value, bool) or not isinstance(value, (int, float)) or value < 1:
        raise Refuse("%s must be a number of seconds, 1 to %d" % (name, most))
    return min(float(value), float(most))


def key_of(request, top):
    parts = [top] + [str(request.get(name) if request.get(name) is not None else "none")
                     for name in ("runId", "stepId", "attempt", "tree")]
    # A release's class and commit join the key only when given, so a request without them keys
    # exactly as it did before they existed: a check started before an upgrade is found after it.
    parts += ["%s=%s" % (name, request[name]) for name, _ in RELEASE_FIELDS if request.get(name) is not None]
    return hashlib.sha256("\0".join(parts + [request["command"]]).encode("utf-8")).hexdigest()[:32]


class Record:
    """The files of one command, by its key."""

    def __init__(self, directory, key):
        self.base = os.path.join(directory, key)

    def path(self, kind):
        return "%s.%s" % (self.base, kind)

    def read(self, kind):
        try:
            with open(self.path(kind), encoding="utf-8") as handle:
                value = json.load(handle)
            return value if isinstance(value, dict) else None
        except (OSError, ValueError):
            return None

    def write(self, kind, value, once=False):
        """Write a file whole; with `once`, never over one that is already there."""
        if once and os.path.exists(self.path(kind)):
            return False
        tmp = "%s.%d.tmp" % (self.path(kind), os.getpid())
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | portable().flags(), 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(value, handle)
        if once and os.path.exists(self.path(kind)):
            os.remove(tmp)
            return False
        portable().replace(tmp, self.path(kind))
        return True

    def forget(self):
        for kind in ("json", "child", "exit", "log", "seen", "beat"):
            try:
                os.remove(self.path(kind))
            except OSError:
                pass

    def open_lock(self, kind):
        return os.open(self.path(kind), os.O_RDWR | os.O_CREAT | portable().flags(), 0o600)

    def supervised(self):
        """True while the supervisor lives: it holds the `alive` lock for its whole life."""
        fd = self.open_lock("alive")
        try:
            return not portable().lock(fd, False)
        finally:
            os.close(fd)


def same_process(child):
    """The recorded command is still that process: its id is alive and started when recorded. An
    unknown start time proves nothing, so it is never a match."""
    if not child or not isinstance(child.get("pid"), int):
        return False
    began = child.get("started")
    return bool(began) and portable().alive(child["pid"]) and portable().started(child["pid"]) == began


def group_alive(pid):
    """True while the command's process group still has a member (never on Windows, where the
    tree is ended in one call)."""
    if portable().IS_WINDOWS:
        return False
    try:
        os.killpg(pid, 0)
        return True
    except OSError:
        return False


def wait_group(pid, seconds, child=None):
    """Give the whole group, not only its leader, up to `seconds` to finish its own clean-up: a
    shell that leads a command list ends at once, while what it started is still tidying up."""
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        if child is not None:
            child.poll()  # reap the leader, or it counts as a member of its group for ever
            if child.returncode is not None and not group_alive(pid):
                return
        elif not (group_alive(pid) or portable().alive(pid)):
            return
        time.sleep(0.2)


def kill_group(child, gently=False):
    """Stop the command and everything it started, only when it is provably still that command."""
    if not same_process(child):
        return
    pid = child["pid"]
    if gently and not portable().IS_WINDOWS:
        try:
            os.killpg(pid, signal.SIGTERM)
        except OSError:
            pass
        wait_group(pid, STOP_GRACE)
        # Whatever is left of the group ignored the request or outlived its leader: end it. A group's
        # id is not reused while it still has members, so this reaches only this command's own.
        try:
            os.killpg(pid, signal.SIGKILL)
        except OSError:
            pass
        if not portable().alive(pid):
            return

    class Process:
        def kill(self):
            pass

    process = Process()
    process.pid = pid
    portable().kill_tree(process)


def shell_line(command):
    """The argument list that runs the command as the agent's own shell would have: bash where there
    is one (a check written with `[[ … ]]` means something else, silently, under a plain sh)."""
    if portable().IS_WINDOWS:
        return portable().shell(command)
    found = portable().which("bash")
    return [found, "-c", command] if found else portable().shell(command)


def budgeted(top):
    """True when this machine or the checkout sets a machine budget; a budget that cannot be read holds
    nothing back."""
    try:
        spec = importlib.util.spec_from_file_location("devstride_machine_budget", MACHINE_BUDGET)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        return module.budget(top) is not None
    except Exception:  # noqa: BLE001
        return False


def supervise(key):
    """The detached runner: hold the liveness lock, run the command, record how it ended. It finds
    the state folder itself and runs nothing the checkout's config does not name: a record placed
    by hand cannot make it run another command."""
    if not KEY.match(key):
        return 2
    record = Record(state_dir(), key)
    alive = record.open_lock("alive")
    portable().lock(alive, True)
    request = record.read("json") or {}
    began = time.time()
    top = request.get("top")
    if not isinstance(request.get("command"), str) or not isinstance(top, str) \
            or request["command"] not in named_commands(top):
        record.write("exit", {"state": "exited", "status": 127, "seconds": 0,
                              "note": "not a command the checkout's config names"}, once=True)
        return 2
    try:
        log = open(record.path("log"), "ab")
        argv = shell_line(request["command"])
        # the budget's own run checks the command again and waits for a slot; a deploy check never waits for one
        if request["command"] not in config_deploy_checks(top) and budgeted(top):
            argv = [sys.executable, "-B", MACHINE_BUDGET, "run", "--label", "long command", "--", request["command"]]
        child = subprocess.Popen(argv, cwd=top, stdin=subprocess.DEVNULL, env=release_env(request),
                                 stdout=log, stderr=subprocess.STDOUT, **portable().group())
    except Exception as error:  # noqa: BLE001 — a command that cannot start is a result, not a crash
        record.write("exit", {"state": "exited", "status": 127, "seconds": 0, "note": str(error)}, once=True)
        return 0
    record.write("child", {"pid": child.pid, "started": portable().started(child.pid)})
    limit = float(request.get("deadlineSeconds") or DEFAULT_DEADLINE)
    while True:
        try:
            status = child.wait(timeout=1)
            if os.path.exists(record.path("exit")):
                wait_group(child.pid, STOP_GRACE, child)  # stopped: what it started may still be cleaning up
            portable().kill_tree(child)  # the command ended: nothing it started outlives it
            if status < 0:
                status = 128 - status
            record.write("exit", {"state": "exited", "status": status, "seconds": int(time.time() - began)}, once=True)
            return 0
        except subprocess.TimeoutExpired:
            pass
        if os.path.exists(record.path("exit")):  # a `stop` recorded the end: this run is over
            wait_group(child.pid, STOP_GRACE, child)  # the time `stop` gives it to finish its own clean-up
            portable().kill_tree(child)
            return 0
        if not os.path.exists(record.path("json")):
            portable().kill_tree(child)  # its record was removed: nothing may find this run again
            return 0
        if idle_for(record) > idle_limit():
            # Nobody has waited on it for a long while: its session is gone. Never run on unseen.
            portable().kill_tree(child)
            record.write("exit", {"state": "abandoned", "seconds": int(time.time() - began)}, once=True)
            return 0
        if time.time() - began > limit:
            portable().kill_tree(child)
            record.write("exit", {"state": "deadline", "seconds": int(time.time() - began)}, once=True)
            return 0


def idle_limit():
    """How long a command runs with nobody waiting on it before its supervisor stops it."""
    try:
        return max(1.0, float(os.environ.get("LONG_COMMAND_IDLE_SECONDS") or IDLE_SECONDS))
    except ValueError:
        return float(IDLE_SECONDS)


def idle_for(record):
    try:
        return time.time() - os.path.getmtime(record.path("beat"))
    except OSError:
        return 0.0


def tail(path, lines=None, most=None):
    try:
        with open(path, "rb") as handle:
            handle.seek(0, os.SEEK_END)
            size = handle.tell()
            handle.seek(max(0, size - (most or TAIL_BYTES)))
            text = handle.read().decode("utf-8", "replace")
    except OSError:
        return ""
    return "\n".join(text.splitlines()[-(lines or TAIL_LINES):])


def verdict(end):
    state = end.get("state")
    if state == "exited":
        return "EXITED %s after %ss" % (end.get("status"), end.get("seconds")), 0 if end.get("status") == 0 else 1
    if state == "deadline":
        return "DEADLINE after %ss — the limit passed and the command was stopped: no result" % end.get("seconds"), 1
    if state == "stopped":
        return "STOPPED — the command was stopped: no result", 1
    if state == "abandoned":
        return "STOPPED — nobody waited on the command for a long while, so it was stopped: no result", 1
    return "GONE — the command ended without a status: no result", 1


def answer(record, end, replayed=False):
    line, code = verdict(end)
    record.write("seen", {"at": time.time()})
    if replayed:
        line += " (recorded earlier; not run again — pass \"fresh\": true to run it again)"
    print(line)
    print("log: %s" % record.path("log"))
    text = tail(record.path("log"))
    if text:
        print(text)
        print(line)
    return code


def prune(directory):
    """Forget finished records older than a week: the folder never grows without bound."""
    cutoff = time.time() - KEEP_SECONDS
    try:
        names = os.listdir(directory)
    except OSError:
        return
    for name in names:
        if not name.endswith(".exit"):
            continue
        path = os.path.join(directory, name)
        try:
            if os.path.getmtime(path) < cutoff:
                Record(directory, name[:-5]).forget()
                for kind in ("lock", "alive"):
                    os.remove(os.path.join(directory, name[:-5] + "." + kind))
        except OSError:
            pass


def cmd_run():
    request = read_request()
    top = checkout_top()
    if request["command"] not in named_commands(top):
        raise Refuse("this command is not one the repository's config names as a check (a verify value, a "
                     "preShipChecks command or a release deploy check), so it is not run here")
    wait = bounded(request, "waitSeconds", DEFAULT_WAIT, MAX_WAIT)
    limit = bounded(request, "deadlineSeconds", DEFAULT_DEADLINE, MAX_DEADLINE)
    directory = state_dir()
    prune(directory)
    record = Record(directory, key_of(request, top))
    lock = record.open_lock("lock")
    try:
        portable().lock(lock, True)
        end = record.read("exit")
        seen = os.path.exists(record.path("seen"))
        if end is not None and request.get("fresh") is True and seen:
            # `fresh` runs again a result a caller has already had. One nobody has seen yet is
            # given first: the same request, repeated, must never throw a result away.
            record.forget()
            end = None
        if end is not None and request.get("runId") is None and seen:
            # Outside a workflow run nothing says this is the same check: once its result has been
            # given to a caller it is never replayed. One that ended between two calls is given first.
            record.forget()
            end = None
        if end is not None:
            # Replayed only when an earlier call already gave this result to its caller.
            return answer(record, end, replayed=os.path.exists(record.path("seen")))
        if record.read("json") is None:
            stored = {"command": request["command"], "top": top, "deadlineSeconds": limit, "startedAt": time.time()}
            stored.update({field: request[field] for field, _ in RELEASE_FIELDS if request.get(field) is not None})
            record.write("json", stored)
            record.write("beat", {"at": time.time()})
            portable().spawn_detached([sys.executable, "-B", os.path.abspath(__file__), "_supervise", os.path.basename(record.base)],
                                      stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, cwd=top)
            until = time.monotonic() + 10
            while time.monotonic() < until and not (os.path.exists(record.path("child")) or os.path.exists(record.path("exit"))):
                time.sleep(0.1)
    finally:
        os.close(lock)
    stored = record.read("json") or {}
    began = stored.get("startedAt") or time.time()
    limit = float(stored.get("deadlineSeconds") or limit)  # the limit it was started with
    until = time.monotonic() + wait
    while True:
        record.write("beat", {"at": time.time()})
        end = record.read("exit")
        if end is not None:
            return answer(record, end)
        started = os.path.exists(record.path("child")) or time.time() - began > START_GRACE
        if started and not record.supervised():
            end = record.read("exit")  # it may have ended between the two looks
            if end is None:
                kill_group(record.read("child"))
                record.write("exit", {"state": "gone", "seconds": int(time.time() - began)}, once=True)
                end = record.read("exit") or {"state": "gone"}
            return answer(record, end)
        if time.monotonic() >= until:
            break
        time.sleep(0.5)
    try:
        info = os.stat(record.path("log"))
        size, quiet = info.st_size, int(time.time() - info.st_mtime)
    except OSError:
        size, quiet = 0, int(time.time() - began)
    ran = int(time.time() - began)
    print("RUNNING %ss — NOT FINISHED, no result yet: run this same line again (this is not a failure). "
          "%ss left before its limit; its log holds %d bytes and last grew %ss ago" % (ran, max(0, int(limit - ran)), size, quiet))
    return 3


def cmd_stop():
    request = read_request()
    directory = state_dir()
    record = Record(directory, key_of(request, checkout_top()))
    lock = record.open_lock("lock")
    try:
        portable().lock(lock, True)
        if record.read("json") is None or record.read("exit") is not None:
            print("STOPPED 0 (nothing of that command was running)")
            return 0
        began = (record.read("json") or {}).get("startedAt") or time.time()
        record.write("exit", {"state": "stopped", "seconds": int(time.time() - began)}, once=True)
        kill_group(record.read("child"), gently=True)
    finally:
        os.close(lock)
    print("STOPPED 1")
    return 0


def cmd_log():
    """More of the command's log than a verdict carries, through this helper: the log's own folder
    is outside what a session may otherwise read."""
    request = read_request()
    record = Record(state_dir(), key_of(request, checkout_top()))
    lines = request.get("lines", LOG_LINES)
    if isinstance(lines, bool) or not isinstance(lines, int) or lines < 1:
        raise Refuse("lines must be a whole number, 1 to %d" % LOG_MOST_LINES)
    if record.read("json") is None and not os.path.exists(record.path("log")):
        raise Refuse("nothing of that command has run here")
    print(tail(record.path("log"), min(lines, LOG_MOST_LINES), LOG_BYTES))
    return 0


def main(argv):
    if len(argv) == 3 and argv[1] == "_supervise":
        try:
            return supervise(argv[2])
        except Refuse:
            return 2
    if len(argv) != 2 or argv[1] not in MODES:
        print(USAGE)
        return 0 if len(argv) < 2 or argv[1] in ("-h", "--help") else 2
    try:
        return MODES[argv[1]]()
    except Refuse as error:
        print("ERROR: %s" % error)
        return 2


MODES = {"run": cmd_run, "stop": cmd_stop, "log": cmd_log}


if __name__ == "__main__":
    sys.exit(main(sys.argv))
