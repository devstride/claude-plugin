#!/usr/bin/env python3
"""What a session did, kept on this machine until its next status report carries it to DevStride.

The Agent Fleet shows what each session is doing: which tools it ran, when its person sent a message
and when a turn ended. The presence hook notes each of those here as it happens, with no network
call; the built-in reporter sends what was noted with the session's next status report and removes
what DevStride answered it had recorded.

Nothing is noted until DevStride says it keeps this session's activity: a recorded report's answer
carries `recordActivity: true` only while the organization keeps agent conversations. The reporter
then switches noting on for the session; an answer without it (an organization that keeps none, or a
server from before this) switches it off and removes what was noted.

One entry is {"at": epoch milliseconds, "kind": "tool" | "prompt" | "turn-end"}, and for a tool its
name (`tool`) and at most 160 characters of `text` built by these fixed rules, and by nothing else:

  Bash                            the call's own `description`, never its command; a path it names
                                  outside the checkout is written as the file's name alone
  Read, Edit, Write, NotebookEdit the file's path inside the checkout; outside it, the file's name alone
  Skill                           the skill's name
  Agent, Task                     the call's own `description`, by the same rule
  WebFetch                        the address's host, never the address
  every other tool                no text: the tool's name alone (an MCP tool's name already holds its
                                  server and tool)

Never a prompt, a reply, a command line, a tool's output or a file's content. The reporter also
withholds credentials and e-mail addresses from each text before it is sent, and a description
longer than an entry holds has them withheld here, before it is cut: a credential the cut would
split (a password whose `@host` falls past it) is never kept.

The notes are ${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/session-activity/<session>.jsonl (one
entry a line), with <session>.on (noting is switched on; it holds what the reporter gave to name
the organization whose answer switched it on, a digest, never an id) and <session>.lock beside it,
owner-only in an owner-only directory. A file past 256 KB takes no more until a report empties it.
The session's end removes all three, and a new session's start prunes files untouched for 7 days.
python3 and the standard library only.
"""
import hashlib
import json
import os
import re
import stat
import sys
import time
import urllib.parse

sys.dont_write_bytecode = True  # never leave compiled files in the installed plugin
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import portable  # noqa: E402

SESSION_ID = re.compile(r"^[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}$")   # the hooks' session ids
TOOL = re.compile(r"^[A-Za-z0-9_.:-]{1,128}$")   # a tool's name as DevStride takes it
KINDS = {"PostToolUse": "tool", "PostToolUseFailure": "tool", "UserPromptSubmit": "prompt",
         "Stop": "turn-end", "StopFailure": "turn-end"}   # the hook events that note an entry
FILE_TOOLS = {"Read": "file_path", "Edit": "file_path", "Write": "file_path", "NotebookEdit": "notebook_path"}
DESCRIBED = ("Bash", "PowerShell", "Agent", "Task")   # tools whose call carries its own description
TEXT_MAX = 160           # UTF-16 units, as DevStride counts them
SCRUB_AHEAD = 2048       # characters past the cut read for a credential the cut would split
HOLDER = re.compile(r"^[A-Za-z0-9_-]{1,64}\Z")   # what names who switched noting on
REPORT_MAX = 60          # entries one report carries; older ones are dropped
COUNT_MAX = 100000
BUFFER_MAX = 262144      # bytes of notes kept for one session
KEEP = 7 * 24 * 3600
SUFFIXES = (".jsonl", ".on", ".lock")


def directory():
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    return os.path.join(base, "devstride-plugin", "session-activity")


def path(sid, suffix):
    return os.path.join(directory(), sid + suffix)


