#!/bin/bash
# scripts/tests/run-result.sh — the result an unattended run leaves on this machine (skills/run-workflow/
# scripts/run_result.py, written by unattended.py, read by `workflow.py result`): every ending, a
# launcher killed with no ending written, the claims a session took, and the folder's lease. Against
# the fake `claude` and fake DevStride unattended.sh uses. A throwaway HOME and cache.
#
#   bash scripts/tests/run-result.sh
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"
cleanup() { [ -f "$WORK/pids" ] && while read -r p; do kill "$p" 2>/dev/null; done < "$WORK/pids"; rm -rf "$WORK"; }
trap cleanup EXIT
export HOME="$WORK/home" XDG_CACHE_HOME="$WORK/cache" XDG_CONFIG_HOME="$WORK/config" CLAUDE_CONFIG_DIR="$WORK/claude"
export APPDATA="$XDG_CONFIG_HOME" PYTHONDONTWRITEBYTECODE=1
export GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$CLAUDE_CONFIG_DIR" "$WORK/bin" "$WORK/ds"
printf '[user]\n\tname = t\n\temail = t@t\n' > "$GIT_CONFIG_GLOBAL"
unset DEVSTRIDE_API_KEY DEVSTRIDE_API_SECRET DEVSTRIDE_ORG_ID DEVSTRIDE_ORG_SLUG DEVSTRIDE_BASE_URL DEVSTRIDE_PRESENCE \
      DEVSTRIDE_SESSION CLAUDE_PID DEVSTRIDE_WORKFLOWS DEVSTRIDE_UNATTENDED CLAUDE_PLUGIN_ROOT CLAUDECODE
FAKE_DS_KEY=test-key FAKE_DS_SECRET=test-secret FAKE_DS_ORG=org-1 python3 "$ROOT/scripts/tests/fixtures/clearance/fake-devstride.py" "$WORK/ds" >/dev/null 2>&1 &
echo "$!" >> "$WORK/pids"; disown
n=0; until [ -s "$WORK/ds/port" ] || [ $n -gt 100 ]; do sleep 0.05; n=$((n + 1)); done
printf '#!/bin/sh\nexec python3 "%s" "$@"\n' "$ROOT/scripts/tests/fixtures/fake-claude.py" > "$WORK/bin/claude"
chmod +x "$WORK/bin/claude"

python3 - "$ROOT" "$WORK" <<'PY'
import hashlib, json, os, signal, subprocess, sys, time

ROOT, WORK = sys.argv[1], sys.argv[2]
LAUNCHER = os.path.join(ROOT, "skills/run-workflow/scripts/unattended.py")
DS = os.path.join(WORK, "ds")
URL = "http://127.0.0.1:%s" % open(os.path.join(DS, "port")).read().strip()
FAIL = []
made = [0]


def check(label, good, detail=""):
    print(("ok   " if good else "FAIL ") + label + ("" if good else " -> %s" % (detail,)))
    if not good:
        FAIL.append(label)


def checkout():
    made[0] += 1
    path = os.path.join(WORK, "repo-%d" % made[0])
    os.makedirs(path)
    subprocess.run(["git", "init", "-q", path], check=True)
    return os.path.realpath(path)


def env(**change):
    base = dict(os.environ, PATH=os.path.join(WORK, "bin") + os.pathsep + os.environ["PATH"],
                DEVSTRIDE_API_KEY="test-key", DEVSTRIDE_API_SECRET="test-secret", DEVSTRIDE_ORG_ID="org-1",
                DEVSTRIDE_PLUGIN_TEST_URL=URL, FAKE_CLAUDE_LOG=os.path.join(WORK, "claude.log"),
                CLAUDE_CODE_SESSION_ID="outer-session", CLAUDE_PLUGIN_ROOT="/elsewhere", CLAUDECODE="1",
                DEVSTRIDE_SUPERVISED_ORG_ID="org-supervised")
    for key, value in change.items():
        if value is None:
            base.pop(key, None)
        else:
            base[key] = value
    return base


def script(document):
    made[0] += 1
    path = os.path.join(WORK, "script-%d.json" % made[0])
    json.dump(document, open(path, "w"))
    return path


def control(name, value):
    path = os.path.join(DS, name)
    if value is None:
        if os.path.exists(path):
            os.unlink(path)
    else:
        open(path, "w").write(value)


