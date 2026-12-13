#!/bin/bash
# scripts/tests/workflow-combined.sh — where the step runner's abilities meet.
#
# The Release workflow brought the yes-or-no stop, the `wait` command, runs with no item kept by run
# id, going back to an earlier step and counted redos; composable workflows brought carrying on
# after a failure (only the behaviors report, on this runner) and recorded run endings. Steps that
# run on a condition, steps done by hand and approval steps are DevStride's to run
# (scripts/tests/workflow-gates.sh proves the refusal). This suite drives the real runner through
# the places the rest touch, as skills/run-workflow/references/workflow-runner.md states them:
#
#   1. Waiting: `wait` marks an issued step, and `status`, `status` with `all` and the position name
#      it correctly.
#   2. Going back (rewind) over a failure the run carried on past and a step bound to its proof.
#   3. One counting rule for re-issues.
#   4. Run-keyed state beside adoption by item: a session holds a run with no item and a run for an
#      item; another session adopts the one with an item by its item only; a state file an earlier
#      plugin wrote is carried on.
#   5. Run endings: a no at a yes-or-no stop is told to the tracker as interrupted, never as the
#      landing an earlier step recorded.
#   6. A step skill that is not switched on is refused, and run only in a rehearsal; an approval
#      step is DevStride's to run, and refused here (engine-only), in a rehearsal too.
# Everything happens in a throwaway directory. No network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
FAIL=0; ok() { echo "  ok   $1"; }; bad() { echo "  FAIL $1"; FAIL=1; }
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
# The step runner sends a run's history itself, with this machine's own DevStride key. No test may
# find one: each runs with a home folder of its own, no key in its environment, and the one
# address a call could go to set to a port of this machine that nothing listens on.
export HOME="$WORK/home" XDG_CONFIG_HOME="$WORK/home/.config" DEVSTRIDE_PLUGIN_TEST_URL="http://127.0.0.1:9"; mkdir -p "$HOME"
unset CLAUDE_CONFIG_DIR DEVSTRIDE_API_KEY DEVSTRIDE_API_SECRET DEVSTRIDE_ORG_ID DEVSTRIDE_ORG_SLUG DEVSTRIDE_BASE_URL
export PYTHONDONTWRITEBYTECODE=1
unset CLAUDE_CODE_SESSION_ID CODEX_THREAD_ID XDG_CACHE_HOME GIT_DIR GIT_WORK_TREE

cat > "$WORK/cases.py" <<'PY'
import copy, json, os, re, shutil, subprocess, sys

ROOT, WORK = sys.argv[1], sys.argv[2]


def told(answer, cache):
    """The runner hands out no step reports: it journals one event a transition and sends them
    itself. Nothing here has a DevStride to send to, so `reports` on an answer below is what that
    one command journaled, read from the run's outbox by the scenario driver (run_scenarios.py)."""
    if not TOLD:
        import importlib.util
        spec = importlib.util.spec_from_file_location("run_scenarios", os.path.join(ROOT, "scripts/tests/run_scenarios.py"))
        TOLD.append(importlib.util.module_from_spec(spec))
        spec.loader.exec_module(TOLD[0])
        TOLD.append({})
    return TOLD[0].told(answer, cache, TOLD[1])


TOLD = []
RUNNER = "skills/run-workflow/scripts/workflow.py"
FIX = json.load(open(os.path.join(ROOT, "skills/run-workflow/scripts/workflow-fixtures.json"), encoding="utf-8"))
CATALOG = json.load(open(os.path.join(ROOT, "schemas/step-contracts.json"), encoding="utf-8"))
SKILLS = ["claim-story", "story-lifecycle", "branch-feature", "ultracode-build", "risk-check", "local-checks", "review-story",
          "merge-story", "capture-findings", "sync-base", "behaviors-covered"]
made = [0]


def check(label, good, detail=""):
    print(("ok   " if good else "FAIL ") + label + ("" if good else " -> %s" % (detail,)))


