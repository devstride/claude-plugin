#!/usr/bin/env python3
"""The work item a session is on, kept on this machine for the session's live status and its name.

A session's branch names its item once it has cut one (`jane/03-14-26/I20100-attachment-storage`).
Before that, a session that has already leased a checkout for an item, or claimed a story, names
none, and the Agent Fleet said "Not on a work item". The steps that take a checkout or a story for
an item write it here; the presence hook reports it while the branch names no item; the built-in
reporter adds the item's title once; and the title hook names the session after it, or hands both
to the repository's own `session.titleCommand` when it names one.

  python3 session_item.py record <text>   keep the ONE item number <text> names (`I20100`, or a
                                          purpose such as `I20100 attachment storage`) for this
                                          session; a text naming none, or several, keeps nothing.
                                          Prints `SESSION ITEM: <item>` or `SESSION ITEM: NONE`.
  python3 session_item.py clear           forget this session's item. Prints `SESSION ITEM: CLEARED`.
  python3 session_item.py show            prints `SESSION ITEM: <item>[ <title>]` or `SESSION ITEM: NONE`.

The session is CLAUDE_CODE_SESSION_ID, else CODEX_THREAD_ID. Always exit 0: the record is a
convenience for what the session shows, never a step's verdict.

The record is ${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/session-item/<session>.json, owner-only in
an owner-only directory, holding only the item number, its title once the reporter has read it, and
`titleRead` (the item whose title was asked for, so a refusal is not asked again every minute). The
presence hook's end removes it, and a new session's start prunes records untouched for 7 days.
python3 and the standard library only.
"""
import json
import os
import re
import secrets
import stat
import sys
import time

sys.dont_write_bytecode = True  # never leave compiled files in the installed plugin
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import portable  # noqa: E402

SESSION_ID = re.compile(r"^[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}$")   # the hooks' session ids
ITEM = re.compile(r"^I[0-9]{1,12}$")
ITEM_IN_TEXT = re.compile(r"(?<![A-Za-z0-9])(I[0-9]{1,12})(?![A-Za-z0-9])")   # never inside a word: `ELI5`
BRANCH_ITEM = re.compile(r"(?:^|[/_.-])(I[0-9]+)(?=$|[/_.-])")   # one whole segment of a branch name
TITLE_LIMIT = 200
RECORD_LIMIT = 4096
KEEP = 7 * 24 * 3600


def directory():
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    return os.path.join(base, "devstride-plugin", "session-item")


def path(sid):
    return os.path.join(directory(), sid + ".json")


def trusted():
    """Whether the records directory and its parent are real directories this user owns, not links,
    and neither is open to other users for writing (the parent may be open to the user's own group)."""
    for folder, closed in ((os.path.dirname(directory()), 0o002), (directory(), 0o022)):
        try:
            info = os.lstat(folder)
        except OSError:
            return False
        if not stat.S_ISDIR(info.st_mode) or info.st_uid != portable.uid() or (
                not portable.IS_WINDOWS and info.st_mode & closed):  # Windows reports no mode bits
            return False
    return True


def item_in(text):
    """The one item number a text names, or None when it names none or several."""
    if not isinstance(text, str):
        return None
    found = set(ITEM_IN_TEXT.findall(text))
    return found.pop() if len(found) == 1 else None


def branch_item(branch):
    """The item number a branch name carries (`jane/03-14-26/I20100-attachment-storage`), or "".
    The reading the session's live status and its name share."""
    match = BRANCH_ITEM.search(branch) if isinstance(branch, str) else None
    return match.group(1) if match else ""


def held_elsewhere(sid, item):
    """Whether ANOTHER session's record on this machine keeps this item, live or not: one written
    or rewritten within the last 7 days (an older one is what the prune removes, and counts for
    nothing here, so a record no prune ever reached cannot hold an item for good). A branch naming
    the item then speaks for that session, not for one that merely started in the same checkout.
    Reads only this directory."""
    if not isinstance(item, str) or not ITEM.match(item) or not trusted():
        return False
    try:
        names = os.listdir(directory())
    except OSError:
        return False
    now = time.time()
    for name in names:
        other = name[:-5] if name.endswith(".json") else ""
        if not other or other == sid or not SESSION_ID.match(other):
            continue
        try:
            if now - os.lstat(path(other)).st_mtime > KEEP:
                continue
        except OSError:
            continue
        kept = read(other)
        if kept and kept["item"] == item:
            return True
    return False


