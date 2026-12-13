#!/usr/bin/env python3
"""hooks/session-title.py — name an unnamed session after the item it is on, or as the repository
says, and apply a rename asked for on the Agent Fleet, through Claude Code's own title.

Claude Code lets a SessionStart or UserPromptSubmit hook set the session's title, with the same
effect as /rename. This hook sets one in two cases, in this order:

  - A rename someone asked for on the Agent Fleet, for a session the plugin's built-in reporter
    reports (hooks/presence-report.py keeps the request on this machine through
    skills/build-item/scripts/session_rename.py, inside a repository or not). It is a person's
    request, so it is applied whatever title the session has, once per request (its time is kept
    in this hook's record as `applied`), is never OWNED, and the repository's command does not run
    at the event that applies it. The reporter's next report, once the session carries the name,
    tells the server it was taken, and the request is removed then.
  - Otherwise, a title from the consuming repository, through ONE command it names in
    `.claude/ds-config.json`:

        "session": { "titleCommand": "<the repository's own command>" }

    With no command (absent, null or blank) the hook works the title out itself, unless the
    config sets `"session": { "autoTitle": false }`: the item this session leased a checkout or
    claimed a story for, with its title once the built-in reporter has read it; else the item the
    checkout's branch names, unless ANOTHER session's kept item on this machine is that one (so a
    session merely started in a checkout where another picked that item up is not named after that
    one's work); else the one item the prompt names. It prints `<item> <title words>`: the title's leading `[1.2]`-style
    numbering dropped, whole words only, 40 characters at most, the number alone until the title
    is known. It reads this machine's own records and git only, never the network, and works
    nothing out for a session a person named. Outside a repository that has the config, or with
    a config that cannot be read, no title is worked out and no command runs (a Fleet rename, the
    case above, still applies there).

  hook     (the hook command; the event comes from the payload's hook_event_name)
           UserPromptSubmit, and SessionStart whose source is startup, resume or fork (the sources
           whose title Claude Code applies; clear and compact are ignored). Runs the command once,
           through the shell, from the directory holding the config (the nearest one above the
           payload's cwd), at most 3 seconds and 64 KB of output, its whole process group killed
           past either (or when it outlives its stdout); only an exit code 0 counts. It exports
           CLAUDE_CODE_SESSION_ID, SESSION_TITLE (the payload's session_title: the session's custom
           title, empty when it has none; a generated title is never a custom one) and
           SESSION_TITLE_OWNED=1 when that title is the one this hook last set on its own (absent
           otherwise), and SESSION_ITEM (the item the session leased a checkout or claimed a story
           for, kept by skills/build-item/scripts/session_item.py) with SESSION_ITEM_TITLE (that
           item's title, once the built-in reporter has read it), each absent when unknown. The
           prompt goes on stdin, cut to 8 KB; SessionStart sends nothing.
           Output: line 1 is the title; an optional line 2 `replace` says a person asked for it.
           Line 1 is cleaned (no control characters, direction overrides or `|`, whitespace collapsed, at most 64
           characters) and applied only when the session has no custom title, or its custom title
           is this hook's own, or line 2 is `replace`; never otherwise, so a name set with --name
           or /rename wins. A title set because of `replace` is a person's, so it is never OWNED, and
           neither is the hook's own title once a prompt has seen the session renamed to another.
           The hook prints `{"hookSpecificOutput":{"hookEventName":<event>,"sessionTitle":<t>}}`
           only when the title differs from the custom title the session already has.
Records: ${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/session-title/<session>.json (the title this hook
last set, whether it set it on its own, and the time of the last Fleet rename it applied),
owner-only, written only when a title is printed, a Fleet rename is applied or a title stops being
the hook's own, and touched whenever the session runs the hook; beside it, the reporter's
<session>.request.json, which this hook only reads. Another session's record or request untouched
for 7 days is pruned at a new session's start. Nothing is written in the repository or the plugin directory. FAILS OPEN: every hook exits 0, and prints
nothing but that one JSON line (a prompt hook's other stdout would become context), whatever goes
wrong. python3 and the standard library only.
"""
import json
import os
import re
import secrets
import stat
import subprocess
import sys
import threading
import time
import unicodedata

sys.dont_write_bytecode = True  # never leave compiled files in the installed plugin

