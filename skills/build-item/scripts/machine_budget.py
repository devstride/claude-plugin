#!/usr/bin/env python3
"""This machine's capacity budget, for every session on it: how many heavy checks run at once, how many
agent sessions may start work, and how much free memory new work leaves alone. Standard library only,
no network (skills/build-item/references/machine-budget.md is the contract).

The budget is the `machineBudget` block of the repository's .claude/ds-config.json, with a file of this
machine's own winning key by key: machine-budget.json in the plugin's configuration folder
($XDG_CONFIG_HOME/devstride-plugin/, else ~/.config/devstride-plugin/, or %APPDATA%\\devstride-plugin\\
on Windows), holding the same keys. Either alone is a budget; with neither nothing waits and nothing
is reported.

  heavyChecks      (integer, 1 or more) heavy checks that run at once on this machine, across every
                   repository and session on it
  maxSessions      (integer, 1 or more) live agent sessions that may start work: the oldest sessions
                   (by when their process started) are admitted, a newer one waits until one ends
  minFreeMemoryMB  (integer, 0 or more) below this much free memory, new work waits

  run [--label <text>] [--max-memory-wait <minutes>] -- "<command>"
        runs only a command the repository's config names as a check (a `verify` value or a
        `preShipChecks[].command`, exactly as written there, by the long-command runner's own rule):
        anything else is refused, exit 2, and never run. Waits for a heavy-check slot (when heavyChecks
        is set), in arrival order, and for free memory (when minFreeMemoryMB is set), saying once on
        standard error, and again when it changes, what it waits for and who holds the slot; then runs
        the command through bash where there is one, exits with its exit code and records how long it
        took. A memory wait longer than --max-memory-wait minutes (default 30) runs the command anyway,
        saying so. No budget: the command runs directly.
  admit [--wait] [--max-minutes <n>]
        `ok` (exit 0), or `wait <reason>` (exit 2) while more live agent sessions than maxSessions are
        older than this one, or free memory is below the floor. --wait checks again every minute until
        admitted or --max-minutes (default 60) pass, saying the reason once and again when it changes.
  status
        one JSON object: the effective budget and its source, the running and waiting heavy checks,
        live sessions, free memory, this session's waiting reason and expectedWaitSeconds (how long a
        heavy check asking now would wait: its place in the queue x the median of recent durations;
        0 with a slot free and nobody waiting; null when unknown). Exit 0.

While `run` or `admit --wait` waits, this session's waiting reason is kept in the state folder below,
where the built-in session reporter (hooks/presence-report.py) reads it for the Agent Fleet, and it is
removed when the wait ends. Live sessions are the presence hook's records (hooks/presence.py) whose
keeper still holds its lock; with session reporting off they cannot be counted, and the session cap
then never holds anything back. Free memory is read from vm_stat on macOS (free, inactive and
speculative pages) and /proc/meminfo's MemAvailable on Linux; anywhere else it is unknown and never
holds anything back.

State, owner-only, in ${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/machine-budget/: slot-<n>.lock (held
by a running check for its life) and slot-<n>.json (who holds it), queue/<ticket>.lock and .json (each
waiting check, held for its life, oldest first), waiting/<session>.json, and durations.json (the last
20 durations in seconds).

For the tests only: DEVSTRIDE_BUDGET_FREE_MB stands in for this machine's free memory, and
DEVSTRIDE_BUDGET_POLL for the seconds between checks while waiting. Nothing else sets either.
"""
import importlib.util
import json
import os
import re
import secrets
import stat
import subprocess
import sys
import time
from datetime import datetime

sys.dont_write_bytecode = True  # never leave compiled files in the installed plugin
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import claim_record  # noqa: E402  the session's own name
import portable  # noqa: E402  the calls that differ on Windows
import reporter_credential  # noqa: E402  the plugin's configuration and cache folders
import session_item  # noqa: E402  the item a session leased a checkout or claimed a story for

