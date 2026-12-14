#!/bin/bash
# The supervisor on Windows, checked on macOS and Linux: `machine.py supervisor install`, `remove` and
# `status` on Windows (the three tiers, run against stand-ins for schtasks, reg and pythonw.exe, which
# machine.py takes only beside DEVSTRIDE_TEST_SERVICE_MANAGERS), the resident launcher Windows runs
# (supervisor-launcher.py, against a stand-in supervisor: fixtures/supervisor/fake-supervisor.py),
# and the live connection through a proxy (supervisor.py, against fixtures/supervisor/fake-proxy.py
# and the stand-in gateway fixtures/supervisor/fake-gateway.py). What only Windows itself can show
# (Task Scheduler, a hidden console, a job) is checked by scripts/windows-check.sh on a Windows
# runner. Everything lives under a throwaway HOME.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; SCRIPTS="$ROOT/skills/machine/scripts"
SUP="$SCRIPTS/supervisor.py"; MACHINE="$SCRIPTS/machine.py"; FX="$ROOT/scripts/tests/fixtures/supervisor"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
WORK="$(mktemp -d)"; WORK="$(cd "$WORK" && pwd -P)"
cleanup() {
  for p in $(cat "$WORK/pids" 2>/dev/null); do kill "$p" 2>/dev/null; done
  chmod -R u+w "$WORK" 2>/dev/null; rm -rf "$WORK"
}
trap cleanup EXIT
export HOME="$WORK/home" XDG_CACHE_HOME="$WORK/cache" XDG_CONFIG_HOME="$WORK/config" CLAUDE_CONFIG_DIR="$WORK/claude"
export APPDATA="$XDG_CONFIG_HOME" PYTHONDONTWRITEBYTECODE=1 DEVSTRIDE_MACHINE_NAME=test-box DEVSTRIDE_SUPERVISOR_SCAN=0.5
unset DEVSTRIDE_API_KEY DEVSTRIDE_API_SECRET DEVSTRIDE_ORG_ID DEVSTRIDE_ORG_SLUG DEVSTRIDE_BASE_URL DEVSTRIDE_PRESENCE \
      DEVSTRIDE_SUPERVISED_ORG_ID DEVSTRIDE_PLUGIN_TEST_APP_URL CLAUDE_PID DEVSTRIDE_UNATTENDED \
      HTTPS_PROXY https_proxy HTTP_PROXY http_proxy NO_PROXY no_proxy ALL_PROXY all_proxy
mkdir -p "$HOME" "$CLAUDE_CONFIG_DIR" "$WORK/bin"
CONF="$XDG_CONFIG_HOME/devstride-plugin"; STATE_DIR="$XDG_CACHE_HOME/devstride-plugin/supervisor"
STATUS="$STATE_DIR/status.json"; LOG="$STATE_DIR/supervisor.log"

# The stand-ins: each logs its own name and arguments to $WORK/calls and exits with the code in
# $WORK/rc.<name>.<first argument> (0 when there is none).
for tool in schtasks reg pythonw; do
  cat > "$WORK/bin/$tool" <<EOF
#!/bin/sh
echo "$tool \$*" >> "$WORK/calls"
verb="\$(printf '%s' "\$1" | tr -d '/')"
[ -f "$WORK/rc.$tool.\$verb" ] && exit "\$(cat "$WORK/rc.$tool.\$verb")"
exit 0
EOF
  chmod +x "$WORK/bin/$tool"
done
cat > "$WORK/pre.py" <<'PY'
# Shared by every case: machine.py loaded as on Windows, against the stand-ins.
import importlib.util, json, os, subprocess, sys, time
ROOT, WORK = os.environ["T_ROOT"], os.environ["T_WORK"]
os.environ.update(DEVSTRIDE_TEST_SERVICE_MANAGERS="1", DEVSTRIDE_TEST_SCHTASKS=os.path.join(WORK, "bin/schtasks"),
                  DEVSTRIDE_TEST_REG=os.path.join(WORK, "bin/reg"), DEVSTRIDE_TEST_PYTHONW=os.path.join(WORK, "bin/pythonw"),
                  USERDOMAIN="HOST", USERNAME="pat", DEVSTRIDE_SUPERVISOR_INSTALL_WAIT="0.2")
def load(name, path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(ROOT, path)); m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m); return m
machine = load("machine_w", "skills/machine/scripts/machine.py")
machine.platform = lambda: "windows"
machine.machine_health.system = lambda: "windows"
CONF = os.path.join(os.environ["XDG_CONFIG_HOME"], "devstride-plugin")
TASK, LAUNCHER, RECORD = (os.path.join(CONF, name) for name in
                          ("devstride-plugin-supervisor.task.xml", "supervisor-launcher.py", "supervisor.json"))
DECLINED = os.path.join(CONF, "supervisor.declined.json")
CALLS = os.path.join(WORK, "calls")
def calls():
    try:
        return [line.split(" ", 2)[:2] for line in open(CALLS).read().splitlines()]
    except OSError:
        return []
def fresh(**rc):
    """Every file and code of the last case gone; rc: {"schtasks.Create": 1, ...}."""
    for path in (TASK, LAUNCHER, RECORD, DECLINED, CALLS):
        if os.path.lexists(path):
            os.remove(path)
    for name in os.listdir(WORK):
        if name.startswith("rc."):
            os.remove(os.path.join(WORK, name))
    for key, code in rc.items():
        open(os.path.join(WORK, "rc." + key), "w").write(str(code))
def record():
    return json.load(open(RECORD))
def run(code):
    """Run `code` (a case's body); a failure prints its reason, success prints nothing."""
    try:
        exec(code, globals())
    except AssertionError as error:
        print("assertion: %s" % error)
    except Exception as error:
        import traceback; traceback.print_exc(limit=4)
PY
export T_ROOT="$ROOT" T_WORK="$WORK"
KEY="mk-supervisor-test-key-0001"; SECRET="$(python3 -c 'print("cd" * 32)')"
python3 - "$ROOT" "$KEY" "$SECRET" <<'PY'
import os, sys
sys.path.insert(0, os.path.join(sys.argv[1], "skills/build-item/scripts"))
import reporter_credential as store
store.write({"apiKey": sys.argv[2], "secret": sys.argv[3], "organizationId": "org-acme", "organizationSlug": "acme",
             "username": "alice", "machine": "test-box", "machineId": "machine-1", "ownerHasOtherOrganizations": False,
             "checkedAt": 4102444800})