SESSION_ID = re.compile(r"^[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}$")
RECORD_TEMP = re.compile(r"^\.[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}\.[0-9a-f]{16}\.tmp$")   # remember()'s temporary file
EVENTS = ("UserPromptSubmit", "SessionStart")
SOURCES = ("startup", "resume", "fork")   # the SessionStart sources whose sessionTitle Claude Code applies
COMMAND_TIMEOUT = 3
PROMPT_LIMIT = 8192
OUTPUT_LIMIT = 65536
TITLE_LIMIT = 64
AUTO_LIMIT = 40   # a title the hook works out itself: a status line has little room
GIT_TIMEOUT = 2
DIRECTION = frozenset("\u061c\u200e\u200f\u202a\u202b\u202c\u202d\u202e\u2066\u2067\u2068\u2069")  # marks, embeds, overrides, isolates
NUMBERING = re.compile(r"^\s*(?:\[[^\]]*\]\s*)+")   # a title's leading `[1.2]` execution-order prefix
PAYLOAD_LIMIT = 4 * 1048576   # a prompt hook's payload carries the whole prompt
KEEP = 7 * 24 * 3600


def portable():
    """The plugin's helper for the calls that differ on Windows (skills/build-item/scripts/portable.py)."""
    scripts = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "skills/build-item/scripts")
    if scripts not in sys.path:
        sys.path.insert(0, scripts)
    import portable as module
    return module


def requested(sid):
    """(name, at) of the rename asked for on the Agent Fleet that the built-in reporter keeps for
    this session, or None."""
    portable()  # puts the plugin's helpers on the path
    import session_rename
    kept = session_rename.read(sid)
    name = clean(kept["name"]) if kept else ""
    return (name, kept["at"]) if name else None


def session_item(sid):
    """{"item", "title"?}: the item this session leased a checkout or claimed a story for, with its
    title once the built-in reporter has read it (skills/build-item/scripts/session_item.py), or None."""
    try:
        portable()  # puts the plugin's helpers on the path
        import session_item as record
        return record.read(sid)
    except Exception:
        return None


def records_path():
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    return os.path.join(base, "devstride-plugin", "session-title")


def private_dir(path):
    os.makedirs(path, mode=0o700, exist_ok=True)
    info = os.lstat(path)
    if not stat.S_ISDIR(info.st_mode) or info.st_uid != portable().uid():
        raise OSError("untrusted directory")
    return path


def read_json(path, limit=65536):
    """A regular file we own, opened without following a symlink; None on any doubt."""
    try:
        helper = portable()
        fd = os.open(path, os.O_RDONLY | helper.flags("O_NONBLOCK", "O_NOFOLLOW"))
    except OSError:
        return None
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid not in (helper.uid(), 0) or info.st_size > limit:
            return None
        return json.loads(os.read(fd, limit + 1))
    except Exception:
        return None
    finally:
        os.close(fd)


def last_set(sid):
    record = read_json(os.path.join(records_path(), sid + ".json"))
    return record if isinstance(record, dict) and isinstance(record.get("title"), str) else {}


def remember(sid, title, own, applied=None):
    """Record the title this hook last set; `applied` is the time of the last Fleet rename it set,
    carried over from the record when not given, so that request is never applied twice."""
    if applied is None:
        kept = last_set(sid).get("applied")
        applied = kept if isinstance(kept, str) else None
    record = {"title": title, "own": own, "at": int(time.time())}
    if applied:
        record["applied"] = applied
    directory = private_dir(records_path())
    data = (json.dumps(record) + "\n").encode()
    temporary = os.path.join(directory, ".%s.%s.tmp" % (sid, secrets.token_hex(8)))
    helper = portable()
    fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL | helper.flags("O_NOFOLLOW"), 0o600)
    try:
        os.write(fd, data)
    finally:
        os.close(fd)
    helper.replace(temporary, os.path.join(directory, sid + ".json"))


def prune(own, now):
    """Remove other sessions' records, kept requests (and temporary files) untouched for KEEP: only
    files this hook or the reporter names, in a records directory that is ours and no symlink, so
    nothing else is ever removed."""
    directory = records_path()
    uid = portable().uid()
    try:
        info = os.lstat(directory)
        if not stat.S_ISDIR(info.st_mode) or info.st_uid != uid:
            return
        names = os.listdir(directory)
    except OSError:
        return
    for name in names:
        if name in (own + ".json", own + ".request.json"):
            continue
        request = name.endswith(".request.json") and SESSION_ID.match(name[:-13])
        if not request and not (name.endswith(".json") and SESSION_ID.match(name[:-5])) and not RECORD_TEMP.match(name):
            continue
        path = os.path.join(directory, name)
        try:
            info = os.lstat(path)
            if stat.S_ISREG(info.st_mode) and info.st_uid == uid and now - info.st_mtime > KEEP:
                os.unlink(path)
        except OSError:
            pass


