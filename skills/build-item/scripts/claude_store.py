#!/usr/bin/env python3
"""Write one file under the checkout's own `.claude/` folder, from standard input.

    python3 claude_store.py write <path under .claude> < <file>

Claude Code refuses a write inside a checkout's `.claude/` folder with its Edit and Write tools in a
session nobody watches, whatever its allow rules say, so such a session can never update the
review's lessons file or a story's skill or rule there. This script writes it instead, and only
that: a Markdown file (`.md`) directly in `.claude/` (the lessons file) or anywhere under its
`skills/` or `rules/` folders. Everything else there stays a person's: Claude Code's settings, the
plugin's config, `hooks/`, agents, commands and any script, because each decides what a session
may run. A Markdown file whose opening block (between `---` lines) names `allowed-tools`, `hooks`,
`permissionMode` or `mcpServers` is refused too: a skill that carries them widens what a session
may do. So is one whose opening block is not plain enough to be read the same way by every YAML
reader: a quoted, escaped, aliased or indented top-level key, a tab, or a line break other than
`\\n` or `\\r\\n`. Names are compared without regard to letter case, trailing dots or spaces, as macOS and
Windows read them (`Settings.json` is `settings.json` there). The path is relative to `.claude/`; a
leading `.claude/` is read as the folder itself, so a configured `.claude/ds-lessons.md` names the
same file. A path that is absolute or holds `..` is refused, and so is a symbolic link anywhere on
the way, so nothing is written outside the folder. The folder is the one at the top of the
checkout the command runs in (`git rev-parse --show-toplevel`). The file is written whole: a
temporary file beside it, then renamed into place. `write` prints the absolute path written.
Exit 0 written, 2 refused.
Standard library only.
"""
import os
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True

WRITABLE_FOLDERS = ("skills", "rules")
ODD_BREAKS = re.compile("\r(?!\n)|[\v\f\x1c\x1d\x1e\x85  ﻿]")
GRANTING_KEYS = re.compile(r"(allowed[-_]?tools|hooks|permission[-_]?mode|mcp[-_]?servers):", re.IGNORECASE)


def refuse(message):
    print("claude_store: %s" % message, file=sys.stderr)
    return 2


def folder(cwd):
    """The `.claude` folder at the top of the checkout `cwd` is in, or None outside one."""
    done = subprocess.run(["git", "rev-parse", "--show-toplevel"], cwd=cwd, capture_output=True, text=True)
    top = done.stdout.strip()
    return os.path.join(top, ".claude") if done.returncode == 0 and top else None


def parts_of(path):
    """The path's parts, relative to `.claude/` (a leading `.claude/` is the folder itself)."""
    parts = path.replace("\\", "/").split("/")
    if len(parts) > 1 and parts[0].rstrip(". ").casefold() == ".claude":
        parts = parts[1:]
    return parts


def why_refused(path):
    """Why `path` may not be written, or None when it may."""
    if not isinstance(path, str) or not path or path.startswith(("/", "\\")) or os.path.isabs(path) or ":" in path:
        return "a path under .claude, not an absolute one: %r" % path
    parts = parts_of(path)
    if any(part.strip(". ") == "" for part in parts):
        return "a plain path under .claude, with no `..`, `.` or empty part: %r" % path
    # As a case-blind file system reads the name: `Settings.json`, `HOOKS/x` and `x.md.` are the same files.
    plain = [part.rstrip(". ").casefold() for part in parts]
    if not plain[-1].endswith(".md") or (len(plain) > 1 and plain[0] not in WRITABLE_FOLDERS):
        return ("only a Markdown file directly in .claude or under its skills/ or rules/ folders is written here; "
                "anything else decides what a session may run, and a person changes it: %r" % path)
    return None


