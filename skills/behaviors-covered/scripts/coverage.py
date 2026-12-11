#!/usr/bin/env python3
"""Which of an item's behavior keys a file in the repository names; the Behaviors covered step's search.

  coverage.py [--base <ref>] [--max-seconds <n>] <key> [<key> ...]

Run inside a git work tree, from any directory in it; the whole work tree is searched. Each key is
a behavior key, the item number, a dot and its sequence (I20130.1); duplicates are dropped.

Files searched: `git ls-files -z --cached --others --exclude-standard`, so tracked files and new
files that are not ignored (a test written but not yet committed counts; ignored build output never
does). Left out, and counted as skipped: a listed file missing from disk, a link, a file over 1 MB,
a file with a NUL byte in its first 8 KB, Markdown and plain text (.md, .mdx, .markdown, .txt) and
lock files (*.lock, package-lock.json, pnpm-lock.yaml). Files are read as bytes and decoded with
replacement, so an odd encoding never stops the run.

The match, anchored on both sides: a bracket group `[...]` of at most 300 characters on one line
names keys only when its whole trimmed content is one or more keys separated by commas and/or
white space, each optionally wrapped in one pair of ", ' or a backtick (a pytest parametrize list,
["I20130.1"]). A key is compared as a whole token: I20130.1 is not named by [I20130.12] or
[xI20130.1], and a group with any other word in it ([wip I20130.1]) names nothing. A key in a
comment or a string counts: the code is not parsed.

Output, exit 0: one JSON object, `covered` (each {key, files: up to 3 paths, fileCount,
inThisChange}, in the order the keys were given), `uncovered` (keys), `searched` (files read) and
`skipped` (files left out). Paths are relative to the work tree root, with forward slashes.
`inThisChange` is true when a naming file is in `git diff --name-only --no-renames <base>...HEAD`
or is untracked; with a base that cannot be resolved it is false for every key, which is not an
error. With no --base only untracked files count as in this change.

Exit 2 with one line on standard error starting `coverage:`: a bad or missing key, an unknown
option, a directory that is not a git work tree, or a search that ran past --max-seconds
(default 120). It reads only the files git lists, follows no link, writes nothing and runs no
program but git.
"""
import json
import os
import re
import subprocess
import sys
import time

KEY = re.compile(r"^I[0-9]+\.[0-9]+$")
GROUP = re.compile(r"\[([^\[\]\r\n]{1,300})\]")
TOKEN = re.compile(r"^([\"'`]?)(I[0-9]+\.[0-9]+)\1$")
SEPARATOR = re.compile(r"\s*,\s*|\s+")
TEXT_SUFFIXES = (".md", ".mdx", ".markdown", ".txt")
LOCK_NAMES = ("package-lock.json", "pnpm-lock.yaml")
MAX_BYTES = 1024 * 1024
SNIFF_BYTES = 8192
MAX_FILES_SHOWN = 3
USAGE = "usage: coverage.py [--base <ref>] [--max-seconds <n>] <key> [<key> ...]"


class Refuse(Exception):
    pass


