#!/bin/bash
# Tests for the steps DevStride runs, in skills/run-workflow/scripts/workflow.py.
#
# An approval step (kind gate, contract approval@1), a step a person does by hand (when.mode manual,
# contract checkpoint@1), a step that runs only when its condition holds (when.mode condition) and a
# step the run carries on past when it fails (onFail continue, other than the behaviors report) are
# DevStride's to run: a workflow that holds one always runs on DevStride's own engine, so this runner
# checks the step's shape and then refuses to run it (engine-only), whoever hands the definition over
# (the request, a file, the tracker's answer, a rehearsal), and never runs the built-in workflow in
# its place. Who may answer (answerers) and where a request for changes goes back to (changesGoTo)
# stand only on the steps a person answers. Everything happens in a throwaway directory: its own
# cache folder, a copy of the plugin whose step skills are placeholders, and a small git repository.
# No network.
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
SKILLS = ["claim-story", "story-lifecycle", "branch-feature", "ultracode-build", "risk-check", "local-checks", "review-story",
          "merge-story", "capture-findings", "sync-base", "behaviors-covered"]
GATE = {"id": "approve", "name": "Approve the change", "summary": "A person approves before the review.", "contract": "approval@1",
        "kind": "gate", "run": {"source": "builtin", "ref": "gate", "version": None}, "when": {"mode": "always", "condition": None},
        "onFail": "stop", "answerers": [{"kind": "item-owner"}, {"kind": "role", "roleId": "role-lead"}]}
count, made = [0], [0]


def check(label, good, detail=""):
    count[0] += 1
    print(("ok   " if good else "FAIL ") + label + ("" if good else " -> %s" % (detail,)))


def plugin():
    root = os.path.join(WORK, "plugin")
    if os.path.isdir(root):
        return root
    for folder in (".claude-plugin", "schemas", "skills/run-workflow/scripts", "skills/build-item/scripts"):
        os.makedirs(os.path.join(root, folder))
    for path in (".claude-plugin/plugin.json", "schemas/step-contracts.json", RUNNER,
                 "skills/build-item/scripts/workflow_report.py", "skills/build-item/scripts/claim_record.py",
                 "skills/build-item/scripts/session_stop.py", "skills/build-item/scripts/portable.py"):
        shutil.copy(os.path.join(ROOT, path), os.path.join(root, path))
    for skill in SKILLS:
        os.makedirs(os.path.join(root, "skills", skill))
        with open(os.path.join(root, "skills", skill, "SKILL.md"), "w") as out:
            out.write("---\nname: %s\n---\nA placeholder for a step skill.\n" % skill)
    return root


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


def commit(repo, name, text, message):
    with open(os.path.join(repo, name), "w") as out:
        out.write(text)
    git(repo, "add", "-A")
    git(repo, "commit", "-q", "-m", message)


def new_repo():
    """A repository on a branch called feature, one commit ahead of main (origin/main follows main)."""
    repo = fresh("repo")
    git(repo, "init", "-q")
    git(repo, "checkout", "-q", "-b", "main")
    commit(repo, "readme.txt", "one\n", "first")
    git(repo, "symbolic-ref", "refs/remotes/origin/main", "refs/heads/main")
    git(repo, "checkout", "-q", "-b", "feature")
    commit(repo, "export.txt", "export\n", "add the export")
    return repo


class Driver:
    def __init__(self, definition, session="s1", rehearsal=True, **more):
        self.root, self.cache, self.repo = plugin(), fresh("cache"), new_repo()
        self.session, self.answers = session, []
        request = {"definition": definition, "context": dict(FIX["context"], cwd=self.repo)}
        if rehearsal:
            request["rehearsal"] = True  # a rehearsal runs no step DevStride runs either
        self.result = self.call("start", dict(request, **more))
        self.answer = self.result[1]

    def written(self):
        folder = os.path.join(self.cache, "devstride-plugin", "workflows")
        return sorted(os.listdir(folder)) if os.path.isdir(folder) else []

    def call(self, command, request, session=None):
        env = dict((k, v) for k, v in os.environ.items() if k not in ("CLAUDE_CODE_SESSION_ID", "CODEX_THREAD_ID"))
        env["XDG_CACHE_HOME"] = self.cache
        request = dict(request, session=session or self.session)
        done = subprocess.run([sys.executable, "-B", os.path.join(self.root, RUNNER), command], input=json.dumps(request),
                              capture_output=True, text=True, env=env, cwd=self.repo)
        answer = told(json.loads(done.stdout), self.cache) if done.returncode == 0 else None
        if answer is not None:
            self.answers.append(answer)
        return done.returncode, answer, done.stdout, done.stderr