PY
case_py() { python3 -c 'import os,sys; exec(open(os.path.join(os.environ["T_WORK"], "pre.py")).read()); run(sys.stdin.read())' 2>&1; }

# (a) tier 1: the task definition, the launcher and the install record written; End, Create, Run in order
OUT="$(case_py <<'PY'
fresh()
line, code = machine.supervisor_install(environ=os.environ)
assert code == 0 and line.startswith("DevStride: the supervisor is installed but did not report"), line
assert [c[:2] for c in calls()][:3] == [["schtasks", "/End"], ["schtasks", "/Create"], ["schtasks", "/Run"]], calls()
# no supervisor reported: Windows took the task but did not start it now, so the plugin starts the launcher itself
for _ in range(50):
    if ["pythonw", LAUNCHER] in [c[:2] for c in calls()]:
        break
    time.sleep(0.05)
assert [c[:2] for c in calls()][3:] == [["pythonw", LAUNCHER]], calls()
assert ["reg", "add"] not in [c[:2] for c in calls()], calls()
assert machine.marked(TASK, machine.SERVICE_MARK) and machine.marked(LAUNCHER, machine.LAUNCHER_MARK)
assert open(TASK, "rb").read()[:2] in (b"\xff\xfe", b"\xfe\xff"), "the task definition is not UTF-16"
values = record()
assert values["tier"] == "task" and values["task"] == "DevStridePluginSupervisor-pat" and values["root"] == machine.PLUGIN_ROOT, values
assert not os.path.exists(DECLINED)
PY
)"
if [ -z "$OUT" ]; then ok "(a) tier 1: the task definition (UTF-16, marked), the launcher and the record written; schtasks End, Create, Run in order; a task Windows did not start now is followed by the launcher's own start"
else bad "(a) $OUT"; fi

# (b) Create refused: the task is deleted, then the start-at-sign-in entry and a start now
OUT="$(case_py <<'PY'
fresh(**{"schtasks.Create": 1})
line, code = machine.supervisor_install(environ=os.environ)
assert code == 0 and line.endswith(machine.RUN_ENTRY), line
got = calls()
assert [c[:2] for c in got[:3]] == [["schtasks", "/End"], ["schtasks", "/Create"], ["schtasks", "/Delete"]], got
assert got[3] == ["reg", "add"], got
for _ in range(50):  # the detached start
    if ["pythonw", LAUNCHER] in [c[:2] for c in calls()]:
        break
    time.sleep(0.05)
assert ["pythonw", LAUNCHER] in [c[:2] for c in calls()], calls()
assert record()["tier"] == "run-entry"
reg = open(CALLS).read().splitlines()[3]
assert '/v DevStridePluginSupervisor /t REG_SZ /d "%s" "%s" start /f' % (os.environ["DEVSTRIDE_TEST_PYTHONW"], LAUNCHER) in reg, reg
PY
)"
if [ -z "$OUT" ]; then ok "(b) Windows refuses the task: it is deleted, the start-at-sign-in entry is added and the launcher started now; the line and the record say so"
else bad "(b) $OUT"; fi

# (c) Create taken but Run refused: the task is deleted, then tier 2
OUT="$(case_py <<'PY'
fresh(**{"schtasks.Run": 1})
line, code = machine.supervisor_install(environ=os.environ)
assert code == 0 and line.endswith(machine.RUN_ENTRY), line
got = [c[:2] for c in calls()]
assert got[:5] == [["schtasks", "/End"], ["schtasks", "/Create"], ["schtasks", "/Run"], ["schtasks", "/Delete"], ["reg", "add"]], got
assert record()["tier"] == "run-entry"
PY
)"
if [ -z "$OUT" ]; then ok "(c) a task Windows takes but will not run is deleted, then the start-at-sign-in entry is used"
else bad "(c) $OUT"; fi

# (d) both refused: one plain line, exit 0, nothing left, declined; nothing automatic tries again; a typed install does
OUT="$(case_py <<'PY'
fresh(**{"schtasks.Create": 1, "reg.add": 1})
line, code = machine.supervisor_install(environ=os.environ)
assert (line, code) == (machine.REFUSED, 0), line
for path in (TASK, LAUNCHER, RECORD):
    assert not os.path.exists(path), path
assert json.load(open(DECLINED))["reason"] == "refused"
assert machine.machine_health.state(os.environ)[0] == "ok"  # no reminder at every prompt
before = len(calls())
assert machine.with_supervisor("enrolled.", os.environ) == "enrolled."  # enroll, setup and doctor's automatic install
assert len(calls()) == before, calls()
fresh()
open(DECLINED, "w").write('{"refusedAt": 1, "reason": "refused"}')
line, code = machine.supervisor_install(environ=os.environ)  # the person's own typed install
assert code == 0 and not os.path.exists(DECLINED) and record()["tier"] == "task", line
PY
)"
if [ -z "$OUT" ]; then ok "(d) both refused: one plain line, exit 0, nothing left but a declined marker; nothing automatic tries again, a typed install does"
else bad "(d) $OUT"; fi

# (e) no pythonw.exe, or the Microsoft Store's: refused, nothing written
OUT="$(case_py <<'PY'
fresh()
del os.environ["DEVSTRIDE_TEST_PYTHONW"]
line, code = machine.supervisor_install(environ=os.environ)
assert (line, code) == (machine.NO_PYTHONW, 0), line
assert not any(os.path.exists(path) for path in (TASK, LAUNCHER, RECORD)) and calls() == []
store = r"C:\Users\pat\AppData\Local\Microsoft\WindowsApps\PythonSoftwareFoundation.Python.3.12\python.exe"
assert machine.pythonw_for(store, {}) is None
PY
)"
if [ -z "$OUT" ]; then ok "(e) no pythonw.exe beside Python, or the Microsoft Store's Python: refused in one line, nothing written or run"
else bad "(e) $OUT"; fi

# (f) the person's own task definition (no managed marker) is kept and named, exit 0
OUT="$(case_py <<'PY'
fresh()
os.makedirs(CONF, exist_ok=True)
open(TASK, "w", encoding="utf-16").write("<Task>mine</Task>")
line, code = machine.supervisor_install(environ=os.environ)
assert code == 0 and "is not the plugin's own" in line and TASK in line, line
assert open(TASK, encoding="utf-16").read() == "<Task>mine</Task>" and calls() == []
line, code = machine.supervisor_remove(environ=os.environ)
assert code == 0 and os.path.exists(TASK) and TASK in line, line
assert ["schtasks", "/Delete"] not in [c[:2] for c in calls()], calls()
os.remove(TASK)
PY
)"
if [ -z "$OUT" ]; then ok "(f) the person's own task definition is never replaced or removed, and is named; exit 0"
else bad "(f) $OUT"; fi

