#!/usr/bin/env python3
"""A stand-in for supervisor.py, for scripts/tests/machine-supervisor-windows.sh: the resident
launcher starts it as `<python> <root>/skills/machine/scripts/supervisor.py run`.

  python3 fake-supervisor.py run

Appends `<epoch> start pid=<pid> root=<its plugin copy> env=<the recorded folders, sorted>` to the
file DEVSTRIDE_TEST_FAKE_SUPERVISOR_LOG names, then waits the seconds in <that file>.delay (default
0) and exits with the code in <that file>.code (default 0). Standard library only.
"""
import os
import sys
import time

log = os.environ["DEVSTRIDE_TEST_FAKE_SUPERVISOR_LOG"]
root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
names = ("XDG_CONFIG_HOME", "XDG_CACHE_HOME", "CLAUDE_CONFIG_DIR", "DEVSTRIDE_BASE_URL")
env = ",".join("%s=%s" % (name, os.environ[name]) for name in names if os.environ.get(name))
with open(log, "a", encoding="utf-8") as handle:
    handle.write("%.3f start pid=%d root=%s args=%s env=%s\n" % (time.time(), os.getpid(), root, " ".join(sys.argv[1:]), env))


def number(path, default):
    try:
        with open(path, encoding="utf-8") as handle:
            return float(handle.read().strip())
    except (OSError, ValueError):
        return default


time.sleep(number(log + ".delay", 0))
sys.exit(int(number(log + ".code", 0)))
