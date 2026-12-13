#!/usr/bin/env python3
"""Checks every built-in workflow definition (workflows/*.json but registry.json): the rules a JSON Schema cannot
say, and that schemas/workflow.schema.json lists the same values this script does. Standard
library only. Run by scripts/validate.sh.

  python3 scripts/check-workflows.py [--root <dir>]

First line `WORKFLOWS: ok (<n> files, <m> steps)`, or one `INVALID <file>: <path>: <reason>` line
per fault. Exit 0 ok, 1 invalid, 2 unreadable input.
"""
import glob
import importlib.util
import json
import os
import re
import sys

STARTS_WHEN = ["item-picked-up", "children-complete", "on-demand"]
ENDS_BY = ["ship", "hand-up", "review", None]
# The pairing: children-complete ends by ship or hand-up; any other trigger ends by null or review.
PAIRING = ({"properties": {"startsWhen": {"const": "children-complete"}}, "required": ["startsWhen"]},
           {"properties": {"endsBy": {"enum": ["ship", "hand-up"]}}},
           {"properties": {"endsBy": {"enum": [None, "review"]}}})
KINDS = ["step", "gate"]
RUN_SOURCES = ["builtin", "library", "repo", "off", "command", "agent"]
WHEN_MODES = ["always", "condition", "manual"]
# A built-in workflow runs on the plugin's own runner as well as on DevStride, so it holds nothing only
# DevStride runs: no approval step, no step a person does by hand, no step that runs only when a
# condition holds, and no step that carries on after a failure but the named exception below. An
# organization's workflow may use the whole condition grammar (schemas/when-condition-fixtures.json),
# which the schema's pattern documents and DevStride decides.
CONDITION_MAX = 200
ON_FAIL = ["stop", "continue"]
# The one named exception: the contracts a built-in step may carry on past when it fails. A report
# that only says which behaviors no test names must never stop a build (the runner still refuses
# continue on a gate or a step another requires, and holds the same list as BUILTIN_CONTINUE).
BUILTIN_CONTINUE = ["behaviors-covered@1"]
# An approval gate: kind gate, contract approval@1 (and only a gate's), run by the reserved built-in
# reference gate, and only ever on DevStride's own engine, so never in a built-in workflow; nor is
# checkpoint@1, a step a person does by hand. answerers, only on a gate or a manual step:
# at most 20, each one of these kinds. changesGoTo, only on a gate: the id of an earlier step that is
# no gate and is not switched off, where the run goes back when the person asks for changes.
GATE_CONTRACT, GATE_RUN = "approval@1", ("builtin", "gate")
CHECKPOINT_CONTRACT = "checkpoint@1"
ANSWERER_KINDS = ["edit-access", "item-owner", "role", "person"]
ANSWERER_FIELDS = {"role": "roleId", "person": "username"}
MAX_ANSWERERS = 20
WORKFLOW_ID = re.compile(r"^[a-z][a-z0-9-]{0,99}$")
SLUG = re.compile(r"^[a-z][a-z0-9-]{0,63}$")
CONTRACT = re.compile(r"^[a-z][a-z0-9-]*@[0-9]+$")
SEMVER = re.compile(r"^[0-9]+\.[0-9]+\.[0-9]+$")
MAX_BYTES, MAX_PHASES, MAX_STEPS_PER_PHASE, MAX_STEPS, MAX_VERSION = 65536, 12, 40, 250, 1000000
NAME_MAX, SUMMARY_MAX = 200, 500


