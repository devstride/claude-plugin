"""Reads the agent's own conversation for a workflow run: the step runner (workflow.py) loads this
file by path, only when DevStride said the run's conversation may be kept.

Only Claude Code keeps a record this can read: one JSON line per entry in
<CLAUDE_CONFIG_DIR, else ~/.claude>/projects/<the working directory, every / and . written as ->/<session id>.jsonl.
Any other agent, or a record that cannot be found or opened safely, gives nothing.

From the main conversation only (never a helper agent's), it keeps what the person or the workflow
asked (`prompt`), the model's text replies (`reply`) and each tool the model called with its input
(`tool`). Tool output, thinking, the session's own bookkeeping and lines Claude Code marks as meta
are never kept. The record is read from a byte offset the run keeps, whole lines only, a bounded
amount at a time. Nothing here scrubs credentials: the runner does that before anything is kept.
"""
import json
import os
import re
import stat

READ_BYTES = 2 * 1048576          # what one runner command reads of the record
BATCH_ENTRIES, BATCH_BYTES = 200, 256 * 1024 - 1024  # one batch: entries, and its entries' JSON (room left for the call's other fields)
SESSION_ID = re.compile(r"^[A-Za-z0-9_-][A-Za-z0-9._-]{0,127}$")
# What a person's shell command printed (Claude Code's `!` commands): output, never kept.
COMMAND_OUTPUT = re.compile(r"^\s*<(?:local-command-std(?:out|err)|bash-std(?:out|err))>")
# A helper agent's or a background command's report, delivered as a user line: never the person's words.
NOTICE = re.compile(r"^\s*<task-notification>")


def config_dir(env):
    return env.get("CLAUDE_CONFIG_DIR") or os.path.join(os.path.expanduser("~"), ".claude")


def encoded(folder):
    """The names Claude Code may give a working directory's projects folder."""
    folder = os.path.abspath(folder)
    return [re.sub(r"[/.]", "-", folder), re.sub(r"[^A-Za-z0-9]", "-", folder)]


def record_path(env, session, folders):
    """The record of a Claude Code session, or None: under the projects folder of one of `folders`
    (the working directories it may have been started in), else in any other projects folder."""
    if not isinstance(session, str) or not SESSION_ID.match(session) or session.startswith("."):
        return None
    projects = os.path.join(config_dir(env), "projects")
    name = session + ".jsonl"
    seen = []
    for folder in folders:
        if isinstance(folder, str) and folder:
            for candidate in encoded(folder):
                if candidate not in seen:
                    seen.append(candidate)
                    path = os.path.join(projects, candidate, name)
                    if os.path.isfile(path):
                        return path
    try:
        others = sorted(os.listdir(projects))
    except OSError:
        return None
    for other in others:
        path = os.path.join(projects, other, name)
        if other not in seen and os.path.isfile(path):
            return path
    return None


def open_record(path, uid):
    """A descriptor for the record and its size, or (None, 0): a regular file this user owns, never a link."""
    if not path:
        return None, 0
    try:
        fd = os.open(path, os.O_RDONLY | getattr(os, "O_NONBLOCK", 0) | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_BINARY", 0))
    except (OSError, ValueError):
        return None, 0
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != uid:
            os.close(fd)
            return None, 0
    except OSError:
        os.close(fd)
        return None, 0
    return fd, info.st_size


def size_of(path, uid):
    """The record's size, or None when it cannot be opened safely."""
    fd, size = open_record(path, uid)
    if fd is None:
        return None
    os.close(fd)
    return size


def read_lines(path, uid, offset, skipping, limit=READ_BYTES):
    """The whole lines written since `offset`, at most `limit` bytes of them. Returns
    (lines, offset, skipping, more) or None when the record cannot be opened. A line longer than
    `limit` is passed over (`skipping` until its end); `more` is true when the read stopped at its
    limit with more written after it. A record that shrank since was replaced: it is read from its end."""
    fd, size = open_record(path, uid)
    if fd is None:
        return None
    try:
        if not isinstance(offset, int) or isinstance(offset, bool) or offset < 0 or offset > size:
            return [], size, False, False
        os.lseek(fd, offset, os.SEEK_SET)
        parts, left = [], min(limit, size - offset)
        while left > 0:
            part = os.read(fd, left)
            if not part:
                break
            parts.append(part)
            left -= len(part)
        data = b"".join(parts)
    finally:
        os.close(fd)
    more = offset + len(data) < size
    if skipping:
        end = data.find(b"\n")
        if end < 0:
            return [], offset + len(data), True, more
        offset, data, skipping = offset + end + 1, data[end + 1:], False
    end = data.rfind(b"\n")
    if end < 0:
        if len(data) >= limit:
            return [], offset + len(data), True, more  # one line longer than a read: passed over
        return [], offset, False, False  # a line still being written: read whole next time
    return data[:end].split(b"\n"), offset + end + 1, False, more


def texts(content):
    """The text blocks of a message's content, in order."""
    if isinstance(content, str):
        return [content]
    if not isinstance(content, list):
        return []
    return [block["text"] for block in content
            if isinstance(block, dict) and block.get("type") == "text" and isinstance(block.get("text"), str)]


def entries(lines):
    """The conversation the lines hold, unscrubbed: [{kind, at, text}] and, for a tool call,
    {kind: tool, at, tool, input}. Only the main conversation's lines; never tool output."""
    found = []
    for line in lines:
        if not line.strip():
            continue
        try:
            entry = json.loads(line.decode("utf-8", "replace"))
        except (ValueError, RecursionError):
            continue
        if not isinstance(entry, dict) or any(
                entry.get(flag) is True
                for flag in ("isSidechain", "isMeta", "isCompactSummary", "isVisibleInTranscriptOnly")):
            continue  # a helper agent's lines, the agent's own notes, a compaction's retelling
        message = entry.get("message") if isinstance(entry.get("message"), dict) else {}
        at = entry.get("timestamp")
        if entry.get("type") == "user":
            said = [text for text in texts(message.get("content"))
                    if text.strip() and not COMMAND_OUTPUT.match(text) and not NOTICE.match(text)]
            if said:
                found.append({"kind": "prompt", "at": at, "text": "\n\n".join(said)})
        elif entry.get("type") == "assistant" and isinstance(message.get("content"), list):
            for block in message["content"]:
                if not isinstance(block, dict):
                    continue
                if block.get("type") == "text" and isinstance(block.get("text"), str) and block["text"].strip():
                    found.append({"kind": "reply", "at": at, "text": block["text"]})
                elif block.get("type") == "tool_use" and isinstance(block.get("name"), str) and block["name"]:
                    found.append({"kind": "tool", "at": at, "tool": block["name"], "input": block.get("input")})
    return found


def batches(kept, first):
    """Entries already scrubbed, as numbered batches from `first`: each at most BATCH_ENTRIES
    entries and BATCH_BYTES of JSON."""
    out, batch, size = [], [], 2
    for entry in kept:
        more = len(json.dumps(entry, separators=(",", ":"))) + 1  # escaped: never longer however it is sent
        if batch and (len(batch) >= BATCH_ENTRIES or size + more > BATCH_BYTES):
            out.append({"batch": first + len(out), "entries": batch})
            batch, size = [], 2
        batch.append(entry)
        size += more
    if batch:
        out.append({"batch": first + len(out), "entries": batch})
    return out
