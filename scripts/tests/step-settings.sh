#!/bin/bash
# Tests for step settings (schemas/step-contracts.json `stepSettings`, a step's `settings` in a workflow
# definition): the catalog's settings are shaped as settings, start accepts a declared setting with a
# listed value and refuses an unknown name (unknown-setting), an unlisted value (bad-setting) and a
# malformed map (bad-schema), and a step that sets any is handed them in its payload under the
# reserved key `settings`, while one that sets none is handed no such key. The skills that read a
# setting say a workflow's value never goes below the repository's own. No network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
export HOME="$WORK/home" XDG_CACHE_HOME="$WORK/cache" PYTHONDONTWRITEBYTECODE=1; mkdir -p "$HOME"

python3 - "$ROOT" <<'PY'
import copy, importlib.util, json, os, sys

ROOT = sys.argv[1]
spec = importlib.util.spec_from_file_location("workflow_settings", os.path.join(ROOT, "skills/run-workflow/scripts/workflow.py"))
WF = importlib.util.module_from_spec(spec)
spec.loader.exec_module(WF)
failed = [0]


def check(label, good, detail=""):
    print(("  ok   " if good else "  FAIL ") + label + ("" if good else " -> %r" % (detail,)))
    if not good:
        failed[0] = 1


WF.load_helpers()
contracts = WF.load_catalog()
build = json.load(open(os.path.join(ROOT, "workflows/build.json"), encoding="utf-8"))


def with_settings(step_id, settings):
    definition = copy.deepcopy(build)
    for phase in definition["phases"]:
        for step in phase["steps"]:
            if step["id"] == step_id:
                step["settings"] = settings
    return definition


def refusal(definition):
    try:
        WF.validate_definition(definition, contracts, "99.0.0", True, root=ROOT)
    except WF.Refuse as refused:
        return refused.code, str(refused)
    return None, None


local = next(s["id"] for p in build["phases"] for s in p["steps"] if s["contract"] == "local-checks@1")
risk = next(s["id"] for p in build["phases"] for s in p["steps"] if s["contract"] == "risk-check@1")
review = next(s["id"] for p in build["phases"] for s in p["steps"] if s["contract"] == "review@1")

check("the catalog declares the local checks' width and the risk check's fix floor, least strict first",
      WF.STEP_SETTINGS["local-checks@1"]["storyVerify"]["values"] == ["touched", "full"]
      and WF.STEP_SETTINGS["risk-check@1"]["fixFloor"]["values"] == ["p1-security", "likely-important", "all-confirmed"])
check("no contract entry carries settings, so a new setting is never a new contract version",
      not any("settings" in entry for entry in contracts.values()))
check("the catalog with its settings is sound", WF.check_catalog(json.load(open(os.path.join(ROOT, "schemas/step-contracts.json")))) == [])
bad = json.load(open(os.path.join(ROOT, "schemas/step-contracts.json")))
bad["stepSettings"]["local-checks@1"]["storyVerify"]["values"] = ["full"]
check("a setting with one value is an unsound catalog", any("stepSettings" in fault for fault in WF.check_catalog(bad)), WF.check_catalog(bad))
bad["stepSettings"]["local-checks@1"] = {"Story-Verify": {"summary": "x", "values": ["a", "b"]}}
check("a setting named outside the grammar is an unsound catalog", any("stepSettings" in fault for fault in WF.check_catalog(bad)))
bad["stepSettings"] = {"nothing@1": {"width": {"summary": "x", "values": ["a", "b"]}}}
check("settings for a contract the catalog does not hold are an unsound catalog", any("stepSettings" in fault for fault in WF.check_catalog(bad)))

check("a declared setting with a listed value starts", refusal(with_settings(local, {"storyVerify": "full"})) == (None, None),
      refusal(with_settings(local, {"storyVerify": "full"})))
check("the risk check's fix floor starts", refusal(with_settings(risk, {"fixFloor": "all-confirmed"})) == (None, None))
code, message = refusal(with_settings(local, {"testWidth": "full"}))
check("a name the contract does not declare is refused unknown-setting, naming what it has",
      code == "unknown-setting" and "storyVerify" in message and local in message, (code, message))
code, message = refusal(with_settings(review, {"fixFloor": "all-confirmed"}))
check("a setting on a step whose contract declares none is refused unknown-setting", code == "unknown-setting", (code, message))
code, message = refusal(with_settings(local, {"storyVerify": "none"}))
check("a value the setting does not list is refused bad-setting, naming the values",
      code == "bad-setting" and "touched, full" in message, (code, message))
code, _ = refusal(with_settings(local, {"storyVerify": ""}))
check("an empty value is refused as a malformed definition", code == "bad-schema", code)
code, _ = refusal(with_settings(local, ["storyVerify"]))
check("settings that are not a map are refused as a malformed definition", code == "bad-schema", code)
code, _ = refusal(with_settings(local, dict(("s%d" % i, "x") for i in range(11))))
check("more than ten settings are refused as a malformed definition", code == "bad-schema", code)


class Stub(WF.Run):
    """Just enough of a run to build one step's payload."""

    def __init__(self, steps):
        self.steps = steps
        self.state = {"context": {"item": "I1", "profile": {"name": "standard", "source": "config"}, "workingBase": "main",
                                  "route": "develop-pr", "oneOff": True, "reviewMoment": "pr-boundary"}}

    def entry(self, index):
        return contracts[self.steps[index]["contract"]]

    def record(self, index):
        return {"status": "done", "class": "continue", "answer": None, "proof": {}, "issuedHead": None, "passed": {},
                "result": {"branch": "feature"}}

    def provider(self, index, contract):
        return 0

    def readable(self, head):
        return True


steps = [dict(s, phase=p["name"]) for p in with_settings(local, {"storyVerify": "full"})["phases"] for s in p["steps"]]
index = next(i for i, s in enumerate(steps) if s["id"] == local)
payload = Stub(steps).payload(index)
check("a step that sets any is handed them under the reserved key settings", payload.get("settings") == {"storyVerify": "full"}, payload)
plain = next(i for i, s in enumerate(steps) if s["id"] == risk)
check("a step that sets none is handed no settings key", "settings" not in Stub(steps).payload(plain), Stub(steps).payload(plain))
check("settings is a reserved payload key no contract may map", "settings" in WF.RESERVED_PAYLOAD_KEYS)

skill = open(os.path.join(ROOT, "skills/local-checks/SKILL.md"), encoding="utf-8").read()
check("the local checks widen to a workflow's full, never narrow", "settings.storyVerify" in skill and "never narrows it" in skill)
risk_text = open(os.path.join(ROOT, "skills/risk-check/references/story-risk-check.md"), encoding="utf-8").read()
check("the risk check adds a workflow's fix floor to its own, never replacing it", "settings.fixFloor" in risk_text and "adds to that floor, never replaces it" in risk_text)
sys.exit(failed[0])
PY
status=$?
[ "$status" -eq 0 ] && echo "step-settings: all passed" || echo "step-settings: FAILED"
exit "$status"