def launch(turns=None, args=None, launcher=LAUNCHER, cwd=None, document=None, target=("build", "I123"), **change):
    cwd = cwd or checkout()
    if os.path.exists(os.path.join(WORK, "claude.log")):
        os.unlink(os.path.join(WORK, "claude.log"))
    e = env(FAKE_CLAUDE_SCRIPT=script(document or {"turns": turns or []}), **change)
    argv = [sys.executable, "-B", launcher, "run", "--workflow", target[0]] + (["--item", target[1]] if target[1] else []) \
        + ["--cwd", cwd] + (args or [])
    done = subprocess.run(argv, capture_output=True, text=True, env=e, cwd=cwd, timeout=180)
    lines = [json.loads(line) for line in done.stdout.splitlines() if line.strip()]
    return done.returncode, lines, done.stderr, cwd


def claude_log():
    path = os.path.join(WORK, "claude.log")
    return [json.loads(line) for line in open(path)] if os.path.exists(path) else []


def by(lines, event):
    return [line for line in lines if line.get("event") == event]


def refused(result, code):
    rc, lines, err, _ = result
    return rc == 2 and lines == [] and len(err.strip().splitlines()) == 1 and err.startswith("unattended: %s: " % code)


sys.path.insert(0, os.path.join(ROOT, "skills/run-workflow/scripts"))
sys.path.insert(0, os.path.join(ROOT, "skills/build-item/scripts"))
import run_result  # noqa: E402
import session_stop  # noqa: E402

RUNNER = os.path.join(ROOT, "skills/run-workflow/scripts/workflow.py")
count = [0]


def new_sid():
    count[0] += 1
    return "0a0a0a0a-0000-4000-8000-%012d" % count[0]


def run(turns, sid=None, args=None, **change):
    """One launch for a session id of its own: (its lines, its result file as left, the session id, the folder)."""
    sid = sid or new_sid()
    rc, lines, err, cwd = launch(turns, args=["--session-id", sid] + (args or []), **change)
    return lines, run_result.read(sid), sid, cwd, (rc, err)


def asked(request):
    """`workflow.py result`, as a program that starts runs asks it: (exit code, answer or error line)."""
    done = subprocess.run([sys.executable, "-B", RUNNER, "result"], input=json.dumps(request), capture_output=True,
                          text=True, env=env())
    return done.returncode, (json.loads(done.stdout) if done.returncode == 0 else done.stderr.strip())


# --- a run that finishes ------------------------------------------------------------------------
lines, left, sid, cwd, seen = run([[{"start": True}, {"finish": True}, {"result": {"num_turns": 7, "total_cost_usd": 1.5}}]])
ended = lines[-1] if lines else {}
check("a finished run leaves a result: ended, finished, the run, nothing open and nothing to do next",
      left and left["state"] == "ended" and left["outcome"] == "finished" and left["reason"] is None
      and left["run"] == ended.get("run") and left["openStep"] is None and left["next"]["action"] == "none"
      and left["item"] == "I123" and left["workflow"] == "build" and left["cwd"] == cwd and left["version"] == 1, (left, seen))
check("... naming the last step it finished and that step's verdict",
      (left["lastCompletedStep"] or {}).get("id") == "claim" and (left["lastCompletedStep"] or {}).get("verdict"), left)
check("... with what the ended line carries: the turns, the cost, the minutes and how to take over",
      (left["turns"], left["costUsd"], left["minutes"]) == (7, 1.5, 0) and left["takeover"] == ended.get("takeover")
      and left["launched"] is True and left["launches"] == 1 and left["endedAt"].endswith("Z"), left)
check("the started and ended lines name the result's file, in the one documented place",
      ended.get("result") == lines[0].get("result") == os.path.join(os.environ["XDG_CACHE_HOME"], "devstride-plugin",
                                                                    "run-results", sid + ".json"), ended)
info = os.stat(ended["result"])
check("the result is the person's own file, closed to others", info.st_mode & 0o077 == 0, oct(info.st_mode))
check("`result` prints it as it is, by session, by run and by item (the newest launch for the item)",
      asked({"session": sid}) == (0, left) and asked({"runId": left["run"]}) == (0, left) and asked({"item": "I123"}) == (0, left),
      asked({"item": "I123"}))
check("`result` for nothing this machine holds is refused no-result, and one that names nothing bad-request",
      asked({"item": "I999"})[0] == 2 and asked({"item": "I999"})[1].startswith("workflow: no-result: ")
      and asked({})[1].startswith("workflow: bad-request: "), (asked({"item": "I999"}), asked({})))