def trusted():
    """Whether the notes directory and its parent are real directories this user owns, not links,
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


def own_file(full):
    """Whether `full` is a regular file this user owns, never a link."""
    try:
        info = os.lstat(full)
    except OSError:
        return False
    return stat.S_ISREG(info.st_mode) and info.st_uid == portable.uid()


def recording(sid):
    """Whether noting is switched on for the session: one look at one file, so a session whose
    organization keeps nothing costs its hooks nothing more."""
    return isinstance(sid, str) and bool(SESSION_ID.match(sid)) and own_file(path(sid, ".on")) and trusted()


def one_line(text):
    """The text as one line: control characters become spaces, and runs of spaces one."""
    return " ".join("".join(" " if ord(c) < 32 or 127 <= ord(c) < 160 else c for c in text).split())


def clip(text, limit=TEXT_MAX):
    """One line of at most `limit` UTF-16 units: control characters become spaces, runs of spaces
    one, and no half of a character pair is left at the cut. None when nothing is left."""
    if not isinstance(text, str):
        return None
    text = one_line(text)
    out, used = [], 0
    for character in text:
        size = 2 if ord(character) > 0xFFFF else 1
        if used + size > limit:
            break
        out.append(character)
        used += size
    return "".join(out).strip() or None


def scrubber():
    """The rule a kept conversation's text goes through (credentials and e-mail addresses withheld,
    home folders written as ~; skills/run-workflow/scripts/workflow.py), or None when it cannot be
    loaded here."""
    try:
        skills = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
        folder = os.path.join(skills, "run-workflow/scripts")
        if folder not in sys.path:
            sys.path.append(folder)
        import workflow
        return workflow.conversation_text
    except Exception:
        return None


# A path written in a description. It starts at the root, at a home folder, at an environment
# variable ($NAME, ${NAME}, %NAME%, $env:NAME), at a drive or with `..`, or on a network share
# (`\\server\share`, `//server/share`). Never part of a web address, never a request's route
# (`GET /v1/items`), and never the tail of a path written from the checkout. Whether this machine
# has the path decides only where a path written with spaces ends, never whether it is one, and the
# name an entry carries is always the one the description wrote: no variable is ever read.
SEGMENT = r"[^\s/\\'\"`<>|;,()\[\]{}=]+"
WRITTEN_PATH = re.compile(
    r"(?<![A-Za-z0-9_/.~$})\]\\])(?:(?:~(?:[A-Za-z_][\w.-]*)?|\$[Ee][Nn][Vv]:[A-Za-z_]\w*|\$[A-Za-z_]\w*|\$\{(?:[Ee][Nn][Vv]:)?[A-Za-z_]\w*\}"
    r"|%%[^%%\s/\\]+%%|[A-Za-z]:|(?:\.[/\\])?\.\.|[/\\]{2}%s)(?=[/\\])(?:[/\\]%s)*|/%s(?:(?:/%s)+|(?=[/\\]))"
    r"|(?<=[\"`])/%s(?=[^\"`/\\]*[/\\][^\"`]*[\"`]))[/\\]?"   # last: in quotes, a first folder named with a space
    % (SEGMENT, SEGMENT, SEGMENT, SEGMENT, SEGMENT))
# file:///a/b is /a/b, file://server/a is //server/a, and smb://server/a is a share too
FILE_ADDRESS = re.compile(r"\b(?:file|smb|afp|nfs|cifs):(?://(?=/))?(?=/)", re.I)
FILE_NAME = re.compile(r"\.[A-Za-z][A-Za-z0-9]{0,7}$")   # the path's last part is a file's name
NEXT_WORD = re.compile(r"\s+(\S+)")
A_PART = re.compile(r"[/\\][^/\\]")               # a separator with a name after it
DRIVE_ROOT = re.compile(r"^/([A-Za-z]):?(?=/)")   # /c/Users and /C:/Users, as a Windows shell writes a drive
WINDOWS = os.name == "nt"
ROUTE_VERBS = ("GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS")
ROUTE = re.compile(r"(?:/[A-Za-z0-9._~:{}$@+=&?#%*-]*)+$")   # how a request's route is written
# After a request's verb, a path from the root in one of these folders is still a path, not a route.
LOCAL_ROOTS = ("Users", "home", "root", "tmp", "var", "etc", "mnt", "media", "Volumes", "opt", "usr",
               "srv", "private", "Library")
SHARE = ("\\\\", "//")
# Words of a sentence that hold a slash and are no part of a path: these and plain fractions.
SLASH_WORDS = ("and/or", "w/o", "w/", "n/a", "i/o", "either/or", "yes/no", "on/off", "ci/cd", "tcp/ip")
FRACTION = re.compile(r"\d+/\d+$")
MORE_WORDS = 20          # words read past a path for the rest of one written with spaces,
PLAIN_RUN = 4            # and at most this many in a row that hold no separator
LOOKUPS = 16             # at most this many looks at the disk for one description, and this many
RESOLVED = 8             # paths under the checkout resolved on it,
LOOKING = 0.5            # and none once they have taken this many seconds
PATHS_READ = TEXT_MAX + SCRUB_AHEAD   # no more of a description is read for paths: the rest is cut
OPENS = "'\"`([{<"
AFTER_A_PATH = "'\"`)]>.,;:!?"
ENDS_A_CLAUSE = ",:;!?"


def on_disk(written):
    """The path a description wrote, as this machine reads it, or None when only a variable, another
    account's home folder or a network share would say where it is: none of those is ever read."""
    written = written.replace("\\ ", " ")
    if written[:2] in SHARE or "$" in written or "%" in written:
        return None
    if WINDOWS:
        written = DRIVE_ROOT.sub(lambda drive: drive.group(1) + ":", written)
    if written[:1] == "~":
        if written[1:2] not in ("/", "\\" if WINDOWS else "/"):
            return None
        written = os.path.expanduser("~") + written[1:]
    return None if written[:2] in SHARE else written