# (g, h) remove: the launcher and the supervisor ended only after their start times match; a run, and a
# reused process id, are left alone; only marked files deleted; the declined marker says removed
OUT="$(case_py <<'PY'
fresh()
machine.supervisor_install(environ=os.environ)
portable = machine.portable
sleeper = lambda: subprocess.Popen([sys.executable, "-c", "import time; time.sleep(60)"])
launcher, supervisor, a_run, reused = sleeper(), sleeper(), sleeper(), sleeper()
time.sleep(0.3)
folder = machine.supervisor_module().folder(os.environ)
os.makedirs(folder, exist_ok=True)
machine.store.write_private(os.path.join(folder, "launcher.json"), {"pid": launcher.pid, "started": portable.started(launcher.pid)})
machine.store.write_private(os.path.join(folder, "status.json"),
                            {"pid": supervisor.pid, "pidStarted": portable.started(supervisor.pid), "startedAt": time.time()})
line, code = machine.supervisor_remove(environ=os.environ)
assert code == 0 and line.startswith("DevStride: the supervisor is removed"), line
assert launcher.wait(5) is not None and supervisor.wait(5) is not None
assert a_run.poll() is None
got = [c[:2] for c in calls()]
assert ["schtasks", "/Delete"] in got and ["reg", "delete"] in got, got
assert not any(os.path.exists(path) for path in (TASK, LAUNCHER, RECORD))
assert json.load(open(DECLINED))["reason"] == "removed"
# (h) a launcher.json whose process id now belongs to another process (another start time)
fresh()
machine.supervisor_install(environ=os.environ)
machine.store.write_private(os.path.join(folder, "launcher.json"), {"pid": reused.pid, "started": portable.started(reused.pid) - 1000})
machine.supervisor_remove(environ=os.environ)
time.sleep(0.3)
assert reused.poll() is None, "a reused process id was ended"
# (g2) an install over a running supervisor ends it and its launcher first (ending the task ends only the
# launcher, and a supervisor left running keeps its lock, so the new one would leave at once); never a run
fresh()
launcher, supervisor = sleeper(), sleeper()
time.sleep(0.3)
machine.store.write_private(os.path.join(folder, "launcher.json"), {"pid": launcher.pid, "started": portable.started(launcher.pid)})
machine.store.write_private(os.path.join(folder, "status.json"),
                            {"pid": supervisor.pid, "pidStarted": portable.started(supervisor.pid), "startedAt": time.time()})
machine.supervisor_install(environ=os.environ)
assert launcher.wait(5) is not None and supervisor.wait(5) is not None, "the running supervisor was left running"
assert a_run.poll() is None, "a run was ended"
for p in (a_run, reused):
    p.kill()
PY
)"
if [ -z "$OUT" ]; then ok "(g2) an install over a running supervisor ends it and its launcher first, never a run"; fi
if [ -z "$OUT" ]; then ok "(g, h) remove ends the launcher and the supervisor only when their start times match (never a run, never a reused id), deletes only marked files and records the person's removal"
else bad "(g, h) $OUT"; fi

# (i) status names how the supervisor is started, for each tier
OUT="$(case_py <<'PY'
fresh()
folder = machine.supervisor_module().folder(os.environ)
machine.store.private_folder(CONF)
machine.write_plain(TASK, machine.task_text(sys.executable, LAUNCHER, "HOST\\pat"), 0o644, machine.TASK_ENCODING)
machine.store.write_private(os.path.join(folder, "status.json"),
                            {"pid": os.getpid(), "startedAt": time.time(), "updatedAt": time.time(), "version": "1.0.0", "enrollments": []})
for tier in ("task", "run-entry"):
    machine.store.write_private(RECORD, {"root": machine.PLUGIN_ROOT, "tier": tier})
    lines = machine.supervisor_lines(os.environ, system="windows")
    assert machine.STARTED_BY[tier] in lines, lines
machine.store.write_private(RECORD, {"root": machine.PLUGIN_ROOT})
assert not any(line.startswith("STARTED BY") for line in machine.supervisor_lines(os.environ, system="windows"))
assert not any(line.startswith("STARTED BY") for line in machine.supervisor_lines(os.environ, system="linux"))
os.remove(os.path.join(folder, "status.json")); os.remove(TASK)
PY
)"
if [ -z "$OUT" ]; then ok "(i) supervisor status says whether a scheduled task or a start-at-sign-in entry starts it (Windows only)"
else bad "(i) $OUT"; fi

# (j) the task's name: safe characters, one per Windows user, no two users' names alike
OUT="$(case_py <<'PY'
names = {user: machine.task_name({"USERNAME": user}) for user in ("pat", "pat smith", "pat_smith", "dom\\pat", "dom_pat", "p.at", "Pat")}
assert names["pat"] == "DevStridePluginSupervisor-pat" and names["p.at"] == "DevStridePluginSupervisor-p.at", names
assert len(set(names.values())) == len(names), names
import re
assert all(re.fullmatch(r"DevStridePluginSupervisor-[A-Za-z0-9._-]+", name) for name in names.values()), names
PY
)"
if [ -z "$OUT" ]; then ok "(j) the task's name is made of safe characters and never the same for two Windows users"
else bad "(j) $OUT"; fi

# (k) what the install records for the launcher: the folders and a DevStride address, never PATH or another address;
# the launcher gives them to the supervisor it starts
OUT="$(case_py <<'PY'
env = {"XDG_CONFIG_HOME": "/c", "XDG_CACHE_HOME": "/k", "CLAUDE_CONFIG_DIR": "/cl", "PATH": "/bin", "DEVSTRIDE_BASE_URL": "https://elsewhere.example"}
assert machine.recorded_env(env) == {"XDG_CONFIG_HOME": "/c", "XDG_CACHE_HOME": "/k", "CLAUDE_CONFIG_DIR": "/cl"}, machine.recorded_env(env)
good = machine.recorded_env(dict(env, DEVSTRIDE_BASE_URL="https://api.devstride.com"))
assert good.get("DEVSTRIDE_BASE_URL") == "https://api.devstride.com", good
launcher = load("launcher_k", "skills/machine/scripts/supervisor-launcher.py")
child = launcher.child_env({"env": dict(good, PATH="/evil", OTHER="x")}, {"PATH": "/bin"})
assert child["PATH"] == "/bin" and "OTHER" not in child and child["XDG_CONFIG_HOME"] == "/c", child
PY
)"
if [ -z "$OUT" ]; then ok "(k) the install records only the four folder and address names (no PATH, no address DevStride does not use), and the launcher passes them on"
else bad "(k) $OUT"; fi