# --- every other ending ---------------------------------------------------------------------------
def ending(label, turns, outcome, action, step="claim", handed=True, reason=None, **change):
    lines, left, sid, cwd, seen = run(turns, **change)
    opened = {"id": step, "attempt": 1, "handedBack": handed} if step else None
    check(label, left and left["state"] == "ended" and left["outcome"] == outcome and left["openStep"] == opened
          and left["next"]["action"] == action and left["next"]["step"] == step and left["next"]["reason"]
          and left["reason"] == lines[-1]["reason"] and (reason is None or left["reason"] == reason), (left, seen))
    return left


ending("a refused call: waiting, the step handed back, and a person is needed (the same call would be refused again)",
       [[{"start": True}, {"deny": "npm publish"}]], "waiting", "needs-person", reason="Refused with nobody to ask: Bash: npm")
ending("the turn limit: waiting, the step handed back, safe to resume",
       [[{"start": True}, {"result": {"subtype": "error_max_turns", "is_error": True}}]], "waiting", "resume")
ending("the spend limit: the same", [[{"start": True}, {"result": {"subtype": "error_max_budget_usd", "is_error": True}}]],
       "waiting", "resume")
ending("an error result: the same",
       [[{"start": True}, {"result": {"subtype": "error_during_execution", "is_error": True, "result": "Overloaded"}}]],
       "waiting", "resume", reason="The session ended on an error: Overloaded")
ending("a session whose process ended by itself: the same", [[{"start": True}, {"exit": 3}]], "waiting", "resume")
ending("a turn that ended with the step open: a person reads what it said",
       [[{"start": True}, {"text": "I could not find the spec."}, {"result": {}}]], "waiting", "needs-person")
left = ending("a session that never opened its run: failed, nothing open, and starting the item again is safe",
              [[{"result": {}}]], "failed", "resume", step=None)
check("... with no run and no step it finished", left["run"] is None and left["lastCompletedStep"] is None, left)
stopped = new_sid()
session_stop.write(stopped, {"id": "stop-1", "by": "A person", "at": "2026-11-28T15:00:00Z", "reason": "Enough", "scope": "session"})
lines, left, _, _, seen = run([[{"start": True}, {"deny": "npm publish"}]], sid=stopped)
check("a session a person stopped: stopped, nothing handed back, and a person lets it continue",
      left["outcome"] == "stopped" and left["next"]["action"] == "needs-person"
      and not (left["openStep"] or {}).get("handedBack"), (left, seen))
lines, left, _, _, seen = run([], document={"init": False})
check("a session that ended before it started: failed, never launched, safe to start again",
      left["outcome"] == "failed" and left["launched"] is False and left["next"]["action"] == "resume"
      and left["reason"] == "The session ended before it started: boom: no sign-in", (left, seen))
lines, left, _, _, seen = run([], args=["--leased"],
                             PATH=os.path.dirname(sys.executable) + os.pathsep + "/usr/bin" + os.pathsep + "/bin")
check("a launch the launcher refused still leaves a result: failed with the refusal, and a person fixes it",
      seen[0] == 2 and lines == [] and left and left["state"] == "ended" and left["outcome"] == "failed"
      and left["reason"].startswith("no-claude: ") and left["launched"] is False and left["next"]["action"] == "needs-person",
      (left, seen))
check("... and never says a leased folder is still held: no session started in it",
      left["holds"]["checkout"]["lease"] == "unknown", left["holds"])
lines, left, _, _, seen = run([], args=["--leased"], document={"init": False})
check("... nor does a session that ended before it started", left["holds"]["checkout"]["lease"] == "unknown", left["holds"])

# --- a launcher killed with no ending written -----------------------------------------------------
killed = new_sid()
cwd = checkout()
process = subprocess.Popen([sys.executable, "-B", LAUNCHER, "run", "--workflow", "build", "--item", "I123", "--cwd", cwd,
                            "--session-id", killed], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                           env=env(FAKE_CLAUDE_SCRIPT=script({"turns": [[{"start": True}, {"hang": True}]]})))
first = json.loads(process.stdout.readline())
time.sleep(2)  # the fake session has taken its step by now
running = run_result.read(killed)
check("while it runs the result reads running, naming the launcher's process and the session's",
      running["state"] == "running" and running["pid"] == process.pid and running["pidStarted"]
      and running["sessionPid"] == first["pid"] and running["outcome"] is None and running["next"] is None, running)