def plugin(name, change=None):
    """A copy of the plugin whose step skills are placeholders, its catalog changed by `change`."""
    root = os.path.join(WORK, name)
    if os.path.isdir(root):
        return root
    for folder in (".claude-plugin", "schemas", "skills/run-workflow/scripts", "skills/build-item/scripts"):
        os.makedirs(os.path.join(root, folder))
    for path in (".claude-plugin/plugin.json", RUNNER, "skills/build-item/scripts/workflow_report.py",
                 "skills/build-item/scripts/claim_record.py", "skills/build-item/scripts/session_stop.py",
                 "skills/build-item/scripts/portable.py", "skills/build-item/scripts/routing.py"):
        shutil.copy(os.path.join(ROOT, path), os.path.join(root, path))
    catalog = copy.deepcopy(CATALOG)
    if change:
        change(catalog)
    with open(os.path.join(root, "schemas/step-contracts.json"), "w", encoding="utf-8") as out:
        json.dump(catalog, out)
    for skill in SKILLS:
        os.makedirs(os.path.join(root, "skills", skill))
        with open(os.path.join(root, "skills", skill, "SKILL.md"), "w") as out:
            out.write("---\nname: %s\n---\nA placeholder for a step skill.\n" % skill)
    return root


def rewinding(catalog):
    """The merge's REFRESHED sends the run back to the local checks."""
    next(v for v in catalog["contracts"]["merge@1"]["verdict"]["values"] if v["value"] == "REFRESHED")["class"] = "rewind:local-checks@1"


def rewinding_to_start(catalog):
    next(v for v in catalog["contracts"]["merge@1"]["verdict"]["values"] if v["value"] == "REFRESHED")["class"] = "rewind:start@1"


def confirming(catalog):
    """A test-only check a person may confirm, run by a placeholder skill."""
    catalog["contracts"]["confirm-check@1"] = {
        "summary": "A test-only step.", "builtinSkill": "sync-base", "payload": {"answer": "step.answer?"}, "argument": None,
        "verdict": {"label": "CHECK", "values": [{"value": "CLEAR", "detail": "none", "class": "continue"},
                                                 {"value": "NOT RUN", "detail": "none", "class": "confirm"}]},
        "result": {"required": [], "types": {"answer": "string"}}, "proof": {"binding": "none"},
        "requires": [], "claimPhase": None, "shipIntentStage": None}


def sleeping(catalog):
    catalog["dormantSkills"] = {"sync-base": "it waits for its rehearsal"}


def fresh(name):
    made[0] += 1
    path = os.path.join(WORK, "%s-%d" % (name, made[0]))
    os.makedirs(path)
    return path


def git(repo, *args, **kw):
    done = subprocess.run(["git", "-C", repo, "-c", "user.name=Test", "-c", "user.email=test@example.com",
                           "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null"] + list(args),
                          capture_output=True, input=kw.get("stdin"))
    if done.returncode != 0:
        raise RuntimeError("git %s: %s" % (" ".join(args), done.stderr.decode()))
    return done.stdout


def new_repo():
    """A repository on a branch called feature, one commit ahead of main (origin/main follows main)."""
    repo = fresh("repo")
    git(repo, "init", "-q")
    git(repo, "checkout", "-q", "-b", "main")
    for name, text, message, branch in (("readme.txt", "one\n", "first", None), ("export.txt", "export\n", "add the export", "feature")):
        if branch:
            git(repo, "symbolic-ref", "refs/remotes/origin/main", "refs/heads/main")
            git(repo, "checkout", "-q", "-b", branch)
        with open(os.path.join(repo, name), "w") as out:
            out.write(text)
        git(repo, "add", "-A")
        git(repo, "commit", "-q", "-m", message)
    return repo


DIFF = ["diff", "--no-color", "--no-ext-diff", "--no-textconv", "--no-relative", "--src-prefix=a/", "--dst-prefix=b/",
        "--ignore-submodules=none", "--unified=3", "--no-renames", "--diff-algorithm=myers", "--inter-hunk-context=0"]


def canned(contract, repo):
    patch = git(repo, "patch-id", "--verbatim", stdin=git(repo, *(DIFF + ["main...HEAD", "--"]))).decode().split()
    known = {"head": git(repo, "rev-parse", "HEAD").decode().strip(), "tree": git(repo, "rev-parse", "HEAD^{tree}").decode().strip(),
             "patchId": patch[0] if patch else ""}
    text = FIX["outputs"][contract]
    for key, value in known.items():
        text = text.replace("{%s}" % key, value)
    return text


def step(step_id, contract="start@1", mode="always", condition=None, on_fail="stop", **extra):
    ref = {"start@1": "story-lifecycle", "approval@1": "gate", "confirm-check@1": "sync-base",
           "behaviors-covered@1": "behaviors-covered"}[contract]
    out = {"id": step_id, "name": step_id.replace("-", " ").capitalize(), "summary": extra.pop("summary", ""), "contract": contract,
           "kind": "gate" if contract == "approval@1" else "step", "run": {"source": "builtin", "ref": ref, "version": None},
           "when": {"mode": mode, "condition": condition}, "onFail": on_fail}
    out.update(extra)
    return out


