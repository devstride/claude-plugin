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
    then = None  # what DevStride hands out after the next answered step, in place of the next step
    waiting_elsewhere = False  # another person's run on the item waits for an approval
    library = None  # a library step's pinned skill: start and next ask whether it is saved here
    force_run = False  # hand the library step out without asking first
    wrong_branch = False  # refuse the next step: the checkout is off the run's story branch
    story_branch = None  # refuse resume and next unless the facts name this branch

    @classmethod
    def library_answer(cls, arguments):
        """A library step: asked about, then fetch-skill on a miss, run with the pinned skill on a hit."""
        seen = "hit" if cls.force_run else ((arguments.get("facts") or {}).get("library") or {}).get("notes")
        if seen is None:
            return {"outcome": "FACTS_WANTED", "runId": "f" * 32, "engine": "devstride", "action": None, "hold": None,
                    "wanted": [{"fact": "observed.library.notes", "stepId": "notes", "skill": cls.library}]}
        if seen == "miss":
            return dict(cls.answer({"action": "fetch-skill", "runId": "f" * 32, "stepId": "notes", "tool": "get_agent_skill",
                                    "arguments": {"name": cls.library["name"], "version": cls.library["version"]},
                                    "expect": cls.library}), hold={"token": cls.token, "stepId": None, "attempt": None,
                                                                    "expiresAt": "2099-01-01T00:00:00Z", "heartbeatSeconds": 60})
        if seen == "hit":
            return cls.answer({"action": "run", "runId": "f" * 32, "step": {"id": "notes", "name": "Notes", "phase": "Build",
                               "contract": "build@1", "attempt": 1}, "skill": None, "payload": {}, "argument": "",
                               "instructions": {"source": "library", "ref": cls.library["name"],
                                                "version": cls.library["version"], "hash": cls.library["hash"]},
                               "heartbeat": {"phase": None, "stage": None, "shipIntent": None}, "agent": "conversation"})
        return {"outcome": "ok", "runId": "f" * 32, "engine": "devstride", "hold": None,
                "action": {"action": "stopped", "runId": "f" * 32, "kind": "failed", "reason": "step notes failed", "stepId": "notes"}}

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
            if cls.waiting_elsewhere:
                return {"outcome": "ok", "runId": None, "engine": "devstride", "hold": None,
                        "action": {"action": "waiting-for-person", "runId": "e" * 32, "stepId": "approve",
                                   "gateId": "g-2", "since": "2026-01-02T03:00:00.000Z", "who": ["edit-access"],
                                   "itemNumber": "I123"}}
            if cls.library:
                return cls.library_answer(arguments)
            if cls.open_run:
                return {"outcome": "RUN_OPEN", "message": "An open run of this workflow is already under way: resume it",
                        "openRunId": cls.open_run, "runId": None, "engine": "devstride", "action": None, "hold": None}
            cls.position = 0
            return cls.answer(cls.action())
        if tool == "complete_workflow_step":
            if cls.story_branch and (arguments.get("facts") or {}).get("branch") != cls.story_branch:
                return {"outcome": "WRONG_BRANCH", "runId": "f" * 32, "engine": "devstride", "action": None, "hold": None,
                        "message": "this run is carried on only on its story branch %s" % cls.story_branch}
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
            if cls.then is not None:
                then, cls.then = cls.then, None
                if then.get("action") == "waiting-for-person":
                    return {"outcome": "ok", "runId": "f" * 32, "engine": "devstride", "action": then, "hold": None}
                return cls.answer(dict(cls.action(), **then))
            return cls.answer(cls.action())
        if tool == "heartbeat_workflow_step":
            return {"outcome": "ok"}
        if tool == "put_step_contract_catalog":
            if cls.refuse_catalog:
                raise ValueError("the catalog is not one this DevStride takes")
            cls.catalog_wanted = False
            return {"outcome": "ok"}
        if tool in ("next_workflow_step", "resume_workflow_run") and cls.story_branch \
                and (arguments.get("facts") or {}).get("branch") != cls.story_branch:
            return {"outcome": "WRONG_BRANCH", "runId": "f" * 32, "engine": "devstride", "action": None, "hold": None,
                    "message": "this run is carried on only on its story branch %s" % cls.story_branch}
        if tool == "next_workflow_step":
            if cls.wrong_branch:
                return {"outcome": "WRONG_BRANCH", "runId": "f" * 32, "engine": "devstride", "action": None, "hold": None,
                        "message": "this run is carried on only on its story branch u/I123-x, and the checkout is on no branch; "
                                   "check out u/I123-x there, then send the same request again"}
            if cls.library:
                return cls.library_answer(arguments)
            return cls.answer(cls.action())
        if tool == "resume_workflow_run":
            if cls.library:
                return cls.library_answer(arguments)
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
check("the start sends the workflow, the item, the context without the checkout's path, HEAD, the branch and the config's state",
      started["workflowId"] == "build" and started["itemNumber"] == "I123" and "cwd" not in started["context"]
      and len(started["facts"]["head"]) == 40 and started["facts"].get("branch") == "main"
      and started["facts"]["config"]["state"] in ("read", "unreadable"), started)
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