check("`result` for a live launch prints it as it is", asked({"session": killed}) == (0, running), asked({"session": killed}))
process.kill()
process.wait(timeout=30)
try:
    os.kill(first["pid"], signal.SIGKILL)
except OSError:
    pass
check("a kill leaves the file as it was: still running, no ending", run_result.read(killed)["state"] == "running")
rc, seen = asked({"session": killed})
check("`result` reads a killed launch as interrupted: it names the step that was issued and never answered, "
      "not handed back, and says running that step again is safe",
      rc == 0 and seen["state"] == "interrupted" and seen["outcome"] is None and seen["run"]
      and seen["openStep"] == {"id": "claim", "attempt": 1, "handedBack": False}
      and seen["next"]["action"] == "rerun-step" and seen["next"]["step"] == "claim" and seen["lastCompletedStep"] is None,
      seen)
check("... and writes nothing: reading a result never changes it", run_result.read(killed)["state"] == "running")
settle = subprocess.run([sys.executable, "-B", LAUNCHER, "settle", "--session-id", killed, "--item", "I123", "--cwd", cwd],
                        capture_output=True, text=True, env=env(), cwd=cwd)
left = run_result.read(killed)
check("`settle` writes the ending the launcher could not: waiting, the step handed back, safe to resume",
      settle.returncode == 0 and left["state"] == "ended" and left["outcome"] == "waiting"
      and left["openStep"] == {"id": "claim", "attempt": 1, "handedBack": True} and left["next"]["action"] == "resume"
      and left["run"] == seen["run"] and left["reason"] == "The session's process ended with this step still open",
      (left, settle.stderr))
again = subprocess.run([sys.executable, "-B", LAUNCHER, "settle", "--session-id", killed, "--item", "I123", "--cwd", cwd],
                       capture_output=True, text=True, env=env(), cwd=cwd)
check("... and a second settle leaves that ending as it is", again.returncode == 0 and run_result.read(killed) == left, again.stderr)

# --- a terminate signal: the launcher writes its own ending ---------------------------------------
signalled = new_sid()
process = subprocess.Popen([sys.executable, "-B", LAUNCHER, "run", "--workflow", "build", "--item", "I123", "--cwd", checkout(),
                            "--session-id", signalled], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                           env=env(FAKE_CLAUDE_SCRIPT=script({"turns": [[{"start": True}, {"hang": True}]]})))
process.stdout.readline()
time.sleep(2)
process.send_signal(signal.SIGTERM)
process.communicate(timeout=60)
left = run_result.read(signalled)
check("a terminate signal: waiting, the step handed back, safe to resume",
      left["state"] == "ended" and left["outcome"] == "waiting" and left["openStep"]["handedBack"] is True
      and left["next"]["action"] == "resume", left)

# --- what the session still holds: its claims, as DevStride holds them ----------------------------
import devstride_connection as connection  # noqa: E402

creds = {"DEVSTRIDE_API_KEY": "test-key", "DEVSTRIDE_API_SECRET": "test-secret", "DEVSTRIDE_ORG_ID": "org-1",
         "DEVSTRIDE_BASE_URL": URL}
os.environ["DEVSTRIDE_PLUGIN_TEST_URL"] = URL
holding = new_sid()


def tool(name, **arguments):
    return connection.call_tool(name, arguments, connection.credentials(
        env(), connection.config_file(env()), connection.project_places(None, WORK), reporter=False))


for kind, key, minutes in (("story", "I123", 240), ("plan-slot", "I100#1", 240), ("release-train", "repo", 240),
                           ("presence", holding, 20)):
    tool("claim_work", kind=kind, key=key, holder="claude:%s@here" % holding, machine="m1", expiryMinutes=minutes,
         payload={"sessionId": holding})
tool("claim_work", kind="story", key="I777", holder="claude:another@there", machine="m2", payload={"sessionId": "another"})
tool("release_claim", kind="plan-slot", key="I100#1", holder="claude:%s@here" % holding, outcome="released")
lines, left, _, _, seen = run([[{"start": True}, {"deny": "npm publish"}]], sid=holding)
claims = sorted((left["holds"]["claims"] or []), key=lambda one: one["kind"])
check("the result lists each claim the session took as DevStride holds it: held with when it lapses, or released; "
      "never another session's, never its own live status",
      [(one["kind"], one["key"], one["state"]) for one in claims] == [("plan-slot", "I100#1", "released"),
                                                                    ("release-train", "repo", "held"), ("story", "I123", "held")]
      and all((one["expiresAt"] is not None) == (one["state"] == "held") for one in claims), (left["holds"], seen))