def build_with(after, *extra):
    """The Build fixture with the given steps put in after one of its own, in order."""
    definition = copy.deepcopy(FIX["definitions"]["build"])
    for phase in definition["phases"]:
        for at, one in enumerate(phase["steps"]):
            if one["id"] == after:
                phase["steps"][at + 1:at + 1] = [copy.deepcopy(s) for s in extra]
                return definition
    raise KeyError(after)


EVERYTHING = build_with("review", step("again"), step("may-fail", "behaviors-covered@1", on_fail="continue"))


class Driver:
    def __init__(self, root, definition, session="s1", context=None, repo=None, cache=None, **more):
        self.root, self.cache, self.repo = root, cache or fresh("cache"), repo or new_repo()
        self.session = session
        context = dict(FIX["context"], cwd=self.repo, **(context or {}))
        self.result = self.call("start", dict({"definition": definition, "context": context}, **more))
        self.answer = self.result[1]

    def call(self, command, request, session=None):
        env = dict((k, v) for k, v in os.environ.items() if k not in ("CLAUDE_CODE_SESSION_ID", "CODEX_THREAD_ID"))
        env["XDG_CACHE_HOME"] = self.cache
        done = subprocess.run([sys.executable, "-B", os.path.join(self.root, RUNNER), command],
                              input=json.dumps(dict(request, session=session or self.session)),
                              capture_output=True, text=True, env=env, cwd=self.repo)
        return done.returncode, (told(json.loads(done.stdout), self.cache) if done.returncode == 0 else None), done.stdout, done.stderr

    def send(self, command, request, session=None):
        self.result = self.call(command, request, session)
        if self.result[1] is not None:
            self.answer = self.result[1]
        return self.result[1]

    def done(self, output=None, session=None, **more):
        at = self.answer["step"]
        return self.send("done", dict({"item": "I123", "stepId": at["id"], "attempt": at["attempt"],
                                       "output": output if output is not None else canned(at["contract"], self.repo)}, **more), session)

    def next(self, session=None, **request):
        return self.send("next", dict(request, item="I123"), session)

    def until(self, step_id, session=None, **more):
        """Answer issued steps with their passing answers until `step_id` is issued, or the run asks for something else."""
        while self.answer and self.answer["action"] == "run" and self.answer["step"]["id"] != step_id:
            self.done(session=session, **more)
        return self.answer

    def state(self, name=None):
        with open(os.path.join(self.cache, "devstride-plugin", "workflows", name or "%s.I123.json" % self.session)) as handle:
            return json.load(handle)

    def files(self):
        folder = os.path.join(self.cache, "devstride-plugin", "workflows")
        # The runs' state files: each run's unsent history is kept beside its state, in `<state name>.outbox.json`.
        return sorted(name for name in os.listdir(folder) if name.endswith(".json") and not name.endswith(".outbox.json")) if os.path.isdir(folder) else []


def refused(result, code):
    rc, _, out, err = result
    return rc == 2 and out == "" and re.match(r"^workflow: %s: [^\n]+\n$" % re.escape(code), err) is not None


def reports(answer, step_id=None):
    return [r for call in (answer or {}).get("reports", []) for r in call.get("reports", []) if step_id in (None, r.get("stepId"))]


def closes(answer, outcome):
    calls = (answer or {}).get("reports", [])
    return bool(calls) and calls[-1].get("run", {}).get("outcome") == outcome


# --- 1. waiting ------------------------------------------------------------------------------------
run = Driver(plugin("plain"), FIX["definitions"]["build"])
run.until("build")
waited = run.call("wait", {"item": "I123", "stepId": "build", "attempt": 1, "reason": "the build queue"})[1]
status, listing = run.call("status", {"item": "I123"})[1], run.call("status", {"all": True})[1]["runs"]
check("wait: the issued step is waiting, and the run is running at it",
      waited["waiting"]["reason"] == "the build queue" and status["state"] == "running" and "parkedAt" not in status
      and status["position"]["stepId"] == "build" and [r["status"] for r in status["rows"] if r["stepId"] == "build"] == ["waiting"]
      and [(r["state"], r["waiting"], r["position"]["stepId"]) for r in listing] == [("running", "the build queue", "build")]
      and "parkedAt" not in listing[0], (status["state"], listing))
