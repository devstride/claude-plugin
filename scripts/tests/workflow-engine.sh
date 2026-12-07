#!/bin/bash
# Tests for runs DevStride hands out (skills/run-workflow/scripts/workflow_engine.py), against a
# stub DevStride on this machine only (DEVSTRIDE_PLUGIN_TEST_URL): a start the organization has not
# switched keeps the runner's own path; a switched one walks Build with one call per step, the
# machine working out what DevStride asks (a proof's binding to the checkout); a DevStride that
# cannot be reached answers devstride-unreachable with the step's answer kept, and the next command
# sends it first; an answer refused because another machine picked the run up is said so; and a run
# is resumed by its id on a machine that holds nothing for it. Everything happens in a throwaway
# directory with its own home, cache and git repository.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
export HOME="$WORK/home" XDG_CONFIG_HOME="$WORK/home/.config"; mkdir -p "$HOME"
unset CLAUDE_CONFIG_DIR DEVSTRIDE_API_KEY DEVSTRIDE_API_SECRET DEVSTRIDE_ORG_ID DEVSTRIDE_ORG_SLUG DEVSTRIDE_BASE_URL
export PYTHONDONTWRITEBYTECODE=1
unset CLAUDE_CODE_SESSION_ID CODEX_THREAD_ID GIT_DIR GIT_WORK_TREE XDG_CACHE_HOME
export GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_CONFIG_NOSYSTEM=1
printf '[user]\n\tname = Test\n\temail = test@example.com\n[init]\n\tdefaultBranch = main\n' > "$GIT_CONFIG_GLOBAL"

python3 - "$ROOT" "$WORK" <<'PY'
import http.server, json, os, subprocess, sys, threading
ROOT, WORK = sys.argv[1], sys.argv[2]
RUNNER = os.path.join(ROOT, "skills/run-workflow/scripts/workflow.py")
BUILD = json.load(open(os.path.join(ROOT, "workflows/build.json"), encoding="utf-8"))
OUTPUTS = json.load(open(os.path.join(ROOT, "skills/run-workflow/scripts/workflow-fixtures.json"), encoding="utf-8"))["outputs"]
failed, count = [0], [0]


def check(label, good, detail=""):
    count[0] += 1
    print(("  ok   " if good else "  FAIL ") + label + ("" if good else " -> %r" % (detail,)))
    if not good:
        failed[0] = 1


STEPS = [(step["id"], step["contract"]) for phase in BUILD["phases"] for step in phase["steps"]]


class Engine:
    """A DevStride that hands out Build one step at a time, by whatever the test sets."""
    engine, down, calls, stale, ask_binding, open_run = "devstride", False, [], False, True, None
    catalog_wanted, ask_no_change, refuse_catalog = False, False, False
    position, token, runs = 0, "tok-1", 0

    @classmethod
    def action(cls):
        step_id, contract = STEPS[cls.position]
        return {"action": "run", "runId": "f" * 32, "step": {"id": step_id, "name": step_id, "phase": "Build",
                "contract": contract, "attempt": 1}, "skill": {"source": "builtin", "ref": step_id},
                "payload": {}, "argument": "", "heartbeat": {"phase": None, "stage": None, "shipIntent": None},
                "agent": "routine"}

    @classmethod
    def answer(cls, action):
        return {"outcome": "ok", "runId": "f" * 32, "engine": "devstride", "action": action,
                "hold": {"token": cls.token, "stepId": action.get("step", {}).get("id"), "attempt": 1,
                         "expiresAt": "2099-01-01T00:00:00Z", "heartbeatSeconds": 60}}

    @classmethod
    def call(cls, tool, arguments):
        cls.calls.append((tool, arguments))
        if tool == "start_workflow_run":
            if cls.engine == "plugin":
                return {"outcome": "ok", "runId": None, "engine": "plugin", "action": None, "hold": None}
            if cls.catalog_wanted:
                return {"outcome": "CATALOG_REQUIRED", "message": "Upload this plugin's step-contract catalog first",
                        "runId": None, "engine": "devstride", "action": None, "hold": None}
            if cls.open_run:
                return {"outcome": "RUN_OPEN", "message": "An open run of this workflow is already under way: resume it",
                        "openRunId": cls.open_run, "runId": None, "engine": "devstride", "action": None, "hold": None}
            cls.position = 0
            return cls.answer(cls.action())
        if tool == "complete_workflow_step":
            if cls.stale or arguments.get("holdToken") != cls.token:
                return {"outcome": "STALE_HOLD", "message": "another session picked the run up", "runId": "f" * 32,
                        "engine": "devstride", "action": None, "hold": None}
            if cls.ask_binding and not (arguments.get("facts") or {}).get("bindings"):
                return {"outcome": "FACTS_WANTED", "runId": "f" * 32, "engine": "devstride", "action": None, "hold": None,
                        "wanted": [{"fact": "observed.bindings.%s" % arguments["stepId"], "stepId": arguments["stepId"],
                                    "binding": "tree", "proof": {"tree": "0" * 40}}]}
            if cls.ask_no_change and not (arguments.get("facts") or {}).get("noChange"):
                return {"outcome": "FACTS_WANTED", "runId": "f" * 32, "engine": "devstride", "action": None, "hold": None,
                        "wanted": [{"fact": "observed.noChange.%s" % arguments["stepId"], "stepId": arguments["stepId"],
                                    "base": "main"}]}
            cls.position += 1
            return cls.answer(cls.action())
        if tool == "put_step_contract_catalog":
            if cls.refuse_catalog:
                raise ValueError("the catalog is not one this DevStride takes")
            cls.catalog_wanted = False
            return {"outcome": "ok"}
        if tool == "next_workflow_step":
            return cls.answer(cls.action())
        if tool == "resume_workflow_run":
            if arguments.get("close") is True:
                cls.open_run = None
                return {"outcome": "ok", "runId": arguments.get("runId"), "engine": "devstride",
                        "action": {"action": "finished", "runId": arguments.get("runId")}, "hold": None}
            return cls.answer(cls.action())
        raise KeyError(tool)


