#!/bin/bash
# Tests for the model and effort a workflow's step agents run on (`agentModels` in the repository's
# .claude/ds-config.json) and the record of what ran a step: the runner hands the repository's choice
# for a routine or judgement agent and none for a step the conversation runs, keeps only words that
# read as a model or an effort, and records the model and effort a `done` reports beside what ran
# the step, in the step's `ran` and on its step-answered event. No network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
export HOME="$WORK/home" XDG_CACHE_HOME="$WORK/cache" PYTHONDONTWRITEBYTECODE=1; mkdir -p "$HOME"

python3 - "$ROOT" <<'PY'
import importlib.util, json, os, sys

ROOT = sys.argv[1]
spec = importlib.util.spec_from_file_location("workflow_models", os.path.join(ROOT, "skills/run-workflow/scripts/workflow.py"))
WF = importlib.util.module_from_spec(spec)
spec.loader.exec_module(WF)
WF.load_helpers()
contracts = WF.load_catalog()
failed = [0]


def check(label, good, detail=""):
    print(("  ok   " if good else "  FAIL ") + label + ("" if good else " -> %r" % (detail,)))
    if not good:
        failed[0] = 1


class Stub(WF.Run):
    """Just enough of a run to choose a model and record what ran a step."""

    def __init__(self, config, ran=None):
        self.config = config
        self.steps = [{"id": "checks", "contract": "local-checks@1", "run": {"source": "builtin", "ref": "local-checks"}}]
        self.rec = {"ran": ran}

    def record(self, index):
        return self.rec


chosen = {"agentModels": {"routine": {"model": "haiku", "effort": "low"}, "judgement": {"model": "opus", "effort": "xhigh"}}}
check("a routine agent is handed the repository's model and effort", Stub(chosen).agent_model("routine") == {"model": "haiku", "effort": "low"})
check("a judgement agent is handed its own", Stub(chosen).agent_model("judgement") == {"model": "opus", "effort": "xhigh"})
check("a step the conversation runs is handed none", Stub(chosen).agent_model("conversation") is None)
check("no agentModels: none, the agents' own defaults", Stub({}).agent_model("routine") is None and Stub(None).agent_model("routine") is None)
check("only the model, when only the model is set", Stub({"agentModels": {"routine": {"model": "sonnet"}}}).agent_model("routine") == {"model": "sonnet"})
odd = {"agentModels": {"routine": {"model": "sonnet; rm -rf /", "effort": "huge"}}}
check("words that do not read as a model or an effort are left out", Stub(odd).agent_model("routine") is None)
check("a block that is not an object is ignored", Stub({"agentModels": ["haiku"]}).agent_model("routine") is None)

run = Stub({}, ran={"source": "builtin", "ref": "local-checks"})
run.note_model(0, {"model": "claude-sonnet-5-5", "effort": "medium"})
check("done's model and effort are kept beside what ran the step",
      run.rec["ran"] == {"source": "builtin", "ref": "local-checks", "model": "claude-sonnet-5-5", "effort": "medium"}, run.rec)
check("... and named when the step's run is told", run.step_ran(0) == {"source": "builtin", "ref": "local-checks",
                                                                        "model": "claude-sonnet-5-5", "effort": "medium"}, run.step_ran(0))
bad = Stub({}, ran={"source": "builtin", "ref": "local-checks"})
bad.note_model(0, {"model": "a b", "effort": "fast"})
check("a done whose words do not read as a model or an effort records neither, and is not refused",
      bad.rec["ran"] == {"source": "builtin", "ref": "local-checks"}, bad.rec)
again = Stub({}, ran={"source": "builtin", "ref": "local-checks"})
again.note_model(0, {"model": "sonnet", "effort": "high"})
again.note_model(0, {"model": "haiku"})
check("a later done replaces both, so a repaired step keeps no earlier effort",
      again.rec["ran"] == {"source": "builtin", "ref": "local-checks", "model": "haiku"}, again.rec)
again.note_model(0, {})
check("a done that names neither clears both", again.rec["ran"] == {"source": "builtin", "ref": "local-checks"}, again.rec)
command = Stub({}, ran={"source": "command", "ref": "tidy-check", "hash": "0" * 64})
command.note_model(0, {"model": "opus", "effort": "high"})
check("a step an approved command ran records no model: the driver did not run it",
      command.rec["ran"] == {"source": "command", "ref": "tidy-check", "hash": "0" * 64}, command.rec)
none = Stub({}, ran=None)
none.note_model(0, {"model": "haiku"})
check("a step with nothing recorded as what ran it records no model", none.rec["ran"] is None)

events = json.load(open(os.path.join(ROOT, "schemas/run-events.schema.json")))
ran_def = events["$defs"]["ran"]["properties"]
check("the event schema names the model and effort of what ran a step",
      ran_def["model"]["type"] == "string" and ran_def["effort"]["enum"] == list(WF.AGENT_EFFORTS))
check("a step-answered event may carry what ran it", events["$defs"]["stepAnswered"]["properties"]["ran"] == {"$ref": "#/$defs/ran"})
registry = json.load(open(os.path.join(ROOT, "schemas/seam-registry.json")))
keys = [entry["key"] for entry in registry["settings"]]
check("agentModels and its two agents are registered config keys",
      all(key in keys for key in ("agentModels", "agentModels.routine", "agentModels.judgement")))
doc = open(os.path.join(ROOT, "skills/run-workflow/references/step-agents.md"), encoding="utf-8").read()
check("the driver passes the model and effort to the agent it starts", "`agentModels`" in doc and "passed to the Agent tool" in doc)
sys.exit(failed[0])
PY
status=$?
[ "$status" -eq 0 ] && echo "agent-models: all passed" || echo "agent-models: FAILED"
exit "$status"