def last_part(written):
    """The file's name as the description wrote it."""
    return re.split(r"[/\\]", written.replace("\\ ", " ").rstrip("/\\"))[-1]


def looked(left, which=0):
    """Spends one of the looks at the disk this description has left; False when none is."""
    if left[which] <= 0 or time.monotonic() > left[2]:
        return False
    left[which] -= 1
    return True


def found(written, left):
    """"file" or "folder" when this machine has the path, else None."""
    try:
        place = on_disk(written)
        if place is None or not looked(left) or not os.path.lexists(place):
            return None
        return "folder" if os.path.isdir(place) else "file"
    except (OSError, ValueError):
        return None


def checkout_roots(top):
    """The checkout as a path may be written under it: as given, and as the disk resolves it."""
    try:
        return [os.path.normcase(os.path.normpath(root)) for root in (top, os.path.realpath(top))] if top else []
    except (OSError, ValueError):
        return []


def in_checkout(written, top, roots, left):
    """The path from the checkout of a path written under it (`roots`), else None. The disk is asked
    only about a path whose writing already places it under the checkout."""
    try:
        whole = on_disk(written)
        if not roots or whole is None or not os.path.isabs(whole):
            return None
        plain = os.path.normcase(os.path.normpath(whole))
        if not any(plain == root or plain.startswith(root.rstrip(os.sep) + os.sep) for root in roots):
            return None
    except (OSError, ValueError):
        return None
    return inside_of(whole, top, roots[-1]) if looked(left, 1) else None


def parted(named):
    """Whether a word of the sentence holds a path's separator, and is no plain word that has one."""
    return ("/" in named or "\\" in named) and named.lower() not in SLASH_WORDS and not FRACTION.match(named)