class Local(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)))
        if Engine.down:
            self.send_response(503)
            self.end_headers()
            return
        try:
            text, failed_call = json.dumps({"data": Engine.call(body["params"]["name"], body["params"]["arguments"])}), False
        except KeyError as error:
            text, failed_call = "Unknown tool: %s" % error, True
        except ValueError as error:
            text, failed_call = str(error), True
        data = json.dumps({"jsonrpc": "2.0", "id": 1, "result": {"content": [{"type": "text", "text": text}], "isError": failed_call}}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Local)
server.daemon_threads = True
threading.Thread(target=server.serve_forever, daemon=True).start()
KEY = {"DEVSTRIDE_PLUGIN_TEST_URL": "http://127.0.0.1:%d" % server.server_address[1], "DEVSTRIDE_API_KEY": "test-key",
       "DEVSTRIDE_API_SECRET": "test-secret", "DEVSTRIDE_ORG_ID": "test-org", "DEVSTRIDE_MACHINE_NAME": "test-machine",
       "DEVSTRIDE_PLUGIN_TEST_BACKOFF": "0.05,0.05"}

repo = os.path.join(WORK, "repo")
os.makedirs(repo)
subprocess.run(["git", "init", "-q", repo], check=True)
with open(os.path.join(repo, "a.txt"), "w") as out:
    out.write("a\n")
subprocess.run(["git", "-C", repo, "add", "."], check=True)
subprocess.run(["git", "-C", repo, "commit", "-qm", "a"], check=True)
CONTEXT = {"item": "I123", "goal": "g", "profile": {"name": "standard", "source": "default"}, "workingBase": "main",
           "oneOff": True, "route": "develop-pr", "releaseUnit": None, "reviewMoment": "pr-boundary", "branchSlug": "x",
           "mode": "named", "cwd": repo}


def cli(command, request, cache, session="s1", env=None):
    environment = dict((k, v) for k, v in os.environ.items() if k not in ("CLAUDE_CODE_SESSION_ID", "CODEX_THREAD_ID"))
    environment.update(env if env is not None else KEY)
    environment["XDG_CACHE_HOME"] = cache
    done = subprocess.run([sys.executable, "-B", RUNNER, command], input=json.dumps(dict(request, session=session)),
                          capture_output=True, text=True, env=environment, cwd=repo, timeout=120)
    return done.returncode, (json.loads(done.stdout) if done.returncode == 0 else None), done.stderr


def engine_files(cache):
    folder = os.path.join(cache, "devstride-plugin", "workflows")
    return sorted(name for name in os.listdir(folder) if name.startswith(".engine.")) if os.path.isdir(folder) else []


# A start the organization has not switched: the runner's own path, as before.
cache = os.path.join(WORK, "cache-plugin")
Engine.engine = "plugin"
rc, answer, err = cli("start", {"definition": BUILD, "context": CONTEXT}, cache)
check("a start the organization has not switched is decided on the machine, as before",
      rc == 0 and answer["action"] == "run" and "engine" not in answer and engine_files(cache) == []
      and Engine.calls[0][0] == "start_workflow_run", (rc, err, answer))

# Switched: DevStride hands out Build, one call per step.
cache = os.path.join(WORK, "cache-engine")
Engine.engine, Engine.calls = "devstride", []
rc, answer, err = cli("start", {"definition": BUILD, "context": CONTEXT}, cache)
check("a switched start is DevStride's: the first step, the hold kept on the machine and never the position",
      rc == 0 and answer["engine"] == "devstride" and answer["step"]["id"] == "claim" and len(engine_files(cache)) == 1, (rc, err, answer))
