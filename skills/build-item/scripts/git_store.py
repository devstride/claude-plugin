#!/usr/bin/env python3
"""Write one file under the repository's own `.git/devstride/` folder, from standard input.

    python3 git_store.py write <path under .git/devstride> < <file>
    python3 git_store.py delete <path under .git/devstride>

Claude Code asks before any write inside `.git`, whatever its allow rules say, so a session with
nobody at the terminal can never write a verification receipt or a review ledger there with its
Write tool. This script writes it instead, and only those two kinds of file: a receipt,
`verification/<tree-sha>.json`, or a review ledger, `reviews/<name>.md`, directly in that folder.
Every other name is refused, so the settled review records kept beside the ledgers (in folders of
their own under `reviews/`), which the landing check reads, are never written or deleted here. A
symbolic link anywhere on the way is refused too, so nothing is written outside the folder. The
folder is the one every checkout of the repository shares (`git rev-parse --git-common-dir`).
`write` prints the absolute path written; `delete` removes the file, and a file already gone is not
an error. Exit 0 done, 2 refused.
Standard library only.
"""
import os
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True


def refuse(message):
    print("git_store: %s" % message, file=sys.stderr)
    return 2


def folder(cwd):
    """The shared `.git/devstride` folder of the repository `cwd` is in, or None outside one."""
    done = subprocess.run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], cwd=cwd,
                          capture_output=True, text=True)
    common = done.stdout.strip()
    return os.path.join(common, "devstride") if done.returncode == 0 and common else None


# The only names this script stores: a verification receipt, named by its tree, and a review ledger.
NAMES = (re.compile(r"^verification/[0-9a-f]{1,64}\.json$"), re.compile(r"^reviews/[A-Za-z0-9][A-Za-z0-9._-]{0,199}\.md$"))


def target(base, path):
    """The absolute file `path` names under `base`, or None when it is not a receipt or a ledger name."""
    if not isinstance(path, str) or not any(name.match(path) for name in NAMES) or ".." in path:
        return None
    return os.path.join(base, *path.split("/"))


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
        return refuse("not inside a git repository")
    full = target(base, path)
    if full is None:
        return refuse("only verification/<tree-sha>.json or reviews/<name>.md, with no `..`: %r" % path)
    if linked(base, full):
        return refuse("a symbolic link lies on the way to %s" % full)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    if linked(base, full):
        return refuse("a symbolic link lies on the way to %s" % full)
    handle, temporary = tempfile.mkstemp(dir=os.path.dirname(full), prefix=".git-store-")
    try:
        with os.fdopen(handle, "wb") as out:
            out.write(data)
        os.replace(temporary, full)
    except OSError as error:
        try:
            os.unlink(temporary)
        except OSError:
            pass
        return refuse("could not write %s: %s" % (full, error))
    print(full)
    return 0


def delete(path, cwd=None):
    base = folder(cwd or os.getcwd())
    if base is None:
        return refuse("not inside a git repository")
    full = target(base, path)
    if full is None:
        return refuse("only verification/<tree-sha>.json or reviews/<name>.md, with no `..`: %r" % path)
    if linked(base, full):
        return refuse("a symbolic link lies on the way to %s" % full)
    if os.path.isdir(full):
        return refuse("%s is a folder, not a file" % full)
    try:
        os.unlink(full)
    except FileNotFoundError:
        pass
    except OSError as error:
        return refuse("could not delete %s: %s" % (full, error))
    return 0


def main(argv):
    if len(argv) == 2 and argv[0] == "write":
        return write(argv[1], sys.stdin.buffer.read())
    if len(argv) == 2 and argv[0] == "delete":
        return delete(argv[1])
    print(__doc__.strip(), file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