def path_end(text, start, end, top, left):
    """Where the path that begins at `start` ends. A path written inside quotes ends at the closing
    quote. Otherwise the whole of its own word is part of it (a folder's name may hold a comma, a
    quote or a bracket), and past that the longest stretch that is a path on this machine wins: on
    through the next words (a name may hold spaces), and a file ends it. When nothing more of it is
    on this machine, it runs, unless it already names a file or ends at a separator, on to the last
    of the next words that holds a separator (and the file's name after it), so that no folder's name
    is left behind; never past a file's name, the end of a clause, a run of plain words or into a
    path that is in the checkout. Reading stops at a web address or the next path."""
    quote = text[start - 1:start]
    closing = text.find(quote, end) if start and quote in ("'", '"', "`") else -1
    if closing >= 0 and quote != "'":
        return closing
    while closing >= 0 and text[closing + 1:closing + 2].isalnum():
        closing = text.find(quote, closing + 1)   # an apostrophe inside a name closes nothing
    stop = text.find(" ", end)   # one_line left no other white space
    stop = len(text) if stop < 0 else stop
    floor = max(end, start + len(text[start:stop].rstrip(AFTER_A_PATH)), closing)
    known = what = None
    here = found(text[start:floor], left)
    if here:
        known, what = floor, here
    guessed = floor
    closed = text[floor - 1] in "/\\" and text[floor - 1:floor + 1] != "\\ "   # written to its closing separator
    guessing, spaced, plain = not closed and not FILE_NAME.search(text[start:floor]), False, 0
    at = max(stop, floor)
    for _ in range(MORE_WORDS):
        word = NEXT_WORD.match(text, at)
        if what == "file" or not word or "://" in word.group(1) or WRITTEN_PATH.match(word.group(1).lstrip(OPENS)):
            break
        named = word.group(1).rstrip(AFTER_A_PATH)
        apart = parted(named)
        plain = 0 if apart else plain + 1
        if (text[at - 1] in ENDS_A_CLAUSE and not apart) or plain > PLAIN_RUN:
            guessing = False
        at = word.end()
        kept = text[start:at].rstrip(AFTER_A_PATH)
        here = found(kept, left)
        if here:
            known, what = start + len(kept), here
        if guessing and apart:
            if top and not os.path.isabs(named) and found(os.path.join(top, named), left):
                guessing = False   # a path of the checkout, written from it
            else:
                guessed, guessing, spaced = start + len(kept), not FILE_NAME.search(named), True
        elif guessing and spaced and FILE_NAME.search(named):
            guessed, guessing = start + len(kept), False   # the file's own name, written with a space
    if known is None or (what == "folder" and guessed > known):
        return guessed   # a folder that is there may only share the first word of the one that was meant
    return max(known, floor)


def a_route(text, start, end, top, left):
    """Whether the path from the root at `start` is a request's route: its verb stands right before
    it (an opening quote or bracket may come between), it is written as a route is (no space, no
    bracket), it neither names a file nor starts in a folder or drive every computer has at its
    root, and read as a path it would end with its own word."""
    opened = start
    while opened and text[opened - 1] in OPENS:
        opened -= 1
    if text[opened - 1:opened] != " " or text[:opened - 1].rsplit(" ", 1)[-1].lstrip(OPENS) not in ROUTE_VERBS:
        return False
    stop = text.find(" ", end)
    stop = len(text) if stop < 0 else stop
    own = max(end, start + len(text[start:stop].rstrip(AFTER_A_PATH)))
    route = text[start:own].rstrip(AFTER_A_PATH)
    first = route.split("/")[1]
    if not ROUTE.match(route) or first in LOCAL_ROOTS or len(first) == 1 or FILE_NAME.search(route.rstrip("/")):
        return False
    following = NEXT_WORD.match(text, stop)
    if following and own == stop and FILE_NAME.search(following.group(1).rstrip(AFTER_A_PATH)):
        return False   # a file's name written with a space
    return path_end(text, start, end, top, left) <= own