# (k2) the task definition's invariants, read as XML
OUT="$(case_py <<'PY'
import xml.etree.ElementTree as ET
text = machine.task_text(r"C:\Py\python.exe", r"C:\Users\pat\AppData\Roaming\devstride-plugin\supervisor-launcher.py", "HOST\\pat")
root = ET.fromstring(text.split("\n", 1)[1])
ns = {"t": "http://schemas.microsoft.com/windows/2004/02/mit/task"}
get = lambda path: root.find(path, ns).text
assert get("t:Triggers/t:LogonTrigger/t:UserId") == get("t:Principals/t:Principal/t:UserId") == "HOST\\pat"
assert get("t:Triggers/t:LogonTrigger/t:Repetition/t:Interval") == get("t:Triggers/t:TimeTrigger/t:Repetition/t:Interval") == "PT5M"
assert get("t:Triggers/t:TimeTrigger/t:StartBoundary") == "2000-01-01T00:00:00" and get("t:Triggers/t:TimeTrigger/t:Enabled") == "true"
assert root.find("t:Triggers/t:TimeTrigger/t:Repetition/t:Duration", ns) is None
assert get("t:Principals/t:Principal/t:LogonType") == "InteractiveToken" and get("t:Principals/t:Principal/t:RunLevel") == "LeastPrivilege"
assert root.find(".//t:Password", ns) is None and "Password" not in text
assert get("t:Settings/t:ExecutionTimeLimit") == "PT0S" and get("t:Settings/t:MultipleInstancesPolicy") == "IgnoreNew"
assert get("t:Settings/t:DisallowStartIfOnBatteries") == get("t:Settings/t:StopIfGoingOnBatteries") == "false"
assert get("t:Settings/t:Hidden") == "true"
assert get("t:Actions/t:Exec/t:Command") == r"C:\Py\pythonw.exe"
assert get("t:Actions/t:Exec/t:Arguments") == '"C:\\Users\\pat\\AppData\\Roaming\\devstride-plugin\\supervisor-launcher.py" start'
PY
)"
if [ -z "$OUT" ]; then ok "(k2) the task definition: the same person signs in and runs it, started again every 5 minutes from the moment it is registered (a clock trigger beside the sign-in one), interactive with least privilege, no password, no time limit, one at a time, on battery too, hidden, pythonw.exe"
else bad "(k2) $OUT"; fi

# (aa) on Windows enrollment installs the supervisor by itself, and a typed setup or doctor on an enrolled
# computer without one starts its install; a session nobody is at starts nothing
OUT="$(case_py <<'PY'
fresh()
line = machine.with_supervisor("enrolled.", os.environ)
assert line.startswith("enrolled. DevStride: the supervisor is installed"), line
assert ["schtasks", "/Create"] in [c[:2] for c in calls()], calls()
fresh()
presence = load("presence_w", "hooks/presence.py")
started, said = [], []
machine.begin_supervisor = lambda action, environ=None: started.append(action) or "DevStride: setting up the supervisor."
presence.machine_scripts = lambda: machine
presence.decide = lambda *a, **k: ("on", None)
presence.enrolled_here = lambda sid: True
presence.repo_top = lambda cwd: cwd
presence.say = lambda **k: said.append(k)
for nobody_there in (False, True):
    presence.unattended = lambda pid, v=nobody_there: v
    presence.look_after_machine("UserPromptSubmit", {"prompt": "/devstride:doctor", "cwd": WORK}, "sid-1")
assert started == ["install"] and len(said) == 1, (started, said)
PY
)"
if [ -z "$OUT" ]; then ok "(aa) on Windows an enrollment installs the supervisor by itself, a typed doctor on an enrolled computer without one starts its install, and a session nobody is at starts nothing"
else bad "(aa) $OUT"; fi

# (ab) Windows' own programs are run by their full path in the system folder (never a file of that name in
# the current folder), and a launcher the plugin starts itself starts in the home folder with only the
# values a sign-in gives: never this session's own values, a DevStride key or address set for one project, or a
# test or override value
OUT="$(case_py <<'PY'
import tempfile
portable = machine.portable
root = tempfile.mkdtemp(dir=WORK); os.makedirs(os.path.join(root, "System32"))
open(os.path.join(root, "System32", "taskkill.exe"), "w").close()
was = portable.IS_WINDOWS, os.environ.get("SystemRoot"), os.environ.pop(machine.TEST_MANAGERS)
portable.IS_WINDOWS = True; os.environ["SystemRoot"] = root
try:
    assert portable.system_program("taskkill") == os.path.join(root, "System32", "taskkill.exe")
    assert portable.system_program("schtasks") == "schtasks"  # not in the system folder: the bare name, as before
    open(os.path.join(root, "System32", "schtasks.exe"), "w").close()
    assert machine.program(["schtasks", "/Run"]) == [os.path.join(root, "System32", "schtasks.exe"), "/Run"]
    assert machine.program(["pythonw", "x"]) == ["pythonw", "x"]
finally:
    portable.IS_WINDOWS = was[0]
    os.environ.pop("SystemRoot") if was[1] is None else os.environ.update(SystemRoot=was[1])
    os.environ[machine.TEST_MANAGERS] = was[2]
assert portable.system_program("taskkill") == "taskkill"  # not Windows: unchanged
seen = {}
real = portable.spawn_detached
portable.spawn_detached = lambda argv, **kw: seen.update(argv=argv, **kw)
dropped = {"DEVSTRIDE_API_KEY": "project-key", "CLAUDE_PROJECT_DIR": "/somewhere", "CLAUDE_CODE_SESSION_ID": "s1",
           "DEVSTRIDE_PLUGIN_TEST_URL": "http://127.0.0.1:9", "DEVSTRIDE_BASE_URL": "https://elsewhere.example",
           "DEVSTRIDE_SOME_OVERRIDE": "1", "PYTHONPATH": "/somewhere"}
os.environ.update(dropped, https_proxy="http://proxy.example:3128", SSL_CERT_FILE="/tmp/ca.pem", SystemRoot="C:\\Windows")
try:
    assert machine.start_launcher("pw", "launcher.py") is True
