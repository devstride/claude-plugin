"""windows-probe.py — the Windows facts the supervisor relies on, each proved on a real Windows machine
by scripts/windows-check.sh. Each probe prints lines starting PASS, FAIL or NOTE, and nothing it
starts outlives it. A maintainer helper: nothing the plugin runs reads it.

  p1 <machine.py> <scratch>   the task definition is accepted by schtasks (/Create, /Query, /Delete),
                              in the encoding machine.TASK_ENCODING names; p7 rides along (/Run)
  p2                          a raised SIGTERM reaches the main thread while it waits each way
  p3 <scratch>                a lock held by a process ended with taskkill /F is free again at once
  p4 <scratch>                pythonw -> python.exe (no window) -> console program share one console
  p5                          job breakaway: refused without permission, survives with it
  p6                          taskkill /T /F ends a three-level tree with its own process group
"""
import json
import os
import subprocess
import sys
import tempfile
import time

NO_WINDOW, NEW_GROUP, BREAKAWAY = 0x08000000, 0x00000200, 0x01000000
HIDE = {"creationflags": NO_WINDOW, "stdout": subprocess.PIPE, "stderr": subprocess.STDOUT, "text": True}


def say(word, line):
    print("%s %s" % (word, line), flush=True)


def run(argv, timeout=30):
    done = subprocess.run(argv, timeout=timeout, **HIDE)
    return done.returncode, (done.stdout or "").strip()