KEYS = {"heavyChecks": (1, 1000), "maxSessions": (1, 1000), "minFreeMemoryMB": (0, 2 ** 40)}  # each key's range
MACHINE_FILE = "machine-budget.json"
STATE = "machine-budget"
FILE_LIMIT = 65536
DURATIONS_KEPT = 20
REASON_LIMIT = 200
SESSION_ID = re.compile(r"^[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}\Z")
ITEM = re.compile(r"(?:^|[/_.-])(I[0-9]+)(?=$|[/_.-])")
EXIT_WAIT = 2
EXIT_REFUSED = 2
LONG_COMMAND = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))),
                            "run-workflow/scripts/long_command.py")
try:  # unset → 0.0, so each wait keeps its own interval (2 s a heavy check, 60 s a session)
    _RAW_POLL = os.environ.get("DEVSTRIDE_BUDGET_POLL")
    POLL = max(0.05, float(_RAW_POLL)) if _RAW_POLL else 0.0
except ValueError:
    POLL = 0.0


# ---------------------------------------------------------------- reading files

def read_json(path, limit=FILE_LIMIT):
    """A regular file this user owns, never through a link; None on any doubt."""
    try:
        fd = os.open(path, os.O_RDONLY | portable.flags("O_NONBLOCK", "O_NOFOLLOW"))
    except OSError:
        return None
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != portable.uid() or info.st_size > limit:
            return None
        return json.loads(os.read(fd, limit + 1))
    except Exception:
        return None
    finally:
        os.close(fd)


def write_json(directory, name, value):
    data = (json.dumps(value, separators=(",", ":"), sort_keys=True) + "\n").encode()
    temporary = os.path.join(directory, ".%s.%s.tmp" % (name, secrets.token_hex(6)))
    fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL | portable.flags("O_NOFOLLOW"), 0o600)
    try:
        os.write(fd, data)
    finally:
        os.close(fd)
    portable.replace(temporary, os.path.join(directory, name))


def remove(path):
    try:
        os.unlink(path)
    except OSError:
        pass


def private_dir(path):
    os.makedirs(path, mode=0o700, exist_ok=True)
    info = os.lstat(path)
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != portable.uid():
        raise OSError("untrusted directory")
    return path


def state_path(environ=None, *parts):
    return os.path.join(reporter_credential.cache_folder(environ), STATE, *parts)


def state_dir(*parts):
    """A state folder, created owner-only when missing."""
    path = private_dir(private_dir(reporter_credential.cache_folder()))
    for part in (STATE,) + parts:
        path = private_dir(os.path.join(path, part))
    return path


# ---------------------------------------------------------------- the budget

def repo_top(start):
    """The checkout's root: the nearest directory holding .git."""
    try:
        here = os.path.realpath(start)
    except (OSError, TypeError, ValueError):
        return None
    while True:
        if os.path.exists(os.path.join(here, ".git")):
            return here
        parent = os.path.dirname(here)
        if parent == here:
            return None
        here = parent


def valid(block):
    """(the keys a block sets with a usable value, the keys it sets with an unusable one)."""
    kept, ignored = {}, []
    if not isinstance(block, dict):
        return kept, ignored
    for key, (least, most) in KEYS.items():
        if key not in block:
            continue
        value = block[key]
        if isinstance(value, int) and not isinstance(value, bool) and least <= value <= most:
            kept[key] = value
        else:
            ignored.append(key)
    return kept, ignored


def budget(top=None, environ=None):
    """{"limits": {key: value|None}, "source": "repository"|"machine"|"repository+machine",
    "ignored": [...]}, or None when neither the repository nor this machine sets one."""
    repo = machine = None
    if top:
        config = read_json(os.path.join(top, ".claude", "ds-config.json"), limit=4 * FILE_LIMIT)
        if isinstance(config, dict) and isinstance(config.get("machineBudget"), dict):
            repo = config["machineBudget"]
    own = read_json(os.path.join(reporter_credential.folder(environ), MACHINE_FILE))
    if isinstance(own, dict):
        machine = own
    if repo is None and machine is None:
        return None
    from_repo, ignored_repo = valid(repo)
    from_machine, ignored_machine = valid(machine)
    limits = {key: from_machine.get(key, from_repo.get(key)) for key in KEYS}
    source = "+".join(name for name, block in (("repository", repo), ("machine", machine)) if block is not None)
    return {"limits": limits, "source": source, "ignored": sorted(set(ignored_repo + ignored_machine))}


