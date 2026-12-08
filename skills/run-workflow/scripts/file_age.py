#!/usr/bin/env python3
"""How long ago a file last changed, in whole seconds, without reading it.

    python3 -B file_age.py <file>

A step agent's transcript grows with each call it makes, so a driver watching for a stalled agent
reads only when it last changed (`skills/run-workflow/references/step-agents.md`). Prints one
number; exit 2 with one line when the file is not there.
Standard library only.
"""
import os
import sys
import time

sys.dont_write_bytecode = True


def main(argv):
    if len(argv) != 1:
        print("usage: file_age.py <file>", file=sys.stderr)
        return 2
    try:
        changed = os.stat(argv[0]).st_mtime
    except OSError as error:
        print("file_age: %s: %s" % (argv[0], error.strerror or error), file=sys.stderr)
        return 2
    print(max(0, int(time.time() - changed)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