def clean_title(value):
    """A title as the record keeps it: one line, no control characters, at most 200 characters."""
    if not isinstance(value, str):
        return None
    text = "".join(" " if ord(c) < 32 or ord(c) == 127 else c for c in value)
    return " ".join(text.split())[:TITLE_LIMIT].strip() or None


def read(sid):
    """{"item", "title"?, "titleRead"?} for the session, or None: a regular file this user owns,
    never a link."""
    if not isinstance(sid, str) or not SESSION_ID.match(sid) or not trusted():
        return None
    try:
        if not stat.S_ISREG(os.lstat(path(sid)).st_mode):
            return None
        fd = os.open(path(sid), os.O_RDONLY | portable.flags("O_NONBLOCK", "O_NOFOLLOW"))
    except OSError:
        return None
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != portable.uid() or info.st_size > RECORD_LIMIT:
            return None
        record = json.loads(os.read(fd, RECORD_LIMIT + 1))
    except Exception:
        return None
    finally:
        os.close(fd)
    if not isinstance(record, dict) or not isinstance(record.get("item"), str) or not ITEM.match(record["item"]):
        return None
    out = {"item": record["item"]}
    title = clean_title(record.get("title"))
    if title:
        out["title"] = title
    if record.get("titleRead") == record["item"]:
        out["titleRead"] = record["item"]
    return out


def write(sid, item, title=None, title_read=False):
    """Keep the session's item; an owner-only file in an owner-only directory, replaced whole."""
    if not isinstance(sid, str) or not SESSION_ID.match(sid) or not isinstance(item, str) or not ITEM.match(item):
        return
    os.makedirs(os.path.dirname(directory()), mode=0o700, exist_ok=True)  # private when this creates it
    os.makedirs(directory(), mode=0o700, exist_ok=True)
    if not trusted():
        raise OSError("untrusted directory")
    record = {"item": item}
    title = clean_title(title)
    if title:
        record["title"] = title
    if title_read:
        record["titleRead"] = item
    temporary = os.path.join(directory(), ".%s.%s.tmp" % (sid, secrets.token_hex(8)))
    fd = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL | portable.flags("O_NOFOLLOW"), 0o600)
    try:
        os.write(fd, (json.dumps(record) + "\n").encode())
    finally:
        os.close(fd)
    portable.replace(temporary, path(sid))


def remove(sid):
    if not isinstance(sid, str) or not SESSION_ID.match(sid) or not trusted():
        return
    try:
        info = os.lstat(path(sid))
        if stat.S_ISREG(info.st_mode) and info.st_uid == portable.uid():
            os.unlink(path(sid))
    except OSError:
        pass


def prune(keep=None, now=None):
    """Remove other sessions' records untouched for 7 days (and stray temporary files)."""
    if not trusted():
        return
    keep_sid, now = keep, time.time() if now is None else now
    try:
        names = os.listdir(directory())
    except OSError:
        return
    for name in names:
        full = os.path.join(directory(), name)
        if name == "%s.json" % keep_sid:
            continue
        try:
            info = os.lstat(full)
            if stat.S_ISREG(info.st_mode) and info.st_uid == portable.uid() and now - info.st_mtime > KEEP:
                os.unlink(full)
        except OSError:
            pass


def session_id(environ=None):
    environ = os.environ if environ is None else environ
    sid = (environ.get("CLAUDE_CODE_SESSION_ID") or environ.get("CODEX_THREAD_ID") or "").strip()
    return sid if SESSION_ID.match(sid) else None


def main(argv):
    try:
        sid = session_id()
        if len(argv) == 2 and argv[0] == "record":
            item = item_in(argv[1])
            if not sid or not item:
                print("SESSION ITEM: NONE")
                return 0
            kept = read(sid)
            if not kept or kept["item"] != item:  # the same item keeps the title already read
                write(sid, item)
            print("SESSION ITEM: %s" % item)
            return 0
        if argv == ["clear"]:
            if sid:
                remove(sid)
            print("SESSION ITEM: CLEARED")
            return 0
        if argv == ["show"]:
            kept = read(sid) if sid else None
            print("SESSION ITEM: %s" % (" ".join(v for v in (kept["item"], kept.get("title")) if v) if kept else "NONE"))
            return 0
        print("usage: session_item.py record <text> | clear | show", file=sys.stderr)
        return 0
    except Exception:
        print("SESSION ITEM: NONE")
        return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