def paths_named(text, top):
    """The text with each path it names outside the checkout `top` written as the file's name alone,
    exactly as the description wrote that name; one inside the checkout is written from the
    checkout."""
    text = FILE_ADDRESS.sub("", text)
    out, at, left, roots = [], 0, [LOOKUPS, RESOLVED, time.monotonic() + LOOKING], None
    while True:
        match = WRITTEN_PATH.search(text, at)
        if not match:
            break
        start, end = match.span()
        word = text.rfind(" ", 0, start) + 1   # one_line left no other white space
        rooted = text[start] == "/" and text[start + 1:start + 2] != "/"
        roots = checkout_roots(top) if roots is None else roots
        tail = rooted and ("/" in text[word:start] or "\\" in text[word:start])
        if "://" in text[word:start + 2] or tail or (rooted and a_route(text, start, end, top, left)):
            # inside a web address, the rest of a path written from the checkout, or a request's
            # route: kept as written
            end = max(end, text.find(" ", end)) if rooted and not tail else end
            out.append(text[at:end])
            at = end
            continue
        end = path_end(text, start, end, top, left)
        written = text[start:end]
        if not A_PART.search(written):
            out.append(text[at:end])   # `~/` or `../` alone names nothing
            at = end
            continue
        out.extend((text[at:start], in_checkout(written, top, roots, left) or last_part(written)))
        at = end
    out.append(text[at:])
    return "".join(out)


def described(text, top=None, prose=True):
    """A call's own description as an entry carries it, with no path outside the checkout (`prose`
    false: the text is a file's path already, written by `file_text`). One that fits is kept as it
    is, for the reporter to scrub whole; a longer one is scrubbed before it is cut, with room to
    spare past the cut, and kept only when the rule could be loaded. None when nothing is left."""
    if not isinstance(text, str):
        return None
    whole = one_line(paths_named(one_line(text)[:PATHS_READ], top)) if prose else one_line(text)
    short = clip(whole)
    if short == whole or not short:
        return short
    scrub = scrubber()
    return clip(scrub(whole[:TEXT_MAX + SCRUB_AHEAD], TEXT_MAX + SCRUB_AHEAD)) if scrub else None


def host_of(address):
    """A web address's host, lower case, with no user name, password or port; None when it has none."""
    if not isinstance(address, str):
        return None
    try:
        parts = urllib.parse.urlsplit(address.strip())
        host = parts.hostname if parts.scheme and parts.netloc else None
    except ValueError:
        return None
    return ("[%s]" % host if ":" in host else host) if host else None


def inside_of(name, top, resolved=None):
    """The path from the checkout `top` (`resolved`: as the disk resolves it, when the caller has it)
    of the file at the absolute path `name` inside it, else None."""
    try:
        inside = os.path.relpath(os.path.realpath(name), resolved or os.path.realpath(top))
    except (OSError, ValueError):
        return None
    if inside and inside != os.pardir and not inside.startswith(os.pardir + os.sep) and not os.path.isabs(inside):
        return inside.replace(os.sep, "/")
    return None


def file_text(name, top):
    """A file's path inside the checkout `top`; outside it, or with no checkout, its name alone."""
    if not isinstance(name, str) or not name.strip():
        return None
    name = name.strip()
    if top and os.path.isabs(name):
        return inside_of(name, top) or os.path.basename(name)
    if top and not os.path.isabs(name) and os.pardir not in name.replace("\\", "/").split("/"):
        return name.replace(os.sep, "/")   # already written from the checkout
    return os.path.basename(name.replace("\\", "/").rstrip("/")) or None


def describe(tool, tool_input, top):
    """The text a tool call's entry carries, by the fixed rules above; None for a tool with none."""
    given = tool_input if isinstance(tool_input, dict) else {}
    if tool in DESCRIBED:
        return described(given.get("description"), top)
    if tool in FILE_TOOLS:   # a path already: never read for paths; a long one is scrubbed before it is cut too
        return described(file_text(given.get(FILE_TOOLS[tool]), top), prose=False)
    if tool == "Skill":
        return clip(given.get("skill"))
    if tool == "WebFetch":
        return clip(host_of(given.get("url")))
    return None


def entry_of(kind, payload, top, at):
    """The entry one hook event notes, or None when it notes none."""
    entry = {"at": int(at), "kind": kind}
    if kind != "tool":
        return entry
    tool = payload.get("tool_name") if isinstance(payload, dict) else None
    if not isinstance(tool, str) or not TOOL.match(tool):
        return None
    entry["tool"] = tool
    text = describe(tool, payload.get("tool_input"), top)
    if text:
        entry["text"] = text
    return entry