# Off the story branch: a detached checkout says so (branch null), and DevStride's refusal is the
# runner's own wrong-branch stop, so the driver checks the branch out and sends the same request again.
subprocess.run(["git", "-C", repo, "checkout", "-q", "--detach"], check=True)
Engine.wrong_branch, before = True, len(Engine.calls)
rc, refused, err = cli("next", {"item": "I123"}, cache)
sent = [args for tool, args in Engine.calls[before:] if tool == "next_workflow_step"]
check("a detached checkout sends branch null, and DevStride's WRONG_BRANCH refusal is the wrong-branch stop, naming the branch",
      rc == 2 and "workflow: wrong-branch:" in err and "u/I123-x" in err and sent and "branch" in sent[-1]["facts"]
      and sent[-1]["facts"]["branch"] is None, (rc, err, [s.get("facts") for s in sent]))
Engine.wrong_branch = False
subprocess.run(["git", "-C", repo, "checkout", "-q", "main"], check=True)

# The session moves to another checkout and checks the story branch out there: the run goes on from
# the checkout the command runs in, never the one the session used first, and is bound to it.
second = os.path.join(WORK, "second")
subprocess.run(["git", "-C", repo, "worktree", "add", "-q", "-b", "u/I123-x", second], check=True)
Engine.story_branch, before = "u/I123-x", len(Engine.calls)
rc, resumed, err = cli("resume", {"item": "I123", "workflow": "build", "cwd": second}, cache)
rc2, carried, err2 = cli("next", {"item": "I123"}, cache)
sent = [args["facts"].get("branch") for tool, args in Engine.calls[before:] if tool in ("resume_workflow_run", "next_workflow_step")]
bound = json.load(open(os.path.join(cache, "devstride-plugin", "workflows", engine_files(cache)[0])))["cwd"]
check("resumed from another checkout on the story branch, the branch is read there and the run is bound to it",
      rc == 0 and rc2 == 0 and resumed["engine"] == "devstride" and carried["engine"] == "devstride"
      and sent == ["u/I123-x", "u/I123-x"] and bound == os.path.realpath(second), (rc, err, rc2, err2, sent, bound))
Engine.story_branch = None

# Reading where a run stands binds it nowhere: status from the first checkout leaves the run where it is.
rc, status, err = cli("status", {"item": "I123", "cwd": repo}, cache)
bound = json.load(open(os.path.join(cache, "devstride-plugin", "workflows", engine_files(cache)[0])))["cwd"]
check("status from another checkout reads the run and leaves it bound where it was",
      rc == 0 and status["engine"] == "devstride" and bound == os.path.realpath(second), (rc, err, status, bound))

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

# An approval step: DevStride says the run waits for a person, and the machine lets the story go.
cache = os.path.join(WORK, "cache-waiting")
Engine.calls, Engine.ask_binding = [], False
rc, answer, err = cli("start", {"definition": BUILD, "context": CONTEXT}, cache)
Engine.then = {"action": "waiting-for-person", "runId": "f" * 32, "stepId": "approve", "gateId": "g-1",
               "since": "2026-01-02T03:00:00.000Z", "who": ["item-owner", 7], "itemNumber": "I123", "extra": "dropped"}
rc, waiting, err = cli("done", {"item": "I123", "stepId": "claim", "attempt": 1, "output": OUTPUTS["claim@1"].replace("{head}", "a" * 40)}, cache)
check("waiting-for-person: the run, the step, the request, since when, who may answer and the item, with one line to say",
      rc == 0 and dict((k, waiting.get(k)) for k in ("action", "runId", "stepId", "gateId", "since", "who", "itemNumber", "engine"))
      == {"action": "waiting-for-person", "runId": "f" * 32, "stepId": "approve", "gateId": "g-1", "since": "2026-01-02T03:00:00.000Z",
          "who": ["item-owner"], "itemNumber": "I123", "engine": "devstride"}
      and "extra" not in waiting and "I123" in waiting["say"] and "run the item again" in waiting["say"]
      and "an approval, or a step done by hand" in waiting["say"] and "the approval on" not in waiting["say"], (rc, err, waiting))