# ---------------------------------------------------------------- free memory and sessions

def free_memory_mb():
    """Free memory in MB, or None when it cannot be read here."""
    override = os.environ.get("DEVSTRIDE_BUDGET_FREE_MB")  # the tests only
    if override is not None:
        return int(override) if override.strip().isdigit() else None
    if sys.platform == "darwin":
        try:
            out = subprocess.run(["vm_stat"], capture_output=True, text=True, timeout=2).stdout
            size = re.search(r"page size of (\d+) bytes", out)
            pages = sum(int(m) for m in re.findall(r"^Pages (?:free|inactive|speculative):\s+(\d+)\.", out, re.M))
            return pages * int(size.group(1)) // 1048576 if size and pages else None
        except Exception:
            return None
    if sys.platform.startswith("linux"):
        try:
            with open("/proc/meminfo", encoding="ascii") as handle:
                found = re.search(r"^MemAvailable:\s+(\d+) kB", handle.read(), re.M)
            return int(found.group(1)) // 1024 if found else None
        except Exception:
            return None
    return None


def held(path):
    """Whether another process holds the lock on an existing lock file (never creates one)."""
    try:
        fd = os.open(path, os.O_RDWR | portable.flags("O_NOFOLLOW"))
    except OSError:
        return False
    try:
        return not portable.lock(fd, False)
    except OSError:
        return False
    finally:
        os.close(fd)


def live_sessions(environ=None):
    """[(process start, session id)] of every session the presence hook keeps a live record for: not
    ended, and its keeper still holding its lock. Oldest first."""
    folder = os.path.join(reporter_credential.cache_folder(environ), "presence")
    try:
        names = os.listdir(folder)
    except OSError:
        return []
    found = []
    for name in names:
        sid = name[:-5] if name.endswith(".json") else None
        if not sid or not SESSION_ID.match(sid):
            continue
        record = read_json(os.path.join(folder, name))
        if not isinstance(record, dict) or record.get("state") in (None, "ended"):
            continue
        if not held(os.path.join(folder, sid + ".keeper.lock")):
            continue
        started = record.get("ownerStarted")
        found.append((started if isinstance(started, int) and started > 0 else 2 ** 62, sid))
    return sorted(found)


# ---------------------------------------------------------------- who is asking

def session_id(environ=None):
    environ = os.environ if environ is None else environ
    sid = (environ.get("CLAUDE_CODE_SESSION_ID") or environ.get("CODEX_THREAD_ID") or "").strip()
    return sid if SESSION_ID.match(sid) else None


def git(top, *args):
    try:
        out = subprocess.run(["git", "-C", top] + list(args), capture_output=True, text=True, timeout=3)
        return out.stdout.strip() if out.returncode == 0 else ""
    except Exception:
        return ""


def who(label=None):
    """What a holder or a waiter is: its session's name, checkout, item and process."""
    sid = session_id()
    top = repo_top(os.getcwd())
    branch = git(top, "symbolic-ref", "--short", "-q", "HEAD") if top else ""
    found = ITEM.search(branch or "")
    item = found.group(1) if found else ((session_item.read(sid) or {}).get("item") if sid else None)
    name = claim_record.session_name(os.environ) or (("session " + sid[:8]) if sid else "a process")
    return {"session": name, "sessionId": sid, "checkout": os.path.basename(top) if top else None,
            "item": item, "label": (label or "")[:REASON_LIMIT] or None, "pid": os.getpid(),
            "since": time.time()}


def local_time(epoch):
    text = datetime.fromtimestamp(epoch).astimezone().strftime("%I:%M %p %Z")
    return text[1:] if text.startswith("0") else text