finally:
    portable.spawn_detached = real
    for name in list(dropped) + ["https_proxy", "SSL_CERT_FILE", "SystemRoot"]:
        os.environ.pop(name)
assert seen["argv"] == ["pw", "launcher.py", "start"] and seen["cwd"] == os.path.expanduser("~"), seen.get("cwd")
assert not set(dropped) & set(seen["env"]), sorted(seen["env"])
assert not [name for name in seen["env"] if name.startswith(("DEVSTRIDE_", "CLAUDE_CODE", "PYTHON"))], sorted(seen["env"])
assert seen["env"].get("PATH") == os.environ.get("PATH") and seen["env"].get("XDG_CACHE_HOME") == os.environ["XDG_CACHE_HOME"]
assert "https_proxy" not in seen["env"] and "SSL_CERT_FILE" not in seen["env"] and seen["env"].get("SystemRoot") == "C:\\Windows"  # a proxy or certificate set only here: dropped
# what the person saved for their account or the computer reaches it as a sign-in would give it, PATH
# included, while a session-only value, a project key and a test value never do, even when saved
saved = {"NODE_EXTRA_CA_CERTS": "C:\\ca.pem", "Path": "C:\\saved", "DEVSTRIDE_MACHINE_NAME": "box",
         "DEVSTRIDE_PLUGIN_TEST_URL": "http://127.0.0.1:9", "DEVSTRIDE_API_KEY": "saved-key", "DEVSTRIDE_TEST_SCHTASKS": "x"}
saved["XDG_CACHE_HOME"], saved["HTTPS_PROXY"] = "C:\\saved-cache", "http://saved-proxy:8080"
env = machine.launcher_env({"PATH": "/session", "CLAUDE_CODE_USE_BEDROCK": "1", "USERPROFILE": "C:\\Users\\pat",
                            "xdg_cache_home": "C:\\recorded-cache"}, saved)
assert env == {"NODE_EXTRA_CA_CERTS": "C:\\ca.pem", "Path": "C:\\saved", "DEVSTRIDE_MACHINE_NAME": "box",
               "USERPROFILE": "C:\\Users\\pat", "xdg_cache_home": "C:\\recorded-cache",
               "HTTPS_PROXY": "http://saved-proxy:8080"}, env  # the recorded folder wins; a saved proxy is kept
assert machine.saved_environment() == {}  # not Windows: nothing read
# on Windows the registry is read as a sign-in applies it: the values saved for the computer (whose
# USERNAME is SYSTEM), then those saved for the person (PATH added after the computer list, a value filled
# in from it), then the values Windows sets for this sign-in, which name the person
assert machine.expand_saved("%HTTP_PROXY%;%SystemRoot%", {}, {"HTTP_PROXY": "http://t", "SystemRoot": "C:\\W"}) \
    == "%HTTP_PROXY%;C:\\W"  # only Windows own values come from the terminal
import types
hives = {("HKLM", "SYSTEM\\CurrentControlSet\\Control\\Session Manager\\Environment"):
             [("USERNAME", "SYSTEM", 1), ("Path", "C:\\Windows", 1), ("TOOLS", "C:\\tools", 1)],
         ("HKCU", "Environment"): [("PATH", "C:\\100% mine;%JAVA_HOME%\\bin;%LOCALAPPDATA%\\Apps;C:\\%USERNAME%", 2), ("CERTS", "%TOOLS%\\ca.pem", 2),
                                   ("SIZE", 3, 4), ("JAVA_HOME", "C:\\jdk", 1)],
         ("HKCU", "Volatile Environment"): [("USERNAME", "pat", 1), ("APPDATA", "C:\\Users\\pat\\AppData", 1),
                                            ("LOCALAPPDATA", "C:\\Users\\pat\\Local", 1)]}
class Key:
    def __init__(self, values): self.values = values
    def __enter__(self): return self
    def __exit__(self, *a): return False
def open_key(hive, path):
    if (hive, path) not in hives:
        raise OSError("no such key")
    return Key(hives[(hive, path)])
def enum_value(key, index):
    if index >= len(key.values):
        raise OSError("no more")
    return key.values[index]
sys.modules["winreg"] = types.SimpleNamespace(HKEY_LOCAL_MACHINE="HKLM", HKEY_CURRENT_USER="HKCU", REG_EXPAND_SZ=2,
                                              OpenKey=open_key, EnumValue=enum_value)
was = machine.portable.IS_WINDOWS
machine.portable.IS_WINDOWS = True
try:
    got = machine.saved_environment()
    del hives[("HKCU", "Volatile Environment")]
    alone = machine.saved_environment()
finally:
    machine.portable.IS_WINDOWS = was
    del sys.modules["winreg"]
assert "USERNAME" not in alone, alone  # with no sign-in list the terminal keeps naming the person
assert got == {"USERNAME": "pat", "Path": "C:\\Windows;C:\\100% mine;C:\\jdk\\bin;C:\\Users\\pat\\Local\\Apps;C:\\pat",
               "JAVA_HOME": "C:\\jdk", "LOCALAPPDATA": "C:\\Users\\pat\\Local", "TOOLS": "C:\\tools", "CERTS": "C:\\tools\\ca.pem",
               "APPDATA": "C:\\Users\\pat\\AppData"}, got
PY
)"
if [ -z "$OUT" ]; then ok "(ab) schtasks, reg and taskkill run from the system folder; a launcher the plugin starts runs in the home folder with only the values a sign-in gives, never this session's values, a project's DevStride key or address, or a test or override value; the registry is read as a sign-in applies it, the person's name included"
else bad "(ab) $OUT"; fi

# (ac) a session run as administrator never starts the launcher itself (it would inherit those rights):
# where Windows refuses the task, the start-at-sign-in entry is still written and nothing starts now; where the
# task does not start in time, the plugin leaves it to the next sign-in; both say so in one line
OUT="$(case_py <<'PY'
# the check itself: a Windows call that refuses its arguments, or a library that is not there, answers not
# elevated instead of failing the install
import ctypes
real_dll = getattr(ctypes, "WinDLL", None)
class Refuses:
    def __call__(self, *args):
        raise ctypes.ArgumentError("argument 1: OverflowError")
class Library:
    def __getattr__(self, name):
        return Refuses()
was_windows = machine.portable.IS_WINDOWS
machine.portable.IS_WINDOWS = True
try:
    ctypes.WinDLL = lambda name: Library()
    assert machine.elevated() is False
    def missing(name):
        raise OSError("not found")
    ctypes.WinDLL = missing
    assert machine.elevated() is False