def load_machine(path):
    import importlib.util
    spec = importlib.util.spec_from_file_location("probe_machine", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def p1(machine_path, scratch):
    machine = load_machine(machine_path)
    user = "%s\\%s" % (os.environ.get("USERDOMAIN", ""), os.environ.get("USERNAME", ""))
    launcher = os.path.join(scratch, "probe-launcher.py")
    with open(launcher, "w", encoding="utf-8") as handle:
        handle.write("import sys\nsys.exit(0)\n")
    name = "DevStrideProbe-%d" % os.getpid()
    text = machine.task_text(sys.executable, launcher, user)
    chosen = None
    for encoding in ("utf-8", "utf-16"):
        body = text.replace('encoding="%s"' % machine.TASK_ENCODING.upper(), 'encoding="%s"' % encoding.upper(), 1)
        path = os.path.join(scratch, "probe-task-%s.xml" % encoding)
        with open(path, "wb") as handle:
            handle.write(body.encode(encoding))  # Python's utf-16 writes the little-endian byte-order mark
        code, out = run(["schtasks", "/Create", "/TN", name, "/XML", path, "/F"])
        if code == 0:
            chosen = encoding
            say("NOTE", "P1 schtasks /Create took the task written as %s (machine.TASK_ENCODING is %s)" % (encoding, machine.TASK_ENCODING))
            break
        say("NOTE", "P1 schtasks /Create refused the task written as %s: %s" % (encoding, out.replace("\n", " ")[:300]))
    if not chosen:
        say("FAIL", "P1 schtasks refused the task definition in both encodings")
        return
    try:
        code, out = run(["schtasks", "/Query", "/TN", name, "/XML"])
        # Windows leaves out what is its own default when it gives a task back: LeastPrivilege is a RunLevel
        # left out, never one that reads HighestAvailable.
        wanted = ["<UserId>%s</UserId>" % user, "InteractiveToken", "<ExecutionTimeLimit>PT0S",
                  "<DisallowStartIfOnBatteries>false", "<StopIfGoingOnBatteries>false", "<Hidden>true",
                  "IgnoreNew", "<Interval>%s" % machine.WATCHDOG[0], "<TimeTrigger>", "<StartBoundary>%s" % machine.WATCHDOG_START,
                  "pythonw.exe"]
        missing = [w for w in wanted if w.lower() not in out.lower()] + (["LeastPrivilege"] if "HighestAvailable" in out else [])
        if code == 0 and not missing and chosen == machine.TASK_ENCODING:
            say("PASS", "P1 the task definition registers in %s and reads back with every setting" % chosen)
        elif code == 0 and not missing:
            say("FAIL", "P1 the task registers only as %s: set machine.TASK_ENCODING to it" % chosen)
        else:
            say("FAIL", "P1 the registered task lacks %s (query exit %d)" % (", ".join(missing) or "nothing", code))
            print(out[:3000])
        code, out = run(["schtasks", "/Run", "/TN", name])
        time.sleep(3)
        _, status = run(["schtasks", "/Query", "/TN", name, "/V", "/FO", "LIST"])
        result = [line.strip() for line in status.splitlines() if "Last Result" in line or "Status:" in line]
        say("NOTE", "P7 schtasks /Run exit %d (%s); %s" % (code, out.replace("\n", " ")[:200], "; ".join(result)))
    finally:
        code, out = run(["schtasks", "/Delete", "/TN", name, "/F"])
        say("PASS" if code == 0 else "FAIL", "P1 schtasks /Delete removed the probe task (exit %d)" % code)


P2_CHILD = r"""
import queue, signal, subprocess, sys, threading, time
mode = sys.argv[1]
class Hit(Exception):
    pass
def handler(signum, frame):
    raise Hit()
signal.signal(signal.SIGTERM, handler)
def later():
    time.sleep(0.5)
    signal.raise_signal(signal.SIGTERM)
threading.Thread(target=later, daemon=True).start()
started = time.monotonic()
child = None
try:
    if mode == "queue":
        queue.Queue().get(timeout=20)
    elif mode == "popen":
        child = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(20)"])
        child.wait()
    elif mode == "event":
        threading.Event().wait()
    elif mode == "event-timed":
        e = threading.Event()
        while not e.wait(0.2):
            pass
    print("NOHIT %.2f" % (time.monotonic() - started))
except Hit:
    print("HIT %.2f" % (time.monotonic() - started))
finally:
    if child is not None:
        child.kill()
"""


def p2():
    for mode in ("queue", "popen", "event", "event-timed"):
        try:
            done = subprocess.run([sys.executable, "-c", P2_CHILD, mode], timeout=8, **HIDE)
            out = (done.stdout or "").strip().splitlines()
            last = out[-1] if out else ""
        except subprocess.TimeoutExpired:
            last = "TIMEOUT"
        if mode != "event-timed" and not last.startswith("HIT"):
            say("NOTE", "P2 a raised SIGTERM does not reach the main thread waiting in %s (%s): the launcher waits in 0.2 s slices" % (mode, last))
        elif last.startswith("HIT") and float(last.split()[1]) < 1.5:
            say("PASS", "P2 a raised SIGTERM reaches the main thread waiting in %s (%s s)" % (mode, last.split()[1]))
        else:
            say("FAIL", "P2 a raised SIGTERM did not reach the main thread waiting in %s within 1 s (%s)" % (mode, last))


P3_CHILD = r"""
import msvcrt, os, sys, time
fd = os.open(sys.argv[1], os.O_RDWR | os.O_CREAT | getattr(os, "O_BINARY", 0))
msvcrt.locking(fd, msvcrt.LK_NBLCK, 1)
print("locked", flush=True)
time.sleep(60)
"""


def p3(scratch):
    import msvcrt
    path = os.path.join(scratch, "probe.lock")
    holder = subprocess.Popen([sys.executable, "-c", P3_CHILD, path], creationflags=NO_WINDOW, stdout=subprocess.PIPE, text=True)
    try:
        if holder.stdout.readline().strip() != "locked":
            say("FAIL", "P3 the holding process never took the lock")
            return
        run(["taskkill", "/F", "/PID", str(holder.pid)])
        start = time.monotonic()
        fd = os.open(path, os.O_RDWR | getattr(os, "O_BINARY", 0))
        taken = None
        while time.monotonic() - start < 5:
            try:
                os.lseek(fd, 0, os.SEEK_SET)
                msvcrt.locking(fd, msvcrt.LK_NBLCK, 1)
                taken = time.monotonic() - start
                break
            except OSError:
                time.sleep(0.05)
        os.close(fd)
        if taken is not None and taken < 1:
            say("PASS", "P3 a lock held by a process ended with taskkill /F is free again in %.2f s" % taken)
        else:
            say("NOTE", "P3 the lock was %s after taskkill /F: the launcher also needs its launcher.json check"
                % ("free after %.2f s" % taken if taken is not None else "still held 5 s"))
    finally:
        holder.kill()


P4_PARENT = r"""
import json, os, subprocess, sys
out, python = sys.argv[1], sys.argv[2]
child = subprocess.Popen([python, "-c", sys.argv[3], out], creationflags=0x08000000,
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, close_fds=True)
child.wait(timeout=60)
with open(out + ".parent", "w") as handle:
    json.dump({"child": child.pid, "code": child.returncode, "stdout": repr(sys.stdout)}, handle)
"""
P4_CHILD = r"""
import ctypes, json, os, subprocess, sys
k32 = ctypes.WinDLL("kernel32")
def plist():
    buf = (ctypes.c_uint32 * 64)()
    n = k32.GetConsoleProcessList(buf, 64)
    return list(buf[:n])
grand = subprocess.run([sys.executable, "-c",
    "import ctypes,json;k=ctypes.WinDLL('kernel32');b=(ctypes.c_uint32*64)();n=k.GetConsoleProcessList(b,64);print(json.dumps(list(b[:n])))"],
    capture_output=True, text=True, timeout=30)
git = subprocess.run(["git", "--version"], capture_output=True, text=True, timeout=30)
with open(sys.argv[1], "w") as handle:
    json.dump({"pid": os.getpid(), "list": plist(), "window": bool(k32.GetConsoleWindow()),
               "grand": json.loads(grand.stdout or "[]"), "git": git.returncode}, handle)
"""


def p4(scratch):
    pythonw = os.path.join(os.path.dirname(sys.executable), "pythonw.exe")
    if not os.path.isfile(pythonw):
        say("FAIL", "P4 no pythonw.exe beside %s" % sys.executable)
        return
    out = os.path.join(scratch, "probe-p4.json")
    subprocess.run([pythonw, "-c", P4_PARENT, out, sys.executable, P4_CHILD], timeout=90)
    try:
        with open(out) as handle:
            child = json.load(handle)
        with open(out + ".parent") as handle:
            parent = json.load(handle)
    except (OSError, ValueError) as error:
        say("FAIL", "P4 the probe left no result (%s)" % type(error).__name__)
        return
    shared = child["pid"] in child["grand"] and child["pid"] in child["list"]
    say("PASS" if shared and child["git"] == 0 else "FAIL",
        "P4 the windowless python.exe has a console its children share (child %s in grandchild's list %s; git exit %s; "
        "console window %s; pythonw stdout %s)" % (child["pid"], child["grand"], child["git"], child["window"], parent["stdout"]))


def job_api():
    import ctypes
    from ctypes import wintypes

    class Basic(ctypes.Structure):
        _fields_ = [("PerProcessUserTimeLimit", ctypes.c_int64), ("PerJobUserTimeLimit", ctypes.c_int64),
                    ("LimitFlags", wintypes.DWORD), ("MinimumWorkingSetSize", ctypes.c_size_t),
                    ("MaximumWorkingSetSize", ctypes.c_size_t), ("ActiveProcessLimit", wintypes.DWORD),
                    ("Affinity", ctypes.c_size_t), ("PriorityClass", wintypes.DWORD), ("SchedulingClass", wintypes.DWORD)]

    class Io(ctypes.Structure):
        _fields_ = [(n, ctypes.c_uint64) for n in ("a", "b", "c", "d", "e", "f")]

    class Extended(ctypes.Structure):
        _fields_ = [("Basic", Basic), ("Io", Io), ("ProcessMemoryLimit", ctypes.c_size_t),
                    ("JobMemoryLimit", ctypes.c_size_t), ("PeakProcessMemoryUsed", ctypes.c_size_t),
                    ("PeakJobMemoryUsed", ctypes.c_size_t)]

    k32 = ctypes.WinDLL("kernel32", use_last_error=True)
    k32.CreateJobObjectW.restype = wintypes.HANDLE
    k32.OpenProcess.restype = wintypes.HANDLE
    return ctypes, k32, Extended


P5_CHILD = r"""
import subprocess, sys
sys.stdin.readline()
try:
    p = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(30)"], creationflags=0x01000000 | 0x08000000)
    print("started %d" % p.pid, flush=True)
except OSError as error:
    print("refused %s" % getattr(error, "winerror", error), flush=True)
sys.stdin.readline()
"""


def p5():
    ctypes, k32, Extended = job_api()
    sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "..", "..", "skills", "build-item", "scripts"))
    import portable
    for allowed in (False, True):
        job = k32.CreateJobObjectW(None, None)
        info = Extended()
        info.Basic.LimitFlags = 0x2000 | (0x800 if allowed else 0)  # KILL_ON_JOB_CLOSE, BREAKAWAY_OK
        k32.SetInformationJobObject(job, 9, ctypes.byref(info), ctypes.sizeof(info))
        probe = subprocess.Popen([sys.executable, "-c", P5_CHILD], creationflags=NO_WINDOW, stdin=subprocess.PIPE,
                                 stdout=subprocess.PIPE, text=True)
        handle = k32.OpenProcess(0x1F0FFF, False, probe.pid)
        assigned = k32.AssignProcessToJobObject(job, handle)
        probe.stdin.write("go\n")
        probe.stdin.flush()
        answer = probe.stdout.readline().strip()
        k32.TerminateJobObject(job, 1)
        time.sleep(1)
        survived = None
        if answer.startswith("started"):
            pid = int(answer.split()[1])
            survived = portable.alive(pid)
            if survived:
                subprocess.run(["taskkill", "/F", "/PID", str(pid)], **HIDE)
        k32.CloseHandle(handle)
        k32.CloseHandle(job)
        probe.kill()
        if not assigned:
            say("NOTE", "P5 the probe could not be put in a job (error %d)" % ctypes.get_last_error())
        elif not allowed:
            word = "PASS" if answer.startswith("refused") else "NOTE"
            say(word, "P5 a job without breakaway permission: a breakaway start %s" % answer)
        else:
            word = "PASS" if survived else "NOTE"
            say(word, "P5 a job with breakaway permission: %s, and the child %s the job's end" % (answer, "survived" if survived else "did not survive"))