def refused(result, code):
    rc, _, out, err = result
    return rc == 2 and out == "" and re.match(r"^workflow: %s: [^\n]+\n$" % re.escape(code), err) is not None


def gated(edits=None):
    definition = copy.deepcopy(FIX["definitions"]["build"])
    for phase in definition["phases"]:
        for at, step in enumerate(phase["steps"]):
            if step["id"] == "local-checks":
                phase["steps"].insert(at + 1, copy.deepcopy(GATE))
                break
    gate = next(step for phase in definition["phases"] for step in phase["steps"] if step["id"] == "approve")
    for key, value in (edits or {}).items():
        if value is None:
            gate.pop(key)
        else:
            gate[key] = value
    return definition


# --- an approval step: DevStride runs it, never this runner ----------------------------------------
def fetched_as_theirs(definition):
    """The tracker's answer for the item: this definition, whole, with its fingerprint."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("report_of", os.path.join(ROOT, "skills/build-item/scripts/workflow_report.py"))
    report = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(report)
    return {"organizationId": "org-1", "skills": [],
            "match": {"workflowId": "our-build", "name": "Our build", "version": 3, "startsWhen": definition["startsWhen"],
                      "minPluginVersion": definition["minPluginVersion"], "hash": report.definition_hash(definition), "definition": definition}}


for rehearsal in (False, True):
    plain = Driver(gated(), rehearsal=rehearsal)
    check("an approval step handed to start%s is refused (engine-only), saying DevStride runs it, and nothing is written"
          % (" in a rehearsal" if rehearsal else ""),
          refused(plain.result, "engine-only") and "DevStride runs this step" in plain.result[3] and plain.written() == [],
          (plain.result[3], plain.written()))
handed = Driver(gated(), rehearsal=False)
path = os.path.join(fresh("definition"), "gated.json")
with open(path, "w") as out:
    json.dump(gated(), out)
result = handed.call("start", {"definitionFile": path, "context": dict(FIX["context"], cwd=handed.repo)})
check("... also when it comes from a file", refused(result, "engine-only") and handed.written() == [], result[3])
theirs = Driver(FIX["definitions"]["build"], rehearsal=False, fetched=fetched_as_theirs(gated()))
check("... and when the tracker answers with one: refused, never the built-in workflow without the approval",
      refused(theirs.result, "engine-only") and theirs.written() == [], theirs.result[3])
plain = Driver(gated({"answerers": None, "changesGoTo": "build"}))
check("an approval step that names where changes go back to is refused the same way", refused(plain.result, "engine-only"), plain.result[3])
for label, edits, code in (
        ("a gate that runs a skill", {"run": {"source": "builtin", "ref": "claim-story", "version": None}}, "unsupported-gate"),
        ("a gate that runs a repository file", {"run": {"source": "repo", "ref": "docs/check.md", "version": None}}, "unsupported-gate"),
        ("a gate switched off", {"run": {"source": "off", "ref": None, "version": None}}, "unsupported-gate"),
        ("a gate with another contract", {"contract": "custom@1"}, "unsupported-gate"),
        ("an approval@1 step that is not a gate", {"kind": "step", "answerers": None}, "unsupported-gate"),
        ("a gate that carries on after a failure", {"onFail": "continue"}, "unsupported-on-fail"),
        ("a manual gate", {"when": {"mode": "manual", "condition": None}}, "unsupported-when"),
        ("a gate that runs only when a condition holds, which DevStride runs", {"when": {"mode": "condition", "condition": "has-repository"}},
         "engine-only"),
        ("more than 20 answerers", {"answerers": [{"kind": "person", "username": "user%d" % n} for n in range(21)]}, "bad-schema"),
        ("an answerer of an unknown kind", {"answerers": [{"kind": "everyone"}]}, "bad-schema"),
        ("a role answerer without its role", {"answerers": [{"kind": "role"}]}, "bad-schema"),
        ("a changesGoTo that names no step", {"changesGoTo": 7}, "bad-schema")):
    attempt = Driver(gated(edits))
    check("start refuses %s (%s)" % (label, code), refused(attempt.result, code), attempt.result[3])
for label, key, value in (("answerers", "answerers", [{"kind": "edit-access"}]), ("changesGoTo", "changesGoTo", "build")):
    plain = copy.deepcopy(FIX["definitions"]["build"])
    plain["phases"][0]["steps"][0][key] = value
    attempt = Driver(plain, rehearsal=False)
    check("%s on a step that is neither an approval step nor a step done by hand is refused (unsupported-answerers), and nothing is written"
          % label, refused(attempt.result, "unsupported-answerers") and attempt.written() == [], attempt.result[3])

# --- a step a person does by hand: DevStride runs it, never this runner ----------------------------
CHECK = {"id": "by-hand", "name": "Try the export by hand", "summary": "Export one board to CSV and open it.", "contract": "checkpoint@1",
         "kind": "step", "run": {"source": "builtin", "ref": "checkpoint", "version": None}, "when": {"mode": "manual", "condition": None},
         "onFail": "stop", "answerers": [{"kind": "item-owner"}]}


def with_step(step, after="local-checks"):
    definition = copy.deepcopy(FIX["definitions"]["build"])
    for phase in definition["phases"]:
        for at, one in enumerate(phase["steps"]):
            if one["id"] == after:
                phase["steps"].insert(at + 1, copy.deepcopy(step))
                return definition


def checked(on_fail="stop"):
    return with_step(dict(CHECK, onFail=on_fail))


for label, edits, code in (
        ("a checkpoint run by a skill", {"run": {"source": "builtin", "ref": "sync-base", "version": None}}, "unsupported-checkpoint"),
        ("a checkpoint that always runs", {"when": {"mode": "always", "condition": None}}, "unsupported-checkpoint"),
        ("a manual step with another contract", {"contract": "custom@1"}, "unsupported-checkpoint")):
    definition = checked()
    for phase in definition["phases"]:
        for one in phase["steps"]:
            if one["id"] == "by-hand":
                one.update(copy.deepcopy(edits))
                if one["when"]["mode"] != "manual":
                    one.pop("answerers")  # answerers belong to a gate or a manual step only (bad-schema otherwise)
    attempt = Driver(definition)
    check("start refuses %s (%s)" % (label, code), refused(attempt.result, code), attempt.result[3])
for label, definition in (("a blocking checkpoint", checked()), ("a checkpoint the run does not wait for", checked("continue"))):
    for rehearsal in (False, True):
        attempt = Driver(definition, rehearsal=rehearsal)
        check("%s handed to start%s is refused (engine-only), saying DevStride runs it, and nothing is written"
              % (label, " in a rehearsal" if rehearsal else ""),
              refused(attempt.result, "engine-only") and "a step a person does by hand: DevStride runs this step" in attempt.result[3]
              and attempt.written() == [], attempt.result[3])
handed = Driver(checked(), rehearsal=False)
path = os.path.join(fresh("definition"), "checked.json")
with open(path, "w") as out:
    json.dump(checked(), out)
result = handed.call("start", {"definitionFile": path, "context": dict(FIX["context"], cwd=handed.repo)})
check("... also when it comes from a file", refused(result, "engine-only") and handed.written() == [], result[3])
theirs = Driver(FIX["definitions"]["build"], rehearsal=False, fetched=fetched_as_theirs(checked()))
check("... and when the tracker answers with one: refused, never the built-in workflow in its place",
      refused(theirs.result, "engine-only") and theirs.written() == [], theirs.result[3])

# --- a step on a condition, and a step the run carries on past: DevStride runs them ------------------
SYNC_ON = {"id": "notes", "name": "Write the notes", "summary": "", "contract": "sync@1", "kind": "step",
           "run": {"source": "builtin", "ref": "sync-base", "version": None}, "when": {"mode": "always", "condition": None}, "onFail": "stop"}


def sync_edited(**edits):
    definition = copy.deepcopy(FIX["definitions"]["build"])
    for phase in definition["phases"]:
        for one in phase["steps"]:
            if one["contract"] == "sync@1":
                one.update(copy.deepcopy(edits))
    return definition


for label, definition, wording in (
        ("a step that runs only when its condition holds", sync_edited(when={"mode": "condition", "condition": "!touches:**/*.md"}),
         "runs only when its condition holds: DevStride decides this step"),
        ("a step on a condition outside the grammar", sync_edited(when={"mode": "condition", "condition": "branch:main"}),
         "runs only when its condition holds"),
        ("a step on a condition that names none", sync_edited(when={"mode": "condition", "condition": None}),
         "runs only when its condition holds"),
        ("a step the run carries on past when it fails", sync_edited(onFail="continue"), "carries on when it fails: DevStride runs this step")):
    for rehearsal in (False, True):
        attempt = Driver(definition, rehearsal=rehearsal)
        check("%s handed to start%s is refused (engine-only), and nothing is written" % (label, " in a rehearsal" if rehearsal else ""),
              refused(attempt.result, "engine-only") and wording in attempt.result[3] and attempt.written() == [], attempt.result[3])
theirs = Driver(FIX["definitions"]["build"], rehearsal=False, fetched=fetched_as_theirs(sync_edited(onFail="continue")))
check("an organization's workflow with one is refused the same way, never the built-in workflow in its place",
      refused(theirs.result, "engine-only") and theirs.written() == [], theirs.result[3])
kept = Driver(sync_edited(when={"mode": "always", "condition": "review-path:fast"}), rehearsal=False)
check("a condition on a step that always runs is kept and never read: the run starts",
      kept.answer is not None and kept.answer["action"] == "run", kept.result[3])
for label, edits, code in (
        ("the review made conditional", {"when": {"mode": "condition", "condition": "review-path:fast"}}, "required-not-always"),
        ("the review done by hand", {"when": {"mode": "manual", "condition": None}}, "required-not-always"),
        ("the review carried on past", {"onFail": "continue"}, "required-not-stop")):
    definition = copy.deepcopy(FIX["definitions"]["build"])
    for phase in definition["phases"]:
        for one in phase["steps"]:
            if one["contract"] == "review@1":
                one.update(copy.deepcopy(edits))
    attempt = Driver(definition, rehearsal=False)
    check("a step every workflow runs is still refused as before, never engine-only: %s (%s)" % (label, code),
          refused(attempt.result, code), attempt.result[3])
BEHAVIORS = {"id": "behaviors-covered", "name": "Report the behaviors no test names", "summary": "", "contract": "behaviors-covered@1",
             "kind": "step", "run": {"source": "builtin", "ref": "behaviors-covered", "version": None},
             "when": {"mode": "always", "condition": None}, "onFail": "continue"}
build = Driver(with_step(BEHAVIORS), rehearsal=False)
check("the behaviors report, which carries on past its own failure in the built-in Build, still starts here",
      build.answer is not None and build.answer["action"] == "run", build.result[3])

PY
OUT="$(python3 -B "$WORK/cases.py" "$ROOT" "$WORK" 2>&1)"; RC=$?
printf '%s\n' "$OUT" | sed 's/^/  /'
N="$(printf '%s\n' "$OUT" | grep -c '^ok')"
if [ $RC -ne 0 ] || printf '%s\n' "$OUT" | grep -q '^FAIL'; then bad "a case failed or the script did not finish (exit $RC)"
elif [ "$N" -lt 40 ]; then bad "only $N cases ran, expected at least 40"
else ok "(all $N cases passed)"; fi
exit $FAIL