started = [args for tool, args in Engine.calls if tool == "start_workflow_run"][-1]
check("the start sends the workflow, the item, the context without the checkout's path, HEAD and the config's state",
      started["workflowId"] == "build" and started["itemNumber"] == "I123" and "cwd" not in started["context"]
      and len(started["facts"]["head"]) == 40 and started["facts"]["config"]["state"] in ("read", "unreadable"), started)
check("a Build start says this repository takes no plan slots (no devstride claims provider)",
      started["context"].get("planSlots") is False, started["context"])
calls = 0
for step_id, contract in STEPS[:3]:
    before = len([c for c in Engine.calls if c[0] == "complete_workflow_step"])
    rc, answer, err = cli("done", {"item": "I123", "stepId": step_id, "attempt": 1, "output": OUTPUTS[contract].replace("{head}", "a" * 40)}, cache)
    sent = [c for c in Engine.calls if c[0] == "complete_workflow_step"][before:]
    check("step %s: answered with one call, and one more only to send the binding DevStride asked for" % step_id,
          rc == 0 and len(sent) == 2 and sent[1][1]["facts"]["bindings"] == {step_id: "stale"}
          and sent[0][1]["answer"]["verdictLine"].startswith(contract and OUTPUTS[contract].split(":")[0])
          and len(sent[0][1]["answer"]["outputHash"]) == 64, (rc, err, [s[1].get("facts") for s in sent]))
check("the answers keep the runner's own shapes", answer and answer["action"] == "run" and answer["step"]["id"] == STEPS[3][0], answer)

# DevStride cannot be reached: the run waits, the answer is kept, and goes first next time.
Engine.down = True
rc, waiting, err = cli("done", {"item": "I123", "stepId": STEPS[3][0], "attempt": 1, "output": OUTPUTS[STEPS[3][1]].replace("{head}", "a" * 40)}, cache)
state = json.load(open(os.path.join(cache, "devstride-plugin", "workflows", engine_files(cache)[0])))
check("unreachable: the answer is devstride-unreachable, the step's answer kept, nothing lost",
      rc == 0 and waiting["action"] == "devstride-unreachable" and waiting["stepId"] == STEPS[3][0]
      and state["pending"]["stepId"] == STEPS[3][0] and "say" in waiting, (rc, err, waiting))
Engine.down = False
before = len(Engine.calls)
rc, resumed, err = cli("next", {"item": "I123"}, cache)
check("the next command sends the kept answer first, and carries on from DevStride's answer",
      rc == 0 and Engine.calls[before][0] == "complete_workflow_step" and resumed["step"]["id"] == STEPS[4][0]
      and json.load(open(os.path.join(cache, "devstride-plugin", "workflows", engine_files(cache)[0])))["pending"] is None, (rc, err, resumed))

# Another machine picked the run up: this machine's answer is refused, and it says so.
Engine.stale = True
rc, refused, err = cli("done", {"item": "I123", "stepId": STEPS[4][0], "attempt": 1, "output": OUTPUTS[STEPS[4][1]].replace("{head}", "a" * 40)}, cache)
check("an answer from a machine that no longer holds the run is refused with one line",
      rc == 2 and "stale-hold" in err and "another session" in err, (rc, err))
Engine.stale = False

# Picked up on a machine that holds nothing for the run: resume by its id.
other = os.path.join(WORK, "cache-other")
Engine.token = "tok-2"
rc, picked, err = cli("resume", {"item": "I123", "workflow": "build", "runId": "f" * 32}, other, session="s2")
asked = [args for tool, args in Engine.calls if tool == "resume_workflow_run"][-1]
check("a run is resumed by its id on a machine that holds nothing for it, and kept there from then on",
      rc == 0 and picked["engine"] == "devstride" and asked["runId"] == "f" * 32 and asked["sessionId"] == "s2"
      and len(engine_files(other)) == 1, (rc, err, picked))

# This session's open Build on the item is never resumed by another workflow's entry.
Engine.calls = []
rc, refused, err = cli("resume", {"item": "I123", "workflow": "plan"}, cache)
check("a Plan resume on an item whose open run here is a Build is refused other-workflow, asking DevStride nothing",
      rc == 2 and "other-workflow" in err and Engine.calls == [], (rc, err, Engine.calls))

# A re-route starts again with replace: the run DevStride holds is closed there, and a new one starts there.
again = os.path.join(WORK, "cache-replace")
Engine.calls, Engine.open_run = [], None
rc, answer, err = cli("start", {"definition": BUILD, "context": CONTEXT}, again)
Engine.open_run, Engine.calls = "f" * 32, []
rc, refused, err = cli("start", {"definition": BUILD, "context": CONTEXT}, again)
check("a second start without replace is refused run-open, asking DevStride nothing",
      rc == 2 and "run-open" in err and Engine.calls == [], (rc, err, Engine.calls))