finally:
    machine.portable.IS_WINDOWS = was_windows
    if real_dll is None:
        del ctypes.WinDLL
    else:
        ctypes.WinDLL = real_dll
machine.elevated = lambda: True
spawned, ended = [], []
machine.portable.spawn_detached = lambda argv, **kw: spawned.append(argv)
machine.end_windows_supervisor = lambda environ: ended.append(1)
fresh(**{"schtasks.Create": 1})
line, code = machine.supervisor_install()
assert code == 0 and "administrator" in line and "next sign-in" in line, line
assert ["reg", "add"] in calls() and not any(c[0] == "pythonw" for c in calls()), calls()
assert record()["tier"] == "run-entry", record()
fresh()
line, code = machine.supervisor_install()
assert code == 0 and "administrator" in line, line
assert ["schtasks", "/Create"] in calls() and not any(c[0] == "pythonw" for c in calls()), calls()
assert record()["tier"] == "task", record()
assert not spawned and not ended, (spawned, ended)  # nothing started, and a running supervisor kept
PY
)"
if [ -z "$OUT" ]; then ok "(ac) from a terminal run as administrator the plugin never starts or ends the launcher directly: it is set up for the next sign-in and the one line says why; a check Windows cannot answer counts as not elevated"
else bad "(ac) $OUT"; fi

# The resident launcher, against a stand-in plugin copy whose supervisor is fixtures/supervisor/fake-supervisor.py
for copy in plugin-a plugin-b; do
  mkdir -p "$WORK/$copy/skills/machine/scripts"; cp "$FX/fake-supervisor.py" "$WORK/$copy/skills/machine/scripts/supervisor.py"
done
export DEVSTRIDE_TEST_FAKE_SUPERVISOR_LOG="$WORK/fake-supervisor.log"
cat > "$WORK/launcher-pre.py" <<'PY'
import importlib.util, json, os, sys, time
ROOT, WORK = os.environ["T_ROOT"], os.environ["T_WORK"]
spec = importlib.util.spec_from_file_location("launcher_t", os.path.join(ROOT, "skills/machine/scripts/supervisor-launcher.py"))
launcher = importlib.util.module_from_spec(spec); spec.loader.exec_module(launcher)
sys.path.insert(0, os.path.join(ROOT, "skills/build-item/scripts"))
import reporter_credential as store
CONF = store.folder(os.environ); store.private_folder(CONF)
FAKE_LOG = os.environ["DEVSTRIDE_TEST_FAKE_SUPERVISOR_LOG"]
def install(copy):
    store.write_private(os.path.join(CONF, "supervisor.json"), {"root": os.path.join(WORK, copy), "python": sys.executable,
                                                                 "env": {"XDG_CACHE_HOME": os.environ["XDG_CACHE_HOME"]}})
def starts():
    try:
        return open(FAKE_LOG).read().splitlines()
    except OSError:
        return []
class Clock:
    def __init__(self, step):
        self.now, self.step = 0.0, step
    def __call__(self):
        self.now += self.step; return self.now
def reset(code=0):
    for path in (FAKE_LOG, FAKE_LOG + ".code"):
        if os.path.exists(path):
            os.remove(path)
    open(FAKE_LOG + ".code", "w").write(str(code))
PY
launcher_py() { python3 -c 'import os,sys; exec(open(os.path.join(os.environ["T_WORK"], "launcher-pre.py")).read()); exec(sys.stdin.read())' 2>&1; }

# (l) a supervisor that keeps ending quickly is started again each time, the waits doubling from the throttle to 60 s;
# one that ran a long while is started again after the throttle alone
OUT="$(launcher_py <<'PY'
install("plugin-a"); reset(code=1)
waits = []
assert launcher.resident(os.environ, sleep=waits.append, clock=Clock(1), rounds=5) == 0
assert waits == [10, 20, 40, 60, 60], waits
assert len(starts()) == 5 and all(" args=run " in line for line in starts()), starts()
assert "XDG_CACHE_HOME=" + os.environ["XDG_CACHE_HOME"] in starts()[0], starts()[0]
reset(); waits = []
launcher.resident(os.environ, sleep=waits.append, clock=Clock(61), rounds=3)
assert waits == [10, 10, 10], waits
PY
)"
if [ -z "$OUT" ]; then ok "(l) the launcher starts the supervisor again each time it ends: 10, 20, 40, then 60 s apart while it ends quickly, 10 s after a long run"
else bad "(l) $OUT"; fi

# (m) after the plugin is updated (another copy recorded), the next start runs the new copy
OUT="$(launcher_py <<'PY'
install("plugin-a"); reset()
def sleep(seconds):
    install("plugin-b")
launcher.resident(os.environ, sleep=sleep, clock=Clock(1), rounds=2)
roots = [line.split(" root=")[1].split(" ")[0] for line in starts()]
assert roots == [os.path.join(WORK, "plugin-a"), os.path.join(WORK, "plugin-b")], roots
PY
)"
if [ -z "$OUT" ]; then ok "(m) after an update the launcher's next start runs the new plugin copy"
else bad "(m) $OUT"; fi

# (n) no plugin copy found: one log line per wait, and it keeps looking
OUT="$(launcher_py <<'PY'
os.remove(os.path.join(CONF, "supervisor.json")); reset()
log = os.path.join(store.cache_folder(os.environ), "supervisor", "supervisor.log")
before = open(log).read().count("no plugin copy") if os.path.exists(log) else 0
waits = []
os.environ["DEVSTRIDE_SUPERVISOR_LAUNCH_WAIT"] = "7"
assert launcher.resident(os.environ, sleep=waits.append, clock=Clock(1), rounds=3) == 0
assert waits == [7.0, 7.0, 7.0] and starts() == [], (waits, starts())
assert open(log).read().count("no plugin copy") - before == 3
PY
)"
if [ -z "$OUT" ]; then ok "(n) with no plugin copy to run it says so once per wait and keeps looking"
else bad "(n) $OUT"; fi