def locked(sid):
    """The session's lock, held: a descriptor to close, or None when it cannot be taken."""
    fd = os.open(path(sid, ".lock"), os.O_RDWR | os.O_CREAT | portable.flags("O_NOFOLLOW"), 0o600)
    try:
        portable.lock(fd, True)
        return fd
    except OSError:
        os.close(fd)
        return None


def note(sid, event, payload, top, now=None):
    """Note what one hook event says the session did; nothing unless noting is switched on. No
    network, and one short append."""
    kind = KINDS.get(event)
    if not kind or not recording(sid):
        return
    entry = entry_of(kind, payload, top, (time.time() if now is None else now) * 1000)
    if not entry:
        return
    line = (json.dumps(entry, separators=(",", ":"), sort_keys=True) + "\n").encode()
    fd = locked(sid)
    if fd is None:
        return
    try:
        notes = os.open(path(sid, ".jsonl"),
                        os.O_WRONLY | os.O_CREAT | os.O_APPEND | portable.flags("O_NOFOLLOW"), 0o600)
        try:
            info = os.fstat(notes)
            if stat.S_ISREG(info.st_mode) and info.st_uid == portable.uid() and info.st_size + len(line) <= BUFFER_MAX:
                if not portable.private(info.st_mode):
                    os.fchmod(notes, 0o600)  # a file that was here already, open to others: owner-only again
                os.write(notes, line)
        finally:
            os.close(notes)
    finally:
        os.close(fd)


def read_lines(sid):
    """The session's noted lines, oldest first; the caller holds the lock."""
    full = path(sid, ".jsonl")
    if not own_file(full):
        return []
    fd = os.open(full, os.O_RDONLY | portable.flags("O_NONBLOCK", "O_NOFOLLOW"))
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != portable.uid():
            return []
        data = b""
        while len(data) <= BUFFER_MAX:
            piece = os.read(fd, 65536)
            if not piece:
                break
            data += piece
    finally:
        os.close(fd)
    return data.splitlines()


def valid(raw):
    """One noted line as an entry, or None: only what `entry_of` writes is ever sent."""
    try:
        entry = json.loads(raw)
    except ValueError:
        return None
    if not isinstance(entry, dict) or entry.get("kind") not in ("tool", "prompt", "turn-end"):
        return None
    at = entry.get("at")
    if not isinstance(at, int) or isinstance(at, bool) or at < 0:
        return None
    out = {"at": at, "kind": entry["kind"]}
    if entry["kind"] == "tool":
        if not isinstance(entry.get("tool"), str) or not TOOL.match(entry["tool"]):
            return None
        out["tool"] = entry["tool"]
        text = clip(entry.get("text"))
        if text:
            out["text"] = text
    return out


def collapsed(entries):
    """Entries with each run of identical ones as one, carrying the last one's time and a `count`."""
    out = []
    for entry in entries:
        last = out[-1] if out else None
        if last and all(last.get(key) == entry.get(key) for key in ("kind", "tool", "text")):
            last["at"] = max(last["at"], entry["at"])
            last["count"] = min(COUNT_MAX, last.get("count", 1) + 1)
        else:
            out.append(dict(entry))
    return out


def take(sid):
    """(the entries the next report carries, how many noted lines they stand for): the newest 60
    after runs are collapsed, oldest first. ([], 0) when noting is off or nothing was noted. The
    lines stay until `sent` removes them."""
    if not recording(sid):
        return [], 0
    fd = locked(sid)
    if fd is None:
        return [], 0
    try:
        lines = read_lines(sid)
    finally:
        os.close(fd)
    entries = collapsed(sorted((e for e in (valid(line) for line in lines) if e), key=lambda e: e["at"]))
    return entries[-REPORT_MAX:], len(lines)