def describe(holder):
    place = ", ".join(part for part in (holder.get("checkout"), holder.get("item")) if part)
    return "%s%s since %s" % (holder.get("session") or "a process", " (%s)" % place if place else "",
                              local_time(holder.get("since") or time.time()))


# ---------------------------------------------------------------- slots, the queue, durations

def holders(environ=None):
    """[(slot number, holder)] of every slot a live process holds."""
    folder = state_path(environ)
    try:
        names = os.listdir(folder)
    except OSError:
        return []
    out = []
    for name in names:
        found = re.match(r"^slot-(\d+)\.lock\Z", name)
        if found and held(os.path.join(folder, name)):
            info = read_json(os.path.join(folder, "slot-%s.json" % found.group(1)))
            out.append((int(found.group(1)), info if isinstance(info, dict) else {}))
    return sorted(out, key=lambda pair: pair[1].get("since") or 0)


def tickets(environ=None, prune=False):
    """[(ticket name, waiter)] of every waiting check whose process still holds its ticket, oldest
    first. With prune, a ticket nobody holds is removed."""
    folder = state_path(environ, "queue")
    try:
        names = sorted(n for n in os.listdir(folder) if n.endswith(".lock"))
    except OSError:
        return []
    out = []
    for name in names:
        base = name[:-5]
        if held(os.path.join(folder, name)):
            info = read_json(os.path.join(folder, base + ".json"))
            out.append((base, info if isinstance(info, dict) else {}))
        elif prune:
            remove(os.path.join(folder, name))
            remove(os.path.join(folder, base + ".json"))
    return out


def take_lock(path):
    """An open descriptor holding the lock on `path` (created owner-only), or None when it is held."""
    fd = os.open(path, os.O_RDWR | os.O_CREAT | portable.flags("O_NOFOLLOW"), 0o600)
    try:
        if portable.lock(fd, False):
            return fd
    except OSError:
        pass
    os.close(fd)
    return None


def durations(environ=None):
    values = read_json(state_path(environ, "durations.json"))
    return [v for v in values if isinstance(v, (int, float)) and v >= 0] if isinstance(values, list) else []


def record_duration(seconds):
    folder = state_dir()
    fd = os.open(os.path.join(folder, "durations.lock"), os.O_RDWR | os.O_CREAT | portable.flags("O_NOFOLLOW"), 0o600)
    try:
        portable.lock(fd, True)
        kept = (durations() + [round(seconds, 1)])[-DURATIONS_KEPT:]
        write_json(folder, "durations.json", kept)
    finally:
        os.close(fd)


def median(values):
    ordered = sorted(values)
    if not ordered:
        return None
    middle = len(ordered) // 2
    return ordered[middle] if len(ordered) % 2 else (ordered[middle - 1] + ordered[middle]) / 2