def config_root(start):
    """The nearest directory at or above start holding .claude/ds-config.json, and its config."""
    here = os.path.abspath(start)
    while True:
        if os.path.isfile(os.path.join(here, ".claude", "ds-config.json")):
            config = read_json(os.path.join(here, ".claude", "ds-config.json"), limit=1048576)
            return here, config if isinstance(config, dict) else None  # None: there, but unreadable
        parent = os.path.dirname(here)
        if parent == here:
            return None, {}
        here = parent


def title_command(config):
    session = config.get("session") if isinstance(config.get("session"), dict) else {}
    command = session.get("titleCommand")
    return command if isinstance(command, str) and command.strip() else None


def auto_title(config):
    """Whether the hook names an unnamed session after its item by itself: on unless the config's
    `session.autoTitle` is false."""
    session = config.get("session") if isinstance(config.get("session"), dict) else {}
    return session.get("autoTitle") is not False


def branch_of(cwd):
    """The branch the session's directory is on, or "" (detached, not a checkout, or git cannot say)."""
    try:
        out = subprocess.run(["git", "-C", cwd, "symbolic-ref", "--short", "-q", "HEAD"], capture_output=True,
                             text=True, encoding="utf-8", errors="replace", timeout=GIT_TIMEOUT)
        return out.stdout.strip() if out.returncode == 0 else ""
    except Exception:
        return ""


def item_title(item, title=None):
    """`<item> <title words>`: whole words only up to AUTO_LIMIT, no trailing punctuation; the
    number alone when the title is not known."""
    out = item
    for word in NUMBERING.sub("", title or "").split():
        if len(out) + 1 + len(word) > AUTO_LIMIT:
            break
        out = out + " " + word
    return clean(out.rstrip(" ,;:.!?-\u2013\u2014")) or item


def built_in(sid, cwd, prompt):
    """The title the hook works out itself, or "": this machine's records and git only."""
    try:
        portable()  # puts the plugin's helpers on the path
        import session_item as record
        kept = record.read(sid)
        if kept:
            return item_title(kept["item"], kept.get("title"))
        named = record.branch_item(branch_of(cwd))
        if named and not record.held_elsewhere(sid, named):
            return item_title(named)
        named = record.item_in(prompt)
        return item_title(named) if named else ""
    except Exception:
        return ""


def clean(value):
    """One line: no control characters (C0, DEL and C1), no direction marks or overrides, no `|`;
    whitespace collapsed, at most 64 characters. A title can come from an item anyone in the
    organization named, and it ends up in a terminal's title."""
    text = "".join(" " if unicodedata.category(c) == "Cc" or c in DIRECTION or c == "|" else c for c in value)
    return " ".join(text.split())[:TITLE_LIMIT].strip()


def run(command, root, sid, current, owned, prompt):
    """The command's stdout, or None when it failed, timed out or could not start."""
    env = dict(os.environ)
    env.update({"CLAUDE_CODE_SESSION_ID": sid, "SESSION_TITLE": current})
    env.pop("SESSION_TITLE_OWNED", None)
    if owned:
        env["SESSION_TITLE_OWNED"] = "1"
    for name in ("SESSION_ITEM", "SESSION_ITEM_TITLE"):
        env.pop(name, None)
    kept = session_item(sid)
    if kept:
        env["SESSION_ITEM"] = kept["item"]
        if kept.get("title"):
            env["SESSION_ITEM_TITLE"] = kept["title"]
    data = prompt.encode("utf-8", "replace")[:PROMPT_LIMIT]
    data = data.decode("utf-8", "ignore").encode("utf-8")  # never end inside a character
    helper = portable()
    try:
        # /bin/sh -c (what shell=True runs) on macOS and Linux, Git for Windows' bash on Windows
        child = subprocess.Popen(helper.shell(command), cwd=root, env=env, stdin=subprocess.PIPE,
                                 stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, **helper.group())
    except Exception:
        return None
    deadline = time.monotonic() + COMMAND_TIMEOUT
    chunks, ended, finished = [], [], threading.Event()

    def feed():
        try:
            child.stdin.write(data)
            child.stdin.close()
        except Exception:
            pass  # the command did not read its stdin

    def drain():
        # A thread, not select(): on Windows select() waits on sockets only, never on a pipe.
        size = 0
        try:
            while size <= OUTPUT_LIMIT:
                chunk = os.read(child.stdout.fileno(), 65536)
                if not chunk:
                    ended.append(True)
                    break
                chunks.append(chunk)
                size += len(chunk)
        except Exception:
            pass
        finished.set()

    threads = [threading.Thread(target=work, daemon=True) for work in (feed, drain)]
    done = False
    try:
        for thread in threads:
            thread.start()
        finished.wait(max(0, deadline - time.monotonic()))
        done = bool(ended)
        if done:
            child.wait(timeout=max(0.01, deadline - time.monotonic()))
    except Exception:
        done = False
    if not done or child.returncode is None:
        # out of time, too much output, or the command outlived its stdout: stop all of it
        helper.kill_tree(child)
        try:
            child.wait(timeout=1)
        except Exception:
            pass
    for thread, stream in zip(threads, (child.stdin, child.stdout)):
        thread.join(timeout=0.2)
        if thread.is_alive():
            continue  # held by something outside the command's group: left to the process's exit
        try:
            stream.close()
        except Exception:
            pass
    if not done or child.returncode != 0:
        return None
    return b"".join(chunks).decode("utf-8", "replace")


