#!/usr/bin/env python3
"""The merge that landed exactly one commit on a base branch's own first-parent line.

    python3 -B landed.py --base origin/<workingBase> --commit <commit>

`merge-story`'s "Already landed" check (a) (`skills/merge-story/references/merge-paths.md`): walk
the base's first-parent line, newest first, and print the first commit with exactly two parents
whose second parent is `<commit>`. Prints nothing when there is none. A script, because the pipe
into a text filter it replaces is refused in a session nobody watches.

Exit 0 with the merge (or nothing) on stdout; exit 2 with one line when git cannot read the base.
Standard library and git only.
"""
import argparse
import subprocess
import sys

sys.dont_write_bytecode = True


def main(argv):
    parser = argparse.ArgumentParser(prog="landed.py", description=__doc__.split("\n")[0])
    parser.add_argument("--base", required=True, help="the base ref, e.g. origin/develop")
    parser.add_argument("--commit", required=True, help="the full id of the commit that should have landed")
    args = parser.parse_args(argv)
    if args.base.startswith("-") or args.commit.startswith("-"):
        print("landed: a ref or commit may not start with '-'", file=sys.stderr)
        return 2
    try:
        listing = subprocess.run(["git", "rev-list", "--first-parent", "--parents", args.base, "--"],
                                 capture_output=True, text=True, check=False)
    except OSError as error:
        print("landed: git could not run: %s" % (error.strerror or error), file=sys.stderr)
        return 2
    if listing.returncode != 0:
        print("landed: git could not read %s: %s" % (args.base, listing.stderr.strip()), file=sys.stderr)
        return 2
    for line in listing.stdout.splitlines():
        fields = line.split()
        if len(fields) == 3 and fields[2] == args.commit:
            print(fields[0])
            break
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