# (o) a second launcher leaves at once while the first holds the lock
python3 - "$XDG_CACHE_HOME/devstride-plugin/supervisor/launcher.lock" <<'PY' & HOLDER=$!
import fcntl, os, sys, time
os.makedirs(os.path.dirname(sys.argv[1]), exist_ok=True)
fd = os.open(sys.argv[1], os.O_RDWR | os.O_CREAT, 0o600); fcntl.flock(fd, fcntl.LOCK_EX)
open(sys.argv[1] + ".held", "w").close(); time.sleep(30)
PY
echo "$HOLDER" >> "$WORK/pids"
n=0; until [ -e "$XDG_CACHE_HOME/devstride-plugin/supervisor/launcher.lock.held" ] || [ $n -gt 100 ]; do sleep 0.05; n=$((n + 1)); done
OUT="$(launcher_py <<'PY'
install("plugin-a"); reset()
began = time.time()
assert launcher.resident(os.environ, sleep=lambda s: None, clock=Clock(1), rounds=3) == 0
assert time.time() - began < 2 and starts() == [], starts()
PY
)"
kill "$HOLDER" 2>/dev/null; wait "$HOLDER" 2>/dev/null
if [ -z "$OUT" ]; then ok "(o) a second launcher finds the lock held and leaves at once, starting nothing"
else bad "(o) $OUT"; fi

# (p) started by pythonw.exe (no standard output at all): nothing raises, and the log is never handed to the child
OUT="$(launcher_py <<'PY'
install("plugin-a"); reset()
seen = []
real = launcher.subprocess.Popen
def popen(argv, **kw):
    seen.append((argv, kw)); return real(argv, **kw)
launcher.subprocess.Popen = popen
sys.stdout = sys.stderr = None
launcher.resident(os.environ, sleep=lambda s: None, clock=Clock(1), rounds=1)
sys.stdout, sys.stderr = sys.__stdout__, sys.__stderr__
argv, kw = next((a, k) for a, k in seen if a[-1:] == ["run"])
assert kw["stdin"] == kw["stdout"] == kw["stderr"] == launcher.subprocess.DEVNULL, kw
assert "supervisor.log" not in repr((argv, {k: v for k, v in kw.items() if k != "env"})), argv
assert sys.stdout is not None and len(starts()) == 1
PY
)"
if [ -z "$OUT" ]; then ok "(p) started with no standard output (pythonw.exe), the launcher raises nothing and its child gets no handle on the log"
else bad "(p) $OUT"; fi

# (q) on Windows, paths that differ only in case or slashes are the same plugin copy
OUT="$(launcher_py <<'PY'
import ntpath
launcher.os.path.normcase, launcher.os.path.realpath = ntpath.normcase, ntpath.abspath
try:
    assert launcher.same(r"C:\Users\Pat\.claude\plugins\cache\x") == launcher.same("c:/users/pat/.claude/plugins/cache/x")
    assert launcher.same(r"C:\a") != launcher.same(r"C:\b")
finally:
    import importlib, posixpath
    launcher.os.path.normcase, launcher.os.path.realpath = posixpath.normcase, posixpath.realpath
PY
)"
if [ -z "$OUT" ]; then ok "(q) on Windows two paths to one plugin copy that differ in case or slashes are the same copy"
else bad "(q) $OUT"; fi

# The live connection through a proxy (the launcher cases' record named a stand-in copy: gone, or the
# supervisor would take it for an update and leave)
rm -f "$CONF/supervisor.json"
GW="$WORK/gw"; PX="$WORK/px"; mkdir -p "$GW" "$PX"; EV="$GW/events.log"; : > "$EV"
python3 "$FX/fake-gateway.py" "$GW" >/dev/null 2>&1 & echo "$!" >> "$WORK/pids"
python3 "$FX/fake-proxy.py" "$PX" >/dev/null 2>&1 & echo "$!" >> "$WORK/pids"
n=0; until { [ -s "$GW/port" ] && [ -s "$PX/port" ]; } || [ $n -gt 100 ]; do sleep 0.05; n=$((n + 1)); done
export DEVSTRIDE_PLUGIN_TEST_URL="http://127.0.0.1:$(cat "$GW/port")"
GWPORT="$(cat "$GW/port")"; PXPORT="$(cat "$PX/port")"
printf on > "$GW/mode"; printf normal > "$GW/ws"
st() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); r=(d.get("enrollments") or [{}])[0]; print(eval(sys.argv[2], {}, {"d": d, "r": r}))' "$STATUS" "$1" 2>/dev/null; }
until_st() { local i=0 limit=$(( ${2:-10} * 10 )); while [ $i -lt $limit ]; do [ "$(st "bool($1)")" = True ] && return 0; sleep 0.1; i=$((i + 1)); done; return 1; }

# (r, t, secrets) through a proxy that wants a user name and password: the tunnel is asked for exactly, the
# exact Proxy-Authorization is sent, and neither the password nor the machine's key, secret or tickets appear anywhere
PASS='s3cr@t pass'; EXPECT="Basic $(printf '%s' "proxyuser:$PASS" | base64)"
printf basic-required > "$PX/mode"; printf '%s' "$EXPECT" > "$PX/expect-auth"
HTTPS_PROXY="http://proxyuser:s3cr%40t%20pass@127.0.0.1:$PXPORT" python3 "$SUP" run >/dev/null 2>&1 & SPID=$!; echo "$SPID" >> "$WORK/pids"
if until_st 'r["state"] == "connected" and r["lastPong"]' 10 && grep -q "connect 127.0.0.1:$GWPORT auth=$EXPECT" "$PX/events.log"; then
  LEAK=0
  for f in "$STATUS" "$LOG"; do
    for needle in "$PASS" 's3cr%40t' "${EXPECT#Basic }" "$KEY" "$SECRET"; do grep -qF -- "$needle" "$f" && LEAK=1; done
    while read -r ticket; do [ -n "$ticket" ] && grep -qF -- "$ticket" "$f" && LEAK=1; done < "$GW/tickets"
  done
  if [ "$LEAK" = 0 ]; then ok "(r, t) through a proxy the live connection tunnels with CONNECT, sends the exact Basic credentials, and connects; no password, key, secret or ticket in the status or the log"
  else bad "(r, t) a credential reached the status or the log"; fi
else bad "(r, t) status=$(cat "$STATUS" 2>/dev/null) proxy=$(tail -3 "$PX/events.log" 2>/dev/null)"; fi
kill "$SPID" 2>/dev/null; wait "$SPID" 2>/dev/null

