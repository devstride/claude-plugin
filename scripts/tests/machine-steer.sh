#!/bin/bash
# scripts/tests/machine-steer.sh — a person interrupts a run a machine's supervisor started, or sends it
# a message: the interrupt-session and send-message handlers (skills/machine/scripts/commands.py), the
# supervisor's control line to its child (runs.py), and the launcher's own controls on its input
# (skills/run-workflow/scripts/unattended.py --control-stdin): the interrupt, the hold that follows it,
# the message, and the answers each gives. Against a stand-in launcher, a fake `claude` and a fake
# DevStride. A throwaway HOME, config and cache: a maintainer's real files are never read.
#
#   bash scripts/tests/machine-steer.sh
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"
cleanup() {
  [ -f "$WORK/pids" ] && while read -r p; do kill "$p" 2>/dev/null; done < "$WORK/pids"
  pkill -f "$WORK" 2>/dev/null; rm -rf "$WORK"
}
trap cleanup EXIT
export HOME="$WORK/home" XDG_CACHE_HOME="$WORK/cache" XDG_CONFIG_HOME="$WORK/config" CLAUDE_CONFIG_DIR="$WORK/claude"
export APPDATA="$XDG_CONFIG_HOME" PYTHONDONTWRITEBYTECODE=1
export GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME" "$CLAUDE_CONFIG_DIR" "$WORK/bin" "$WORK/ds"
printf '[user]\n\tname = t\n\temail = t@t\n' > "$GIT_CONFIG_GLOBAL"
unset DEVSTRIDE_API_KEY DEVSTRIDE_API_SECRET DEVSTRIDE_ORG_ID DEVSTRIDE_ORG_SLUG DEVSTRIDE_BASE_URL DEVSTRIDE_PRESENCE \
      ANTHROPIC_API_KEY DEVSTRIDE_SESSION CLAUDE_PID DEVSTRIDE_WORKFLOWS DEVSTRIDE_UNATTENDED CLAUDE_PLUGIN_ROOT CLAUDECODE \
      CLAUDE_CODE_SESSION_ID DEVSTRIDE_COMMAND_ID DEVSTRIDE_SUPERVISED_ORG_ID DEVSTRIDE_UNATTENDED_HOLD_SECONDS
FAKE_DS_KEY=test-key FAKE_DS_SECRET=test-secret FAKE_DS_ORG=org-1 python3 "$ROOT/scripts/tests/fixtures/clearance/fake-devstride.py" "$WORK/ds" >/dev/null 2>&1 &
echo "$!" >> "$WORK/pids"; disown
n=0; until [ -s "$WORK/ds/port" ] || [ $n -gt 100 ]; do sleep 0.05; n=$((n + 1)); done
printf '#!/bin/sh\nexec python3 "%s" "$@"\n' "$ROOT/scripts/tests/fixtures/fake-claude.py" > "$WORK/bin/claude"
chmod +x "$WORK/bin/claude"

python3 - "$ROOT" "$WORK" <<'PY'
import importlib.util, io, json, os, subprocess, sys, threading, time, uuid
from contextlib import redirect_stdout

ROOT, WORK = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(ROOT, "skills/machine/scripts"))
sys.path.insert(0, os.path.join(ROOT, "skills/build-item/scripts"))
sys.path.insert(0, os.path.join(ROOT, "skills/run-workflow/scripts"))
import commands  # noqa: E402
import run_places  # noqa: E402
import runs  # noqa: E402

FAKE = os.path.join(ROOT, "scripts/tests/fixtures/runs/fake-launcher.py")
LAUNCHER = os.path.join(ROOT, "skills/run-workflow/scripts/unattended.py")
LAUNCHES = os.path.join(WORK, "launches.log")
URL = "http://127.0.0.1:%s" % open(os.path.join(WORK, "ds", "port")).read().strip()
TEXT = "Rebase on the epic first, then carry on with the tests."
FAIL = []
made = [0]


def check(label, good, detail=""):
    print(("ok   " if good else "FAIL ") + label + ("" if good else " -> %s" % (detail,)))
    if not good:
        FAIL.append(label)