answer = run.done()
status = run.call("status", {"item": "I123"})[1]
check("the step's done ends the wait and the run goes on", answer["action"] == "run" and answer["step"]["id"] == "risk-check"
      and [r["status"] for r in status["rows"] if r["stepId"] == "build"] == ["done"], answer)

# --- 2. going back ---------------------------------------------------------------------------------
root = plugin("rewinding", rewinding)
run = Driver(root, EVERYTHING)
answer = run.until("may-fail")
check("the behaviors report is handed out after the step added past the review",
      answer["action"] == "run" and answer["step"]["id"] == "may-fail", answer)
answer = run.done("not a verdict\n")
check("a failure the run carries on past is shown failed and the run goes on to the merge",
      answer["action"] == "run" and answer["step"]["id"] == "merge" and run.state()["steps"]["may-fail"]["status"] == "failed"
      and run.state()["steps"]["may-fail"].get("continued") is True, answer)
answer = run.done("MERGE: REFRESHED\n")
check("the merge's rewind goes back to the local checks, as a second attempt",
      answer["action"] == "run" and answer["step"] == dict(answer["step"], id="local-checks", attempt=2)
      and answer["recorded"]["class"] == "rewind:local-checks@1", answer)
state = run.state()
check("everything in between is pending again, except the review, kept while its own proof holds",
      [state["steps"][s]["status"] for s in ("review", "again", "may-fail")] == ["done", "pending", "pending"]
      and state["steps"]["review"].get("recheck") is True and "continued" not in state["steps"]["may-fail"],
      dict((k, v["status"]) for k, v in state["steps"].items()))
answer = run.done()   # the local checks, again, with the same answer: the review is kept
check("the step with no proof binding runs again (the review kept)",
      answer["action"] == "run" and answer["step"] == dict(answer["step"], id="again", attempt=2), answer)
answer = run.done()
check("the step that failed and was carried on past runs again", answer["action"] == "run"
      and answer["step"] == dict(answer["step"], id="may-fail", attempt=2), answer)
answer = run.until(None)
check("the run finishes with no failure listed: the old one no longer counts",
      answer["action"] == "finished" and answer["outcome"] == "completed" and answer["continuedPastFailures"] == []
      and "openCheckpoints" not in answer and "skippedByCondition" not in answer, answer)
again = Driver(root, EVERYTHING)
again.until("may-fail")
again.done("not a verdict\n")
answer = again.until(None)
check("without a rewind the same run ends with its failure listed",
      answer["action"] == "finished" and [f["stepId"] for f in answer["continuedPastFailures"]] == ["may-fail"], answer)
conditional_target = build_with("review", step("extra", mode="condition", condition="has-repository"))
attempt = Driver(plugin("rewinding-to-start", rewinding_to_start), conditional_target)
check("start refuses a rewind whose step to go back to is conditional (rewind-not-always)", refused(attempt.result, "rewind-not-always"), attempt.result[3])
attempt = Driver(plugin("rewinding-to-start", rewinding_to_start), build_with("review", step("extra", on_fail="continue")))
check("... or carries on after a failure (rewind-not-always)", refused(attempt.result, "rewind-not-always"), attempt.result[3])
attempt = Driver(plugin("rewinding-to-start", rewinding_to_start), build_with("review", step("extra")))
check("... and accepts one that always runs and stops on failure", attempt.answer is not None and attempt.answer["action"] == "run", attempt.result[3])

# --- 3. one counting rule --------------------------------------------------------------------------
source = open(os.path.join(ROOT, RUNNER), encoding="utf-8").read()
check("the runner counts in one place: one condition, naming the contract's maxAutoRedo",
      source.count('record["autoRedo"] += 1') == 1
      and 'if cause and (cause != "redo" or "maxAutoRedo" in entry):' in source)

# --- 4. run-keyed state beside adoption by item ----------------------------------------------------
run = Driver(plugin("plain"), FIX["definitions"]["build"])
run.until("review")
loose = run.call("start", {"definition": FIX["definitions"]["claim-only"], "context": dict(FIX["context"], cwd=run.repo, item=None)})[1]
check("a session holds a run with no item, kept by its run id, beside a run kept by its item",
      run.files() == sorted(["s1.I123.json", "s1.%s.json" % loose["runId"]]), run.files())