rc, answer, err = cli("start", {"definition": BUILD, "context": CONTEXT, "replace": True}, again)
tools = [tool for tool, _ in Engine.calls]
closed = [args for tool, args in Engine.calls if tool == "resume_workflow_run"]
check("start with replace closes the open run on DevStride and starts the new one there, never on the machine",
      rc == 0 and answer["engine"] == "devstride" and answer["step"]["id"] == "claim"
      and tools == ["start_workflow_run", "resume_workflow_run", "start_workflow_run"]
      and closed[0]["runId"] == "f" * 32 and closed[0]["close"] is True and len(engine_files(again)) == 1,
      (rc, err, tools, answer))

# With the history switched off, nothing is asked.
off = os.path.join(WORK, "cache-off")
Engine.calls = []
rc, answer, err = cli("start", {"definition": BUILD, "context": CONTEXT}, off, env=dict(KEY, DEVSTRIDE_WORKFLOWS="0"))
check("with the history switched off, DevStride is not asked", rc == 0 and Engine.calls == [] and "engine" not in answer, (rc, err, Engine.calls))

# A repository whose claims go through DevStride takes plan slots, and says so.
os.makedirs(os.path.join(repo, ".claude"), exist_ok=True)
with open(os.path.join(repo, ".claude", "ds-config.json"), "w") as out:
    json.dump({"claims": {"provider": "devstride"}}, out)
Engine.calls, Engine.open_run = [], None
rc, answer, err = cli("start", {"definition": BUILD, "context": CONTEXT}, os.path.join(WORK, "cache-slots"))
sent = [args for tool, args in Engine.calls if tool == "start_workflow_run"]
check("a Build start in a repository with the devstride claims provider says it takes plan slots",
      rc == 0 and sent and sent[0]["context"].get("planSlots") is True, (rc, err, sent and sent[0]["context"]))

# DevStride does not hold this plugin's step contracts yet: they are sent once, then the start again.
Engine.calls, Engine.open_run, Engine.catalog_wanted = [], None, True
rc, answer, err = cli("start", {"definition": BUILD, "context": CONTEXT}, os.path.join(WORK, "cache-catalog"))
tools = [tool for tool, _ in Engine.calls]
uploaded = [args for tool, args in Engine.calls if tool == "put_step_contract_catalog"]
check("a start refused for this plugin's step contracts sends them once, then starts again",
      rc == 0 and answer["engine"] == "devstride" and answer["step"]["id"] == "claim"
      and tools == ["start_workflow_run", "put_step_contract_catalog", "start_workflow_run"]
      and isinstance(uploaded[0].get("catalog"), dict) and uploaded[0]["catalog"].get("contracts"), (rc, err, tools))

# A refused upload of the step contracts is said; the start is never decided on the machine instead.
Engine.calls, Engine.catalog_wanted, Engine.refuse_catalog = [], True, True
rc, answer, err = cli("start", {"definition": BUILD, "context": CONTEXT}, os.path.join(WORK, "cache-catalog-refused"))
check("a refused upload of the step contracts stops the start with its line, never the machine's own run",
      rc == 2 and "devstride-error" in err and engine_files(os.path.join(WORK, "cache-catalog-refused")) == []
      and [tool for tool, _ in Engine.calls] == ["start_workflow_run", "put_step_contract_catalog"], (rc, err, Engine.calls))
Engine.catalog_wanted, Engine.refuse_catalog = False, False

# A no-change verdict: DevStride asks whether the branch holds a change since its working base.
cache = os.path.join(WORK, "cache-nochange")
Engine.calls, Engine.ask_binding, Engine.ask_no_change = [], False, True
rc, answer, err = cli("start", {"definition": BUILD, "context": CONTEXT}, cache)
rc, answer, err = cli("done", {"item": "I123", "stepId": "claim", "attempt": 1, "output": OUTPUTS["claim@1"].replace("{head}", "a" * 40)}, cache)
sent = [args for tool, args in Engine.calls if tool == "complete_workflow_step"]
check("asked whether the branch holds a change since its working base, the machine reads it with git and answers",
      rc == 0 and len(sent) == 2 and "noChange" not in sent[0]["facts"] and sent[1]["facts"].get("noChange") == {"claim": "none"}
      and answer["step"]["id"] == STEPS[1][0], (rc, err, [s.get("facts") for s in sent]))
Engine.ask_binding, Engine.ask_no_change = True, False

server.shutdown()
print("  ok   (all %d cases passed)" % count[0] if not failed[0] else "  FAIL (%d cases)" % count[0])
sys.exit(failed[0])
PY
