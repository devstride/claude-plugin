#!/usr/bin/env python3
"""The supervisor on a real Windows machine, for scripts/windows-check.sh section 7: run with python.exe
from python.org, never on macOS or Linux.

  windows-supervisor-check.py s1 | s2 | s3 | s4 | s5

The scratch folder comes from WINDOWS_CHECK_SCRATCH (never an argument, so that no process's command line
names it but the ones under test). Each case prints PASS, FAIL or NOTE lines and changes nothing outside
the scratch folder, except s3, which installs and removes the supervisor for the runner's own user (its
scheduled task and its start-at-sign-in value; windows-check.sh deletes both again on exit).

  s1  the supervisor against the stand-in gateway: connected, and no key, secret or ticket in its files
  s2  the resident launcher under pythonw.exe starts the supervisor again after a forced end, and the
      log rotates while both run
  s3  a real install, its status, and a remove that leaves no task, no value and no process
  s4  one stand-in unattended run started and stopped: settled done stopped, nothing of it left
  s5  the plugin's folder is shared with nobody beyond the profile's own inherited entries
"""
import json
import os
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", "..", ".."))
SCRATCH = os.environ["WINDOWS_CHECK_SCRATCH"]
SCRIPTS = os.path.join(ROOT, "skills", "machine", "scripts")
for folder in (SCRIPTS, os.path.join(ROOT, "skills", "build-item", "scripts"), os.path.join(ROOT, "skills", "run-workflow", "scripts")):
    sys.path.insert(0, folder)
sys.dont_write_bytecode = True
NO_WINDOW = 0x08000000
KEY, SECRET = "mk-windows-check-key-0001", "ab" * 32


def say(word, text):
    print("%s %s" % (word, text), flush=True)


def scratch_env(name, base=None):
    """An environment whose plugin folders are under the scratch folder."""
    where = os.path.join(SCRATCH, name)
    env = dict(base if base is not None else os.environ)
    env.update(APPDATA=os.path.join(where, "appdata"), XDG_CACHE_HOME=os.path.join(where, "cache"),
               CLAUDE_CONFIG_DIR=os.path.join(where, "claude"), DEVSTRIDE_MACHINE_NAME="windows-check",
               DEVSTRIDE_SUPERVISOR_SCAN="0.5", PYTHONDONTWRITEBYTECODE="1")
    for folder in ("appdata", "cache", "claude"):
        os.makedirs(os.path.join(where, folder), exist_ok=True)
    return env


def wait(test, seconds, step=0.25):
    deadline = time.time() + seconds
    while time.time() < deadline:
        value = test()
        if value:
            return value
        time.sleep(step)
    return test()