P6_LEVEL = r"""
import subprocess, sys, time
depth = int(sys.argv[1])
if depth > 0:
    flags = 0x00000200 if depth == 2 else 0
    p = subprocess.Popen([sys.executable, "-c", sys.argv[2], str(depth - 1), sys.argv[2]], creationflags=flags | 0x08000000,
                         stdout=subprocess.PIPE, text=True)
    print("%d %s" % (p.pid, p.stdout.readline().strip()), flush=True)
else:
    print("", flush=True)
time.sleep(60)
"""


def p6():
    sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "..", "..", "skills", "build-item", "scripts"))
    import portable
    top = subprocess.Popen([sys.executable, "-c", P6_LEVEL, "2", P6_LEVEL], creationflags=NO_WINDOW, stdout=subprocess.PIPE, text=True)
    pids = [top.pid] + [int(x) for x in top.stdout.readline().split()]
    subprocess.run(["taskkill", "/T", "/F", "/PID", str(top.pid)], **HIDE)
    time.sleep(2)
    left = [pid for pid in pids if portable.alive(pid)]
    for pid in left:
        subprocess.run(["taskkill", "/F", "/PID", str(pid)], **HIDE)
    say("PASS" if len(pids) == 3 and not left else "NOTE",
        "P6 taskkill /T /F on a three-level tree (%s) left %s" % (pids, left or "nothing"))


def main(argv):
    name, rest = argv[0], argv[1:]
    try:
        {"p1": p1, "p2": p2, "p3": p3, "p4": p4, "p5": p5, "p6": p6}[name](*rest)
    except Exception as error:  # a probe that cannot run is a finding, never a crash of the check
        say("FAIL", "%s could not run: %s: %s" % (name.upper(), type(error).__name__, error))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:] or ["p2"]))