def sent(sid, lines):
    """Remove the first `lines` noted lines, which a report carried (or dropped as too old): what
    was noted while the report was on its way stays for the next one."""
    if not lines or not isinstance(sid, str) or not SESSION_ID.match(sid) or not trusted():
        return
    fd = locked(sid)
    if fd is None:
        return
    try:
        rest = read_lines(sid)[lines:]
        full = path(sid, ".jsonl")
        if not rest:
            if own_file(full):
                os.unlink(full)
            return
        temporary = os.path.join(directory(), ".%s.%d.tmp" % (sid, os.getpid()))
        out = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | portable.flags("O_NOFOLLOW"), 0o600)
        try:
            os.write(out, b"\n".join(rest) + b"\n")
        finally:
            os.close(out)
        portable.replace(temporary, full)
    finally:
        os.close(fd)


def holder_of(organization):
    """What names an organization as the one whose answer switched noting on: a digest of its id,
    never the id (no file of the notes holds one)."""
    return hashlib.sha256(str(organization or "").encode()).hexdigest()[:32]


def granted_by(sid):
    """What `switch_on` was given to name who switched the session's noting on; "" when noting is
    off, it was given nothing, or the file cannot be read."""
    if not recording(sid):
        return ""
    try:
        fd = os.open(path(sid, ".on"), os.O_RDONLY | portable.flags("O_NONBLOCK", "O_NOFOLLOW"))
        try:
            info = os.fstat(fd)
            mine = stat.S_ISREG(info.st_mode) and info.st_uid == portable.uid()
            held = os.read(fd, 65).decode("ascii", "replace") if mine else ""
        finally:
            os.close(fd)
    except OSError:
        return ""
    return held if HOLDER.match(held) else ""


def switch_on(sid, holder=""):
    """DevStride keeps this session's activity: note what it does from now on. `holder` names whose
    answer said so (the reporter gives a digest of the organization, never its id), for the
    reporter to send the notes to nobody else."""
    holder = holder if isinstance(holder, str) and HOLDER.match(holder) else ""
    if not isinstance(sid, str) or not SESSION_ID.match(sid) or (recording(sid) and granted_by(sid) == holder):
        return
    os.makedirs(os.path.dirname(directory()), mode=0o700, exist_ok=True)  # private when this creates it
    os.makedirs(directory(), mode=0o700, exist_ok=True)
    if not trusted():
        raise OSError("untrusted directory")
    if not portable.IS_WINDOWS and not portable.private(os.lstat(directory()).st_mode):
        os.chmod(directory(), 0o700)  # a directory that was here already: owner-only again
    fd = os.open(path(sid, ".on"), os.O_WRONLY | os.O_CREAT | os.O_TRUNC | portable.flags("O_NOFOLLOW"), 0o600)
    try:
        os.write(fd, holder.encode("ascii"))
    finally:
        os.close(fd)


def forget(sid):
    """DevStride keeps nothing for this session (or it ended): stop noting and remove what was noted."""
    if not isinstance(sid, str) or not SESSION_ID.match(sid) or not trusted():
        return
    for suffix in (".on", ".jsonl", ".lock"):   # the switch first: nothing more is noted
        full = path(sid, suffix)
        try:
            if own_file(full):
                os.unlink(full)
        except OSError:
            pass


def prune(keep=None, now=None):
    """Remove other sessions' files untouched for 7 days (and stray temporary files)."""
    if not trusted():
        return
    now = time.time() if now is None else now
    try:
        names = os.listdir(directory())
    except OSError:
        return
    for name in names:
        if keep and any(name == keep + suffix for suffix in SUFFIXES):
            continue
        full = os.path.join(directory(), name)
        try:
            info = os.lstat(full)
            if stat.S_ISREG(info.st_mode) and info.st_uid == portable.uid() and now - info.st_mtime > KEEP:
                os.unlink(full)
        except OSError:
            pass
