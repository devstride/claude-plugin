#!/bin/bash
# Windows compatibility, checked on macOS and Linux: every shipped Python file imports with the
# Unix-only calls removed (scripts/tests/fixtures/fake-windows.py), and no shipped code uses the
# few constructs that always fail on Windows outside the shared helper (portable.py): a top-level
# `import fcntl`, `shell=True` (cmd.exe there), or a `%-` date format (refused there). The helper's
# own way to end one process (portable.terminate) is checked in both of its halves: the signal it
# sends here, and the command it would run on Windows. The check that runs on a real Windows
# machine is scripts/windows-check.sh.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$ROOT" || exit 1
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
export PYTHONDONTWRITEBYTECODE=1
if out=$(python3 scripts/tests/fixtures/fake-windows.py --import hooks/*.py skills/*/scripts/*.py 2>&1); then
  ok "(1) every shipped Python file imports without fcntl, getuid, killpg, pread, O_NOFOLLOW, O_NONBLOCK or dir_fd"
else
  bad "(1) $out"
fi
found=$(grep -nE '^import fcntl|^from fcntl|shell=True|strftime\([^)]*%-' hooks/*.py skills/*/scripts/*.py 2>/dev/null \
  | grep -v '^skills/build-item/scripts/portable.py:' | grep -vE ':[0-9]+:\s*#' | grep -v '# .*shell=True' || true)
if [ -z "$found" ]; then ok "(2) no top-level fcntl import, shell=True or %- date format outside portable.py"; else bad "(2) $found"; fi
# On Windows, Python 3.12 and later give a different st_ctime_ns for one file by path and by open
# handle, so a check comparing the two always fails there: every use reads the creation time instead.
found=$(grep -nE 'st_ctime_ns' hooks/*.py hooks/*.sh skills/*/scripts/*.py skills/*/scripts/*.sh 2>/dev/null \
  | grep -v 'if os.name == "nt" else [A-Za-z_]*\.st_ctime_ns)' || true)
if [ -z "$found" ]; then ok "(2b) no file check compares st_ctime_ns on Windows"; else bad "(2b) $found"; fi
out=$(cd "$(mktemp -d)" && OSTYPE=msys PATH=/usr/bin:/bin HOME="$PWD" bash -uc '. "$1/hooks/python.sh"; echo "$?:${DEVSTRIDE_PY:+set}"' _ "$ROOT" 2>&1)
case "$out" in 0:set) ok "(3) the launcher finds Python on a Windows-style shell with no cache, under set -u" ;; *) bad "(3) $out" ;; esac
if out=$(python3 - "$ROOT" <<'PY' 2>&1
import os, signal, subprocess, sys
sys.path.insert(0, os.path.join(sys.argv[1], "skills/build-item/scripts"))
import portable

# here: SIGTERM to that one process, which a program may handle; nothing else is started
handles = "import signal, sys, time\nsignal.signal(signal.SIGTERM, lambda *_: sys.exit(7))\nprint('ready', flush=True)\ntime.sleep(60)"
child = subprocess.Popen([sys.executable, "-c", handles], stdout=subprocess.PIPE)
plain = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(60)"])
try:
    child.stdout.readline()
    assert portable.terminate(child.pid) is True and child.wait(timeout=10) == 7, "a program that handles SIGTERM ends its own way"
    assert portable.terminate(plain.pid) is True and plain.wait(timeout=10) == -signal.SIGTERM, "one that does not is ended by it"
finally:
    for process in (child, plain):
        if process.poll() is None:
            process.kill()
        process.wait()
    child.stdout.close()

real_kill, real_run, sent, ran = os.kill, subprocess.run, [], []
try:
    os.kill = lambda pid, sig: sent.append((pid, sig))
    for never in (0, 1, -1, -4242, True, False, None, "4242", 4242.0, [4242]):
        assert portable.terminate(never) is False, never
    assert sent == [], "no process id but a whole number above 1 is ever signalled"
    assert portable.terminate(4242) is True and sent == [(4242, signal.SIGTERM)], sent

    def gone(pid, sig):
        raise ProcessLookupError()
    os.kill = gone
    assert portable.terminate(4242) is False, "a process that has gone is no request made"

    # on Windows: taskkill ends the process and everything it started; no signal is sent
    def never_signal(pid, sig):
        raise AssertionError("os.kill on Windows")

    class Done:
        returncode = 0

    def run(argv, **options):
        ran.append((argv, options))
        return Done()
    os.kill, subprocess.run, portable.IS_WINDOWS = never_signal, run, True
    assert portable.terminate(4242) is True
    assert ran == [(["taskkill", "/T", "/F", "/PID", "4242"], {"stdout": subprocess.DEVNULL, "stderr": subprocess.DEVNULL,
                                                             "timeout": 5, "creationflags": 0x8000000})], ran
    Done.returncode = 128
    assert portable.terminate(4242) is False, "taskkill found no such process"
    for never in (0, 1, -1, True, None, "4242"):
        assert portable.terminate(never) is False, never
    assert len(ran) == 2, "nor is taskkill run for anything but a whole number above 1"

    def missing(argv, **options):
        raise FileNotFoundError("taskkill")
    subprocess.run = missing
    assert portable.terminate(4242) is False
    # a process's own arguments cannot be read there: no session is taken for an unattended one by them
    platform, sys.platform = sys.platform, "win32"
    try:
        assert portable.arguments(os.getpid()) == [] and portable.arguments(0) == [] and portable.arguments(None) == []
    finally:
        sys.platform = platform
finally:
    os.kill, subprocess.run, portable.IS_WINDOWS = real_kill, real_run, os.name == "nt"
mine = portable.arguments(os.getpid())
assert mine == [] or mine[1:] == ["-", sys.argv[1]], mine   # read whole where this system keeps them
PY
); then ok "(4) portable.terminate asks one process to end: SIGTERM here, taskkill /T /F on Windows, never for a process id of 1 or below or one that is not a whole number; a process's arguments are not read on Windows"
else bad "(4) $out"; fi
out=$(python3 - "$ROOT" <<'PY' 2>&1
import os, sys
sys.path.insert(0, os.path.join(sys.argv[1], "skills", "build-item", "scripts"))
import portable, reporter_credential as rc
portable.IS_WINDOWS = True
assert rc.folder({"APPDATA": "/appdata", "XDG_CONFIG_HOME": "/xdg"}) == os.path.join("/appdata", "devstride-plugin")
portable.IS_WINDOWS = False
assert rc.folder({"APPDATA": "/appdata", "XDG_CONFIG_HOME": "/xdg"}) == os.path.join("/xdg", "devstride-plugin")
assert rc.folder({"HOME": os.path.expanduser("~")}) == os.path.join(os.path.expanduser("~"), ".config", "devstride-plugin")
PY
)
if [ -z "$out" ]; then ok "(5) the machine's credentials live under %APPDATA% on Windows, else \$XDG_CONFIG_HOME or ~/.config"
else bad "(5) $out"; fi
out=$(python3 scripts/tests/fixtures/fake-windows.py --import skills/machine/scripts/supervisor.py skills/machine/scripts/supervisor-launcher.py 2>&1 \
  && python3 - "$ROOT" <<'PY' 2>&1
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("machine_w", os.path.join(sys.argv[1], "skills/machine/scripts/machine.py"))
machine = importlib.util.module_from_spec(spec); spec.loader.exec_module(machine)
machine.platform = lambda: "windows"
lines = machine.supervisor_lines(os.environ)
assert lines and lines[0].startswith("SUPERVISOR:") and "not available" not in lines[0], lines
PY
)
if [ -z "$out" ]; then ok "(6) the supervisor and its launcher import without what Windows lacks, and on Windows supervisor status gives its real lines"
else bad "(6) $out"; fi
# (6b) under the simulator: the Windows liveness asks the system, never os.kill (signal 0 is a Ctrl+C
# there), and the resident launcher starts its child with python.exe, no window, never detached or
# through a shell, with all three standard streams closed
out=$(python3 scripts/tests/fixtures/fake-windows.py --import skills/build-item/scripts/machine_health.py >/dev/null 2>&1 && python3 - "$ROOT" <<'PY' 2>&1
import importlib.util, os, subprocess, sys, tempfile
def load(name, path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(sys.argv[1], path)); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m); return m
mh = load("mh_w", "skills/build-item/scripts/machine_health.py")
def no_kill(*a):
    raise AssertionError("os.kill called")
os.kill = no_kill
mh.system = lambda: "windows"
called = []
mh.windows_alive = lambda pid: called.append(pid) or True
assert mh.alive(os.getpid()) is True and called == [os.getpid()]
launcher = load("launcher_w", "skills/machine/scripts/supervisor-launcher.py")
folder = tempfile.mkdtemp()
pyw = os.path.join(folder, "pythonw.exe"); open(pyw, "w").close()
assert launcher.child_python({"python": pyw}) == os.path.join(folder, "python.exe")
starts = []
class Child:
    def wait(self):
        return 0
def popen(argv, **kw):
    starts.append((argv, kw)); return Child()
launcher.WINDOWS = True
launcher.choose = lambda environ: folder
launcher.installed = lambda environ: {"python": pyw}
launcher.subprocess.Popen = popen
env = dict(os.environ, XDG_CACHE_HOME=folder, XDG_CONFIG_HOME=folder)
assert launcher.resident(env, sleep=lambda s: None, rounds=1) == 0
argv, kw = starts[0]
assert kw.get("creationflags", 0) & 0x08000000 and not kw.get("creationflags", 0) & 0x00000008, kw
assert not kw.get("shell") and kw.get("stdin") == kw.get("stdout") == kw.get("stderr") == subprocess.DEVNULL, kw
assert argv[0] == os.path.join(folder, "python.exe"), argv
PY
)
if [ -z "$out" ]; then ok "(6b) on Windows liveness never uses os.kill, and the launcher's child is python.exe, windowless, never detached or through a shell"
else bad "(6b) $out"; fi
out=$(python3 - "$ROOT" <<'PY' 2>&1
import os, subprocess, sys
sys.path.insert(0, os.path.join(sys.argv[1], "skills/build-item/scripts"))
import portable
real_popen, started = subprocess.Popen, []
try:
    def popen(argv, **options):
        started.append(options.get("creationflags"))
        if options.get("creationflags", 0) & 0x1000000 and refuse_breakaway:
            raise OSError("breakaway refused")
        return "started"
    subprocess.Popen, portable.IS_WINDOWS = popen, True
    refuse_breakaway = False
    assert portable.spawn_detached(["git"]) == "started"
    refuse_breakaway = True
    assert portable.spawn_detached(["git"]) == "started"
    # allowed: one start with the breakaway; refused: the breakaway, then the same start without it
    assert started == [0x8000000 | 0x200 | 0x1000000, 0x8000000 | 0x200 | 0x1000000, 0x8000000 | 0x200], started
    for flags in started:
        assert flags & 0x8000000, "a detached process has a hidden console, so nothing it starts opens a window"
        assert not flags & 0x8, "never no console at all: each console program it started would get a visible window"
        assert flags & 0x200, "it keeps its own process group"
finally:
    subprocess.Popen, portable.IS_WINDOWS = real_popen, os.name == "nt"
PY
)
if [ -z "$out" ]; then ok "(7) on Windows a detached process starts with a hidden console of its own in its own process group, breaking away from the job when allowed, so the console programs it starts open no window"
else bad "(7) $out"; fi
exit "$FAIL"