state = json.load(open(os.path.join(cache, "devstride-plugin", "workflows", engine_files(cache)[0])))
check("... and the machine keeps the run id with no hold, so running the item again resumes it",
      state["runId"] == "f" * 32 and state["hold"] is None and state["pending"] is None, state)
rc, status, err = cli("status", {"item": "I123"}, cache)
check("... and its status reads waiting, so a session that ends there is reported waiting for a person, not failed",
      rc == 0 and status.get("state") == "waiting", (rc, err, status))
rc, resumed, err = cli("resume", {"item": "I123", "workflow": "build"}, cache)
check("... running the item again asks DevStride to carry the run on", rc == 0 and resumed["action"] == "run"
      and [tool for tool, _ in Engine.calls][-1] == "resume_workflow_run", (rc, err, resumed))

# Another person's run on the item waits for an approval: the start is told so, and nothing is kept here.
elsewhere_cache = os.path.join(WORK, "cache-waiting-elsewhere")
Engine.calls, Engine.waiting_elsewhere = [], True
rc, elsewhere, err = cli("start", {"definition": BUILD, "context": CONTEXT}, elsewhere_cache)
Engine.waiting_elsewhere = False
check("another person's run waits for an approval: the start says so, names who may answer, and keeps no run here",
      rc == 0 and elsewhere.get("action") == "waiting-for-person" and elsewhere.get("runId") == "e" * 32
      and "anyone who can edit the item" in elsewhere.get("say", "") and engine_files(elsewhere_cache) == [], (rc, err, elsewhere))

# A request for changes: the step the run goes back to carries the person's note, in its argument too.
asked = {"note": "Name the export button Download", "at": "2026-01-02T04:00:00.000Z"}
for label, argument, reads in (("a plain argument", "I123 export", lambda a: a == "I123 export changes requested: Name the export button Download"),
                               ("a JSON argument", '{"item":"I123"}', lambda a: json.loads(a) == {"item": "I123", "changesRequested": asked}),
                               ("an argument that already names it", "I123 changes requested: Name the export button Download",
                                lambda a: a == "I123 changes requested: Name the export button Download")):
    Engine.then = {"payload": {"changesRequested": asked}, "argument": argument}
    rc, answer, err = cli("done", {"item": "I123", "stepId": resumed["step"]["id"], "attempt": 1,
                                   "output": OUTPUTS[resumed["step"]["contract"]].replace("{head}", "a" * 40)}, cache)
    check("changes requested, %s: the step names the request and its argument carries the note once" % label,
          rc == 0 and answer["action"] == "run" and answer["changesRequested"] == asked and reads(answer["argument"]), (rc, err, answer))
    resumed = answer
Engine.ask_binding = True

# need-facts: the facts the agent passes on next reach DevStride, a list it cannot know named under unknown.
before = len(Engine.calls)
rc, answer, err = cli("next", {"item": "I123", "facts": {"changedPaths": ["src/export.ts"], "itemTags": None, "other": 1}}, cache)
sent = [args for tool, args in Engine.calls[before:] if tool == "next_workflow_step"]
check("the condition facts a next carries reach DevStride, a list the agent cannot know named under unknown",
      rc == 0 and sent and sent[-1]["facts"].get("conditionFacts") == {"changedPaths": ["src/export.ts"], "unknown": ["itemTags"]},
      (rc, err, [s.get("facts") for s in sent]))
before = len(Engine.calls)
rc, answer, err = cli("next", {"item": "I123", "facts": {"changedPaths": ["f%d.ts" % i for i in range(201)]}}, cache)
sent = [args for tool, args in Engine.calls[before:] if tool == "next_workflow_step"]
check("a changed-files list longer than DevStride takes reaches it as unknown, so the step runs, never a refused call",
      rc == 0 and sent and sent[-1]["facts"].get("conditionFacts") == {"unknown": ["changedPaths"]},
      (rc, err, [s.get("facts") for s in sent]))
rc, answer, err = cli("next", {"item": "I123", "facts": {"changedPaths": "src/export.ts"}}, cache)
check("a malformed fact is refused with one line", rc == 2 and "bad-request" in err, (rc, err))