def hook():
    try:
        payload = json.loads(portable().stdin_text(PAYLOAD_LIMIT) or "{}")
    except Exception:
        return
    if not isinstance(payload, dict):
        return
    event, sid = payload.get("hook_event_name"), payload.get("session_id")
    if event not in EVENTS or not isinstance(sid, str) or not SESSION_ID.match(sid):
        return
    if event == "SessionStart" and payload.get("source") not in SOURCES:
        return
    if event == "SessionStart" and payload.get("source") == "startup":
        prune(sid, time.time())  # reads nothing but this hook's own directory, and only when it exists
    current = payload.get("session_title") if isinstance(payload.get("session_title"), str) else ""
    asked = requested(sid)
    if asked and last_set(sid).get("applied") != asked[1]:
        # a person asked for this name on the Agent Fleet: it wins over any title once, and is never
        # the hook's own, so a later /rename and the repository's own titles take over again after it
        name, at = asked
        remember(sid, name, False, applied=at)  # before printing: a title the hook cannot record is never set
        if name != current:
            sys.stdout.write(json.dumps({"hookSpecificOutput": {"hookEventName": event, "sessionTitle": name}}) + "\n")
            sys.stdout.flush()
        return
    cwd = payload.get("cwd") if isinstance(payload.get("cwd"), str) and payload.get("cwd") else os.getcwd()
    root, config = config_root(cwd)
    if config is None:
        return  # a config that cannot be read may hold a command or the switch: leave the name alone
    command = title_command(config) if root else None
    if not command and not (root and auto_title(config)):
        return  # no repository, or no command and the built-in title off: nothing runs or is written
    mine = last_set(sid)
    if mine:
        try:  # a session still in use keeps its record however long its title stays the same
            os.utime(os.path.join(records_path(), sid + ".json"))
        except OSError:
            pass
    owned = bool(current) and mine.get("own") is True and mine.get("title") == current
    if current and mine.get("own") is True and not owned:
        # a person renamed the session since: the hook's title is no longer its own, even if the
        # person later names it back to that same text
        remember(sid, mine["title"], False)
    prompt = payload.get("prompt") if event == "UserPromptSubmit" and isinstance(payload.get("prompt"), str) else ""
    if command:
        out = run(command, root, sid, current, owned, prompt)
        if out is None:
            return
        lines = out.splitlines()
    elif current and not owned:
        return  # a person's name: the built-in title works nothing out
    else:
        lines = [built_in(sid, cwd, prompt)]
    title = clean(lines[0]) if lines else ""
    replace = len(lines) > 1 and lines[1].strip() == "replace"
    if title and title == current and owned and replace:
        remember(sid, title, False)  # the same text, now a person's request: never replaced on its own again
        return
    if not title or title == current or not (not current or owned or replace):
        return
    remember(sid, title, not replace)  # before printing: a title the hook cannot record is never set
    sys.stdout.write(json.dumps({"hookSpecificOutput": {"hookEventName": event, "sessionTitle": title}}) + "\n")
    sys.stdout.flush()


def main(argv):
    try:
        if argv[:1] == ["hook"]:
            hook()
    except Exception:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