listing = run.call("status", {"all": True})[1]["runs"]
check("status with all lists both as running",
      sorted((r["item"] or "", r["state"]) for r in listing) == [("", "running"), ("I123", "running")], listing)
answer = run.call("resume", {"item": "I123", "workflow": "build"}, "s2")[1]
check("another session adopts the run by its item, and gets its issued step back",
      answer is not None and answer["action"] == "run" and answer["step"]["id"] == "review" and answer["adoptedFrom"]["sessionId"] == "s1", answer)
check("the run with no item stays where it was, untouched",
      run.files() == sorted(["s2.I123.json", "s1.%s.json" % loose["runId"]])
      and [r["runId"] for r in run.call("status", {"all": True})[1]["runs"]] == [loose["runId"]], run.files())
check("a run with no item is adopted only by its run id",
      refused(run.call("resume", {"workflow": "claim-only"}, "s3"), "no-run")
      and (run.call("resume", {"runId": loose["runId"], "workflow": "claim-only"}, "s3")[1] or {}).get("adoptedFrom", {}).get("sessionId") == "s1")
old = Driver(plugin("plain"), FIX["definitions"]["claim-only"], context={"item": None}, session="s5")
folder = os.path.join(old.cache, "devstride-plugin", "workflows")
os.rename(os.path.join(folder, "s5.%s.json" % old.answer["runId"]), os.path.join(folder, "s5.run.json"))  # as an earlier plugin kept it
listing = old.call("status", {"all": True})[1]["runs"]
carried = old.call("next", {})[1]
check("a state file an earlier plugin wrote for a run with no item is listed, and carried on under its run id by the next command",
      [r["runId"] for r in listing] == [old.answer["runId"]] and carried["step"]["id"] == "claim"
      and old.files() == ["s5.%s.json" % old.answer["runId"]], (listing, old.files()))

# --- 5. run endings --------------------------------------------------------------------------------
root = plugin("confirming", confirming)
ending = build_with("complete", step("check", "confirm-check@1"))
accepts = {"match": None, "runOutcomes": ["landed", "handed-up", "shipped"]}
run = Driver(root, ending, fetched=accepts)
while run.answer["action"] == "run" and run.answer["step"]["id"] != "check":
    at = run.answer["step"]
    run.done("COMPLETE: LANDED\n" + canned("complete@1", run.repo).split("\n", 1)[1] if at["contract"] == "complete@1" else None)
answer = run.done("CHECK: NOT RUN\n")
check("the yes-or-no stop is a stop", answer["action"] == "stopped" and answer.get("confirm") is True
      and run.call("status", {"item": "I123"})[1]["state"] == "stopped", answer)
answer = run.send("resume", {"item": "I123", "workflow": "build", "answer": "no, not today"})
check("a no ends the run as declined, and the tracker is told interrupted, never the landing an earlier step recorded",
      answer["action"] == "finished" and answer["outcome"] == "declined" and answer["recordedOutcome"] is None
      and closes(answer, "interrupted") and run.state()["steps"]["complete"]["recordsOutcome"] == "landed", answer)
run = Driver(root, ending, fetched=accepts)
while run.answer["action"] == "run" and run.answer["step"]["id"] != "check":
    at = run.answer["step"]
    run.done("COMPLETE: LANDED\n" + canned("complete@1", run.repo).split("\n", 1)[1] if at["contract"] == "complete@1" else None)
run.done("CHECK: NOT RUN\n")
answer = run.send("resume", {"item": "I123", "workflow": "build", "answer": "yes"})
answer = run.until(None)
check("a yes goes on, and the finished run is told as the landing the tracker accepts",
      answer["action"] == "finished" and answer["outcome"] == "completed" and answer["recordedOutcome"] == "landed" and closes(answer, "landed"), answer)

# --- 6. a step skill that is not switched on --------------------------------------------------------
root = plugin("sleeping", sleeping)
attempt = Driver(root, FIX["definitions"]["build"])
check("a definition that runs a step skill not switched on yet is refused (skill-dormant), with the reason, and nothing is written",
      refused(attempt.result, "skill-dormant") and "it waits for its rehearsal" in attempt.result[3] and attempt.files() == [], attempt.result[3])
rehearsed = Driver(root, FIX["definitions"]["build"], rehearsal=True)
check("the same start as a rehearsal runs it, and the run remembers it is one",
      rehearsed.answer is not None and rehearsed.answer["action"] == "run" and rehearsed.state().get("rehearsal") is True, rehearsed.result[3])