def git(root, *args):
    """Run git and return its standard output as bytes, or None when it fails."""
    try:
        done = subprocess.run(["git"] + list(args), cwd=root, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError:
        raise Refuse("git is not available")
    return done.stdout if done.returncode == 0 else None


def parse(argv):
    base, limit, keys = None, 120.0, []
    args = list(argv)
    while args:
        arg = args.pop(0)
        if arg in ("-h", "--help"):
            print(__doc__.strip())
            sys.exit(0)
        if arg in ("--base", "--max-seconds"):
            if not args:
                raise Refuse("%s needs a value (%s)" % (arg, USAGE))
            value = args.pop(0)
            if arg == "--base":
                base = value
            else:
                try:
                    limit = float(value)
                except ValueError:
                    limit = -1.0
                if limit < 0:
                    raise Refuse("--max-seconds must be a number of seconds, not %r" % value)
        elif arg.startswith("-"):
            raise Refuse("unknown option %s (%s)" % (arg, USAGE))
        elif not KEY.match(arg):
            raise Refuse("%r is not a behavior key such as I20130.1" % arg)
        elif arg not in keys:
            keys.append(arg)
    if not keys:
        raise Refuse("no behavior key given (%s)" % USAGE)
    return base, limit, keys


def named_keys(text):
    """Every key a bracket group in the text names, anchored on both sides."""
    found = set()
    for group in GROUP.finditer(text):
        content = group.group(1).strip()
        tokens = SEPARATOR.split(content) if content else [""]
        matches = [TOKEN.match(token) for token in tokens]
        if all(matches):
            found.update(match.group(2) for match in matches)
    return found


def left_out(root, path):
    """Why a listed file is not read, or None when it is read."""
    name = path.rsplit("/", 1)[-1]
    lower = name.lower()
    if lower.endswith(TEXT_SUFFIXES) or lower.endswith(".lock") or name in LOCK_NAMES:
        return "excluded"
    full = os.path.join(root, *path.split("/"))
    if os.path.islink(full) or not os.path.isfile(full):
        return "missing"
    if os.path.getsize(full) > MAX_BYTES:
        return "large"
    return None


def search(root, keys, limit, started):
    wanted = set(keys)
    listed = git(root, "ls-files", "-z", "--cached", "--others", "--exclude-standard")
    if listed is None:
        raise Refuse("git could not list the work tree's files")
    paths = sorted(set(os.fsdecode(p) for p in listed.split(b"\0") if p))
    naming = dict((key, []) for key in keys)
    searched = skipped = 0
    for path in paths:
        if time.monotonic() - started >= limit:
            raise Refuse("the search ran past %g seconds" % limit)
        if left_out(root, path):
            skipped += 1
            continue
        try:
            with open(os.path.join(root, *path.split("/")), "rb") as handle:
                data = handle.read(MAX_BYTES + 1)
        except OSError:
            skipped += 1
            continue
        if b"\0" in data[:SNIFF_BYTES]:
            skipped += 1
            continue
        searched += 1
        if b"I" not in data:
            continue
        for key in named_keys(data.decode("utf-8", "replace")) & wanted:
            naming[key].append(path)
    if time.monotonic() - started >= limit:
        raise Refuse("the search ran past %g seconds" % limit)
    return naming, searched, skipped


def changed_files(root, base):
    """The files this change touched: untracked ones, plus those changed since the base; None when
    the base cannot be resolved."""
    untracked = git(root, "ls-files", "-z", "--others", "--exclude-standard") or b""
    changed = set(os.fsdecode(p) for p in untracked.split(b"\0") if p)
    if base is None:
        return changed
    diff = git(root, "diff", "--name-only", "--no-renames", "-z", "%s...HEAD" % base)
    if diff is None:
        return None
    return changed | set(os.fsdecode(p) for p in diff.split(b"\0") if p)


def main(argv):
    started = time.monotonic()
    base, limit, keys = parse(argv)
    top = git(os.getcwd(), "rev-parse", "--show-toplevel")
    if top is None or git(os.getcwd(), "rev-parse", "--is-inside-work-tree") != b"true\n":
        raise Refuse("not a git work tree")
    root = os.fsdecode(top).rstrip("\r\n")
    naming, searched, skipped = search(root, keys, limit, started)
    changed = changed_files(root, base)
    covered = [{"key": key, "files": files[:MAX_FILES_SHOWN], "fileCount": len(files),
                "inThisChange": changed is not None and any(f in changed for f in files)}
               for key, files in naming.items() if files]
    answer = {"covered": covered, "uncovered": [key for key in keys if not naming[key]],
              "searched": searched, "skipped": skipped}
    sys.stdout.write(json.dumps(answer, ensure_ascii=False) + "\n")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except Refuse as err:
        sys.stderr.write("coverage: %s\n" % err)
        sys.exit(2)
    except Exception as err:  # never a traceback on the caller's screen
        sys.stderr.write("coverage: internal error: %s\n" % err)
        sys.exit(1)