control("now", "2099-01-01T00:00:00Z")
lines, left, _, _, seen = run([[{"start": True}, {"deny": "npm publish"}]], sid=holding)
control("now", None)
states = {one["kind"]: one["state"] for one in left["holds"]["claims"] or []}
check("a claim nobody renewed reads expired, and the session's second launch counts itself",
      states == {"plan-slot": "released", "release-train": "expired", "story": "expired"} and left["launches"] == 2
      and left["firstStartedAt"] < left["startedAt"], (left["holds"], left["launches"], seen))
control("mode", "http500")
lines, left, _, _, seen = run([[{"start": True}, {"deny": "npm publish"}]])
control("mode", None)
check("claims DevStride did not answer for read as unknown (null), never as none held",
      left["outcome"] == "waiting" and left["holds"]["claims"] is None, (left["holds"], seen))

# --- the folder's lease -------------------------------------------------------------------------
lines, left, _, cwd, _ = run([[{"start": True}, {"deny": "npm publish"}]], args=["--leased"])
check("a folder the starting program leased for the run stays held when the run did not finish",
      left["holds"]["checkout"] == {"path": cwd, "lease": "held"}, left["holds"])
lines, left, _, cwd, _ = run([[{"start": True}, {"finish": True}, {"result": {}}]], args=["--leased"])
check("... and after a finished run, or with no lease named, the lease is the repository's own pool to say",
      left["holds"]["checkout"] == {"path": cwd, "lease": "unknown"}
      and run([[{"result": {}}]])[1]["holds"]["checkout"]["lease"] == "unknown", left["holds"])

# --- what is safe next, rule by rule ----------------------------------------------------------------
at = {"run": "r", "runState": "running", "openStep": {"id": "build", "attempt": 2}}
table = (
    (("finished", None, at), ("none", None)),
    (("stopped", None, at), ("needs-person", None)),
    (("waiting", None, dict(at, runState="stopped", stopKind="needs-person")), ("needs-person", "build")),
    (("failed", None, dict(at, runState="stopped", stopKind="failed")), ("needs-person", "build")),
    (("failed", "start", {}), ("resume", None)),
    (("failed", "refused", {}), ("needs-person", None)),
    (("waiting", "refused", at, True), ("needs-person", "build")),
    (("waiting", "turns", at, True), ("resume", "build")),
    ((None, None, at), ("rerun-step", "build")),
    ((None, None, dict(at, openStep=None)), ("resume", None)),
    ((None, None, dict(at, runState="finished")), ("none", None)),
    ((None, None, {}), ("resume", None)),
    (("waiting", None, dict(at, runState="waiting", openStep=None)), ("needs-person", None)),
    (("waiting", "turns", dict(at, runState="waiting", openStep=None)), ("needs-person", None)),
)
wrong = [(given, run_result.next_for(*given)) for given, (action, step) in table
         if (run_result.next_for(*given)["action"], run_result.next_for(*given)["step"]) != (action, step)]
check("what is safe next follows one rule for every ending and every interrupted run", wrong == [], wrong)
seen = {"run": "r", "runState": "running", "stopKind": None, "openStep": {"id": "approve", "attempt": None}}
check("a run whose saved state is not on this machine is read from its status: a question still needs a person, "
      "and a killed launch says starting again carries on whatever run DevStride holds",
      run_result.next_for("waiting", "open", dict(seen, runState="stopped", stopKind="needs-person"), True)["action"] == "needs-person"
      and "DevStride holds" in run_result.next_for(None, None, {})["reason"]
      and "No run was opened" in run_result.next_for("failed", "start", {})["reason"])
check("a run DevStride holds for a person (an approval, a step done by hand) needs that person, and says so",
      "answer an approval or do a step by hand" in run_result.next_for("waiting", None, {"run": "r", "runState": "waiting"})["reason"])
check("a session that could not be carried on starts a new one",
      run_result.next_for("failed", "start", {}, launched=False, resume_failed=True)["action"] == "resume")
old = run_result.path(new_sid())
open(old, "w").write("{}")
os.utime(old, (time.time() - 15 * 86400,) * 2)
run_result.tidy()
check("results older than 14 days are removed; newer ones stay", not os.path.exists(old) and run_result.read(killed), old)

print("run-result: %s" % ("FAIL" if FAIL else "ok"))
sys.exit(1 if FAIL else 0)
PY