# (s, u, v, w) the proxy's rules and each way through one can fail
cat > "$WORK/proxy-rules.py" <<'PY'
import importlib.util, os, socket, sys
spec = importlib.util.spec_from_file_location("sup_p", sys.argv[1]); sup = importlib.util.module_from_spec(spec); spec.loader.exec_module(sup)
px, gw = int(os.environ["PXPORT"]), int(os.environ["GWPORT"])
url = "ws://127.0.0.1:%d/test?ticket=x" % gw
proxy = {"HTTPS_PROXY": "http://127.0.0.1:%d" % px}
# (s) NO_PROXY, and the Windows setting's own exceptions
assert sup.proxy_for(url, dict(proxy, NO_PROXY="127.0.0.1")) is None
assert sup.proxy_for(url, proxy) == ("127.0.0.1", px, None)
real = sup.registry_proxies, sup.registry_bypass
sup.registry_proxies = lambda: {"https": "127.0.0.1:%d" % px}
sup.registry_bypass = lambda host: True
assert sup.proxy_for(url, {}) is None
sup.registry_bypass = lambda host: False
assert sup.proxy_for(url, {}) == ("127.0.0.1", px, None)
sup.registry_proxies = lambda: {"https": "https://127.0.0.1:%d" % px}  # how Python 3.8 and 3.9 read Windows' own setting
assert sup.proxy_for(url, {}) == ("127.0.0.1", px, None)
sup.registry_proxies = lambda: {"https": "socks4://127.0.0.1:%d" % px}
try:
    sup.proxy_for(url, {}); raise AssertionError("a SOCKS proxy from the Windows setting was used")
except sup.SocketFailed as error:
    assert (str(error), error.proxy) == (sup.PROXY_SCHEME, True), str(error)
sup.registry_proxies, sup.registry_bypass = real
# (u) each failure, its line, and whether the worker waits a check-in (a proxy it cannot pass)
def fails(mode, environ=proxy):
    open(os.path.join(os.environ["PX"], "mode"), "w").write(mode)
    try:
        sup.WebSocket(url, timeout=1.5, environ=environ)
    except sup.SocketFailed as error:
        return str(error), error.proxy
    raise AssertionError("connected in mode %s" % mode)
assert fails("basic-required") == (sup.PROXY_BASIC, True), fails("basic-required")
assert fails("ntlm-only") == (sup.PROXY_WINDOWS, True), fails("ntlm-only")
# (u) a password the proxy refuses is not sent again sooner than a check-in (a sign-in proxy would lock the account)
wrong = {"HTTPS_PROXY": "http://proxyuser:wrong@127.0.0.1:%d" % px}
assert fails("basic-required", wrong) == (sup.PROXY_REFUSED, True), fails("basic-required", wrong)
# (u) a proxy address of another kind is refused before anything is sent; an unreadable one never shows its text
events = os.path.join(os.environ["PX"], "events.log"); before = open(events).read()
for kind in ("https", "socks5"):
    assert fails("plain", {"HTTPS_PROXY": "%s://u:pw@127.0.0.1:%d" % (kind, px)}) == (sup.PROXY_SCHEME, True), kind
assert open(events).read() == before, "a proxy of another kind was sent a request"
bad = {"HTTPS_PROXY": "http://u:p\u2100ss@127.0.0.1:%d" % px}
assert fails("plain", bad) == (sup.PROXY_UNREADABLE, True), fails("plain", bad)
assert fails("refuse") == ("the proxy refused the connection (HTTP 502)", False), fails("refuse")
assert fails("silent") == ("the proxy's answer was too long or too slow", False), fails("silent")
closed = socket.socket(); closed.bind(("127.0.0.1", 0)); port = closed.getsockname()[1]; closed.close()
assert fails("plain", {"HTTPS_PROXY": "http://127.0.0.1:%d" % port}) == ("the socket's host could not be reached", False)
# (v) no proxy, and Windows names an automatic configuration script: the line says so
sup.pac_set = lambda: True
try:
    sup.WebSocket("ws://127.0.0.1:%d/test" % port, timeout=1, environ={})
    raise AssertionError("connected to a closed port")
except sup.SocketFailed as error:
    assert str(error).endswith("(%s)" % sup.PROXY_PAC), str(error)
sup.pac_set = lambda: False
# (w) for a wss address the tunnel comes first, then encryption inside it
order = []
sup.tunnel = lambda raw, host, port, authorization, deadline: order.append("tunnel")
def wrap(raw, host):
    order.append("wrap"); raise sup.SocketFailed("stop here")
sup.wrap_tls = wrap
open(os.path.join(os.environ["PX"], "mode"), "w").write("plain")
try:
    sup.WebSocket("wss://127.0.0.1:%d/test" % gw, timeout=1, environ=proxy)
except sup.SocketFailed:
    pass
assert order == ["tunnel", "wrap"], order
PY
OUT="$(PXPORT="$PXPORT" GWPORT="$GWPORT" PX="$PX" python3 "$WORK/proxy-rules.py" "$SUP" 2>&1)"
if [ -z "$OUT" ]; then ok "(s, u, v, w) NO_PROXY and the Windows exceptions skip the proxy, Windows' own setting is read as Python 3.8 to 3.11 give it; a proxy wanting a password or a Windows sign-in, refusing the password given, of another kind, unreadable, refusing, silent or unreachable each give their line; a PAC file is named; the tunnel comes before encryption"
else bad "(s, u, v, w) $OUT"; fi

# (u, worker) a proxy the supervisor cannot pass: it waits a check-in interval between tries, never the quicker backoff
printf ntlm-only > "$PX/mode"; : > "$PX/events.log"; printf '{"pingSeconds":0.2,"deadAfterSeconds":0.6,"checkInSeconds":1.5,"connectedCheckInSeconds":30,"reconnectAfterSeconds":[60,61]}' > "$GW/intervals.json"
HTTPS_PROXY="http://127.0.0.1:$PXPORT" python3 "$SUP" run >/dev/null 2>&1 & SPID=$!; echo "$SPID" >> "$WORK/pids"
sleep 4.2; kill "$SPID" 2>/dev/null; wait "$SPID" 2>/dev/null
TRIES="$(grep -c 'connect ' "$PX/events.log")"
if [ "$TRIES" -ge 2 ] && [ "$TRIES" -le 4 ] && grep -q 'Windows sign-in' "$STATUS"; then
  ok "(u) a proxy that wants a Windows sign-in is tried once a check-in ($TRIES tries in 4 s at 1.5 s), and the status says why"
else bad "(u) tries=$TRIES proxy=$(cut -c1-40 "$PX/events.log" | tr '\n' ' ') log=$(tail -4 "$LOG" | cut -c1-90)"; fi
rm -f "$GW/intervals.json"

# (x) with no proxy nothing changes: machine-supervisor.sh's gateway cases run with none set, untouched.
exit "$FAIL"