def expected_wait(slots, running, waiting, environ=None):
    """Seconds a heavy check asking now would wait: 0 with a slot free and nobody waiting; else its
    place in the queue x the median recent duration; None when no duration is known yet."""
    if not slots or (running < slots and waiting == 0):
        return 0
    typical = median(durations(environ))
    if typical is None:
        return None
    return int(round((waiting // slots + 1) * typical))


# ---------------------------------------------------------------- this session's waiting reason

def set_waiting(reason):
    sid = session_id()
    if not sid:
        return
    try:
        write_json(state_dir("waiting"), sid + ".json",
                   {"reason": reason[:REASON_LIMIT], "since": time.time(), "pid": os.getpid()})
    except OSError:
        pass


def clear_waiting():
    sid = session_id()
    if sid:
        remove(state_path(None, "waiting", sid + ".json"))


def waiting_reason(sid, environ=None):
    """The reason this session waits, while the process that wrote it still runs; else None."""
    if not isinstance(sid, str) or not SESSION_ID.match(sid):
        return None
    kept = read_json(state_path(environ, "waiting", sid + ".json"))
    if not isinstance(kept, dict) or not isinstance(kept.get("reason"), str):
        return None
    if not portable.alive(kept.get("pid")):
        return None
    return " ".join(kept["reason"].split())[:REASON_LIMIT] or None


class Waiter:
    """Says what it waits for once, and again only when that changes; keeps the reason for the Fleet."""

    def __init__(self):
        self.said = None

    def note(self, reason, line):
        if reason != self.said:
            print(line, file=sys.stderr, flush=True)
            set_waiting(reason)
            self.said = reason

    def done(self):
        if self.said is not None:
            clear_waiting()
            self.said = None


def memory_short(floor):
    """The reason new work waits for memory, or None."""
    if not floor:
        return None
    free = free_memory_mb()
    if free is None or free >= floor:
        return None
    return "free memory %d MB is below this machine's floor of %d MB" % (free, floor)


# ---------------------------------------------------------------- the commands

def configured_checks(top):
    """The commands the repository's config names as checks, by the long-command runner's own rule:
    `run` runs nothing else, so a pre-approved call to this helper can never run an arbitrary command."""
    if not top:
        return set()
    spec = importlib.util.spec_from_file_location("devstride_long_command", LONG_COMMAND)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.named_commands(top)


def run(argv):
    label, max_memory_wait = None, 30.0
    while argv and argv[0] != "--":
        if argv[0] == "--label" and len(argv) > 1:
            label, argv = argv[1], argv[2:]
        elif argv[0] == "--max-memory-wait" and len(argv) > 1:
            max_memory_wait, argv = float(argv[1]), argv[2:]
        else:
            return usage("unknown argument %s" % argv[0])
    command = argv[1:]
    if not command:
        return usage("run needs -- <command>")
    top = repo_top(os.getcwd())
    if len(command) != 1 or command[0] not in configured_checks(top):
        print("MACHINE BUDGET: refused: run takes one command the repository's config names as a check (a verify "
              "value or a preShipChecks command), exactly as written there; this one is not, so it was not run",
              file=sys.stderr)
        return EXIT_REFUSED
    found_bash = None if portable.IS_WINDOWS else portable.which("bash")
    argv_or_shell = [found_bash, "-c", command[0]] if found_bash else portable.shell(command[0])
    try:
        found = budget(top)
    except Exception:
        found = None  # a budget that cannot be read holds nothing back
    limits = found["limits"] if found else {}
    slots, floor = limits.get("heavyChecks"), limits.get("minFreeMemoryMB")
    poll = POLL or 2.0
    waiter, me, ticket_fd, slot_fd, ticket_paths = Waiter(), None, None, None, ()
    try:
        if slots:
            me = who(label)
            queue = state_dir("queue")
            base = "%020d-%d" % (time.time_ns(), os.getpid())
            ticket_paths = (os.path.join(queue, base + ".lock"), os.path.join(queue, base + ".json"))
            write_json(queue, base + ".json", me)
            ticket_fd = take_lock(ticket_paths[0])
        memory_since = time.time()
        while True:
            short = memory_short(floor)
            if short and time.time() - memory_since < max_memory_wait * 60:
                waiter.note(short, "WAITING: " + short)
                time.sleep(poll)
                continue
            if short:
                print("RUNNING ANYWAY: %s, after waiting %d minutes" % (short, max_memory_wait), file=sys.stderr, flush=True)
                floor = None
            if not slots:
                break
            queue_now = tickets(prune=True)
            first = queue_now[0][0] if queue_now else None
            if first is None or first == os.path.basename(ticket_paths[1])[:-5]:
                folder = state_dir()
                for number in range(slots):
                    slot_fd = take_lock(os.path.join(folder, "slot-%d.lock" % number))
                    if slot_fd is not None:
                        me["since"] = time.time()
                        write_json(folder, "slot-%d.json" % number, me)
                        break
                if slot_fd is not None:
                    break
            running = holders()
            if running:
                holder = describe(running[0][1])
                waiter.note("heavy-check slot held by " + holder, "WAITING for a heavy-check slot: held by " + holder)
            elif queue_now:
                first_in = describe(queue_now[0][1])
                waiter.note("heavy-check slot, %s asked first" % first_in,
                            "WAITING for a heavy-check slot: %s asked first" % first_in)
            time.sleep(poll)
    except OSError as error:
        print("MACHINE BUDGET: could not take a slot (%s); running the command without one" % error, file=sys.stderr)
    finally:
        waiter.done()
        if ticket_fd is not None:
            os.close(ticket_fd)
        for path in ticket_paths:
            remove(path)
    started = time.time()
    try:
        code = subprocess.run(argv_or_shell).returncode
    except OSError as error:
        print("MACHINE BUDGET: could not run the command: %s" % error, file=sys.stderr)
        code = 127
    finally:
        if slot_fd is not None:
            try:
                record_duration(time.time() - started)
            except OSError:
                pass
            os.close(slot_fd)
    return code


def admission(limits):
    """None when this session may start work now, else the reason it waits."""
    cap = limits.get("maxSessions")
    if cap:
        sessions = live_sessions()
        sid = session_id()
        ids = [s for _, s in sessions]
        ahead = ids.index(sid) if sid in ids else len(ids)
        if ahead >= cap:
            return "%d agent sessions are running on this machine, its limit is %d" % (
                len(ids) if sid in ids else len(ids) + 1, cap)
    return memory_short(limits.get("minFreeMemoryMB"))


def admit(argv):
    wait, max_minutes = False, 60.0
    while argv:
        if argv[0] == "--wait":
            wait, argv = True, argv[1:]
        elif argv[0] == "--max-minutes" and len(argv) > 1:
            max_minutes, argv = float(argv[1]), argv[2:]
        else:
            return usage("unknown argument %s" % argv[0])
    try:
        found = budget(repo_top(os.getcwd()))
    except Exception:
        found = None
    limits = found["limits"] if found else {}
    reason = admission(limits) if found else None
    if reason and wait:
        waiter, until = Waiter(), time.time() + max_minutes * 60
        try:
            while reason and time.time() < until:
                waiter.note(reason, "WAITING: " + reason)
                time.sleep(POLL or 60.0)
                reason = admission(limits)
        finally:
            waiter.done()
    if reason:
        print("wait %s" % reason)
        return EXIT_WAIT
    print("ok")
    return 0


def snapshot(top=None, environ=None):
    """The small budget object a session's live status carries, or None with no budget. No process is
    started and nothing is written: running and waiting counts, the limits and expectedWaitSeconds."""
    found = budget(top, environ)
    if not found:
        return None
    limits = found["limits"]
    running, waiting = len(holders(environ)), len(tickets(environ))
    return dict(limits, running=running, waiting=waiting,
                expectedWaitSeconds=expected_wait(limits.get("heavyChecks"), running, waiting, environ))


def status(argv):
    top = repo_top(os.getcwd())
    found = budget(top)
    limits = found["limits"] if found else {}
    running = [dict(h, slot=n) for n, h in holders()]
    waiting = [w for _, w in tickets()]
    sessions = live_sessions()
    sid = session_id()
    out = {
        "budget": limits or None,
        "source": found["source"] if found else None,
        "ignored": found["ignored"] if found else [],
        "running": [{k: h.get(k) for k in ("session", "checkout", "item", "label", "since", "slot")} for h in running],
        "waiting": [{k: w.get(k) for k in ("session", "checkout", "item", "label", "since")} for w in waiting],
        "liveSessions": len(sessions),
        "freeMemoryMB": free_memory_mb(),
        "thisSession": {"sessionId": sid, "waiting": waiting_reason(sid)},
        "expectedWaitSeconds": expected_wait(limits.get("heavyChecks"), len(running), len(waiting)) if found else None,
    }
    print(json.dumps(out, sort_keys=True))
    return 0


def usage(problem):
    print("machine_budget.py: %s. Usage: run [--label <text>] -- <configured check> | admit [--wait] | status" % problem,
          file=sys.stderr)
    return 64


def main(argv):
    if not argv:
        return usage("no command")
    commands = {"run": run, "admit": admit, "status": status}
    if argv[0] not in commands:
        return usage("unknown command %s" % argv[0])
    try:
        return commands[argv[0]](argv[1:])
    except ValueError as error:
        return usage(str(error))


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