def load_helper(root):
    path = os.path.join(root, "skills", "build-item", "scripts", "workflow_report.py")
    spec = importlib.util.spec_from_file_location("workflow_report", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def load_block_rule(root):
    """The launcher's script, which owns the one rule for a definition's `unattended` block."""
    path = os.path.join(root, "skills", "run-workflow", "scripts", "unattended.py")
    spec = importlib.util.spec_from_file_location("devstride_unattended", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def version_tuple(text):
    return tuple(int(part) for part in text.split("."))


def text(value, limit, allow_empty=False):
    return isinstance(value, str) and len(value) <= limit and (allow_empty or bool(value))


def whole(value):
    return isinstance(value, int) and not isinstance(value, bool)


def check_definition(name, document, plugin_version, helper, block_rule=None):
    faults = []

    def fault(path, reason):
        faults.append((path, reason))

    if not isinstance(document, dict):
        return [("$", "a definition is one JSON object")], 0
    try:
        size = len(helper.canonical_json(document))
        if size > MAX_BYTES:
            fault("$", "the canonical form is %d bytes; at most %d" % (size, MAX_BYTES))
    except ValueError as error:
        fault("$", str(error))
    if document.get("schema") != 1 or isinstance(document.get("schema"), bool):
        fault("schema", "must be 1")
    ident = document.get("id")
    if not isinstance(ident, str) or not WORKFLOW_ID.match(ident):
        fault("id", "must be a lower-case slug")
    elif ident + ".json" != name:
        fault("id", "the file name must be the id plus .json (%s.json)" % ident)
    if not whole(document.get("version")) or not 1 <= document["version"] <= MAX_VERSION:
        fault("version", "must be a whole number from 1 to %d" % MAX_VERSION)
    if not text(document.get("name"), NAME_MAX):
        fault("name", "must be text of 1 to %d characters" % NAME_MAX)
    if document.get("startsWhen") not in STARTS_WHEN:
        fault("startsWhen", "must be one of %s" % ", ".join(STARTS_WHEN))
    if "endsBy" not in document or document["endsBy"] not in ENDS_BY:
        fault("endsBy", "must be ship, hand-up, review or null")
    elif document.get("startsWhen") in STARTS_WHEN and (document["startsWhen"] == "children-complete") != (document["endsBy"] in ("ship", "hand-up")):
        fault("endsBy", "a children-complete workflow ends by ship or hand-up, and any other ends by null or review")
    elif document["endsBy"] == "review":
        # The schema allows a review ending for an organization's own workflow; DevStride runs it, so no built-in has one.
        fault("endsBy", "a built-in workflow never ends by review: DevStride runs such a workflow")
    if document.get("reviewStatus") is not None:
        fault("reviewStatus", "a built-in workflow names no review status")
    applies = document.get("appliesTo")
    if not isinstance(applies, dict) or any(
            not isinstance(applies.get(key), list) or any(not isinstance(v, str) for v in applies[key])
            for key in ("workTypes", "tags", "repositories")):
        fault("appliesTo", "must hold workTypes, tags and repositories, each a list of text")
    minimum = document.get("minPluginVersion")
    if not isinstance(minimum, str) or not SEMVER.match(minimum):
        fault("minPluginVersion", "must be x.y.z")
    elif plugin_version and version_tuple(minimum) > version_tuple(plugin_version):
        fault("minPluginVersion", "%s is newer than this plugin (%s)" % (minimum, plugin_version))
    if "unattended" in document and block_rule is not None:
        faults.extend(block_rule.check_block(document["unattended"]))
    phases = document.get("phases")
    if not isinstance(phases, list) or not phases:
        fault("phases", "must be a list of at least one phase")
        return faults, 0
    if len(phases) > MAX_PHASES:
        fault("phases", "at most %d phases" % MAX_PHASES)
    seen, earlier, total = {}, {}, 0
    for p, phase in enumerate(phases):
        where = "phases[%d]" % p
        if not isinstance(phase, dict):
            fault(where, "a phase is an object")
            continue
        if not isinstance(phase.get("id"), str) or not SLUG.match(phase["id"]):
            fault(where + ".id", "must be a lower-case slug")
        if not text(phase.get("name"), NAME_MAX):
            fault(where + ".name", "must be text of 1 to %d characters" % NAME_MAX)
        steps = phase.get("steps")
        if not isinstance(steps, list) or not steps:
            fault(where + ".steps", "must be a list of at least one step")
            continue
        if len(steps) > MAX_STEPS_PER_PHASE:
            fault(where + ".steps", "at most %d steps in a phase" % MAX_STEPS_PER_PHASE)
        for s, step in enumerate(steps):
            at = "%s.steps[%d]" % (where, s)
            total += 1
            if not isinstance(step, dict):
                fault(at, "a step is an object")
                continue
            ident = step.get("id")
            if not isinstance(ident, str) or not SLUG.match(ident):
                fault(at + ".id", "must match ^[a-z][a-z0-9-]{0,63}$")
            elif ident in seen:
                fault(at + ".id", "duplicate step id %s (also at %s)" % (ident, seen[ident]))
            else:
                seen[ident] = at
            if not text(step.get("name"), NAME_MAX):
                fault(at + ".name", "must be text of 1 to %d characters" % NAME_MAX)
            if not text(step.get("summary"), SUMMARY_MAX, allow_empty=True):
                fault(at + ".summary", "must be text of at most %d characters" % SUMMARY_MAX)
            if not isinstance(step.get("contract"), str) or not CONTRACT.match(step["contract"]):
                fault(at + ".contract", "must be <name>@<major>")
            if step.get("kind") not in KINDS:
                fault(at + ".kind", "must be one of %s" % ", ".join(KINDS))
            run = step.get("run")
            if not isinstance(run, dict) or run.get("source") not in RUN_SOURCES:
                fault(at + ".run.source", "must be one of %s" % ", ".join(RUN_SOURCES))
            else:
                if "ref" not in run or not (run["ref"] is None or isinstance(run["ref"], str)):
                    fault(at + ".run.ref", "must be text or null")
                elif run["source"] != "off" and not run["ref"]:
                    fault(at + ".run.ref", "must name what runs the step unless the source is off")
                elif run["source"] in ("command", "agent"):
                    fault(at + ".run.source", "a built-in workflow runs no repository's approved command or agent")
                if "version" not in run or not (run["version"] is None or isinstance(run["version"], str) or whole(run["version"])):
                    fault(at + ".run.version", "must be a whole number, text or null")
            when = step.get("when")
            if not isinstance(when, dict) or when.get("mode") not in WHEN_MODES:
                fault(at + ".when.mode", "must be one of %s" % ", ".join(WHEN_MODES))
            elif "condition" not in when:
                fault(at + ".when.condition", "must be present (null unless the mode is condition)")
            elif when["mode"] == "condition":
                fault(at + ".when.mode", "a built-in workflow has no step that runs only when a condition holds")
            elif when.get("condition") is not None:
                fault(at + ".when.condition", "must be null")
            elif when["mode"] == "manual":
                fault(at + ".when.mode", "a built-in workflow has no step a person does by hand")
            if step.get("onFail") not in ON_FAIL:
                fault(at + ".onFail", "must be one of %s" % ", ".join(ON_FAIL))
            elif step["onFail"] != "stop" and step.get("contract") not in BUILTIN_CONTINUE:
                fault(at + ".onFail", "a built-in workflow's steps stop the run when they fail")
            if step.get("kind") == "gate":
                fault(at + ".kind", "a built-in workflow has no approval step")
            if step.get("contract") == CHECKPOINT_CONTRACT:
                fault(at + ".contract", "a built-in workflow has no step a person does by hand")
            for where, reason in gate_faults(step, earlier):
                fault(at + where, reason)
            if isinstance(ident, str):
                earlier[ident] = step
    if total > MAX_STEPS:
        fault("phases", "at most %d steps in all" % MAX_STEPS)
    return faults, total


def gate_faults(step, earlier=None):
    """What breaks the gate rules: a gate is an approval@1 step run by the built-in gate, an approval@1
    step is a gate, only a gate (or a manual step) names its answerers, a list of at most 20 known kinds,
    and only a gate names where changes go back to: an earlier step, no gate and not switched off."""
    faults = []
    gate = step.get("kind") == "gate"
    if "changesGoTo" in step:
        target = (earlier or {}).get(step["changesGoTo"]) if isinstance(step["changesGoTo"], str) else None
        if not gate:
            faults.append((".changesGoTo", "only a gate names where a request for changes goes back to"))
        elif not isinstance(target, dict) or target.get("kind") == "gate" or (target.get("run") or {}).get("source") == "off":
            faults.append((".changesGoTo", "must name an earlier step that is no gate and is not switched off"))
    if gate and step.get("contract") != GATE_CONTRACT:
        faults.append((".contract", "a gate's contract is %s" % GATE_CONTRACT))
    if not gate and step.get("contract") == GATE_CONTRACT:
        faults.append((".kind", "%s is a gate's contract, so the step's kind is gate" % GATE_CONTRACT))
    run = step.get("run") if isinstance(step.get("run"), dict) else {}
    if gate and (run.get("source"), run.get("ref")) != GATE_RUN:
        faults.append((".run", "a gate runs the reserved built-in reference: source builtin, ref gate"))
    if "answerers" not in step:
        return faults
    answerers = step["answerers"]
    manual = isinstance(step.get("when"), dict) and step["when"].get("mode") == "manual"
    if not gate and not manual:
        faults.append((".answerers", "only a gate or a manual step names who may answer it"))
    elif not isinstance(answerers, list) or len(answerers) > MAX_ANSWERERS:
        faults.append((".answerers", "must be a list of at most %d entries" % MAX_ANSWERERS))
    else:
        for n, entry in enumerate(answerers):
            kind = entry.get("kind") if isinstance(entry, dict) else None
            field = ANSWERER_FIELDS.get(kind)
            if kind not in ANSWERER_KINDS or (field and not text(entry.get(field), NAME_MAX)):
                faults.append((".answerers[%d]" % n, "must be edit-access, item-owner, a role with its roleId or a person with their username"))
    return faults


def check_schema(root, block_rule=None):
    """The lists in the published schema must equal this script's, so the two cannot drift."""
    path = os.path.join(root, "schemas", "workflow.schema.json")
    with open(path, encoding="utf-8") as handle:
        schema = json.load(handle)
    props = schema["properties"]
    step = props["phases"]["items"]["properties"]["steps"]["items"]["properties"]
    pairs = [
        ("startsWhen", props["startsWhen"]["enum"], STARTS_WHEN),
        ("endsBy", props["endsBy"]["enum"], ENDS_BY),
        ("kind", step["kind"]["enum"], KINDS),
        ("run.source", step["run"]["properties"]["source"]["enum"], RUN_SOURCES),
        ("when.mode", step["when"]["properties"]["mode"]["enum"], WHEN_MODES),
        ("when.condition.type", step["when"]["properties"]["condition"]["type"], ["string", "null"]),
        ("when.condition.maxLength", step["when"]["properties"]["condition"]["maxLength"], CONDITION_MAX),
        ("onFail", step["onFail"]["enum"], ON_FAIL),
        ("answerers.kind", [one["properties"]["kind"]["const"] for one in step["answerers"]["items"]["oneOf"]], ANSWERER_KINDS),
        ("answerers.maxItems", step["answerers"]["maxItems"], MAX_ANSWERERS),
    ]
    if block_rule is not None:
        block = props["unattended"]
        tools = block["properties"]["allowedTools"]
        pairs += [
            ("unattended.required", sorted(block["required"]), sorted(["allowedTools"] + list(block_rule.BLOCK_LIMITS))),
            ("unattended.allowedTools.maxItems", tools["maxItems"], block_rule.MAX_TOOLS),
            ("unattended.allowedTools.items.maxLength", tools["items"]["maxLength"], block_rule.TOOL_MAX),
            ("unattended.effort", block["properties"]["effort"]["enum"], list(block_rule.efforts())),
            ("unattended.model.pattern", block["properties"]["model"]["pattern"], block_rule._runtime().MODEL_ID.pattern),
        ] + [("unattended.%s.minimum" % key, block["properties"][key]["minimum"], 1) for key in block_rule.BLOCK_LIMITS]
    faults = [(name, "the schema lists %s; check-workflows.py lists %s" % (json.dumps(have), json.dumps(want)))
              for name, have, want in pairs if have != want]
    pattern = re.compile(step["when"]["properties"]["condition"]["pattern"])
    with open(os.path.join(root, "schemas", "when-condition-fixtures.json"), encoding="utf-8") as handle:
        valid = [case["text"] for case in json.load(handle)["cases"] if case["valid"]]
    missed = [text for text in valid if not pattern.search(text)]
    if missed:
        faults.append(("when.condition.pattern", "the schema's pattern refuses conditions the grammar accepts: %s" % json.dumps(missed[:3])))
    pairing = (schema.get("if"), schema.get("then"), schema.get("else"))
    if pairing != PAIRING:
        faults.append(("startsWhen/endsBy", "the schema's if/then/else is not the pairing this script checks"))
    return faults


def main(argv):
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    if argv[:1] == ["--root"] and len(argv) == 2:
        root = argv[1]
    elif argv:
        print("check-workflows: usage: check-workflows.py [--root <dir>]", file=sys.stderr)
        return 2
    try:
        helper = load_helper(root)
        block_rule = load_block_rule(root)
        with open(os.path.join(root, ".claude-plugin", "plugin.json"), encoding="utf-8") as handle:
            plugin_version = json.load(handle).get("version")
        lines = ["INVALID schemas/workflow.schema.json: %s: %s" % fault for fault in check_schema(root, block_rule)]
        # workflows/registry.json is the version record of these definitions, not one of them.
        files = sorted(p for p in glob.glob(os.path.join(root, "workflows", "*.json")) if os.path.basename(p) != "registry.json")
        if not files:
            raise OSError("no workflows/*.json under %s" % root)
        steps = 0
        for path in files:
            name = os.path.basename(path)
            with open(path, encoding="utf-8") as handle:
                document = json.load(handle)
            faults, count = check_definition(name, document, plugin_version, helper, block_rule)
            steps += count
            lines += ["INVALID workflows/%s: %s: %s" % (name, where, reason) for where, reason in faults]
    except (OSError, ValueError, KeyError, TypeError, AttributeError, RecursionError) as error:
        print("check-workflows: cannot read its input: %s" % error, file=sys.stderr)
        return 2
    if lines:
        print("\n".join(lines))
        return 1
    print("WORKFLOWS: ok (%d files, %d steps)" % (len(files), steps))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