check("a run that is no rehearsal does not say it is one", "rehearsal" not in Driver(plugin("plain"), FIX["definitions"]["build"]).state())
attempt = Driver(root, FIX["definitions"]["build"], rehearsal="yes")
check("rehearsal is only ever true or false", refused(attempt.result, "bad-request"), attempt.result[3])
ours = dict(copy.deepcopy(FIX["definitions"]["build"]), id="ours", name="Ours", version=2)
spec = __import__("importlib.util").util.spec_from_file_location("report_of", os.path.join(ROOT, "skills/build-item/scripts/workflow_report.py"))
report = __import__("importlib.util").util.module_from_spec(spec)
spec.loader.exec_module(report)
fetched = {"organizationId": "org-1", "skills": [], "match": {"workflowId": "ours", "name": "Ours", "version": 2, "startsWhen": "item-picked-up",
                                                               "minPluginVersion": ours["minPluginVersion"], "hash": report.definition_hash(ours), "definition": ours}}
mostly = copy.deepcopy(FIX["definitions"]["claim-only"])
answer = Driver(root, mostly, fetched=fetched).answer
check("an organization's workflow that runs one falls back to the built-in workflow, with a notice",
      answer is not None and answer["definitionSource"] == "builtin" and "could not be run by this plugin" in (answer.get("notice") or ""), answer)
runner_catalog = __import__("importlib.util").util.spec_from_file_location("runner_of", os.path.join(ROOT, RUNNER))
module = __import__("importlib.util").util.module_from_spec(runner_catalog)
runner_catalog.loader.exec_module(module)
bad = copy.deepcopy(CATALOG)
bad["dormantSkills"] = {"no-such-skill": "why"}
check("the catalog check refuses a dormant skill no contract names", any(f.startswith("dormant-skill: no-such-skill") for f in module.check_catalog(bad)), module.check_catalog(bad))
bad["dormantSkills"] = {"sync-base": ""}
check("... and one with no reason", module.check_catalog(bad) == ["shape: dormantSkills: each entry is a step skill's name and one line on what it waits for"], module.check_catalog(bad))
bad["dormantSkills"] = {"gate": "why"}
check("... and the approval step, which is DevStride's to run and never dormant here", any(f.startswith("dormant-skill: gate") for f in module.check_catalog(bad)), module.check_catalog(bad))
bad["dormantSkills"] = {"checkpoint": "why"}
check("... and a step done by hand, which is DevStride's to run and never dormant here", any(f.startswith("dormant-skill: checkpoint") for f in module.check_catalog(bad)), module.check_catalog(bad))
check("the shipped catalog lists nothing as not switched on (the release steps are on)",
      CATALOG.get("dormantSkills") == {} and module.check_catalog(CATALOG) == [], CATALOG.get("dormantSkills"))
attempt = Driver(plugin("plain"), build_with("local-checks", step("approve", "approval@1")), rehearsal=False)
check("an approval step handed to start is refused as DevStride's to run (engine-only), and nothing is written",
      refused(attempt.result, "engine-only") and attempt.files() == [], attempt.result[3])
attempt = Driver(plugin("plain"), build_with("local-checks", step("approve", "approval@1")), rehearsal=True)
check("... in a rehearsal too", refused(attempt.result, "engine-only") and attempt.files() == [], attempt.result[3])
reference = " ".join(open(os.path.join(ROOT, "skills/run-workflow/references/workflow-runner.md"), encoding="utf-8").read().split())
check("the runner reference states each rule this suite drives",
      all(heading in reference for heading in ("## Waiting", "## Going back", "## Counting a step's re-issues"))
      and "need-facts" in reference and "declined (a no at a `confirm` stop)" in reference and "`skill-dormant`" in reference)
PY

OUT="$(python3 -B "$WORK/cases.py" "$ROOT" "$WORK" 2>&1)"; RC=$?
printf '%s\n' "$OUT" | sed 's/^/  /'
N="$(printf '%s\n' "$OUT" | grep -c '^ok')"
if [ $RC -ne 0 ] || printf '%s\n' "$OUT" | grep -q '^FAIL'; then bad "a case failed or the script did not finish (exit $RC)"
elif [ "$N" -lt 30 ]; then bad "only $N cases ran, expected at least 30"
else ok "(all $N cases passed)"; fi
exit $FAIL