# A library step: DevStride asks whether its pinned skill is saved here; a miss is fetched and saved,
# then the step is handed out with the text of the verified copy.
import hashlib, importlib.util
_spec = importlib.util.spec_from_file_location("workflow_runner", RUNNER)
WRAPPER = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(WRAPPER)
WRAPPER = WRAPPER.LIBRARY_WRAPPER
TEXT = b"Write the release notes for the change.\n"
SKILL = {"name": "tidy-notes", "version": 1, "hash": hashlib.sha256(TEXT).hexdigest(), "implements": "build@1"}
HELPER = os.path.join(ROOT, "skills/run-workflow/scripts/library_skill.py")
cache = os.path.join(WORK, "cache-library")
Engine.calls, Engine.library, Engine.open_run, Engine.ask_binding = [], SKILL, None, False
rc, fetch, err = cli("start", {"definition": BUILD, "context": CONTEXT}, cache)
sent = [args for tool, args in Engine.calls if tool == "start_workflow_run"]
state = json.load(open(os.path.join(cache, "devstride-plugin", "workflows", engine_files(cache)[0]))) if engine_files(cache) else {}
check("asked about a library step's skill with no copy saved here, the machine answers miss",
      rc == 0 and len(sent) == 2 and "library" not in sent[0]["facts"] and sent[1]["facts"].get("library") == {"notes": "miss"},
      (rc, err, [s.get("facts") for s in sent]))
check("... and fetch-skill names the tool, the pinned version, the put command and its request, as the runner's own does",
      rc == 0 and fetch["action"] == "fetch-skill" and fetch["stepId"] == "notes" and fetch["tool"] == "get_agent_skill"
      and fetch["arguments"] == {"name": "tidy-notes", "version": 1} and fetch["put"]["command"].endswith("library_skill.py put")
      and fetch["put"]["request"] == {"organizationId": "test-org", "expect": SKILL} and "get_agent_skill" in fetch["then"]
      and fetch["attempt"] == 1 and state.get("libraryFetches") == {"notes": 1}, (rc, err, fetch))
put = json.dumps(dict(fetch["put"]["request"], answer=SKILL)).encode() + b"\n" + TEXT
saved = subprocess.run([sys.executable, "-B", HELPER, "put"], input=put, capture_output=True,
                       env=dict(os.environ, XDG_CACHE_HOME=cache))
before = len(Engine.calls)
rc, run, err = cli("next", {"item": "I123"}, cache)
sent = [args for tool, args in Engine.calls[before:] if tool == "next_workflow_step"]
state = json.load(open(os.path.join(cache, "devstride-plugin", "workflows", engine_files(cache)[0])))
check("once saved, the machine answers hit and the step is handed out with the verified text and the fixed frame",
      saved.returncode == 0 and rc == 0 and sent[-1]["facts"].get("library") == {"notes": "hit"} and run["action"] == "run"
      and run["skill"] is None and run["instructions"] == {"source": "library", "ref": "tidy-notes", "version": "1",
                                                            "hash": SKILL["hash"], "text": TEXT.decode()}
      and run["instruction"] == WRAPPER
      and not state.get("libraryFetches"), (rc, err, saved.stderr, run))
with open(os.path.join(cache, "devstride-plugin", "skill-library", "test-org", "tidy-notes", "1.md"), "ab") as out:
    out.write(b"changed")
rc, refused, err = cli("next", {"item": "I123"}, cache)
check("a saved copy that no longer verifies is never handed out",
      rc == 0 and refused["action"] == "fetch-skill", (rc, err, refused))
subprocess.run([sys.executable, "-B", HELPER, "put"], input=put, capture_output=True, env=dict(os.environ, XDG_CACHE_HOME=cache))
with open(os.path.join(cache, "devstride-plugin", "skill-library", "test-org", "tidy-notes", "1.md"), "ab") as out:
    out.write(b"changed")
Engine.force_run = True
rc, refused, err = cli("next", {"item": "I123"}, cache)
Engine.force_run = False
check("a step DevStride hands out after its saved copy changed is refused skill-missing, its text never handed out",
      rc == 2 and "skill-missing" in err and refused is None, (rc, err, refused))
cache = os.path.join(WORK, "cache-library-tries")
Engine.calls = []
rc, first, err = cli("start", {"definition": BUILD, "context": CONTEXT}, cache)
rc, second, err = cli("next", {"item": "I123"}, cache)
before = len(Engine.calls)
rc, third, err = cli("next", {"item": "I123"}, cache)
sent = [args for tool, args in Engine.calls[before:] if tool == "next_workflow_step"]
check("after two fetches that saved nothing the machine answers unusable, saying why, and the step fails as on its own runs",
      first["attempt"] == 1 and second["attempt"] == 2 and rc == 0 and sent[-1]["facts"].get("library") == {"notes": "unusable"}
      and sent[-1]["facts"].get("libraryUnusable") == {"notes": "text-unavailable"}
      and third["action"] == "stopped", (rc, err, first, second, third))