def status(env):
    try:
        with open(os.path.join(env["XDG_CACHE_HOME"], "devstride-plugin", "supervisor", "status.json"), encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def enroll(env):
    """A machine credential under the scratch folder, as an approved enrollment writes it."""
    code = ("import sys, reporter_credential as store; store.write({'apiKey': sys.argv[1], 'secret': sys.argv[2], "
            "'organizationId': 'org-acme', 'organizationSlug': 'acme', 'username': 'alice', 'machine': 'windows-check', "
            "'machineId': 'machine-1', 'ownerHasOtherOrganizations': False, 'checkedAt': 4102444800})")
    subprocess.run([sys.executable, "-c", code, KEY, SECRET], env=dict(env, PYTHONPATH=os.path.join(ROOT, "skills", "build-item", "scripts")),
                   check=True, creationflags=NO_WINDOW)


def gateway(name):
    state = os.path.join(SCRATCH, name)
    os.makedirs(state, exist_ok=True)
    with open(os.path.join(state, "mode"), "w") as f:
        f.write("on")
    with open(os.path.join(state, "ws"), "w") as f:
        f.write("normal")
    process = subprocess.Popen([sys.executable, os.path.join(HERE, "fake-gateway.py"), state], stdout=subprocess.DEVNULL,
                               stderr=subprocess.DEVNULL, creationflags=NO_WINDOW)
    port = wait(lambda: open(os.path.join(state, "port")).read().strip() if os.path.exists(os.path.join(state, "port")) else "", 10)
    return process, state, "http://127.0.0.1:%s" % port


def taskkill(pid):
    subprocess.run(["taskkill", "/T", "/F", "/PID", str(pid)], capture_output=True, creationflags=NO_WINDOW)


def leaked(env, state):
    """Whether the machine key, its secret or a ticket is in the supervisor's status or log."""
    needles = [KEY, SECRET]
    try:
        needles += [line for line in open(os.path.join(state, "tickets")).read().splitlines() if line]
    except OSError:
        pass
    folder = os.path.join(env["XDG_CACHE_HOME"], "devstride-plugin", "supervisor")
    for name in ("status.json", "supervisor.log"):
        try:
            text = open(os.path.join(folder, name), encoding="utf-8", errors="replace").read()
        except OSError:
            continue
        if any(needle in text for needle in needles):
            return True
    return False


def s1():
    process, state, url = gateway("gw1")
    env = scratch_env("s1")
    env["DEVSTRIDE_PLUGIN_TEST_URL"] = url
    enroll(env)
    sup = subprocess.Popen([sys.executable, os.path.join(SCRIPTS, "supervisor.py"), "run"], env=env, stdin=subprocess.DEVNULL,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, creationflags=NO_WINDOW)
    try:
        def connected():
            rows = status(env).get("enrollments") or [{}]
            return rows[0].get("state") == "connected" and rows[0].get("lastPong")
        if wait(connected, 30):
            say("PASS", "supervisor: python.exe connects to the stand-in gateway and answers its pings")
        else:
            say("FAIL", "supervisor: not connected after 30 s: %s" % json.dumps((status(env).get("enrollments") or [{}])[0].get("lastError")))
        if leaked(env, state):
            say("FAIL", "supervisor: the machine key, its secret or a ticket reached the status or the log")
        else:
            say("PASS", "supervisor: no machine key, secret or ticket in the status or the log")
    finally:
        taskkill(sup.pid)
        taskkill(process.pid)


def s2():
    process, state, url = gateway("gw2")
    env = scratch_env("s2")
    env["DEVSTRIDE_PLUGIN_TEST_URL"] = url
    enroll(env)
    conf = os.path.join(env["APPDATA"], "devstride-plugin")
    import reporter_credential as store
    store.write_private(os.path.join(conf, "supervisor.json"),
                        {"root": ROOT, "python": sys.executable, "env": {"XDG_CACHE_HOME": env["XDG_CACHE_HOME"]}})
    pythonw = os.path.join(os.path.dirname(sys.executable), "pythonw.exe")
    launcher = subprocess.Popen([pythonw, os.path.join(SCRIPTS, "supervisor-launcher.py"), "start"], env=env,
                                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, creationflags=NO_WINDOW)
    try:
        first = wait(lambda: status(env).get("pid"), 30)
        if not first:
            say("FAIL", "launcher: no supervisor reported within 30 s of pythonw.exe starting the launcher")
            return
        taskkill(first)
        second = wait(lambda: status(env).get("pid") if status(env).get("pid") not in (None, first) else None, 25)
        if second:
            say("PASS", "launcher: under pythonw.exe it starts the supervisor again within 25 s of a forced end (pid %s, then %s)"
                % (first, second))
        else:
            say("FAIL", "launcher: no new supervisor within 25 s of ending pid %s" % first)
        # The log rotates while the launcher and its supervisor run
        helper = ("import os, sys; sys.path.insert(0, sys.argv[1]); import supervisor as s; s.LOG_LIMIT = 2000\n"
                  "log = os.path.join(s.folder(os.environ), 'supervisor.log')\n"
                  "for n in range(400):\n"
                  "    s.log('rotation check %d ' % n + 'x' * 40)\n"
                  "    if os.path.exists(log + '.1'): break\n"
                  "s.log('after the rotation')\n"
                  "print('rotated' if os.path.exists(log + '.1') else 'not rotated',"
                  " 'after the rotation' in open(log, encoding='utf-8').read())")
        out = subprocess.run([sys.executable, "-c", helper, SCRIPTS], env=env, capture_output=True, text=True,
                             creationflags=NO_WINDOW, timeout=60)
        if out.stdout.split() == ["rotated", "True"]:
            say("PASS", "log: supervisor.log rotates to supervisor.log.1 while the launcher and the supervisor run, and lines keep landing")
        else:
            say("FAIL", "log: %s %s" % (out.stdout.strip(), out.stderr.strip()[-300:]))
    finally:
        taskkill(launcher.pid)
        pid = status(env).get("pid")
        if pid:
            taskkill(pid)
        taskkill(process.pid)


def processes(fragment):
    """Process ids whose command line holds `fragment` (case ignored), this one excluded."""
    command = ("Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -and $_.CommandLine.ToLower().Contains($env:WC_FRAGMENT) }"
               " | ForEach-Object { $_.ProcessId }")
    out = subprocess.run(["powershell", "-NoProfile", "-Command", command], capture_output=True, text=True,
                         env=dict(os.environ, WC_FRAGMENT=fragment.lower()), creationflags=NO_WINDOW, timeout=60)
    return [int(p) for p in out.stdout.split() if p.isdigit() and int(p) != os.getpid()]


def s3():
    # The runner's own user and its own APPDATA: the task Windows starts at sign-in reads that, never ours
    env = dict(os.environ, XDG_CACHE_HOME=os.path.join(SCRATCH, "s3", "cache"), DEVSTRIDE_SUPERVISOR_INSTALL_WAIT="30")
    os.makedirs(env["XDG_CACHE_HOME"], exist_ok=True)
    for name in ("DEVSTRIDE_PLUGIN_TEST_URL", "DEVSTRIDE_TEST_SERVICE_MANAGERS"):
        env.pop(name, None)
    import machine
    machine_py = os.path.join(SCRIPTS, "machine.py")
    run = lambda *args: subprocess.run([sys.executable, machine_py, "supervisor"] + list(args), env=env, capture_output=True,
                                       text=True, creationflags=NO_WINDOW, timeout=120)
    out = run("install")
    record = machine.read_record(machine.record_path(env))
    tier, task = record.get("tier"), record.get("task") or machine.task_name(env)
    say("NOTE", "install: %s (tier %s)" % (out.stdout.strip()[:300], tier))
    query = subprocess.run(["schtasks", "/Query", "/TN", task], capture_output=True, creationflags=NO_WINDOW).returncode
    value = subprocess.run(["reg", "query", machine.RUN_KEY, "/v", machine.RUN_VALUE], capture_output=True, creationflags=NO_WINDOW).returncode
    if out.returncode == 0 and ((tier == "task" and query == 0) or (tier == "run-entry" and value == 0)):
        say("PASS", "install: without admin rights, as a %s" % ("scheduled task" if tier == "task" else "start-at-sign-in value (Windows would not run the task here)"))
    else:
        say("FAIL", "install: exit %s, tier %s, task query %s, value query %s: %s" % (out.returncode, tier, query, value, out.stderr.strip()[-300:]))
    if machine.elevated():
        # A runner whose session was run as administrator: the plugin starts nothing itself (it would hand
        # the supervisor those rights) and says so in one line; the next sign-in starts it.
        if "administrator" in out.stdout:
            say("PASS", "status: set up for the next sign-in, not started from an administrator session")
        else:
            say("FAIL", "an administrator session did not say why nothing started: %s" % out.stdout.strip()[:300])
    elif wait(lambda: run("status").stdout if "installed, running" in run("status").stdout else "", 40, step=2):
        say("PASS", "status: installed, running (%s)" % ("a scheduled task" if tier == "task" else "a start-at-sign-in value"))
    else:
        say("FAIL", "status: %s" % run("status").stdout.strip()[:300])
    launcher_pid = (machine.read_record(os.path.join(machine.supervisor_module().folder(env), "launcher.json")) or {}).get("pid")
    out = run("remove")
    time.sleep(3)
    query = subprocess.run(["schtasks", "/Query", "/TN", task], capture_output=True, creationflags=NO_WINDOW).returncode
    value = subprocess.run(["reg", "query", machine.RUN_KEY, "/v", machine.RUN_VALUE], capture_output=True, creationflags=NO_WINDOW).returncode
    left = processes("supervisor-launcher.py") + processes(os.path.join("machine", "scripts", "supervisor.py"))
    if out.returncode == 0 and query != 0 and value != 0 and not left:
        say("PASS", "remove: no task, no start-at-sign-in value, and no launcher or supervisor process left (launcher was pid %s)" % launcher_pid)
    else:
        say("FAIL", "remove: exit %s, task query %s, value query %s, processes left %s: %s" % (out.returncode, query, value, left, out.stdout.strip()[:300]))


def s4():
    env = scratch_env("s4")
    os.environ.update(env)
    import commands
    import run_places
    import runs
    import session_stop
    runs.STOP_GRACE = 20
    runs.windows_missing = lambda: None  # the stand-in launcher needs no claude.exe
    fake = os.path.join(ROOT, "scripts", "tests", "fixtures", "runs", "fake-launcher.py")
    launches = os.path.join(SCRATCH, "s4", "launches.log")
    repo = os.path.join(SCRATCH, "s4", "repo")
    subprocess.run(["git", "init", "-q", repo], check=True, creationflags=NO_WINDOW)
    subprocess.run(["git", "-C", repo, "remote", "add", "origin", "https://github.com/acme/widgets.git"], check=True, creationflags=NO_WINDOW)
    run_places.allow(repo)
    calls = []
    runs.store.read_all = lambda environ=None, strict=False: [{"organizationId": "org-1"}]
    environ = dict(os.environ, DEVSTRIDE_API_KEY="k", DEVSTRIDE_API_SECRET="s", DEVSTRIDE_ORG_ID="org-1",
                   FAKE_LAUNCHER_LOG=launches, FAKE_LAUNCHER_MODE="hang")
    supervisor = runs.Runs(environ, lambda org, method, path, body: calls.append((path, body)) or {}, lambda line: None, launcher=fake)
    answer = supervisor.start({"id": "cmd-1", "organizationId": "org-1", "machineId": "machine-1", "type": "start-run"},
                              {"itemNumber": "I7", "repository": "github.com/acme/widgets"},
                              {"organizationId": "org-1", "ownerHasOtherOrganizations": False})
    started = wait(lambda: [json.loads(l) for l in open(launches)] if os.path.exists(launches) else [], 20)
    if not started:
        say("FAIL", "run: the stand-in launcher never started (%s)" % (answer,))
        return
    sid = started[0]["argv"][started[0]["argv"].index("--session-id") + 1]
    pid = started[0].get("pid")
    payload = {"sessionId": sid, "stopId": "stop-1", "by": "Pat", "at": "2026-12-07T10:00:00.000Z", "reason": None, "scope": "session"}
    stop = {"id": "stop-cmd-1", "organizationId": "org-1", "machineId": "machine-1", "type": "stop-session", "payload": json.dumps(payload)}
    commands.stop_session(payload, supervisor.environ, {"runs": supervisor, "command": stop})
    deadline = time.time() + 40
    while supervisor.children and time.time() < deadline:
        supervisor.tick()
        time.sleep(0.2)
    supervisor.tick()
    results = [body for path, body in calls if path.endswith("/cmd-1/result")]
    import portable
    session = next((entry["session"] for entry in (json.loads(l) for l in open(launches)) if "session" in entry), None)
    gone = not any(p and portable.alive(p) for p in (pid, session))
    if results[-1:] == [{"status": "done", "code": "stopped", "sessionId": sid}] and gone:
        say("PASS", "run: a stop closes the run's input, the launcher ends its session, and the start-run settles done stopped with nothing left")
    else:
        say("FAIL", "run: results %s, nothing left %s, stop record %s" % (results, gone, session_stop.read(sid)))


def s5():
    env = scratch_env("s5")
    enroll(env)
    folder = os.path.join(env["APPDATA"], "devstride-plugin")
    out = subprocess.run(["icacls", folder], capture_output=True, text=True, creationflags=NO_WINDOW).stdout
    # Only an inherited Users or Everyone entry the profile already has may appear; none granted by the plugin
    shared = [line.strip() for line in out.splitlines()
              if ("Everyone" in line or "BUILTIN\\Users" in line) and "(I)" not in line]
    if shared:
        say("FAIL", "folder: entries beyond the profile's own: %s" % shared)
    else:
        say("PASS", "folder: the plugin's folder adds no entry for Everyone or Users")


if __name__ == "__main__":
    {"s1": s1, "s2": s2, "s3": s3, "s4": s4, "s5": s5}[sys.argv[1]]()