def why_content_refused(data):
    """Why a Markdown file's text may not be written, or None: an opening block that grants tools,
    hooks, a permission mode or servers, or that is not plain enough to tell. Its top-level keys
    must be plain words (no quotes, escapes, anchors, aliases, merges or flow mappings, which a
    YAML reader would still read as one of those keys), and no line before its close may start
    `---` or `...`."""
    try:  # UTF-8 only: another encoding (UTF-16 with its mark) could hold a header this reader never sees
        text = data.decode("utf-8")
    except UnicodeDecodeError:
        return "it is not UTF-8 text; a person writes that"
    if "\0" in text:
        return "it holds a NUL character; a person writes that"
    text = text[1:] if text.startswith("﻿") else text
    # Lines break on `\n` alone, as Claude Code reads a header; any other line break, a lone `\r` or
    # a second byte-order mark could make this reader and Claude Code's see different lines.
    if ODD_BREAKS.search(text):
        return "it holds a line break other than \\n or \\r\\n, or a byte-order mark past its start; a person writes that"
    lines = [line[:-1] if line.endswith("\r") else line for line in text.split("\n")]
    while lines and not lines[0].strip():
        lines.pop(0)
    if not lines or not lines[0].lstrip().startswith("---"):
        return None
    if lines[0].rstrip(" \t") != "---":
        return "its opening line is not a plain `---`; a person writes that"
    nested_ok = False  # an indented line belongs to the key above it only when that key's value starts below it
    for n, line in enumerate(lines[1:]):
        # Claude Code's close needs a line break of its own before it, so the line straight after
        # the opener never closes the block (`---` there falls to the refusal below).
        if n > 0 and re.fullmatch(r"---[ \t]*", line):
            return None
        if line.startswith(("---", "...")):
            return "its opening block has a line starting `%s` before its close; a person writes that" % line[:3]
        if not line.strip() or line.strip().startswith("#"):
            continue
        indent = line[:len(line) - len(line.lstrip(" \t"))]
        if "\t" in indent:
            return "its opening block indents a line with a tab; a person writes that"
        if indent:
            if not nested_ok:
                return "its opening block indents a line no key above it opens; a person writes that"
            continue
        if line.startswith("- ") and nested_ok:  # an item of the list the key above opens
            continue
        key = re.fullmatch(r"([A-Za-z0-9_-]+):( .*)?", line)
        if not key:
            return "its opening block has a key that is not a plain word (%r); a person writes that" % line[:40]
        if GRANTING_KEYS.fullmatch(key.group(1) + ":"):
            return "its opening block names %s, which widens what a session may do; a person writes that" % key.group(1)
        value = (key.group(2) or "").strip()
        nested_ok = value == "" or bool(re.fullmatch(r"[|>][-+0-9]*", value))
    return "its opening block never closes; a person writes that"


def linked(base, full):
    """Whether the folder, any folder between it and the file, or the file is a symbolic link."""
    place = os.path.dirname(base)
    for part in [os.path.basename(base)] + os.path.relpath(full, base).split(os.sep):
        place = os.path.join(place, part)
        if os.path.islink(place):
            return True
    return False


def write(path, data, cwd=None):
    base = folder(cwd or os.getcwd())
    if base is None:
        return refuse("not inside a git checkout")
    why = why_refused(path) or why_content_refused(data)
    if why:
        return refuse(why)
    full = os.path.join(base, *parts_of(path))
    if linked(base, full):
        return refuse("a symbolic link lies on the way to %s" % full)
    if os.path.isdir(full):
        return refuse("%s is a folder, not a file" % full)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    if linked(base, full):
        return refuse("a symbolic link lies on the way to %s" % full)
    handle, temporary = tempfile.mkstemp(dir=os.path.dirname(full), prefix=".claude-store-")
    try:
        with os.fdopen(handle, "wb") as out:
            out.write(data)
        # The mode a file of the checkout has (a temporary file is made private): kept when it is there.
        mask = os.umask(0)
        os.umask(mask)
        os.chmod(temporary, os.stat(full).st_mode & 0o777 if os.path.exists(full) else 0o666 & ~mask)
        os.replace(temporary, full)
    except OSError as error:
        try:
            os.unlink(temporary)
        except OSError:
            pass
        return refuse("could not write %s: %s" % (full, error))
    print(full)
    return 0


def main(argv):
    if len(argv) == 2 and argv[0] == "write":
        return write(argv[1], sys.stdin.buffer.read())
    print(__doc__.strip(), file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