rc, again, err = cli("resume", {"item": "I123", "workflow": "build"}, cache)
check("resumed after that, the step's skill is fetched afresh: fetch-skill attempt 1",
      rc == 0 and again["action"] == "fetch-skill" and again["attempt"] == 1, (rc, err, again))
Engine.library, Engine.ask_binding = None, True

# A finished run DevStride hands out names the steps its conditions skipped and the failed steps it
# carried on past; the runner passes both on, so the driver says each list that is not empty.
cache = os.path.join(WORK, "cache-finished")
Engine.calls, Engine.ask_binding = [], False
rc, answer, err = cli("start", {"definition": BUILD, "context": CONTEXT}, cache)
Engine.then = {"action": "finished", "outcome": "completed", "results": {}, "openCheckpoints": [],
               "continuedPastFailures": [{"stepId": "docs", "verdict": "DOCS: FAILED"}], "skippedByCondition": ["notes"]}
rc, finished, err = cli("done", {"item": "I123", "stepId": "claim", "attempt": 1, "output": OUTPUTS["claim@1"].replace("{head}", "a" * 40)}, cache)
check("a finished run DevStride hands out passes on skippedByCondition and continuedPastFailures",
      rc == 0 and finished["action"] == "finished" and finished["skippedByCondition"] == ["notes"]
      and finished["continuedPastFailures"] == [{"stepId": "docs", "verdict": "DOCS: FAILED"}], (rc, err, finished))
Engine.ask_binding = True

# A run with an item, driven by its run id alone (a step agent's next, done and wait): the session's
# file kept under the item is found by the run id it holds, never answered no-run.
cache = os.path.join(WORK, "cache-run-id")
Engine.calls, Engine.ask_binding, Engine.open_run = [], False, None
rc, answer, err = cli("start", {"definition": BUILD, "context": CONTEXT}, cache)
rc, carried, err = cli("done", {"runId": "f" * 32, "stepId": "claim", "attempt": 1,
                                "output": OUTPUTS["claim@1"].replace("{head}", "a" * 40)}, cache)
check("an item's run answered by its run id alone is the one DevStride hands out, kept under the item",
      rc == 0 and carried["engine"] == "devstride" and carried["step"]["id"] == STEPS[1][0]
      and engine_files(cache) == [".engine.s1.I123.json"], (rc, err, carried, engine_files(cache)))
rc, waited, err = cli("wait", {"runId": "f" * 32, "stepId": STEPS[1][0], "attempt": 1, "reason": "Waiting for CI"}, cache)
rc2, nexted, err2 = cli("next", {"runId": "f" * 32}, cache)
check("... and so are its wait and next",
      rc == 0 and waited["engine"] == "devstride" and rc2 == 0 and nexted["engine"] == "devstride", (rc, err, rc2, err2))
rc, missing, err = cli("next", {"runId": "e" * 32}, cache)
check("... while a run id this session holds no run for is still no run of DevStride's",
      rc == 2 and "engine" not in err and "no-run" in err, (rc, err))

# An answer kept while DevStride could not be reached survives a wrong-branch refusal, and is sent once
# the story branch is checked out.
Engine.down = True
rc, waiting, err = cli("done", {"item": "I123", "stepId": nexted["step"]["id"], "attempt": 1,
                                "output": OUTPUTS[nexted["step"]["contract"]].replace("{head}", "a" * 40)}, cache)
Engine.down, Engine.story_branch = False, "u/I123-y"
rc, refused, err = cli("next", {"item": "I123"}, cache)
kept = json.load(open(os.path.join(cache, "devstride-plugin", "workflows", engine_files(cache)[0])))["pending"]
check("a kept answer refused off the story branch is kept, never dropped",
      waiting["action"] == "devstride-unreachable" and rc == 2 and "wrong-branch" in err
      and kept and kept["stepId"] == nexted["step"]["id"], (rc, err, kept))
Engine.story_branch, before = "main", len(Engine.calls)
rc, sent, err = cli("next", {"item": "I123"}, cache)
check("... and is sent first once the checkout is on the story branch",
      rc == 0 and Engine.calls[before][0] == "complete_workflow_step" and Engine.calls[before][1]["stepId"] == nexted["step"]["id"]
      and json.load(open(os.path.join(cache, "devstride-plugin", "workflows", engine_files(cache)[0])))["pending"] is None, (rc, err, sent))
Engine.story_branch = None
Engine.ask_binding = True

server.shutdown()
print("  ok   (all %d cases passed)" % count[0] if not failed[0] else "  FAIL (%d cases)" % count[0])
sys.exit(failed[0])
PY