def repo(remote="https://github.com/acme/widgets.git"):
    made[0] += 1
    path = os.path.realpath(os.path.join(WORK, "repo-%d" % made[0]))
    os.makedirs(path)
    subprocess.run(["git", "init", "-q", path], check=True)
    if remote:
        subprocess.run(["git", "-C", path, "remote", "add", "origin", remote], check=True)
    return path


# --- the supervisor: its handlers and the control line to its child ------------------------------
for _ in range(4):
    run_places.allow(repo())
said = []
ENV = dict(os.environ, DEVSTRIDE_API_KEY="k", DEVSTRIDE_API_SECRET="s", DEVSTRIDE_ORG_ID="org-1",
           FAKE_LAUNCHER_LOG=LAUNCHES)
supervisor = runs.Runs(dict(ENV), lambda org, method, path, body: {}, said.append, launcher=FAKE)
ENROLLED = {"organizationId": "org-1", "ownerHasOtherOrganizations": False}
number = [0]


def start(item, mode="steer", **env):
    number[0] += 1
    supervisor.environ = dict(ENV, FAKE_LAUNCHER_MODE=mode, **env)
    command = {"id": "start-%d" % number[0], "organizationId": "org-1", "machineId": "machine-1", "type": "start-run"}
    answer = supervisor.start(command, {"itemNumber": item, "repository": "github.com/acme/widgets"}, ENROLLED)
    assert answer == ("deferred", None), answer
    with supervisor.lock:
        return [sid for sid, child in supervisor.children.items() if child.command == command["id"]][0]


def context(ident, runs_=supervisor, org="org-1"):
    return {"runs": runs_, "command": {"id": ident, "organizationId": org}}


now = start("I7")
check("both commands have a handler", {"interrupt-session", "send-message"} <= set(commands.HANDLERS))
check("interrupt-session for a supervised child: done interrupted",
      commands.interrupt_session({"sessionId": now}, ENV, context("k1")) == ("done", "interrupted"))
check("send-message the session takes now: done delivered",
      commands.send_message({"sessionId": now, "text": TEXT}, ENV, context("k2")) == ("done", "delivered"))
queued = start("I8", FAKE_LAUNCHER_WHEN="end-of-turn")
check("send-message the session takes when its turn ends: done queued",
      commands.send_message({"sessionId": queued, "text": TEXT}, ENV, context("k3")) == ("done", "queued"))
refusing = start("I9", FAKE_LAUNCHER_REFUSE="not-supported")
check("a launcher that refuses the control: failed not-supported",
      commands.interrupt_session({"sessionId": refusing}, ENV, context("k4")) == ("failed", "not-supported"))
runs.CONTROL_WAIT = 1
silent = start("I10", mode="hang")
check("a launcher that never answers (one from before these controls): failed not-supported",
      commands.send_message({"sessionId": silent, "text": TEXT}, ENV, context("k5")) == ("failed", "not-supported"))
stranger = str(uuid.uuid4())
check("a session that is not one of the supervisor's children: failed not-running",
      commands.interrupt_session({"sessionId": stranger}, ENV, context("k6")) == ("failed", "not-running")
      and commands.send_message({"sessionId": stranger, "text": TEXT}, ENV, context("k7")) == ("failed", "not-running"))
check("with no runs to hand (run --once): failed not-running",
      commands.interrupt_session({"sessionId": now}, ENV, {"command": {"id": "k8"}}) == ("failed", "not-running"))
check("an empty message is never handed on",
      commands.send_message({"sessionId": now, "text": "  "}, ENV, context("k9")) == ("failed", "not-supported"))
controls = [json.loads(line) for line in open(LAUNCHES) if '"control"' in line]
check("each child heard the control it was sent, the message whole",
      {"control": "interrupt", "length": 0} in controls and {"control": "message", "length": len(TEXT)} in controls, controls)
logs = "".join(open(os.path.join(runs.folder(supervisor.environ), name)).read()
               for name in os.listdir(runs.folder(supervisor.environ)) if name.endswith(".log"))
check("the message is in no log, record or line of the supervisor's",
      TEXT not in logs and TEXT not in "".join(said)
      and all(TEXT not in open(os.path.join(runs.folder(supervisor.environ), name)).read()
              for name in os.listdir(runs.folder(supervisor.environ)) if name.endswith(".json")), said)
with supervisor.lock:
    for child in supervisor.children.values():
        child.process.kill()

# --- the launcher's own controls ----------------------------------------------------------------
def launcher_env(document, **change):
    path = os.path.join(WORK, "script-%d.json" % len(os.listdir(WORK)))
    json.dump(document, open(path, "w"))
    base = dict(os.environ, PATH=os.path.join(WORK, "bin") + os.pathsep + os.environ["PATH"],
                DEVSTRIDE_API_KEY="test-key", DEVSTRIDE_API_SECRET="test-secret", DEVSTRIDE_ORG_ID="org-1",
                DEVSTRIDE_PLUGIN_TEST_URL=URL, FAKE_CLAUDE_SCRIPT=path,
                FAKE_CLAUDE_MESSAGES=os.path.join(WORK, "messages.log"))
    base.update(change)
    return base


class Launch:
    def __init__(self, turns, route=False, **change):
        cwd = repo(remote=None)
        self.sid = str(uuid.uuid4())
        self.lines, self.raw = [], []
        self.process = subprocess.Popen(
            [sys.executable, "-B", LAUNCHER, "run", "--workflow", "build", "--item", "I123", "--cwd", cwd,
             "--session-id", self.sid, "--control-stdin"] + (["--route-prompts"] if route else []), cwd=cwd,
            env=launcher_env({"turns": turns}, **change),
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        threading.Thread(target=self.read, daemon=True).start()

    def read(self):
        for line in self.process.stdout:
            self.raw.append(line)
            try:
                self.lines.append(json.loads(line))
            except ValueError:
                pass

    def send(self, control):
        self.process.stdin.write(json.dumps(control) + "\n")
        self.process.stdin.flush()

    def steer(self, control, timeout=10):
        """Send an interrupt or a message to the session the launcher has just announced. It announces
        `started` a moment before it holds the session it steers, so a control sent in that moment is
        refused not-running; a slow machine (a two-core CI runner) can lose that race. Send it again
        then, while the session lives; any other answer stands."""
        ident = control["id"]

        def not_running():
            return sum(1 for line in self.lines if line.get("event") == "control-refused"
                       and line.get("id") == ident and line.get("reason") == "not-running")
        deadline = time.time() + timeout
        while time.time() < deadline:
            before = not_running()
            self.send(control)
            while time.time() < deadline:
                if any(line.get("id") == ident and not (line.get("event") == "control-refused"
                       and line.get("reason") == "not-running") for line in self.lines):
                    return
                if not_running() > before:
                    break
                time.sleep(0.05)
            if self.process.poll() is not None:
                return
            time.sleep(0.1)

    def wait_for(self, event, ident=None, timeout=30):
        deadline = time.time() + timeout
        while time.time() < deadline:
            found = [line for line in self.lines if line.get("event") == event
                     and (ident is None or ident in (line.get("id"), line.get("requestId")))]
            if found:
                return found[-1]
            time.sleep(0.05)
        return None

    def end(self, timeout=60):
        try:
            self.process.wait(timeout)
        except subprocess.TimeoutExpired:
            self.process.kill()
        time.sleep(0.2)
        return self.wait_for("ended", timeout=1)


# Interrupted, held, then a message: the run carries on to its end.
launch = Launch([[{"start": True}, {"until-interrupt": True}], [{"finish": True}, {"result": {}}]])
started = launch.wait_for("started")
check("the launcher started its session", started is not None, launch.raw)
launch.steer({"control": "interrupt", "id": "c1"})
check("an interrupt is answered interrupted, naming its id", launch.wait_for("interrupted", "c1") is not None, launch.raw)
time.sleep(1.5)
check("the interrupted turn ended on an error, and the session is held open for its person",
      launch.process.poll() is None and launch.wait_for("ended", timeout=0.1) is None, launch.raw)
launch.send({"control": "message", "id": "c2", "text": "  %s  " % TEXT})
delivered = launch.wait_for("message-delivered", "c2")
check("a message to the waiting session is delivered now", delivered is not None and delivered.get("when") == "now",
      launch.raw)
ended = launch.end()
check("the run then carries on to its end", ended is not None and ended.get("outcome") == "finished", launch.raw)
messages = [json.loads(line) for line in open(os.path.join(WORK, "messages.log"))]
check("the session got the message as its person wrote it, trimmed", messages[-1] == TEXT, messages)
check("the message text is never on the launcher's output", TEXT not in "".join(launch.raw), launch.raw)

# Interrupted, and no message follows: the session ends after the hold.
launch = Launch([[{"start": True}, {"until-interrupt": True}]], DEVSTRIDE_UNATTENDED_HOLD_SECONDS="2")
launch.wait_for("started")
launch.steer({"control": "interrupt", "id": "c3"})
check("an interrupt is answered", launch.wait_for("interrupted", "c3") is not None, launch.raw)
begun = time.time()
ended = launch.end()
check("with no message the held session ends once the hold is over, and says why",
      ended is not None and ended.get("reason") == "Interrupted from DevStride, and no message followed"
      and time.time() - begun < 20, launch.raw)
folder = os.path.join(WORK, "cache", "devstride-plugin", "workflows")
boxes = [os.path.join(folder, name) for name in os.listdir(folder) if name.endswith(".outbox.json")] if os.path.isdir(folder) else []
events = json.load(open(max(boxes, key=os.path.getmtime)))["events"] if boxes else []
handed = [event for event in events if event["type"] == "step-answered"
          and event["payload"].get("command", {}).get("name") == "hand-back"]
check("the hold running out hands the step back without asking the person a question",
      bool(handed) and handed[-1]["payload"].get("question") is None, handed[-1:] or "no hand-back")

# A message during a turn: taken when the turn ends; a bad one is refused.
launch = Launch([[{"start": True}, {"sleep": 3}, {"finish": True}, {"result": {}}]])
launch.wait_for("started")
launch.steer({"control": "message", "id": "c4", "text": "ring \u0007 the bell"})
refused = launch.wait_for("control-refused", "c4")
check("a message holding a control character is refused, never sent",
      refused is not None and refused.get("reason") == "bad-message", launch.raw)
launch.steer({"control": "message", "id": "c5", "text": TEXT})
queued = launch.wait_for("message-delivered", "c5")
check("a message during a turn is taken at the end of that turn", queued is not None and queued.get("when") == "end-of-turn",
      launch.raw)
launch.send({"control": "something-else", "id": "c6"})
ended = launch.end()
check("an unknown control is ignored, and the run ends as it would have", ended is not None and ended.get("outcome") == "finished"
      and not launch.wait_for("control-refused", "c6", timeout=0.1), launch.raw)

# A message sent during a turn that then ends with its step still open is not lost: when the session
# takes it as its next turn, that turn is watched like any other before the step is handed back. (Its
# next turn here is slower than the launcher's 5-second look for background work, so a launcher that
# ends the session at the first turn's end ends it before the message is acted on.)
launch = Launch([[{"start": True}, {"sleep": 3}, {"text": "Still reading the spec."}, {"result": {}}],
                 [{"sleep": 7}, {"finish": True}, {"result": {}}]])
launch.wait_for("started")
launch.steer({"control": "message", "id": "c7", "text": "Use the v2 format."})
queued = launch.wait_for("message-delivered", "c7")
ended = launch.end()
messages = [json.loads(line) for line in open(os.path.join(WORK, "messages.log"))]
check("a message sent mid-turn, whose turn then ends with the step open, is taken as the next turn: the run finishes",
      queued is not None and queued.get("when") == "end-of-turn" and ended is not None
      and ended.get("outcome") == "finished" and messages[-1] == "Use the v2 format.", launch.raw)
launch = Launch([[{"start": True}, {"sleep": 3}, {"text": "Still reading the spec."}, {"result": {}}]])
launch.wait_for("started")
launch.steer({"control": "message", "id": "c8", "text": "Use the v2 format."})
ended = launch.end()
check("... and when that next turn also ends with the step open, the step is handed back as before",
      ended is not None and ended.get("outcome") == "waiting", launch.raw)
# Only the start of a turn ends that wait: notices the session prints between turns (a rate limit) do not
# stretch it, so a message the session never takes leaves the step handed back about 10 seconds on.
NOTICE = {"raw": json.dumps({"type": "rate_limit_event", "rate_limit_info": {"status": "allowed"}})}
launch = Launch([[{"start": True}, {"sleep": 3}, {"text": "Still reading the spec."}, {"result": {}}]
                 + [{"sleep": 3}, NOTICE] * 8])
launch.wait_for("started")
launch.steer({"control": "message", "id": "c9", "text": "Use the v2 format."})
begun = time.time()
ended = launch.end(timeout=40)
check("... and notices between turns do not stretch the wait: the step is handed back within about 10 seconds",
      ended is not None and ended.get("outcome") == "waiting" and time.time() - begun < 25, (time.time() - begun, launch.raw[-2:]))

# Only a success answers an interrupt: an error answer is refused, holds nothing, and the run goes on.
# The fake's error ("No turn to interrupt") is made up, not seen from Claude Code: 2.1.340 was only seen
# to answer success, the idle case below included. Both are covered.
launch = Launch([[{"start": True}, {"until-interrupt": True, "answer": "error"}, {"sleep": 1}, {"finish": True},
                  {"result": {}}]])
launch.wait_for("started")
launch.steer({"control": "interrupt", "id": "c10"})
refused = launch.wait_for("control-refused", "c10")
check("an interrupt Claude Code answers with an error is refused with its reason, never interrupted",
      refused is not None and refused.get("reason") == "No turn to interrupt"
      and launch.wait_for("interrupted", "c10", timeout=0.1) is None, launch.raw)
ended = launch.end()
check("and holds nothing: the turn's own result ends the run as it would have",
      ended is not None and ended.get("outcome") == "finished", launch.raw)

# A turn that ends before its interrupt is answered: the normal rule, and the press is refused.
launch = Launch([[{"start": True}, {"until-interrupt": True, "answer": "none"}]])
launch.wait_for("started")
launch.steer({"control": "interrupt", "id": "c11"})
refused = launch.wait_for("control-refused", "c11")
check("a result with no answer to the interrupt: the press is refused",
      refused is not None and launch.wait_for("interrupted", "c11", timeout=0.1) is None, launch.raw)
begun = time.time()
ended = launch.end()
check("and that result ends the step by the normal rule, never held",
      ended is not None and "error_during_execution" in (ended.get("reason") or "") and time.time() - begun < 20,
      launch.raw)

# A budget limit right after an acknowledged interrupt still ends the step on that limit.
launch = Launch([[{"start": True}, {"until-interrupt": True, "then": {"subtype": "error_max_budget_usd"}}]])
launch.wait_for("started")
launch.steer({"control": "interrupt", "id": "c12"})
begun = time.time()
ended = launch.end()
check("a budget-limit result after an interrupt ends the step on the limit, never held",
      ended is not None and (ended.get("reason") or "").startswith("Reached the spend limit")
      and time.time() - begun < 20, launch.raw)

# Only the interrupted turn's own result is skipped: a later one during the hold takes the normal rule.
launch = Launch([[{"start": True}, {"until-interrupt": True}, {"sleep": 1}, {"text": "a background task finished"},
                  {"result": {}}]])
launch.wait_for("started")
launch.steer({"control": "interrupt", "id": "c13"})
check("the interrupt is answered", launch.wait_for("interrupted", "c13") is not None, launch.raw)
begun = time.time()
ended = launch.end()
check("a second result during the hold ends the step by the normal rule, not the hold",
      ended is not None and (ended.get("reason") or "").startswith("The session ended its turn with this step still open")
      and time.time() - begun < 20, launch.raw)

# An interrupt while the session already waits has no turn to end: it keeps the hold and skips no
# result, so after the person's message that message's own turn ends the step by the normal rule.
# Between turns the fake answers an interrupt with success and no result, as Claude Code 2.1.340 did.
launch = Launch([[{"start": True}, {"until-interrupt": True}], [{"text": "carried on"}, {"result": {}}]])
launch.wait_for("started")
launch.steer({"control": "interrupt", "id": "c14"})
check("the first interrupt is answered", launch.wait_for("interrupted", "c14") is not None, launch.raw)
time.sleep(1)
launch.send({"control": "interrupt", "id": "c15"})
check("an interrupt of the waiting session is answered too", launch.wait_for("interrupted", "c15") is not None,
      launch.raw)
launch.send({"control": "message", "id": "c16", "text": TEXT})
delivered = launch.wait_for("message-delivered", "c16")
check("the message after both is delivered now", delivered is not None and delivered.get("when") == "now", launch.raw)
begun = time.time()
ended = launch.end()
check("the message's own turn ends the step by the normal rule, never skipped",
      ended is not None and (ended.get("reason") or "").startswith("The session ended its turn with this step still open")
      and time.time() - begun < 20, launch.raw)

# An interrupt beside a routed permission request (--route-prompts). An interrupt the session does not
# answer never holds up the person's answer to the request: the answer is applied and the run finishes.
launch = Launch([[{"start": True}, {"ask": "npm run build", "id": "toolu_ask1"}, {"finish": True}, {"result": {}}]],
                route=True)
asked = launch.wait_for("permission-request")
launch.send({"control": "interrupt", "id": "c17"})
launch.send({"control": "permission-answer", "requestId": (asked or {}).get("requestId"), "answer": "approve"})
answered = launch.wait_for("permission-answered", (asked or {}).get("requestId"), timeout=4)
check("a permission answer sent beside an interrupt is applied at once, never after the interrupt's wait",
      answered is not None and launch.wait_for("interrupted", "c17", timeout=0.1) is None, launch.raw)
ended = launch.end()
check("the run then finishes; the interrupt, overtaken, is refused and holds nothing",
      ended is not None and ended.get("outcome") == "finished" and launch.wait_for("control-refused", "c17", timeout=1)
      is not None, launch.raw)

# An interrupt that ends the turn a request waits in: the request is withdrawn, so an answer for it is
# not waiting and it never ends the session later, and the person's message carries the run on.
launch = Launch([[{"start": True}, {"ask": "npm run build", "id": "toolu_ask2", "on-interrupt": "end"}],
                 [{"finish": True}, {"result": {}}]], route=True)
asked = launch.wait_for("permission-request")
ident = (asked or {}).get("requestId")
launch.send({"control": "interrupt", "id": "c18"})
check("the interrupt of a turn waiting on a request is answered interrupted",
      launch.wait_for("interrupted", "c18") is not None, launch.raw)
check("and the request is withdrawn", launch.wait_for("permission-withdrawn", ident, timeout=5) is not None, launch.raw)
launch.send({"control": "permission-answer", "requestId": ident, "answer": "approve"})
check("an answer for the withdrawn request is not waiting",
      launch.wait_for("permission-not-waiting", ident, timeout=5) is not None, launch.raw)
launch.send({"control": "message", "id": "c19", "text": TEXT})
check("the message is delivered now", (launch.wait_for("message-delivered", "c19") or {}).get("when") == "now", launch.raw)
ended = launch.end()
check("the run carries on to its end", ended is not None and ended.get("outcome") == "finished", launch.raw)

# With prompts routed, the hold still ends a session that gets no message.
launch = Launch([[{"start": True}, {"until-interrupt": True}]], route=True, DEVSTRIDE_UNATTENDED_HOLD_SECONDS="2")
launch.wait_for("started")
launch.steer({"control": "interrupt", "id": "c20"})
launch.wait_for("interrupted", "c20")
ended = launch.end()
check("a routed session held with no message ends once the hold is over",
      ended is not None and ended.get("reason") == "Interrupted from DevStride, and no message followed", launch.raw)

# Before a session has started its run, or after it ended: not running.
spec = importlib.util.spec_from_file_location("unattended_under_test", LAUNCHER)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
out = io.StringIO()
with redirect_stdout(out):
    steer = module.Steer()
    steer.interrupt("c7")
    steer.message("c8", "hello")
answers = [json.loads(line) for line in out.getvalue().splitlines()]
check("with no session to steer, both controls are refused not-running",
      [(a["event"], a["id"], a["reason"]) for a in answers] == [("control-refused", "c7", "not-running"),
                                                               ("control-refused", "c8", "not-running")], answers)
os.environ["DEVSTRIDE_UNATTENDED_HOLD_SECONDS"] = "nonsense"
check("a hold that is not a whole number of seconds keeps the ten minutes", module.hold_seconds() == 600)

print("\n%s" % ("all passed" if not FAIL else "%d failed" % len(FAIL)))
sys.exit(1 if FAIL else 0)
PY
