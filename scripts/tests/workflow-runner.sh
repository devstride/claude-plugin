#!/bin/bash
# Tests for skills/run-workflow/scripts/workflow.py, the step runner: every case in
# skills/run-workflow/scripts/workflow-fixtures.json, the refusal contract (exit 2, exactly one
# `workflow:` line, nothing on stdout, never a traceback), and a run driven end to end with
# canned step answers. Everything happens in a throwaway directory: its own cache folder, copies
# of the plugin whose step skills are placeholders, and small git
# repositories for the proof cases. No network.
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
import ast, base64, copy, hashlib, importlib.util, json, os, re, shutil, stat, subprocess, sys, time

ROOT, WORK, SECTION = sys.argv[1], sys.argv[2], sys.argv[3]
RUNNER = "skills/run-workflow/scripts/workflow.py"
FIX = json.load(open(os.path.join(ROOT, "skills/run-workflow/scripts/workflow-fixtures.json"), encoding="utf-8"))
REAL_CATALOG = json.load(open(os.path.join(ROOT, "schemas/step-contracts.json"), encoding="utf-8"))
PENDING = ["claim-story", "story-lifecycle", "risk-check", "local-checks", "review-story", "merge-story",
           "capture-findings", "sync-base"]
CODES = ["bad-schema", "duplicate-step-id", "unknown-contract", "unknown-contract-major", "requires-missing",
         "requires-not-earlier", "required-not-always", "required-not-stop", "required-off", "skill-missing",
         "plugin-too-old", "repository-required", "unsupported-gate", "unsupported-when", "unsupported-source", "library-version",
         "unsupported-on-fail", "credential-in-definition", "unsupported-checkpoint", "engine-only", "unsupported-answerers"]
# skill-dormant needs a catalog that lists a dormant step skill: workflow-combined.sh (6) refuses one.
OFF = {"source": "off", "ref": None, "version": None}
counter, made = [0], [0]


def check(label, good, detail=""):
    counter[0] += 1
    print(("ok   " if good else "FAIL ") + label + ("" if good else " -> %s" % (detail,)))
    return good


def load(root=ROOT):
    spec = importlib.util.spec_from_file_location("workflow_under_test", os.path.join(root, RUNNER))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    module.load_helpers()
    return module


def load_driver():
    """The scenario driver: the stand-in tracker, the scripted World, the schema check and the outbox reader."""
    spec = importlib.util.spec_from_file_location("run_scenarios", os.path.join(ROOT, "scripts/tests/run_scenarios.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


SC, SEEN = load_driver(), {}
SCHEMA = SC.read_json(SC.SCHEMA)
HISTORY_LINE = "This run's history is not reaching DevStride yet; the run carries on, and the history is sent once DevStride can be reached."


def stand_in_catalog():
    catalog = copy.deepcopy(REAL_CATALOG)
    catalog["contracts"].update(copy.deepcopy(FIX["catalogs"]["standIn"]["contracts"]))
    for name, satisfiers in FIX["catalogs"]["standIn"]["satisfiedBy"].items():
        catalog["contracts"][name]["satisfiedBy"] = list(satisfiers)
    return catalog


def plugin_copy(name, catalog=None):
    """A copy of the plugin whose Build step skills are placeholders."""
    root = os.path.join(WORK, name)
    if os.path.isdir(root):
        return root
    for folder in (".claude-plugin", "schemas", "skills/run-workflow/scripts", "skills/build-item/scripts"):
        os.makedirs(os.path.join(root, folder))
    shutil.copy(os.path.join(ROOT, ".claude-plugin/plugin.json"), os.path.join(root, ".claude-plugin/plugin.json"))
    for path in (RUNNER, "skills/build-item/scripts/workflow_report.py", "skills/build-item/scripts/claim_record.py",
                 "skills/build-item/scripts/devstride_connection.py", "skills/build-item/scripts/session_stop.py",
                 "skills/build-item/scripts/portable.py", "skills/build-item/scripts/reporter_credential.py"):
        shutil.copy(os.path.join(ROOT, path), os.path.join(root, path))
    with open(os.path.join(root, "schemas/step-contracts.json"), "w", encoding="utf-8") as out:
        json.dump(catalog or REAL_CATALOG, out)
    for skill in ("branch-feature", "ultracode-build"):
        os.makedirs(os.path.join(root, "skills", skill))
        shutil.copy(os.path.join(ROOT, "skills", skill, "SKILL.md"), os.path.join(root, "skills", skill, "SKILL.md"))
    for skill in PENDING + ["stand-in"]:
        os.makedirs(os.path.join(root, "skills", skill))
        with open(os.path.join(root, "skills", skill, "SKILL.md"), "w") as out:
            out.write("---\nname: %s\n---\nA placeholder for a step skill.\n" % skill)
    return root


def raised_redo_catalog():
    catalog = copy.deepcopy(REAL_CATALOG)
    catalog["contracts"]["local-checks@1"]["maxAutoRedo"] = 8
    return catalog


def merge_catalog(**change):
    """The real catalog with the merge's REFRESHED class, or its maxAutoRedo, changed."""
    catalog = copy.deepcopy(REAL_CATALOG)
    merge = catalog["contracts"]["merge@1"]
    if "refreshed" in change:
        next(v for v in merge["verdict"]["values"] if v["value"] == "REFRESHED")["class"] = change["refreshed"]
    if "maxAutoRedo" in change:
        merge["maxAutoRedo"] = change["maxAutoRedo"]
    return catalog


def roots(which):
    if which == "real":
        return ROOT
    if which == "raisedRedo":
        return plugin_copy("plugin-raised-redo", raised_redo_catalog())
    if which == "rewind":
        return plugin_copy("plugin-rewind", merge_catalog(refreshed="rewind:local-checks@1"))
    if which == "rewindNowhere":
        return plugin_copy("plugin-rewind-nowhere", merge_catalog(refreshed="rewind:hotfix-branch@1"))
    if which == "countedRedo":
        return plugin_copy("plugin-counted-redo", merge_catalog(maxAutoRedo=6))
    return plugin_copy("plugin-stand-in", stand_in_catalog()) if which == "standIn" else plugin_copy("plugin")


def fresh(name):
    made[0] += 1
    path = os.path.join(WORK, "%s-%s-%d" % (SECTION, name, made[0]))
    os.makedirs(path)
    return path


def cli(root, command, request, cache, cwd=None, session="s1", raw=None, env=None):
    """Run one command. Returns (exit code, the answer or None, stdout, stderr).

    The runner hands out no step reports: it journals one event a transition and sends them itself.
    Here there is no DevStride to send to (this file's first lines see to that), so every event stays
    in the run's outbox, and `reports` on an answer below is NOT the runner's: it is what that one
    command journaled (absent when it journaled nothing), read from the outboxes and laid out one run
    at a time as a person is shown it
    (run_scenarios.py `journaled`): {runId, sessionId, itemNumber?, repository?, definition?, events,
    reports: [a row for each event that changes a step], run?: {outcome, endedAt}}."""
    extra = env or {}
    env = dict((k, v) for k, v in os.environ.items() if k not in ("CLAUDE_CODE_SESSION_ID", "CODEX_THREAD_ID"))
    env.update(extra)
    env["XDG_CACHE_HOME"] = cache
    if raw is None:
        request = dict(request)
        request.setdefault("session", session)
        raw = json.dumps(request)
    done = subprocess.run([sys.executable, "-B", os.path.join(root, RUNNER)] + ([command] if command else []),
                          input=raw, capture_output=True, text=True, env=env, cwd=cwd or WORK)
    answer = None
    if done.returncode == 0:
        answer = json.loads(done.stdout)
        if isinstance(answer, dict):
            if "reports" in answer:
                raise AssertionError("the runner handed out step reports: %s" % done.stdout[:300])
            told = SC.journaled(cache, SEEN)
            if told:
                answer["reports"] = told
    return done.returncode, answer, done.stdout, done.stderr


def refused(result, code):
    rc, _, out, err = result
    return rc == 2 and out == "" and re.match(r"^workflow: %s: [^\n]+\n$" % re.escape(code), err) is not None and "Traceback" not in err


def edit(definition, edits):
    definition = copy.deepcopy(definition)

    def find(step_id):
        for phase in definition["phases"]:
            for at, step in enumerate(phase["steps"]):
                if step["id"] == step_id:
                    return phase["steps"], at
        raise KeyError(step_id)

    def put(target, path, value):
        for key in path[:-1]:
            target = target[key]
        target[path[-1]] = value

    for change in edits:
        op = change["op"]
        if op == "replace":
            return copy.deepcopy(change["value"])
        if op == "top":
            put(definition, change["path"], copy.deepcopy(change["value"]))
        elif op == "drop":
            target = definition
            for key in change["path"][:-1]:
                target = target[key]
            del target[change["path"][-1]]
        elif op == "repeat":
            target = definition
            for key in change["path"]:
                target = target[key]
            first = target[0]
            target[:] = [first] + [dict(copy.deepcopy(first), id="%s-%d" % (first["id"], n)) for n in range(2, change["count"] + 1)]
        elif op == "set":
            steps, at = find(change["step"])
            put(steps[at], change["path"], copy.deepcopy(change["value"]))
        elif op == "remove":
            steps, at = find(change["step"])
            del steps[at]
        elif op == "move":
            steps, at = find(change["step"])
            moved = steps.pop(at)
            steps, at = find(change["after"])
            steps.insert(at + 1, moved)
        elif op == "add":
            steps, at = find(change["after"])
            steps.insert(at + 1, copy.deepcopy(change["value"]))
    return definition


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


def new_repo(remote=None):
    """A repository on a branch called feature, one commit ahead of main."""
    repo = fresh("repo")
    git(repo, "init", "-q")
    git(repo, "checkout", "-q", "-b", "main")
    commit(repo, "readme.txt", "one\n", "first")
    # origin/main follows main: the base a risk check screens against, with no remote to fetch.
    git(repo, "symbolic-ref", "refs/remotes/origin/main", "refs/heads/main")
    git(repo, "checkout", "-q", "-b", "feature")
    commit(repo, "export.txt", "export\n", "add the export")
    if remote:
        git(repo, "remote", "add", "origin", remote)
    return repo


# Ordinary text that only looks like a credential: each survives as evidence, a name, a summary,
# a refusal and a question.
LOOKALIKES = ["password_reset.py: 12 passed", "auth/token.py:40: unused import", "Token: 911", "token_count=12", "has_token=true",
              "secret-scanner: clean", "api_key_rotation: 0 failures", "Rotate the token: weekly", "Authorization: header is now checked"]
DIFF = ["diff", "--no-color", "--no-ext-diff", "--no-textconv", "--no-relative", "--src-prefix=a/", "--dst-prefix=b/",
        "--ignore-submodules=none", "--unified=3", "--no-renames", "--diff-algorithm=myers", "--inter-hunk-context=0"]


def facts(repo, base="main"):
    """What a step skill reports about the repository, computed the way the runner checks it."""
    diff = git(repo, *(DIFF + [base + "...HEAD", "--"]))
    patch = git(repo, "patch-id", "--verbatim", stdin=diff).decode().split()
    return {"head": git(repo, "rev-parse", "HEAD").decode().strip(),
            "tree": git(repo, "rev-parse", "HEAD^{tree}").decode().strip(),
            "patchId": patch[0] if patch else ""}


def canned(contract, repo=None, **change):
    """The passing answer for a contract, its result changed by `change` (a dotted key: value)."""
    text = FIX["outputs"][contract]
    for key, value in (facts(repo) if repo else {"head": "h", "tree": "t", "patchId": "p"}).items():
        text = text.replace("{%s}" % key, value)
    if change:
        head, _, block = text.partition("```json\n")
        result = json.loads(block.split("```")[0])
        for path, value in change.items():
            target = result
            keys = path.split(".")
            for key in keys[:-1]:
                target = target.setdefault(key, {})
            target[keys[-1]] = value
        text = head + "```json\n" + json.dumps(result) + "\n```\n"
    return text


class Driver:
    """Starts a run and answers its steps with the canned outputs."""

    def __init__(self, which="fixture", definition="build", edits=(), context=None, repo=None, session="s1", plain=False, fetched=None):
        self.root = roots(which)
        self.cache = fresh("cache")
        self.repo = None if plain else (repo or new_repo())
        self.cwd = self.repo or fresh("plain")
        self.session = session
        self.answers = []
        request = {"definition": edit(FIX["definitions"][definition], edits),
                   "context": dict(FIX["context"], cwd=self.cwd, **(context or {}))}
        if fetched is not None:
            request["fetched"] = fetched
        self.result = self.call("start", request)
        self.answer = self.result[1]

    def call(self, command, request, session=None):
        result = cli(self.root, command, request, self.cache, cwd=self.cwd, session=session or self.session)
        if result[1] is not None:
            self.answers.append(result[1])
        return result

    def done(self, output=None, **change):
        step = self.answer["step"]
        if output is None:
            output = canned(step["contract"], self.repo, **change)
        self.result = self.call("done", {"item": "I123", "stepId": step["id"], "attempt": step["attempt"], "output": output})
        self.answer = self.result[1]
        return self.answer

    def done_by_hand(self, step_id, attempt, output=None):
        """Report a stopped step again, repaired by hand, with its passing answer."""
        contract = next(step["contract"] for phase in FIX["definitions"]["build"]["phases"] for step in phase["steps"] if step["id"] == step_id)
        self.result = self.call("done", {"item": "I123", "stepId": step_id, "attempt": attempt, "output": output or canned(contract, self.repo)})
        self.answer = self.result[1]
        return self.answer

    def next(self):
        self.result = self.call("next", {"item": "I123"})
        self.answer = self.result[1]
        return self.answer

    def until(self, step_id):
        """Answer steps until `step_id` is the one issued (or the run stops or ends)."""
        while self.answer and self.answer["action"] == "run" and self.answer["step"]["id"] != step_id:
            self.done()
        return self.answer

    def to_end(self):
        return self.until(None)

    def state(self, session=None, item="I123"):
        path = os.path.join(self.cache, "devstride-plugin", "workflows", "%s.%s.json" % (session or self.session, item))
        with open(path) as handle:
            return json.load(handle)

    def state_path(self, session=None, item="I123"):
        return os.path.join(self.cache, "devstride-plugin", "workflows", "%s.%s.json" % (session or self.session, item))

    def step_reports(self, answers=None):
        return [report for answer in (answers or self.answers) for call in answer.get("reports", []) for report in call.get("reports", [])]


def is_run(answer, step_id, attempt=None):
    return (answer is not None and answer.get("action") == "run" and answer["step"]["id"] == step_id
            and (attempt is None or answer["step"]["attempt"] == attempt))


def is_stopped(answer, kind, step_id=None):
    return (answer is not None and answer.get("action") == "stopped" and answer["kind"] == kind
            and (step_id is None or answer["stepId"] == step_id))


def closes(answer, outcome):
    calls = answer.get("reports", [])
    return bool(calls) and calls[-1].get("run", {}).get("outcome") == outcome


def ends_run(answer):
    """Whether any report in the answer ends the run."""
    return any("run" in call for call in answer.get("reports", []))


# --- sections ---------------------------------------------------------------------------------

def section_catalog():
    module = load()
    real = module.check_catalog(REAL_CATALOG)
    check("the shipped catalog is sound", real == [], real)
    pinned = {
        "build": ["claim@1", "start@1", "branch@1", "build@1", "risk-check@1", "local-checks@1", "behaviors-covered@1", "review@1", "merge@1",
                  "complete@1", "capture@1", "sync@1"],
        "plan": ["session-model@1", "plan-orient@1", "plan-ground@1", "plan-discovery@1", "plan-sign-off-record@1",
                 "plan-draft@1", "plan-draft-approval@1", "plan-create@1", "plan-wire@1", "rationalize-gantt@1",
                 "plan-number@1", "plan-hand-off@1"],
        "rebalance": ["session-model@1", "rebalance-gates@1", "plan-ground@1", "rebalance-partition@1", "rebalance-proposal@1",
                      "rebalance-probe@1", "rebalance-successors@1", "rebalance-rewire@1", "rebalance-renumber@1",
                      "rebalance-archive@1", "rebalance-marker@1", "rationalize-gantt@1", "rebalance-report@1"],
    }
    for name, contracts in pinned.items():
        shipped = json.load(open(os.path.join(ROOT, "workflows", name + ".json"), encoding="utf-8"))
        steps = [step["contract"] for phase in shipped["phases"] for step in phase["steps"]]
        check("the shipped %s workflow names its pinned contracts, in order" % name, steps == contracts, steps)
    hotfix = json.load(open(os.path.join(ROOT, "workflows", "hotfix.json"), encoding="utf-8"))
    hotfix_contracts = [step["contract"] for phase in hotfix["phases"] for step in phase["steps"]]
    release_contracts = set()
    for name in ("release", "release-cut-to-deploy", "release-merge-and-deploy", "release-single-hop", "release-docs", "release-notes", "release-post-deploy"):
        shipped = json.load(open(os.path.join(ROOT, "workflows", name + ".json"), encoding="utf-8"))
        release_contracts |= set(step["contract"] for phase in shipped["phases"] for step in phase["steps"])
    # approval@1 and checkpoint@1: a gate and a step a person does by hand, which no shipped workflow holds
    standalone = {"custom@1", "splice@1", "approval@1", "checkpoint@1"}
    expected = set(c for contracts in pinned.values() for c in contracts) | set(hotfix_contracts) | release_contracts | standalone
    check("the shipped catalog holds the Build, Plan, Rebalance, Hotfix and Release contracts plus custom@1, splice@1, approval@1 and checkpoint@1, and nothing else",
          set(REAL_CATALOG["contracts"]) == expected, sorted(set(REAL_CATALOG["contracts"]) ^ expected))
    skill = lambda n: REAL_CATALOG["contracts"][n]["builtinSkill"]
    release_only = sorted(release_contracts - set(hotfix_contracts))
    check("the Release contracts: 58, every one served by release-steps or an existing seam step",
          len(release_only) == 58 and all(skill(n) in ("release-steps", "classify-release", "pre-ship", "pre-merge-check", "post-deploy") for n in release_only), release_only)
    satisfied = {name: entry["satisfiedBy"] for name, entry in REAL_CATALOG["contracts"].items() if "satisfiedBy" in entry}
    check("the satisfiers shipped: the Hotfix and Rebalance ones, the production merge, a found merged release and a promotion for the hotfix merge, and the final-gate recheck for the go-ahead",
          satisfied == {"branch@1": ["hotfix-branch@1"], "build@1": ["hotfix-fix@1"], "plan-wire@1": ["rebalance-rewire@1"],
                        "hotfix-merge@1": ["production-merge@1", "merged-release@1", "promote@1"], "owner-go-ahead@1": ["owner-go-ahead-recheck@1"]}, satisfied)
    standin = module.check_catalog(stand_in_catalog())
    check("the fixture catalog, where stand-in@1 satisfies build@1, is sound", standin == [], standin)

    def variant(case):
        catalog = copy.deepcopy(REAL_CATALOG if case["base"] == "real" else stand_in_catalog())
        for change in case["edits"]:
            if "copy" in change:
                source = catalog
                for key in change["copy"]:
                    source = source[key]
                path, value = change["to"], copy.deepcopy(source)
            else:
                path, value = change["set"], copy.deepcopy(change["value"])
            target = catalog
            for key in path[:-1]:
                target = target[key]
            target[path[-1]] = value
        return module.check_catalog(catalog)

    for case in FIX["catalogs"]["faults"]:
        faults = variant(case)
        check("catalog fault: %s -> %s" % (case["name"], case["expect"]),
              any(fault.startswith(case["expect"] + ": ") for fault in faults), faults)
    for case in FIX["catalogs"]["sound"]:
        faults = variant(case)
        check("catalog sound: %s" % case["name"], faults == [], faults)
    # requiresAfter: a requirement met only by a step after another contract's nearest step. In the
    # build order the risk check comes after the build and before the local checks.
    def order_refusal(after):
        ordered = copy.deepcopy(REAL_CATALOG)
        ordered["contracts"]["merge@1"]["requiresAfter"] = {"risk-check@1": [after]}
        faults = module.check_catalog(ordered)
        try:
            module.validate_definition(FIX["definitions"]["build"], ordered["contracts"], "99.0.0", True)
            return faults, None
        except module.Refuse as error:
            return faults, error.code
    check("start: a requirement met after the step it must follow is accepted, before it -> requires-not-after",
          (order_refusal("build@1"), order_refusal("local-checks@1")) == (([], None), ([], "requires-not-after")),
          (order_refusal("build@1"), order_refusal("local-checks@1")))
    check("an empty catalog is refused", module.check_catalog({"schema": 1, "contracts": {}}) != [])
    check("a catalog of another schema is refused", module.check_catalog(dict(REAL_CATALOG, schema=2)) != [])
    # a plugin whose catalog is unsound runs nothing
    broken = copy.deepcopy(REAL_CATALOG)
    broken["contracts"]["sync@1"]["requires"] = ["deploy@1"]
    root = plugin_copy("plugin-broken", broken)
    rc, _, out, err = cli(root, "next", {}, fresh("cache"))
    check("an unsound catalog stops every command (exit 1, one line)", rc == 1 and out == "" and err.startswith("workflow: internal-error: ") and err.count("\n") == 1 and "Traceback" not in err, (rc, err))


def section_validation():
    seen = set()
    repo, plain = new_repo(), fresh("plain")
    for case in FIX["validation"]:
        root, cache = roots(case["root"]), fresh("cache")
        cwd = repo if case["git"] else plain

        def start(edits):
            request = {"definition": edit(FIX["definitions"][case["definition"]], edits), "context": dict(FIX["context"], cwd=cwd)}
            if case.get("rehearsal"):
                request["rehearsal"] = True  # a rehearsal never runs a step only DevStride runs
            return cli(root, "start", request, cache, cwd=cwd)

        result = start(case["edits"])
        if case["expect"] == "ok":
            good = result[0] == 0 and result[1]["action"] == "run" and re.match(r"^[0-9a-f]{32}$", result[1]["runId"]) is not None
        else:
            seen.add(case["expect"])
            wrote = os.path.isdir(os.path.join(cache, "devstride-plugin", "workflows")) and os.listdir(os.path.join(cache, "devstride-plugin", "workflows"))
            good = refused(result, case["expect"]) and not wrote
            if good and "sameAsOriginal" in case:
                good = refused(start(case["sameAsOriginal"]), case["expect"])
        check("start: %s -> %s" % (case["name"], case["expect"]), good, (result[0], result[3].strip()))
    check("every validation code has a case", seen == set(CODES), sorted(set(CODES) ^ seen))
    # the refusal contract of the command line itself
    cache = fresh("cache")
    for label, command, raw in (("an unknown command", "explode", "{}"), ("no command", None, "{}"), ("a request that is not JSON", "next", "not json"),
                                ("a request that is a list", "next", "[]"), ("a session that is a path", "next", '{"session": "../x"}'),
                                ("an item that is not an item number", "next", '{"session": "s1", "item": "../../x"}'),
                                ("a run id that is not one", "next", '{"session": "s1", "runId": "zz"}'),
                                ("a clock that is not a time", "next", '{"session": "s1", "now": "noon"}')):
        check("refused: %s" % label, refused(cli(ROOT, command, None, cache, raw=raw), "bad-request"))
    check("refused: no run to continue", refused(cli(ROOT, "next", {}, cache), "no-run"))
    for label, request in (("both a definition and a file", {"definition": {}, "definitionFile": "x", "context": {}}),
                           ("neither a definition nor a file", {"context": {}}),
                           ("no context", {"definition": FIX["definitions"]["claim-only"]}),
                           ("a working directory that does not exist", {"definition": FIX["definitions"]["claim-only"], "context": dict(FIX["context"], cwd=os.path.join(WORK, "nowhere"))})):
        check("refused: start with %s" % label, refused(cli(roots("fixture"), "start", request, cache), "bad-request"))
    check("refused: a definition file that does not exist", refused(cli(roots("fixture"), "start", {"definitionFile": os.path.join(WORK, "none.json"), "context": FIX["context"]}, cache), "definition-unreadable"))
    big = os.path.join(WORK, "big.json")
    with open(big, "w") as out:
        out.write(json.dumps(dict(FIX["definitions"]["claim-only"], name="x" * (257 * 1024))))
    check("refused: a definition file over 256 KB", refused(cli(roots("fixture"), "start", {"definitionFile": big, "context": FIX["context"]}, cache), "definition-unreadable"))
    small = os.path.join(WORK, "claim-only.json")
    with open(small, "w") as out:
        json.dump(FIX["definitions"]["claim-only"], out)
    rc, answer, _, err = cli(roots("fixture"), "start", {"definitionFile": small, "context": FIX["context"]}, cache)
    check("a definition file is read", rc == 0 and is_run(answer, "claim", 1), err)
    context = dict(FIX["context"])
    del context["goal"]
    result = cli(roots("fixture"), "start", {"definition": FIX["definitions"]["build"], "context": dict(context, cwd=repo)}, fresh("cache"), cwd=repo)
    check("refused: a context that lacks what a step is handed", refused(result, "context-missing"), result[3])
    # the plugin as released starts its own shipped Build definition (the whole run: build-workflow-run.sh)
    rc, answer, _, err = cli(ROOT, "start", {"definitionFile": os.path.join(ROOT, "workflows", "build.json"), "context": dict(FIX["context"], cwd=repo)}, fresh("cache"), cwd=repo)
    check("the released plugin starts workflows/build.json at its claim step", rc == 0 and is_run(answer, "claim", 1), err)
    # a refusal never echoes what looks like a credential
    edits = [{"op": "set", "step": "sync", "path": ["run", "ref"], "value": "gh" + "p_abcdefghijklmnop"}]
    result = cli(roots("fixture"), "start", {"definition": edit(FIX["definitions"]["build"], edits), "context": dict(FIX["context"], cwd=repo)}, fresh("cache"), cwd=repo)
    check("a step skill named like a token is refused by where it is, never echoed",
          refused(result, "credential-in-definition") and "gh" + "p_abcdef" not in result[3] and "phases[3].steps[3].run.ref" in result[3], result[3])
    edits = [{"op": "top", "path": ["auth"], "value": {"password": "huntertwo"}}]
    result = cli(roots("fixture"), "start", {"definition": edit(FIX["definitions"]["build"], edits), "context": dict(FIX["context"], cwd=repo)}, fresh("cache"), cwd=repo)
    check("a credential-named key holding a credential-shaped value is refused, never echoed",
          refused(result, "credential-in-definition") and "huntertwo" not in result[3], result[3])
    for line in LOOKALIKES:
        edits = [{"op": "set", "step": "build", "path": ["name"], "value": line}, {"op": "set", "step": "review", "path": ["summary"], "value": line}]
        result = cli(roots("fixture"), "start", {"definition": edit(FIX["definitions"]["build"], edits), "context": dict(FIX["context"], cwd=repo)}, fresh("cache"), cwd=repo)
        check("a step name and summary that only look like a credential are run: %s" % line, result[0] == 0 and is_run(result[1], "claim", 1), result[3])
    for step_id in ("rotate-token", "client-secret", "reset-password"):
        edits = [{"op": "set", "step": "sync", "path": ["run", "ref"], "value": "no-such-skill"}, {"op": "set", "step": "sync", "path": ["id"], "value": step_id}]
        result = cli(roots("fixture"), "start", {"definition": edit(FIX["definitions"]["build"], edits), "context": dict(FIX["context"], cwd=repo)}, fresh("cache"), cwd=repo)
        check("a refusal naming the step %s is shown as it is" % step_id, refused(result, "skill-missing") and step_id in result[3] and "not shown" not in result[3], result[3])
    run = Driver(definition="claim-only", plain=True)
    result = run.call("done", {"item": "I123", "stepId": "token=abc123def", "attempt": 1, "output": "CLAIM: WON"})
    check("a refusal that would echo a credential from the request says so instead",
          refused(result, "not-current-step") and "abc123def" not in result[3] and result[3].endswith("so it is not shown\n"), result[3])


def section_verdicts():
    module = load()
    contracts = stand_in_catalog()["contracts"]
    covered = set()
    for case in FIX["verdicts"]:
        parsed = module.parse_verdict(contracts[case["contract"]], case["output"])
        if case["class"] is None:
            good, label = parsed is None, "no verdict: %s" % case["why"]
        else:
            good = parsed is not None and parsed[0]["value"] == case["value"] and parsed[0]["class"] == case["class"] and parsed[1] == case["detail"]
            label = "verdict: %s %s -> %s" % (case["contract"], case["value"], case["class"])
            covered.add((case["contract"], case["value"]))
        check(label, good, (case["output"], parsed))
    two = {"verdict": {"label": "CLAIM", "values": [{"value": "HELD", "detail": "optional", "class": "stop"},
                                                    {"value": "HELD BACK", "detail": "optional", "class": "continue"}]}}
    for values in (two["verdict"]["values"], list(reversed(two["verdict"]["values"]))):
        parsed = module.parse_verdict({"verdict": {"label": "CLAIM", "values": values}}, "CLAIM: HELD BACK for now\n")
        check("the longest listed value wins, whatever the order", parsed is not None and parsed[0]["value"] == "HELD BACK" and parsed[1] == "for now", parsed)
    every = set((name, value["value"]) for name, entry in REAL_CATALOG["contracts"].items() for value in entry["verdict"]["values"])
    check("every value of every contract has a verdict case", every <= covered, sorted(every - covered))


def section_proof_fixtures():
    module = load()
    contracts = REAL_CATALOG["contracts"]
    for case in FIX["proofs"]:
        answers = case["git"]

        def fake(cwd, *args, **options):
            if args[:2] == ("rev-parse", "c0^{tree}") and "tree" in answers:
                return answers["tree"].encode()
            if args[0] == "diff" and args[-2].endswith("...c0"):
                return ("diff " + args[-2][:-len("...c0")]).encode()
            if args[0] == "diff":  # a story binding's other head: keyed by the whole range
                return ("diff " + args[-2]).encode()
            if args[0] == "patch-id" and options.get("stdin", b"").decode()[5:] in answers.get("patchIds", {}):
                patch = answers["patchIds"][options["stdin"].decode()[5:]]
                return (patch + " 0000\n").encode() if patch else b""
            raise module.GitFailed("no answer")

        world = module.World(env={}, git=fake, uid=os.getuid())
        entry = contracts[case["contract"]]
        value = [v for v in entry["verdict"]["values"] if v["value"] == case["verdict"]][0] if "verdict" in case else None
        fault = module.proof_fault(case["contract"], entry, case["proof"], value, case.get("result"))
        if fault:
            got = "refused"
        else:
            try:
                got = "holds" if module.binding_holds(entry["proof"]["binding"], case["proof"], world, WORK, "c0") else "stale"
            except module.GitFailed:
                got = "unreadable"
        good = got == case["expect"] and ("rule" not in case or fault.startswith(case["rule"] + ": "))
        check("proof: %s -> %s" % (case["name"], case["expect"]), good, (got, fault))


def section_lifecycle():
    run = Driver()
    first = run.answer
    reports = first["reports"]
    check("start answers with the first step and the run's id", is_run(first, "claim", 1) and re.match(r"^[0-9a-f]{32}$", first["runId"]) is not None, first)
    module = load()
    check("the first report of a run carries the definition, and the run its hash",
          len(reports) == 1 and reports[0]["definition"] == FIX["definitions"]["build"]
          and first["definitionHash"] == module.REPORT.definition_hash(reports[0]["definition"]) == run.state()["definitionHash"], reports)
    check("the reports name the run, the session and the item", reports[0]["runId"] == first["runId"] and reports[0]["sessionId"] == "s1" and reports[0]["itemNumber"] == "I123" and "repository" not in reports[0], reports[0])
    again = run.next()
    check("asking twice returns the same step and attempt", is_run(again, "claim", 1) and again["payload"] == first["payload"], again)
    check("asking again journals nothing: a step handed back is no new event", "reports" not in again, again.get("reports"))
    seen, order = {}, []
    while run.answer["action"] == "run":
        answer = run.answer
        seen[answer["step"]["id"]] = answer
        order.append(answer["step"]["id"])
        run.done()
    final = run.answer
    wanted = ["claim", "start", "branch", "build", "risk-check", "local-checks", "review", "merge", "complete", "capture", "sync"]
    check("the eleven steps are issued in order, once each", order == wanted, order)
    check("the run finishes completed, with every step's result by contract",
          final["action"] == "finished" and final["outcome"] == "completed" and set(final["results"]) == set(answer["step"]["contract"] for answer in seen.values())
          and final["results"]["sync@1"] == {"branch": "main", "clean": True}, final)
    check("the last report closes the run as completed", closes(final, "completed"), final["reports"])
    check("done says what it recorded", final["recorded"] == {"stepId": "sync", "attempt": 1, "verdict": "SYNC: CLEAN", "class": "continue", "status": "done"}, final["recorded"])
    keys_ok = all(list(answer["payload"])[-2:] == ["step", "contract"] and answer["payload"]["step"] == step_id
                  and answer["payload"]["contract"] == answer["step"]["contract"] for step_id, answer in seen.items())
    check("every payload ends with the reserved step and contract keys", keys_ok)
    check("a skill that takes text gets its template rendered",
          seen["branch"]["argument"] == "export-button base: main"
          and seen["build"]["argument"] == "I123 Add the export button profile: standard review-moment: release-deferred", (seen["branch"]["argument"], seen["build"]["argument"]))
    check("any other skill gets its payload as one compact JSON string",
          json.loads(seen["claim"]["argument"]) == seen["claim"]["payload"] and "\n" not in seen["claim"]["argument"] and ": " not in seen["claim"]["argument"], seen["claim"]["argument"])
    check("each step names its skill", seen["start"]["skill"] == {"source": "builtin", "ref": "story-lifecycle"} and seen["complete"]["skill"]["ref"] == "story-lifecycle" and seen["build"]["skill"]["ref"] == "ultracode-build")
    check("the heartbeat carries the claim phase and the ship-intent request",
          seen["build"]["heartbeat"] == {"phase": "Build", "stage": "building", "shipIntent": {"route": "epic-release", "unit": "I123", "branch": "feature", "target": "main", "stage": "building"}}
          and seen["claim"]["heartbeat"] == {"phase": None, "stage": None, "shipIntent": None}
          and seen["local-checks"]["heartbeat"]["phase"] == "Verify" and seen["merge"]["heartbeat"]["stage"] == "landing", seen["build"]["heartbeat"])
    check("each step names where it runs: the judgement steps in the conversation, the rest routine",
          dict((step_id, answer["agent"]) for step_id, answer in seen.items())
          == dict((step_id, "conversation" if step_id in ("build", "risk-check", "review", "merge", "capture") else "routine") for step_id in seen),
          dict((step_id, answer["agent"]) for step_id, answer in seen.items()))
    module_agent = module.step_agent
    check("a step that talks with the person, starts agents of its own or weighs evidence stays in the conversation, and so does a repository's or library's step",
          all(module_agent({flag: True}, "builtin") == "conversation" for flag in ("interactive", "delegates", "judgement"))
          and module_agent({}, "repo") == "conversation" and module_agent({}, "library") == "conversation"
          and module_agent({}, "builtin") == "routine")
    check("a judgement step marked ownContext runs in the judgement step agent, never one that talks or delegates, nor a repository's",
          module_agent({"judgement": True, "ownContext": True}, "builtin") == "judgement"
          and module_agent({"judgement": True, "ownContext": True, "interactive": True}, "builtin") == "conversation"
          and module_agent({"judgement": True, "ownContext": True}, "repo") == "conversation")
    holds = lambda test, config, payload=None, workflow="release": module.skip_test_holds(test, config, payload or {}, workflow)
    check("config-skip tests: absent, empty, not-true, in, notIn and workflowNotIn read as written",
          holds({"config": "claims", "is": "absent"}, {}) and holds({"config": "claims", "is": "absent"}, {"claims": None})
          and not holds({"config": "claims", "is": "absent"}, {"claims": {}})
          and holds({"config": "preShipChecks", "is": "empty"}, {"preShipChecks": []}) and not holds({"config": "preShipChecks", "is": "empty"}, {"preShipChecks": [1]})
          and holds({"config": "release.autoStart.enabled", "is": "not-true"}, {"release": {"autoStart": {"enabled": "true"}}})
          and not holds({"config": "release.autoStart.enabled", "is": "not-true"}, {"release": {"autoStart": {"enabled": True}}})
          and holds({"payload": "releaseNotes", "in": ["false", False]}, {}, {"releaseNotes": False})
          and not holds({"payload": "releaseNotes", "in": ["false", False]}, {}, {})
          and holds({"payload": "shape", "notIn": ["MERGED"]}, {}, {}) and not holds({"payload": "shape", "notIn": ["MERGED"]}, {}, {"shape": "MERGED"})
          and not holds({"workflowNotIn": ["release-notes"]}, {}, {}, "release-notes")
          and module.config_skip({"configSkip": [{"when": [{"config": "claims", "is": "absent"}]}]}, None, {}, "release") is None)
    declared = subprocess.run([sys.executable, "-B", os.path.join(ROOT, "skills/build-item/scripts/ship-intent.py"), "record"],
                              input=json.dumps(seen["build"]["heartbeat"]["shipIntent"]), capture_output=True, text=True)
    check("the ship-intent request is one the ship-intent helper takes as it is",
          declared.returncode == 0 and json.loads(declared.stdout)["payload"]["stage"] == "building" and json.loads(declared.stdout)["key"] == "I123", declared.stderr)
    check("a payload reads the context and earlier results",
          seen["risk-check"]["payload"]["build"]["newWork"] == ["tidy the export menu"] and seen["risk-check"]["payload"]["profile"] == "standard"
          and seen["local-checks"]["payload"]["branch"] == "feature" and seen["local-checks"]["payload"]["previousProof"] is None
          and seen["build"]["payload"]["answer"] is None and seen["complete"]["payload"]["releaseUnit"] == "I120"
          and seen["merge"]["payload"]["review"]["path"] == "fast-local", seen["risk-check"]["payload"])
    steps = run.step_reports()
    version = json.load(open(os.path.join(run.root, ".claude-plugin/plugin.json")))["version"]
    by_step = {}
    for report in steps:
        by_step.setdefault(report["stepId"], []).append(report)
    def digest(skill):
        return hashlib.sha256(open(os.path.join(run.root, "skills", skill, "SKILL.md"), "rb").read()).hexdigest()
    refs = dict((step_id, answer["skill"]["ref"]) for step_id, answer in seen.items())
    shaped = all(set(r["status"] for r in by_step[step_id]) == {"running", "done"}
                 and all(r["ran"] == {"source": "builtin", "ref": refs[step_id], "version": version, "hash": digest(refs[step_id])} for r in by_step[step_id])
                 for step_id in wanted)
    check("every step has a running and a finished report naming the skill, the version and the hash of its text", shaped, by_step.get("claim"))
    journal = history(run.cache, first["runId"])
    faults = [fault for event in journal for fault in SC.schema_faults(event, SCHEMA)]
    check("the run journaled one event a transition, numbered from 1 with no hole, each one the schema allows",
          [event["clientSequence"] for event in journal] == list(range(1, 25)) and not faults
          and [event["type"] for event in journal] == ["run-started"] + ["step-issued", "step-answered"] * 11 + ["run-finished"], faults[:3])
    merge_done = [r for r in by_step["merge"] if r["status"] == "done"][0]
    check("a finished report carries the verdict, the evidence and the links",
          merge_done["verdict"] == "MERGE: LANDED main" and merge_done["links"] == {"commit": "https://example.com/commit/1"}
          and [r for r in by_step["build"] if r["status"] == "done"][0]["evidence"] == ["3 files changed", "12 tests pass"], merge_done)
    rc, status, _, _ = run.call("status", {"item": "I123"})
    check("status lists every step, with a ready table",
          rc == 0 and status["state"] == "finished" and status["position"] is None and len(status["rows"]) == 11 and "reports" not in status
          and status["history"] == {"events": 24, "unsent": 24, "stopped": None, "off": False, "lost": None, "dropped": 0}
          and status["conversation"] == {"status": "unknown", "waiting": 0}
          and status["rows"][0] == {"stepId": "claim", "phase": "Pick up", "name": "Claim it", "status": "done", "verdict": "CLAIM: WON", "attempt": 1}
          and len(status["table"].split("\n")) == 13 and status["table"].startswith("| Phase | Step | Status | Verdict | Attempt |\n|---|"), status)
    box = run.state_path()[:-len(".json")] + ".outbox.json"
    before = (open(run.state_path()).read(), open(box).read())
    rc, status, _, _ = run.call("status", {"item": "I123", "evidence": True})
    check("status changes nothing: neither the run's state nor its unsent history",
          rc == 0 and (open(run.state_path()).read(), open(box).read()) == before and "definition" not in status, sorted(status))
    check("a finished run takes no more answers", refused(run.call("done", {"item": "I123", "stepId": "sync", "attempt": 1, "output": "SYNC: CLEAN"}), "not-current-step"))
    check("a finished run stays finished", run.next()["action"] == "finished" and "reports" not in run.answer)

    # a renamed step keeps its contract
    run = Driver(edits=[{"op": "set", "step": "review", "path": ["id"], "value": "second-opinion"}])
    answer = run.until("second-opinion")
    check("a renamed step id leaves the contract unchanged", is_run(answer, "second-opinion") and answer["payload"]["step"] == "second-opinion" and answer["payload"]["contract"] == "review@1", answer)
    answer = run.done(**{"proof.patchId": "3" * 40})
    check("... and the renamed step still owes its contract's proof", is_run(answer, "second-opinion", 2) and answer["recorded"]["status"] == "failed", answer)
    answer = run.done()
    commit(run.repo, "export.txt", "export\nchanged under the merge\n", "a late change")
    answer = run.done("MERGE: REFRESHED\n")
    check("... and is still required: the merge waits for the risk check, the checks and the renamed review again",
          is_run(answer, "risk-check", 2) and is_run(run.done(), "local-checks", 2) and is_run(run.done(), "second-opinion", 3), answer)

    # position while running
    run = Driver()
    run.until("build")
    rc, status, _, _ = run.call("status", {"item": "I123"})
    check("status says where a running run is", status["state"] == "running" and status["position"] == {"stepId": "build", "index": 4, "of": 11}
          and [row["status"] for row in status["rows"]][:5] == ["done", "done", "done", "issued", "pending"], status)
    check("an answer for another step is refused", refused(run.call("done", {"item": "I123", "stepId": "merge", "attempt": 1, "output": "MERGE: LANDED main"}), "not-current-step"))
    check("an answer for another attempt is refused", refused(run.call("done", {"item": "I123", "stepId": "build", "attempt": 2, "output": "BUILD: READY"}), "not-current-step"))
    check("an answer whose attempt is not a number is refused", refused(run.call("done", {"item": "I123", "stepId": "build", "attempt": True, "output": "BUILD: READY"}), "bad-request"))

    # HELD ends the run
    run = Driver()
    answer = run.done("CLAIM: HELD another session, since this morning\n")
    check("HELD ends the run as held and reports it interrupted",
          answer["action"] == "finished" and answer["outcome"] == "held" and closes(answer, "interrupted")
          and answer["recorded"]["class"] == "end:held" and run.state()["outcome"] == "held", answer)
    check("a held claim without its holder is no verdict", is_stopped(Driver().done("CLAIM: HELD\n"), "no-verdict", "claim"))

    # the claim is optional
    for output in ("CLAIM: NOT CONFIGURED\n", "CLAIM: DEGRADED the claims service timed out\n", "CLAIM: DEGRADED\n"):
        run = Driver()
        answer = run.done(output)
        report = run.step_reports([answer])[0]
        check("%s is skipped and the run goes on" % output.strip()[:21], is_run(answer, "start", 1) and answer["recorded"]["status"] == "skipped" and report["status"] == "skipped", answer)

    # NEEDS DECISION waits for a person
    run = Driver()
    run.until("build")
    answer = run.done("BUILD: NEEDS DECISION keep the old export format?\nthe spec does not say\n")
    report = run.step_reports([answer])[-1]
    check("NEEDS DECISION stops the run for a person, with a waiting report, and leaves the run open",
          is_stopped(answer, "needs-person", "build") and answer["reason"] == "keep the old export format?" and report["status"] == "waiting"
          and not ends_run(answer) and answer["recorded"]["status"] == "waiting", answer)
    check("a stopped run stays stopped until it is resumed", is_stopped(run.next(), "needs-person") and "reports" not in run.answer)
    rc, answer, _, _ = run.call("resume", {"item": "I123", "answer": "yes, keep it"})
    check("resume with an answer re-issues the step with the answer in its payload, and ends nothing",
          is_run(answer, "build", 2) and answer["payload"]["answer"] == "yes, keep it" and not ends_run(answer), answer)
    check("the answer is still there when the step is asked for again", run.next()["payload"]["answer"] == "yes, keep it" and is_run(run.answer, "build", 2))
    answer = run.done()
    check("the answer is handed out for that attempt only", is_run(answer, "risk-check", 1) and run.state()["steps"]["build"]["answer"] is None, answer)
    check("an answer that is not text is refused", refused(run.call("resume", {"item": "I123", "answer": 7}), "bad-request"))

    # A run waiting for a person stays open in its history: the step waits, the run is not ended.
    run = Driver()
    run.until("build")
    parked = run.done("BUILD: NEEDS DECISION keep the old export format?\n")
    waiting = history(run.cache, parked["runId"])
    # Resuming from another folder of the same checkout finds the run: its own session by the
    # session, another session by the run's recorded repository, never by the current folder.
    deeper = os.path.join(run.cwd, "docs", "inner")
    os.makedirs(deeper)
    rc, mine, _, err = cli(run.root, "resume", {"item": "I123", "workflow": "build", "answer": "yes", "cwd": deeper}, run.cache, cwd=deeper)
    check("resume from a folder deeper in the same checkout finds this session's run", rc == 0 and is_run(mine, "build", 2), (rc, err))
    check("the history of a run waiting for a person says its waiting step and does not end the run",
          not ends_run(parked) and [r["status"] for r in run.step_reports([parked]) if r["stepId"] == "build"][-1] == "waiting"
          and (waiting[-1]["type"], waiting[-1]["payload"]["kind"], waiting[-1]["payload"].get("trackerOutcome")) == ("run-stopped", "needs-person", None)
          and SC.run_ending(waiting) is None, waiting[-1])

    # FAIL and BLOCKED stop
    run = Driver()
    run.until("build")
    answer = run.done("BUILD: BLOCKED the tests cannot be made to pass\n")
    check("BLOCKED stops the run as failed", is_stopped(answer, "failed", "build") and closes(answer, "failed") and answer["recorded"]["status"] == "failed"
          and answer["reason"] == "BUILD: BLOCKED the tests cannot be made to pass", answer)
    rc, answer, _, _ = run.call("resume", {"item": "I123"})
    check("resume re-issues the stopped step", is_run(answer, "build", 2), answer)
    run.answer = answer
    run.until("local-checks")
    answer = run.done("LOCAL CHECKS: FAIL unit\n3 tests failed\n")
    check("FAIL stops the run as failed", is_stopped(answer, "failed", "local-checks") and closes(answer, "failed"), answer)
    answer = run.call("done", {"item": "I123", "stepId": "local-checks", "attempt": 1, "output": canned("local-checks@1", run.repo)})[1]
    check("the step a run stopped on can be repaired by hand and reported", is_run(answer, "review", 1) and answer["recorded"]["status"] == "done", answer)

    # no verdict is never a pass
    for label, output in (("no verdict line", "Everything went fine.\n"), ("an empty answer", ""), ("the wrong label", "BUILD: READY\n"),
                          ("an unlisted value", "CLAIM: SURE\n"), ("a verdict below the first line", "Done.\nCLAIM: WON\n"), ("an answer that is not text", None)):
        run = Driver()
        if output is None:
            result = run.call("done", {"item": "I123", "stepId": "claim", "attempt": 1, "output": 7})
            answer = result[1]
        else:
            answer = run.done(output)
        check("%s stops the run with no-verdict" % label, is_stopped(answer, "no-verdict", "claim") and answer["recorded"]["status"] == "failed"
              and answer["recorded"]["class"] is None and run.state()["steps"]["claim"]["status"] == "failed" and closes(answer, "failed"), answer)
    kept = json.dumps(answer) + open(run.state_path()).read()
    run = Driver()
    answer = run.done("Everything went fine, the key is hidden-words-here.\n")
    check("the text of an answer with no verdict is not kept", "hidden-words-here" not in json.dumps(answer) + open(run.state_path()).read())
    run = Driver()
    run.until("build")
    answer = run.done("BUILD: BLOCKED " + "x" * 400 + "\n")
    check("a verdict longer than 200 characters is cut to 200", len(answer["recorded"]["verdict"]) == 200 and len(run.step_reports([answer])[-1]["verdict"]) == 200, len(answer["recorded"]["verdict"]))
    run = Driver()
    answer = run.done("CLAIM: WON\nclaimed\n")
    check("a continue verdict without its required result is a stop, never a pass", is_stopped(answer, "failed", "claim") and "state" in answer["reason"] and answer["recorded"]["status"] == "failed", answer)
    run = Driver()
    answer = run.done("CLAIM: WON\n```json\n{\"state\": 7}\n```\n")
    check("a required result key of the wrong type counts as missing", is_stopped(answer, "failed", "claim"), answer)
    run = Driver()
    answer = run.done("CLAIM: WON\n```json\n[1, 2]\n```\n")
    check("a result block that is not an object is a stop", is_stopped(answer, "failed", "claim"), answer)

    # a switched-off step is skipped, and a run with no item works by itself
    run = Driver(edits=[{"op": "set", "step": "claim", "path": ["run"], "value": OFF}], context={"item": None})
    check("a switched-off step is reported skipped and the next one issued",
          is_run(run.answer, "start", 1) and [(r["stepId"], r["status"]) for r in run.step_reports()] == [("claim", "skipped"), ("start", "running")]
          and "itemNumber" not in run.answer["reports"][0] and os.path.isfile(run.state_path(item=run.answer["runId"])), run.answer)
    check("a session's only open run is found without naming it", is_run(run.call("next", {})[1], "start", 1))
    check("a run with no item declares no ship intent", run.call("next", {})[1]["heartbeat"]["shipIntent"] is None)


def section_proofs():
    # a wrong tree is a failed attempt, issued again
    run = Driver()
    run.until("local-checks")
    answer = run.done(**{"proof.tree": "0" * 40})
    check("a proof whose tree is not the real tree is recorded failed and the step issued again",
          is_run(answer, "local-checks", 2) and answer["recorded"]["status"] == "failed" and answer["recorded"]["verdict"] == "LOCAL CHECKS: PASS (2 ran)"
          and answer["payload"]["previousProof"]["tree"] == "0" * 40, answer)
    answer = run.done()
    check("a proof with the right tree passes", is_run(answer, "review", 1) and answer["recorded"]["status"] == "done", answer)

    # a new commit before the merge re-issues the risk check, for the delta, then the local checks
    commit(run.repo, "export.txt", "export\nmore\n", "a review fix")
    answer = run.done()
    check("after a new commit, the risk check is issued again before the merge, handed the proof it gave",
          is_run(answer, "risk-check", 2) and answer["recorded"] == {"stepId": "review", "attempt": 1, "verdict": "REVIEW: SETTLED", "class": "continue", "status": "done"}
          and answer["payload"]["previousProof"]["head"] != facts(run.repo)["head"], answer)
    answer = run.done()
    check("... then the local checks, the review keeping its own proof", is_run(answer, "local-checks", 3), answer)
    answer = run.done()
    check("then the merge, since the review was of the patch as it now is", is_run(answer, "merge", 1), answer)

    # a reply kept on a step is not carried into its reissue for another cause (its proof gone stale)
    kept = Driver()
    kept.until("review")
    state = kept.state()
    state["steps"]["local-checks"]["answer"] = "run the unit suite only"
    with open(kept.state_path(), "w") as out:
        json.dump(state, out)
    commit(kept.repo, "export.txt", "export\nmore\n", "a review fix")
    kept.done()
    answer = kept.done()
    check("a step issued again because its proof went stale or was superseded is not handed a reply given to an "
          "earlier attempt", is_run(answer, "local-checks", 2) and "answer" not in answer["payload"]
          and kept.state()["steps"]["local-checks"]["answer"] is None, answer.get("payload"))

    # REFRESHED: a base refresh that leaves the patch alone
    commit_on_main = lambda text: (git(run.repo, "checkout", "-q", "main"), commit(run.repo, "readme.txt", text, "base moves"), git(run.repo, "checkout", "-q", "feature"))
    commit_on_main("one\ntwo\n")
    before = facts(run.repo)
    git(run.repo, "rebase", "-q", "main")
    after = facts(run.repo)
    answer = run.done("MERGE: REFRESHED\n")
    check("(the refresh changed the tree and left the patch alone)", before["tree"] != after["tree"] and before["patchId"] == after["patchId"])
    check("REFRESHED: the local checks, gone stale, are issued again first; the risk check, of an unchanged story, is not",
          is_run(answer, "local-checks", 4) and answer["recorded"]["class"] == "redo:self" and run.state()["steps"]["risk-check"]["attempt"] == 2, answer)
    answer = run.done()
    check("after a base refresh that leaves the patch identical the review is not issued again; the merge is",
          is_run(answer, "merge", 2) and run.state()["steps"]["review"]["attempt"] == 1, answer)

    # a commit that changes the patch
    commit(run.repo, "export.txt", "export\nmore\nand more\n", "another fix")
    answer = run.done("MERGE: REFRESHED\n")
    check("after a commit that changes the patch: the risk check again", is_run(answer, "risk-check", 3), answer)
    answer = run.done()
    check("... then the local checks", is_run(answer, "local-checks", 5), answer)
    answer = run.done()
    check("... and then the review again", is_run(answer, "review", 2), answer)
    answer = run.done()
    check("... and only then the merge", is_run(answer, "merge", 3), answer)

    # after the merge nothing earlier is re-opened
    answer = run.done()
    commit(run.repo, "later.txt", "later\n", "work after the merge")
    check("after the merge finishes and the tree changes, the run goes on", is_run(answer, "complete", 1) and is_run(run.next(), "complete", 1), answer)
    final = run.to_end()
    attempts = dict((name, record["attempt"]) for name, record in run.state()["steps"].items())
    check("... and nothing before the merge is re-opened", final["action"] == "finished" and final["outcome"] == "completed"
          and attempts["local-checks"] == 5 and attempts["review"] == 2 and attempts["risk-check"] == 3, attempts)

    # supersession: the build completed again. No command of this release runs a finished step
    # again, so the test marks the build as issued in the state file, as a later loop would.
    def reissue(run, step_id):
        state = run.state()
        record = state["steps"][step_id]
        record.update(status="issued", attempt=record["attempt"] + 1)
        state["current"] = {"stepId": step_id, "attempt": record["attempt"]}
        with open(run.state_path(), "w") as out:
            json.dump(state, out)
        return run.next()

    run = Driver()
    run.until("merge")
    answer = reissue(run, "build")
    answer = run.done()
    check("a re-run of the build voids the risk check", is_run(answer, "risk-check", 2), answer)
    answer = run.done()
    # The risk check answered as before, on the same story: nothing after it is thrown away.
    check("... which, answering the same again, keeps the local checks and the review: the merge is issued", is_run(answer, "merge"), answer)
    steps = run.state()["steps"]
    check("... with the risk check's place in the order kept, and when it last answered recorded",
          steps["risk-check"]["checkedSeq"] > steps["risk-check"]["doneSeq"] and steps["local-checks"]["attempt"] == 1
          and steps["review"]["attempt"] == 1, steps["risk-check"])

    # a different answer from the risk check still throws away what relied on it
    run = Driver()
    run.until("merge")
    reissue(run, "build")
    answer = run.done()
    answer = run.done(canned("risk-check@1", run.repo).replace("RISK CHECK: CLEAR", "RISK CHECK: FIXED", 1))
    check("a risk check that answers differently after a re-run voids the local checks", is_run(answer, "local-checks", 2), answer)
    answer = run.done()
    check("... and the review, which relies on the risk check too, though the local checks answered the same", is_run(answer, "review", 2), answer)
    check("... and then the merge", is_run(run.done(), "merge"), run.answer)

    # the risk check's own rule
    run = Driver()
    run.until("risk-check")
    answer = run.done(**{"proof.triggers": ["auth"], "proof.verifiers": 0})
    check("a risk check with triggers and no verifier is refused", is_stopped(answer, "proof", "risk-check") and "risk-triggers-need-verifiers" in answer["reason"]
          and answer["recorded"]["status"] == "failed" and closes(answer, "failed"), answer)
    run = Driver()
    run.until("risk-check")
    block = json.loads(canned("risk-check@1", run.repo).split("```json\n")[1].split("```")[0])
    del block["proof"]
    answer = run.done("RISK CHECK: CLEAR\n```json\n%s\n```\n" % json.dumps(block))
    check("a risk check with no proof is refused", is_stopped(answer, "proof", "risk-check"), answer)
    run = Driver()
    run.until("risk-check")
    check("a risk check with triggers and a verifier passes", is_run(run.done(**{"proof.triggers": ["auth"], "proof.verifiers": 2}), "local-checks", 1))

    # nothing configured locally: only a pull-request review lets the merge go
    for path, allowed in (("fast-local", False), ("pull-request", True)):
        run = Driver()
        run.until("local-checks")
        block = json.loads(canned("local-checks@1", run.repo, **{"proof.kind": "none-configured"}).split("```json\n")[1].split("```")[0])
        run.done("LOCAL CHECKS: NOT CONFIGURED\n```json\n%s\n```\n" % json.dumps(block))
        answer = run.done(**{"proof.path": path, "path": path})
        if allowed:
            check("local checks that found nothing configured are accepted by the merge after a pull-request review", is_run(answer, "merge", 1), answer)
        else:
            check("local checks that found nothing configured are refused by the merge after any other review",
                  is_stopped(answer, "proof", "merge") and "none-configured-needs-pull-request-route" in answer["reason"], answer)
            rc, answer, _, _ = run.call("resume", {"item": "I123"})
            check("... and a resume does not get past it", is_stopped(answer, "proof", "merge"), answer)
            check("... nor does an answer for the merge", refused(run.call("done", {"item": "I123", "stepId": "merge", "attempt": 0, "output": "MERGE: LANDED main"}), "not-current-step")
                  and refused(run.call("done", {"item": "I123", "stepId": "merge", "attempt": 1, "output": "MERGE: LANDED main"}), "not-current-step"))

    # ... also when the merge had been issued before the local checks came back with nothing configured
    run = Driver()
    run.until("merge")
    commit(run.repo, "export.txt", "export\nrefreshed\n", "a refresh")
    check("(the changed story is screened again first)", is_run(run.done("MERGE: REFRESHED\n"), "risk-check", 2), run.answer)
    run.done()
    block = json.loads(canned("local-checks@1", run.repo, **{"proof.kind": "none-configured"}).split("```json\n")[1].split("```")[0])
    answer = run.done("LOCAL CHECKS: NOT CONFIGURED\n```json\n%s\n```\n" % json.dumps(block))
    check("(the review is issued again for the changed patch)", is_run(answer, "review", 2), answer)
    answer = run.done()
    check("the merge rule holds for a merge that was issued once already", is_stopped(answer, "proof", "merge"), answer)
    answer = run.call("done", {"item": "I123", "stepId": "merge", "attempt": 1, "output": canned("merge@1", run.repo)})[1]
    check("... and a merge reported by hand does not get past it", is_stopped(answer, "proof", "merge") and answer["recorded"]["status"] == "failed" and run.state()["outcome"] is None, answer)

    # the cap on the runner's own re-issues
    run = Driver()
    run.until("local-checks")
    for attempt in range(1, 5):
        answer = run.done(**{"proof.tree": "1" * 40})
        check("a mismatched proof: automatic re-issue %d" % attempt, is_run(answer, "local-checks", attempt + 1), answer)
    answer = run.done(**{"proof.tree": "1" * 40})
    check("the fifth automatic re-issue stops the run instead", is_stopped(answer, "attempts-exhausted", "local-checks") and closes(answer, "failed"), answer)
    rc, answer, _, _ = run.call("resume", {"item": "I123"})
    check("... and a resume continues it", is_run(answer, "local-checks", 6), answer)
    run.answer = answer
    check("... to the next step once the proof is right", is_run(run.done(), "review", 1))

    # a contract's maxAutoRedo raises the cap for its own step only
    raised = Driver("raisedRedo")
    raised.until("local-checks")
    for attempt_no in range(1, 8):
        answer = raised.done(**{"proof.tree": "1" * 40})
        check("maxAutoRedo 8: automatic re-issue %d" % attempt_no, is_run(answer, "local-checks", attempt_no + 1), answer)
    answer = raised.done(**{"proof.tree": "1" * 40})
    check("maxAutoRedo 8: the eighth automatic re-issue stops the run", is_stopped(answer, "attempts-exhausted", "local-checks")
          and "re-issued 7 times" in answer["reason"], answer)
    runner = load()
    for bad in (5, 0, 21, True, "8"):
        catalog = raised_redo_catalog()
        catalog["contracts"]["local-checks@1"]["maxAutoRedo"] = bad
        check("a maxAutoRedo of %r is refused by the catalog check" % (bad,), any("maxAutoRedo" in f for f in runner.check_catalog(catalog)), runner.check_catalog(catalog))
    check("a maxAutoRedo of 8 is a sound catalog", runner.check_catalog(raised_redo_catalog()) == [], runner.check_catalog(raised_redo_catalog()))

    # a review proof that names another patch
    answer = run.done(**{"proof.patchId": "2" * 40})
    check("a review proof whose patch id is not the real one is recorded failed and issued again", is_run(answer, "review", 2) and answer["recorded"]["status"] == "failed", answer)
    answer = run.done(**{"proof.base": "--output=leak"})
    check("a review proof whose base is not a git name cannot be checked, and stops the run", is_stopped(answer, "proof", "review") and not os.path.exists(os.path.join(run.repo, "leak")), answer)

    # an issued step is handed back as it was: it may already have acted
    landed = lambda head: FIX["outputs"]["merge@1"].replace("{head}", head)
    for how in ("the checkout switched to the base", "the base ref moved to include it"):
        run = Driver()
        run.until("merge")
        issued = facts(run.repo)["head"]
        if how.startswith("the checkout"):
            git(run.repo, "checkout", "-q", "main")
            git(run.repo, "merge", "-q", "--no-ff", "-m", "merge the feature", "feature")
            git(run.repo, "branch", "-q", "-D", "feature")
        else:
            git(run.repo, "branch", "-f", "main", "feature")
        rc, answer, _, _ = run.call("resume", {"item": "I123"})
        check("resume after a merge landed (%s) hands the merge back unchanged" % how,
              is_run(answer, "merge", 1) and answer["payload"]["commit"] == issued, answer)
        run.answer = answer
        answer = run.done(landed(issued))
        check("... and its LANDED naming the commit it was handed is accepted", is_run(answer, "complete", 1)
              and answer["recorded"]["status"] == "done" and run.state()["steps"]["merge"]["result"]["sha"] != issued, answer)
        check("... and the run ends", run.to_end()["action"] == "finished" and run.answer["outcome"] == "completed", run.answer)
    run = Driver()
    run.until("merge")
    commit(run.repo, "export.txt", "export\nchanged after the merge was issued\n", "a late change")
    check("next hands an issued merge back as it was, with the full commit it is to merge",
          is_run(run.next(), "merge", 1) and run.answer["payload"]["commit"] == run.state()["steps"]["merge"]["issuedHead"]
          and len(run.answer["payload"]["commit"]) == 40, run.answer)
    answer = run.done(landed(facts(run.repo)["head"]))
    check("... and a LANDED naming any other commit stops the run, showing the full commit it expected",
          is_stopped(answer, "proof", "merge") and run.state()["steps"]["merge"]["issuedHead"] in answer["reason"], answer)
    # a review that committed its own fixes, then a compaction
    run = Driver()
    run.until("review")
    commit(run.repo, "export.txt", "export fixed\n", "a review fix")
    rc, answer, _, _ = run.call("resume", {"item": "I123"})
    check("resume during a review that committed fixes hands the review back", is_run(answer, "review", 1), answer)
    run.answer = answer
    answer = run.done()
    check("... its answer is accepted, and the risk check, then the local checks are issued again for the new commit",
          is_run(answer, "risk-check", 2) and answer["recorded"]["status"] == "done" and is_run(run.done(), "local-checks", 2), answer)
    check("... then the merge, without a second review", is_run(run.done(), "merge", 1) and run.state()["steps"]["review"]["attempt"] == 1, run.answer)

    # a merge reported landed names the commit the checks and the review were proven on
    run = Driver()
    run.until("merge")
    commit(run.repo, "unreviewed.txt", "unreviewed\n", "an unreviewed change")
    answer = run.done()
    check("a merge that landed a commit added after it was issued stops the run",
          is_stopped(answer, "proof", "merge") and "merge-lands-what-was-checked" in answer["reason"] and answer["recorded"]["status"] == "failed", answer)
    issued = run.state()["steps"]["merge"]["issuedHead"]
    rc, answer, _, _ = run.call("resume", {"item": "I123"})
    check("... and resume answers with that stop, naming the commit the merge was handed, until told it did not land",
          is_stopped(answer, "proof", "merge") and answer.get("mayHaveLanded") is True and answer.get("commit") == issued
          and answer.get("attempt") == 1 and run.state()["stopped"] is not None, answer)
    rc, answer, _, _ = run.call("resume", {"item": "I123", "landed": False})
    check("... then, told it did not land, screens and checks the new commit first", is_run(answer, "risk-check", 2), answer)
    for bad_value in ({"landed": True}, {"landed": "no"}, {"close": False}):
        rc, answer, _, err = run.call("resume", dict({"item": "I123"}, **bad_value))
        check("resume refuses %s: landed is only ever false, close only ever true" % json.dumps(bad_value), rc == 2 and "bad-request" in err, err)
    run = Driver()
    run.until("merge")
    answer = run.done(output="MERGE: BLOCKED conflicts\n")
    commit(run.repo, "fixed.txt", "conflict fixed by hand\n", "a hand fix")
    answer = run.call("done", {"item": "I123", "stepId": "merge", "attempt": 1, "output": canned("merge@1", run.repo)})[1]
    check("a merge repaired by hand after a block, over a new commit, stops the run", is_stopped(answer, "proof", "merge") and "merge-lands-what-was-checked" in answer["reason"], answer)
    run = Driver()
    run.until("merge")
    block = json.loads(canned("merge@1", run.repo).split("```json\n")[1].split("```")[0])
    del block["proof"]
    answer = run.done("MERGE: LANDED main\n```json\n%s\n```\n" % json.dumps(block))
    check("a merge that does not name what it merged stops the run", is_stopped(answer, "proof", "merge") and "proof" in answer["reason"], answer)

    # every byte of the patch counts, white space too
    run = Driver()
    commit(run.repo, "auth.py", "def allowed(user):\n    if user.admin:\n        audit(user)\n        return True\n    return False\n", "auth")
    run.until("merge")
    stable = lambda: git(run.repo, "patch-id", "--stable", stdin=git(run.repo, *(DIFF + ["main...HEAD", "--"]))).split()[0]
    before = (facts(run.repo)["patchId"], stable())
    commit(run.repo, "auth.py", "def allowed(user):\n    if user.admin:\n        audit(user)\n    return True\n    return False\n", "an indentation change")
    check("(an indentation change keeps the stable patch id and changes the verbatim one)",
          facts(run.repo)["patchId"] != before[0] and stable() == before[1], before)
    answer = run.done("MERGE: REFRESHED\n")
    check("a change of indentation alone: the risk check and the local checks again",
          is_run(answer, "risk-check", 2) and is_run(run.done(), "local-checks", 2), answer)
    check("... and the review again, never straight to the merge", is_run(run.done(), "review", 2), run.answer)

    # git settings neither break the patch id nor run anything
    repo = new_repo()
    git(repo, "checkout", "-q", "main")
    commit(repo, "notes.txt", "".join("note %d\n" % n for n in range(12)), "notes")
    commit(repo, "spread.txt", "".join("line %d\n" % n for n in range(20)), "two changes, close together")
    os.makedirs(os.path.join(repo, "vendor"))  # a submodule that is not checked out: a pointer only, no network
    git(repo, "update-index", "--add", "--cacheinfo", "160000,%s,vendor" % ("1" * 40))
    git(repo, "commit", "-q", "-m", "a submodule")
    git(repo, "checkout", "-q", "feature")
    git(repo, "rebase", "-q", "main")
    git(repo, "mv", "notes.txt", "moved.txt")
    commit(repo, "readme.txt", "one\ntwo\nthree\nfour\n", "a rename and a change with context")
    commit(repo, "spread.txt", "".join("line %d%s\n" % (n, " changed" if n in (2, 11) else "") for n in range(20)), "two hunks close together")
    git(repo, "update-index", "--cacheinfo", "160000,%s,vendor" % ("2" * 40))
    git(repo, "commit", "-q", "-m", "the submodule moves")
    check("(the fixture's two close hunks are joined by diff.interHunkContext=10)",
          git(repo, *(DIFF + ["main...HEAD", "--"])).count(b"\n@@ ") > git(repo, "-c", "diff.interHunkContext=10", *(DIFF[:-1] + ["main...HEAD", "--"])).count(b"\n@@ "))
    check("(the fixture changes a submodule, which diff.ignoreSubmodules=all would hide)",
          b"Subproject commit" in git(repo, *(DIFF + ["main...HEAD", "--"]))
          and b"Subproject commit" not in git(repo, "-c", "diff.ignoreSubmodules=all", "diff", "main...HEAD"))
    run = Driver(repo=repo)
    run.until("review")
    hook = os.path.join(WORK, "ext-diff-ran")
    settings = {"color.diff": "always", "color.ui": "always", "diff.noprefix": "true", "diff.mnemonicPrefix": "true", "diff.relative": "true",
                "diff.external": "touch %s; false" % hook, "diff.wsErrorHighlight": "all", "core.pager": "cat", "diff.ignoreSubmodules": "all",
                "diff.context": "0", "diff.renames": "copies", "diff.algorithm": "patience", "diff.interHunkContext": "10"}
    env = dict(os.environ, GIT_CONFIG_COUNT=str(len(settings)))
    for n, (key, value) in enumerate(settings.items()):
        env["GIT_CONFIG_KEY_%d" % n], env["GIT_CONFIG_VALUE_%d" % n] = key, value
    plain = subprocess.run(["git", "-C", run.repo, "diff", "--no-ext-diff", "main...HEAD"], capture_output=True, env=env).stdout
    plain = subprocess.run(["git", "-C", run.repo, "patch-id", "--verbatim"], input=plain, capture_output=True, env=env).stdout.split()
    check("(these settings change a diff made without the fixed flags)", plain[:1] != [facts(run.repo)["patchId"].encode()], plain)
    output = canned("review@1", run.repo)
    done = subprocess.run([sys.executable, "-B", os.path.join(run.root, RUNNER), "done"], capture_output=True, text=True, cwd=run.cwd,
                          input=json.dumps({"session": "s1", "item": "I123", "stepId": "review", "attempt": 1, "output": output}),
                          env=dict(env, XDG_CACHE_HOME=run.cache))
    answer = json.loads(done.stdout) if done.returncode == 0 else done.stderr
    check("colour, prefix, external-diff, context, rename, algorithm and submodule settings leave the patch id as it is", is_run(answer, "merge", 1), answer)
    check("... and no external diff program runs", not os.path.exists(hook))

    # a count is a whole number of at least 0
    run = Driver()
    run.until("risk-check")
    block = json.loads(canned("risk-check@1", run.repo).split("```json\n")[1].split("```")[0])
    text = json.dumps(block).replace('"verifiers": 0', '"verifiers": NaN').replace('"triggers": []', '"triggers": ["auth"]')
    answer = run.done("RISK CHECK: CLEAR\n```json\n%s\n```\n" % text)
    check("a risk check whose verifier count is not a number (NaN) is refused", is_stopped(answer, "proof", "risk-check"), answer)
    run = Driver()
    run.until("risk-check")
    answer = run.done(**{"proof.triggers": ["auth"], "proof.verifiers": -2})
    check("... and a negative one", is_stopped(answer, "proof", "risk-check"), answer)

    # the verdict, not a free-text field, says whether anything is configured
    for label, verdict, kind in (("NOT CONFIGURED with a receipt", "LOCAL CHECKS: NOT CONFIGURED", "receipt"),
                                 ("a pass that says nothing is configured", "LOCAL CHECKS: PASS (2 ran)", "none-configured"),
                                 ("a kind the catalog does not list", "LOCAL CHECKS: NOT CONFIGURED", "not-configured")):
        run = Driver()
        run.until("local-checks")
        answer = run.done(canned("local-checks@1", run.repo, **{"proof.kind": kind}).replace("LOCAL CHECKS: PASS (2 ran)", verdict))
        check("local checks: %s is refused, never passed" % label, is_stopped(answer, "proof", "local-checks") and answer["recorded"]["status"] == "failed", answer)
    for label, change in (("ran no command", {"commands": [], "results": []}), ("carries no receipt", {"receipt": None, "proof.receipt": None}),
                          ("carries a blank receipt", {"receipt": "  ", "proof.receipt": "  "}), ("names a blank command", {"commands": ["unit", " "]}),
                          ("names a command that is not text", {"commands": [7]})):
        run = Driver()
        run.until("local-checks")
        answer = run.done(**change)
        check("local checks: a PASS that %s is refused, never passed" % label, is_stopped(answer, "proof", "local-checks") and answer["recorded"]["status"] == "failed", answer)
    run = Driver()
    run.until("review")
    answer = run.done(**{"proof.path": "pull-request-ish"})
    check("a review proof whose path the catalog does not list is refused", is_stopped(answer, "proof", "review"), answer)

    # healthy refreshes never use up the runner's own re-issues
    run = Driver()
    run.until("merge")
    for n in range(1, 8):
        git(run.repo, "checkout", "-q", "main")
        commit(run.repo, "base-%d.txt" % n, "x\n", "the base moves %d" % n)
        git(run.repo, "checkout", "-q", "feature")
        git(run.repo, "rebase", "-q", "main")
        if not is_run(run.done("MERGE: REFRESHED\n"), "local-checks") or not is_run(run.done(), "merge"):
            break
    check("seven base refreshes in a row each re-check the local checks and come back to the merge", n == 7 and is_run(run.answer, "merge", 8)
          and run.state()["steps"]["local-checks"]["autoRedo"] == 0 and run.state()["steps"]["review"]["attempt"] == 1, (n, run.answer))

    # a repository that disappears under a run
    run = Driver()
    run.until("review")
    output = canned("review@1", run.repo)
    shutil.move(os.path.join(run.repo, ".git"), os.path.join(run.repo, "gone"))
    answer = run.done(output)
    check("a proof that can no longer be checked is never accepted", is_stopped(answer, "proof"), answer)


def section_stand_in():
    edits = [{"op": "remove", "step": "build"}, {"op": "add", "after": "branch", "value": [c for c in FIX["validation"] if c["name"] == "stand-in: in place of the build"][0]["edits"][1]["value"]}]
    run = Driver("standIn", edits=edits)
    answer = run.until("risk-check")
    check("the risk check's payload reads the build's result from the stand-in", is_run(answer, "risk-check", 1) and answer["payload"]["build"]["scopeLine"] == "stood in", answer)
    run.until("merge")
    state = run.state()
    record = state["steps"]["stand-in"]
    record.update(status="issued", attempt=2)
    state["current"] = {"stepId": "stand-in", "attempt": 2}
    with open(run.state_path(), "w") as out:
        json.dump(state, out)
    run.next()
    answer = run.done()
    check("completing the stand-in again voids the risk check, which is issued again", is_run(answer, "risk-check", 2), answer)
    both = [{"op": "add", "after": "build", "value": edits[1]["value"]}]
    run = Driver("standIn", edits=both)
    answer = run.until("risk-check")
    check("with both in the workflow the nearest earlier one provides", answer["payload"]["build"]["scopeLine"] == "stood in", answer["payload"]["build"])


def section_evidence():
    module = load()

    def claim(output):
        run = Driver(definition="claim-only", plain=True)
        answer = run.done(output)
        text = json.dumps(answer) + open(run.state_path()).read()
        reports = run.step_reports([answer])
        return run, answer, text, (reports[-1] if reports else {})

    result = '```json\n{"state": "won"}\n```\n'
    run, answer, text, report = claim("CLAIM: WON\n" + "".join("line %04d %s\n" % (n, "e" * 300) for n in range(60)) + result)
    evidence = report["evidence"]
    check("evidence over 8 KB is cut, and the last line says so",
          sum(len(line.encode()) for line in evidence) <= 8192 and evidence[-1] == module.REPORT.EVIDENCE_DROPPED and evidence[0].startswith("line 0000")
          and run.state()["steps"]["claim"]["evidence"] == evidence, len(evidence))
    secrets = ["holder CLAIM_HOLDER=abc", "Authorization: Bearer abc.def-ghi.jkl-mno", "gh" + "p_example", "gh" + "o_example", "githu" + "b_pat_example",
               "key AK" + "IAEXAMPLEONLY12", "xo" + "xb-example", "xo" + "xp-example", "-----BE" + "GIN EXAMPLE KEY-----", "password=hunter2", "API_TOKEN = abcdefgh",
               "client_secret=abcdefgh", '{"password": "hunter2"}', "token: abc123def"]
    for line in secrets:
        run, answer, text, report = claim("CLAIM: WON\nbefore\n%s\nafter\n%s" % (line, result))
        check("an evidence line with a secret marker is dropped whole: %s" % line.split("=")[0].split(" ")[-1][:14],
              report["evidence"] == ["before", "after"] and line not in text, report.get("evidence"))
    run, answer, text, report = claim("CLAIM: WON\nthe token rotation is documented\npassword= \n" + result)
    check("a line that only mentions a secret word is kept", report["evidence"] == ["the token rotation is documented", "password="], report.get("evidence"))
    run, answer, text, report = claim("CLAIM: WON\nbell\x07 and escape\x1b[31m here\n" + result)
    check("control characters are stripped", report["evidence"] == ["bell and escape [31m here"] and "\\u0007" not in text and "\\u001b" not in text, report.get("evidence"))
    run, answer, text, report = claim("CLAIM: HELD the holder is CLAIM_HOLDER=abc123\n")
    check("a verdict detail that holds a secret marker is withheld", answer["recorded"]["verdict"] == "CLAIM: HELD [withheld]" and "abc123" not in text, answer["recorded"])
    run = Driver()
    run.until("build")
    answer = run.done("BUILD: NEEDS DECISION use token=abc123def or not?\n")
    check("a question that holds a secret marker is withheld too", answer["reason"] == "[withheld]" and "abc123def" not in json.dumps(answer) + open(run.state_path()).read(), answer)
    run, answer, text, report = claim('CLAIM: WON\n```json\n{"state": "won", "padding": "%s"}\n```\n' % ("p" * 17000))
    check("a result over 16 KB is refused", is_stopped(answer, "failed", "claim") and "16 KB" in answer["reason"] and run.state()["steps"]["claim"]["result"] == {}, answer)
    # An event trimmed to the 32 KB limit still fits once the names of what was left out are added.
    module = load()
    limit = module.EVENT_PAYLOAD_MAX_BYTES
    base = {"verdictLine": "CLAIM: WON", "status": "done", "proof": {"head": "a" * 60}, "evidence": ["e" * 900] * 4}
    room = limit - module.event_bytes(dict(base, links={"other": ""}))
    # Fifty bytes over: leaving the proof out brings the payload under the limit by less than its own name in `leftOut` adds back.
    fitted = module.fit_event({"type": "step-answered", "payload": dict(base, links={"other": "x" * (room + 50)})})["payload"]
    check("an event trimmed to its size limit fits with the list of what was left out",
          module.event_bytes(fitted) <= limit and fitted.get("leftOut") == ["proof", "evidence"], (module.event_bytes(fitted), fitted.get("leftOut")))
    run, answer, text, report = claim('CLAIM: WON\n```json\n{"state": "won", "heldBy": 7, "holderToken": "tok-123", "since": "today"}\n```\nand the transcript went on: tail-text\n')
    check("an unknown result key, and an optional one of the wrong type, are dropped", run.state()["steps"]["claim"]["result"] == {"state": "won", "since": "today"} and "tok-123" not in text, run.state()["steps"]["claim"]["result"])
    check("nothing after the result block is kept", "tail-text" not in text)
    links = {"pullRequest": "http://example.com/pull/1", "commit": "https://example.com/commit/1", "comment": "javascript:alert(1)", "other": "https://example.com/x"}
    run, answer, text, report = claim('CLAIM: WON\n```json\n%s\n```\n' % json.dumps({"state": "won", "links": links}))
    check("a link that is not an https address is dropped", report["links"] == {"commit": "https://example.com/commit/1"} and "alert" not in text and "http://example.com" not in text, report.get("links"))
    run, answer, text, report = claim('CLAIM: WON\n```json\n%s\n```\n' % json.dumps({"state": "won", "links": {"commit": "https://example.com/" + "c" * 500}}))
    check("a link over 500 characters is dropped", "links" not in report, report.get("links"))
    run, answer, text, report = claim('CLAIM: WON\n```json\n%s\n```\n' % json.dumps({"state": "won", "links": {"branch": "feature/gh" + "p_example", "commit": "https://example.com/c?token=abc123def"}}))
    check("a link or branch name that holds a secret marker is dropped", "links" not in report and "gh" + "p_example" not in text and "token=abc123def" not in text, report.get("links"))
    # a web token signed RS256 with a key id: its header is 94 characters
    header = base64.urlsafe_b64encode(b'{"alg":"RS256","kid":"0123456789abcdef0123456789abcdef01","typ":"JWT"}').decode().rstrip("=")
    RS256 = header + ".e" + "yJzdWIiOiIxMjM0NTY3ODkwIn0.SflKxwRJSMeKKF2QT4fwpMeJf36POk6yJV_adQssw5c"
    check("(the web token's header is 94 characters)", len(header) == 94, len(header))
    shapes = ["GOLDEN_DB_CONNECTION_STRING=postgresql://owner:pw-123@db.example.com/db", "aws_secret_access_key = wJalrXUtnFEMIEXAMPLEKEY",
              "authorization: bearer e" + "yJhbGciOiJIUzI1NiJ9.e" + "yJzdWIiOiIxIn0.sig", "AUTHORIZATION:   Basic dXNlcjpodW50ZXIy",
              "STRIPE_SECRET_KEY sk_l" + "ive_51Habcdefghijklmnop", "api_key=sk-" + "ant-api03-abcdefghijklmnop", "apikey: abcdefgh", "private_key=abcdefgh",
              "glp" + "at-abcdefghijklmnop0123", "the key s" + "k-proj-abcdefghijklmnopqrstu", "AWS_ACCESS_KEY_ID=AK" + "IAEXAMPLEONLY",
              "a token e" + "yJabcdefg.e" + "yJhijklmn.sig9 in the log", "Bearer abcd1234efgh5678", "passwd=x1y2z3w4", "https://user:pw@example.com/x",
              "secretKey=" + "abcd1234efgh", "password: hunter2hunter", "bearer \t ABCDEFGHIJKLMNOPQRST", "AS" + "IAABCDEFGHIJKLMNOP",
              "np" + "m_abcdefghijklmnopqrstuvwxyz0123456789", "AI" + "zaSyA1234567890abcdefghijklmnopqrstu", "whs" + "ec_abcdefgh",
              "S" + "G.abcdefghijklmn.opqrstuvwxyz", "X-Api-Key: abc", "--password hunter2", "--token abcdef123", "client_secret hunter2",
              "Authorization: ApiKey abcdefghijklmnopqrstuvwxyz012345", "Authorization: Token " + "0123456789abcdef" * 2 + "01234567",
              "Authorization: Bot abcdefghijklmnopqrstu", "Authorization: SSWS 00abcdefghijklmnopqrstuvwx", "Authorization: abcdefghijklmnopqrstu",
              "db.password=huntertwo", "spring.datasource.password: huntertwo",
              "credential_for_production_region_production_region_production_region_password=huntertwo",
              "Authorization: Api-Key abcdefghijklmnopqrstuvwx", "redis://:pw@cache.example.com",
              RS256, "jwt=" + RS256, "the cookie was " + RS256 + " ok"]
    ordinary = ["3 files changed", "unit: 12 passed", "lint: clean", "tokens: 911 used", "the token rotation is documented",
                "secretary: Jane", "clone ssh://git@github.com/example/widgets", "git@github.com:example/widgets.git", "the Authorization header is checked",
                "a bearer of good news", "task-runner: done", "the password reset flow works", "https://example.com/commit/1", "main...HEAD",
                "eyJmb28iOiJiYXIifQ.json"] + LOOKALIKES
    run, answer, text, report = claim("CLAIM: WON\n%s\n%s" % ("\n".join(shapes + ordinary), result))
    check("credentials of every common shape are dropped, case and spacing aside", not any(line in text for line in shapes), [l for l in shapes if l in text])
    check("... and ordinary evidence lines survive", report["evidence"] == ordinary, report.get("evidence"))
    # a line holding a provider's token prefix is stored as parts cut inside the prefix, joined here
    corpus = dict((key, ["".join(line) if isinstance(line, list) else line for line in FIX["credentials"][key]]) for key in ("caught", "kept"))
    missed = [line for line in corpus["caught"] if not module.has_secret(line)]
    check("every line of the credential corpus that must be caught is (%d)" % len(corpus["caught"]), not missed and len(corpus["caught"]) == 158, missed)
    shown = [line for line in corpus["kept"] if module.has_secret(line)]
    check("... and every ordinary line in it is kept (%d)" % len(corpus["kept"]), not shown and len(corpus["kept"]) == 81, shown)
    step = module.SCAN_WINDOW - module.SCAN_OVERLAP
    for secret in ("password=huntertwo", RS256, "https://owner:huntertwo@example.com/db"):
        lost = [at for at in range(step - len(secret) - 8, module.SCAN_WINDOW + 8)
                if not module.has_secret(" " * at + secret + " " * (2 * module.SCAN_WINDOW - at))]
        check("a credential at every offset across a window boundary is caught (%s...)" % secret[:12], not lost, lost[:5])
    families = {"authorization= then /a.b": lambda n: "authorization=" * (n // 14) + "/a.b",
                "authorization=a/ then a.b": lambda n: "authorization=a/" * (n // 16) + "a.b",
                "token": lambda n: "token" * (n // 5), "a.": lambda n: "a." * (n // 2), "SG.": lambda n: "SG." * (n // 3),
                "eyJa.": lambda n: "eyJa." * (n // 5), "eyJ": lambda n: "eyJ" * (n // 3), "eyJ-": lambda n: "eyJ-" * (n // 4),
                "eyJa then a dot": lambda n: "eyJa" * (n // 4) + ".", "password=": lambda n: "password=" * (n // 9),
                "bearer": lambda n: "bearer " * (n // 7), "a scheme run": lambda n: "a" * n + "://",
                "a://": lambda n: "a://" * (n // 4), "a long key": lambda n: ("k" * 70 + "_password=") * (n // 80),
                "dots then a key": lambda n: "x." * (n // 2) + "password=huntertwo", "a=": lambda n: "a=" * (n // 2),
                "a:b:": lambda n: "a:b:" * (n // 4), "authorization: and spaces": lambda n: "authorization:" + " " * n,
                "-u a:b, curl last": lambda n: " -u a:b" * (n // 7) + " curl", "curlx -u a:b": lambda n: "curlx -u a:b " * (n // 13),
                "curl; -u a:b": lambda n: "curl;" + " -u a:b" * (n // 7), "curl -uuu": lambda n: "curl -" + "u" * n}
    for name, build in families.items():
        for size in (100000, 400000):
            line = build(size)
            began = time.time()
            module.has_secret(line)
            took = time.time() - began
            check("a %d KB line built to be slow is scanned in under a second (%s)" % (size // 1000, name), took < 1.0, took)
    for line in LOOKALIKES:
        run = Driver()
        run.until("build")
        answer = run.done("BUILD: NEEDS DECISION %s\n" % line)
        check("a question that only looks like a credential is shown: %s" % line, answer["reason"] == line, answer)
    run = Driver()
    run.until("build")
    answer = run.done("BUILD: NEEDS DECISION use Authorization: Bearer abc123def456ghi789?\n")
    check("a question with an Authorization header is withheld", answer["reason"] == "[withheld]" and "abc123def456" not in json.dumps(answer) + open(run.state_path()).read(), answer)


def section_state():
    module = load()
    run = Driver(definition="claim-only", plain=True)
    folder = os.path.dirname(run.state_path())
    check("the state file is owner-only, in an owner-only folder",
          stat.S_IMODE(os.stat(run.state_path()).st_mode) == 0o600 and stat.S_IMODE(os.stat(folder).st_mode) == 0o700 and sorted(os.listdir(folder)) == ["s1.I123.json", "s1.I123.outbox.json"]
          and stat.S_IMODE(os.stat(os.path.join(folder, "s1.I123.outbox.json")).st_mode) == 0o600, os.listdir(folder))
    state = run.state()
    check("the state file holds the run as specified",
          state["stateVersion"] == 2 and state["sessionId"] == "s1" and state["item"] == "I123" and state["outcome"] is None and state["endedAt"] is None
          and state["current"] == {"stepId": "claim", "attempt": 1} and state["stopped"] is None and "definitionReported" not in state and state["eventSeq"] == 2
          and state["context"]["repository"] is None and state["context"]["cwd"] == os.path.realpath(run.cwd) and state["seq"] == 1
          and state["steps"]["claim"]["status"] == "issued" and state["pluginVersion"] == json.load(open(os.path.join(ROOT, ".claude-plugin/plugin.json")))["version"], state)
    world = module.World(env={}, uid=os.getuid())
    check("this user's state file is read", module.read_state(run.state_path(), world)["runId"] == state["runId"])
    try:
        module.read_state(run.state_path(), module.World(env={}, uid=os.getuid() + 1))
        other = False
    except module.Refuse as refusal:
        other = refusal.code == "state-unreadable"
    check("a state file owned by another user is refused", other)
    real = run.state_path() + ".moved"
    os.rename(run.state_path(), real)
    os.symlink(real, run.state_path())
    check("a symbolic link in place of a state file is refused", refused(run.call("next", {"item": "I123"}), "state-unreadable") and refused(run.call("done", {"item": "I123", "stepId": "claim", "attempt": 1, "output": "CLAIM: WON"}), "state-unreadable")
          and refused(run.call("start", {"definition": FIX["definitions"]["claim-only"], "context": dict(FIX["context"], cwd=run.cwd)}), "state-unreadable"))
    os.unlink(run.state_path())
    with open(run.state_path(), "w") as out:
        out.write(json.dumps(dict(state, padding="x" * 1100000)))
    check("a state file over 1 MB is refused", refused(run.call("next", {"item": "I123"}), "state-unreadable"))
    tampered = copy.deepcopy(state)
    tampered["definition"]["phases"][0]["steps"][0]["contract"] = "sync@1"
    with open(run.state_path(), "w") as out:
        json.dump(tampered, out)
    check("a state file whose definition was changed is refused", refused(run.call("next", {"item": "I123"}), "state-unreadable"))
    with open(run.state_path(), "w") as out:
        out.write("{not json")
    check("a state file that is not JSON is refused", refused(run.call("status", {"item": "I123"}), "state-unreadable"))

    # pruning
    run = Driver(definition="claim-only", plain=True)
    folder = os.path.dirname(run.state_path())
    old, recent = os.path.join(folder, "gone.I9.json"), os.path.join(folder, "kept.I9.json")
    for path, days in ((old, 8), (recent, 6)):
        with open(path, "w") as out:
            out.write("{}")
        os.utime(path, (time.time() - days * 86400, time.time() - days * 86400))
    run.call("start", {"definition": FIX["definitions"]["claim-only"], "context": dict(FIX["context"], cwd=run.cwd, item="I124")})
    check("a file older than seven days is pruned, a newer one is kept", not os.path.exists(old) and os.path.exists(recent), os.listdir(folder))

    # an open run, and replacing it
    request = {"definition": FIX["definitions"]["claim-only"], "context": dict(FIX["context"], cwd=run.cwd)}
    first = run.state()["runId"]
    check("a second start for the same session and item is refused", refused(run.call("start", request), "run-open") and run.state()["runId"] == first)
    rc, answer, _, _ = run.call("start", dict(request, replace=True))
    check("replace ends the open run as interrupted and starts a new one",
          rc == 0 and answer["runId"] != first and answer["reports"][0]["runId"] == first and answer["reports"][0]["run"]["outcome"] == "interrupted"
          and answer["reports"][1]["runId"] == answer["runId"] and "definition" in answer["reports"][1], answer and answer["reports"])
    run.answer = answer
    run.done()
    rc, answer, _, _ = run.call("start", request)
    check("a finished run does not block a new start", rc == 0 and is_run(answer, "claim", 1), answer)

    # adoption after a cleared conversation
    run = Driver(definition="claim-only", plain=True)
    first = run.state()
    rc, answer, _, err = run.call("resume", {"item": "I123"}, session="s2")
    adopted = run.state("s2")
    check("resume adopts the unfinished run an earlier session left: same run, same step, new session",
          rc == 0 and is_run(answer, "claim", 1) and answer["runId"] == first["runId"] and adopted["sessionId"] == "s2"
          and not os.path.exists(run.state_path("s1")) and sorted(os.listdir(os.path.dirname(run.state_path()))) == ["s2.I123.json", "s2.I123.outbox.json"], err)
    moved = SC.outboxes(run.cache)["s2.I123.outbox.json"]
    check("the unsent history of an adopted run moves with it: under the new session, from its first event, still with the definition",
          moved["sessionId"] == "s2" and moved["definition"] == FIX["definitions"]["claim-only"] and answer["reports"][0]["sessionId"] == "s2"
          and [event["type"] for event in moved["events"]] == ["run-started", "step-issued", "run-adopted", "run-resumed"]
          and (moved["events"][2]["payload"]["fromSessionId"], moved["events"][2]["payload"]["toSessionId"]) == ("s1", "s2"), moved["events"][2])
    check("the old session no longer has the run", refused(run.call("next", {"item": "I123"}, session="s1"), "no-run"))
    run.session = "s2"
    run.answer = answer
    check("the adopted run carries on", run.done()["action"] == "finished")
    check("a finished run is never adopted", refused(run.call("resume", {"item": "I123"}, session="s3"), "no-run") and os.path.exists(run.state_path("s2")))

    run = Driver(definition="claim-only", plain=True, session="old")
    older = run.state("old")["runId"]
    cache, cwd = run.cache, run.cwd
    request = {"definition": FIX["definitions"]["claim-only"], "context": dict(FIX["context"], cwd=cwd)}
    newer = cli(run.root, "start", request, cache, cwd=cwd, session="new")[1]["runId"]
    other = cli(run.root, "start", dict(request, context=dict(request["context"], item="I124")), cache, cwd=cwd, session="else")[1]["runId"]
    past = time.time() - 3600
    os.utime(run.state_path("old"), (past, past))
    rc, answer, _, _ = cli(run.root, "resume", {"item": "I123"}, cache, cwd=cwd, session="s9")
    check("with two earlier unfinished runs the newest is adopted", rc == 0 and answer["runId"] == newer and os.path.exists(run.state_path("old")) and not os.path.exists(run.state_path("new")), answer)
    check("a run for another item is left alone", os.path.exists(run.state_path("else", "I124")))
    rc, answer, _, _ = cli(run.root, "resume", {"runId": other}, cache, cwd=cwd, session="s9")
    check("a run can be adopted by its id", rc == 0 and answer["runId"] == other and os.path.exists(run.state_path("s9", "I124")), answer)
    check("resume with nothing to name is refused", refused(cli(run.root, "resume", {}, cache, cwd=cwd, session="s10"), "no-run"))
    os.symlink(run.state_path("old"), run.state_path("link"))
    with open(run.state_path("junk"), "w") as out:
        out.write("{}")
    rc, answer, _, _ = cli(run.root, "resume", {"item": "I123"}, cache, cwd=cwd, session="s11")
    check("a link or a stray file in the folder is never adopted", rc == 0 and answer["runId"] == newer and older != newer and os.path.exists(run.state_path("old")), answer["runId"])

    # the same item number in another organization is another item: its run is never adopted here
    run = Driver(definition="claim-only", plain=True)
    kept = run.state()
    kept["historyOrg"] = "org-a"
    with open(run.state_path(), "w") as out:
        json.dump(kept, out)
    refusal = cli(run.root, "resume", {"item": "I123"}, run.cache, cwd=run.cwd, session="s2",
                  env={"DEVSTRIDE_SUPERVISED_ORG_ID": "org-b"})
    check("a session working in another organization is refused adopting a run of an item numbered the same, "
          "and the run is left where it was", refused(refusal, "run-other-organization")
          and os.path.exists(run.state_path("s1")) and not os.path.exists(run.state_path("s2")), refusal[3])
    rc, answer, _, err = cli(run.root, "resume", {"item": "I123"}, run.cache, cwd=run.cwd, session="s2",
                             env={"DEVSTRIDE_SUPERVISED_ORG_ID": "org-a"})
    check("... and a session working in the run's own organization adopts it",
          rc == 0 and answer["runId"] == kept["runId"] and answer["adoptedFrom"]["sessionId"] == "s1", err)

    # a run is carried on only by a plugin at least as new as the one that started it
    run = Driver(definition="claim-only", plain=True)
    started = run.state()["pluginVersion"]
    older = plugin_copy("plugin-older")
    with open(os.path.join(older, ".claude-plugin/plugin.json"), encoding="utf-8") as handle:
        manifest = json.load(handle)
    major, minor, patch = (int(part) for part in started.split("."))
    manifest["version"] = "%d.%d.%d" % (major - 1, minor, patch)
    with open(os.path.join(older, ".claude-plugin/plugin.json"), "w", encoding="utf-8") as out:
        json.dump(manifest, out)
    folder = os.path.dirname(run.state_path())
    before = {name: open(os.path.join(folder, name), "rb").read() for name in os.listdir(folder)}
    untouched = lambda: {name: open(os.path.join(folder, name), "rb").read() for name in os.listdir(folder)} == before
    result = cli(older, "resume", {"item": "I123", "workflow": "claim-only"}, run.cache, cwd=run.cwd, session="s2")
    check("an older plugin is refused adopting a run a newer one started, and the run is left exactly as it was",
          refused(result, "plugin-older-than-run") and untouched(), result[3])
    check("... the refusal names the version to load and how to resume",
          ("needs plugin %s or later" % started) in result[3] and "/devstride:update" in result[3] and "resume again" in result[3], result[3])
    for command, request in (("resume", {"item": "I123", "workflow": "claim-only"}), ("next", {"item": "I123"}),
                             ("done", {"item": "I123", "stepId": "claim", "attempt": 1, "output": "CLAIM: WON"})):
        result = cli(older, command, request, run.cache, cwd=run.cwd, session="s1")
        check("an older plugin in the run's own session is refused %s, nothing written" % command,
              refused(result, "plugin-older-than-run") and untouched(), result[3])
    start_again = {"definition": FIX["definitions"]["claim-only"], "context": dict(FIX["context"], cwd=run.cwd), "fetched": {"match": None}}
    for label, request in (("start (which picks up the open run)", start_again), ("start with replace", dict(start_again, replace=True))):
        result = cli(older, "start", request, run.cache, cwd=run.cwd, session="s1")
        check("an older plugin in the run's own session is refused %s, nothing written" % label,
              refused(result, "plugin-older-than-run") and untouched(), result[3])
    rc, answer, _, err = cli(older, "status", {"item": "I123"}, run.cache, cwd=run.cwd, session="s1")
    check("an older plugin may still look at the run (status reads, never refused)", rc == 0 and answer["state"] == "running" and untouched(), err)
    rc, answer, _, err = run.call("resume", {"item": "I123", "workflow": "claim-only"}, session="s2")
    check("the plugin the run started on adopts it as before", rc == 0 and is_run(answer, "claim", 1), err)
    carried = Driver(definition="claim-only", plain=True)
    carried_path = carried.state_path()
    lifted = json.load(open(carried_path, encoding="utf-8"))
    lifted["pluginVersion"] = "0.0.1"  # started long ago ...
    with open(carried_path, "w", encoding="utf-8") as out:
        json.dump(lifted, out)
    carried.call("next", {"item": "I123"})  # ... then carried on by this plugin
    check("each write records the newest plugin that carried the run", carried.state()["carriedBy"] == started, carried.state().get("carriedBy"))
    check("... and marks the state as one no runner before the version guard reads (they read only version 1)",
          carried.state()["stateVersion"] == 2, carried.state().get("stateVersion"))
    # a runner from before the guard, as it read state: version 1 only (fixed here, never a moving ref)
    released = plugin_copy("plugin-released")
    runner = os.path.join(released, "skills/run-workflow/scripts/workflow.py")
    with open(runner, encoding="utf-8") as handle:
        text = handle.read()
    guarded = 'state["stateVersion"] in (1, STATE_VERSION)'
    with open(runner, "w", encoding="utf-8") as out:
        out.write(text.replace(guarded, 'state["stateVersion"] == 1'))
    result = cli(released, "next", {"item": "I123"}, carried.cache, cwd=carried.cwd, session="s1")
    check("a runner from before the version guard (reading only version 1) refuses a run the guarded runner wrote",
          guarded in text and result[0] != 0 and "not one this runner wrote" in result[3], result[3])
    result = cli(older, "next", {"item": "I123"}, carried.cache, cwd=carried.cwd, session="s1")
    check("an older plugin is refused a run a newer one carried, even though the run started on an older one still",
          refused(result, "plugin-older-than-run") and ("needs plugin %s or later" % started) in result[3], result[3])
    needs_more = Driver(definition="claim-only", plain=True)
    state_path = needs_more.state_path()
    pinned = json.load(open(state_path, encoding="utf-8"))
    pinned["pluginVersion"] = "0.0.1"
    pinned["definition"]["minPluginVersion"] = "%d.0.0" % (major + 1)
    spec = importlib.util.spec_from_file_location("report_for_hash", os.path.join(ROOT, "skills/build-item/scripts/workflow_report.py"))
    report = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(report)
    pinned["definitionHash"] = report.definition_hash(pinned["definition"])
    with open(state_path, "w", encoding="utf-8") as out:
        json.dump(pinned, out)
    result = needs_more.call("next", {"item": "I123"})
    check("a run whose pinned workflow needs a newer plugin than this one is refused too, naming that version",
          refused(result, "plugin-older-than-run") and ("needs plugin %d.0.0 or later" % (major + 1)) in result[3], result[3])

    # adopting another session's run never overwrites this session's own open one
    run = Driver(definition="claim-only", plain=True, session="mine")
    mine = run.state("mine")["runId"]
    theirs = cli(run.root, "start", {"definition": FIX["definitions"]["claim-only"], "context": dict(FIX["context"], cwd=run.cwd)}, run.cache, cwd=run.cwd, session="theirs")[1]["runId"]
    result = run.call("resume", {"runId": theirs})
    check("resume by run id is refused while this session has its own open run for that item",
          refused(result, "run-open") and run.state("mine")["runId"] == mine and run.state("theirs")["runId"] == theirs, result[3])
    run.done()
    rc, answer, _, _ = run.call("resume", {"runId": theirs})
    check("... and adopts it once this session's own run has finished", rc == 0 and answer["runId"] == theirs and run.state("mine")["runId"] == theirs, answer)

    # where state may live
    repo = new_repo()
    request = {"definition": FIX["definitions"]["claim-only"], "context": dict(FIX["context"], cwd=repo)}
    check("state is never written under a .git folder", refused(cli(roots("fixture"), "start", request, os.path.join(repo, ".git", "cache"), cwd=repo), "state-unusable")
          and not os.path.exists(os.path.join(repo, ".git", "cache")))
    inside = os.path.join(roots("fixture"), "cache")
    check("state is never written into the plugin", refused(cli(roots("fixture"), "start", request, inside, cwd=repo), "state-unusable") and not os.path.exists(inside))
    caches = [name for root in (roots("fixture"), roots("standIn")) for _, names, _ in os.walk(root) for name in names if name == "__pycache__"]
    check("running the runner writes no byte-code into the plugin", caches == [], caches)
    # the session id: the request's, else the agent's own
    cache = fresh("cache")
    env = dict(os.environ, XDG_CACHE_HOME=cache, CODEX_THREAD_ID="thread-7")
    done = subprocess.run([sys.executable, "-B", os.path.join(roots("fixture"), RUNNER), "start"], input=json.dumps(request), capture_output=True, text=True, env=env, cwd=repo)
    check("without a session in the request the agent's own session id is used", done.returncode == 0 and state_files(os.path.join(cache, "devstride-plugin", "workflows")) == ["thread-7.I123.json"], done.stderr)
    env["CLAUDE_CODE_SESSION_ID"] = "claude-9"
    done = subprocess.run([sys.executable, "-B", os.path.join(roots("fixture"), RUNNER), "start"], input=json.dumps(request), capture_output=True, text=True, env=env, cwd=repo)
    check("... the first of the two the claim helper reads", done.returncode == 0 and "claude-9.I123.json" in os.listdir(os.path.join(cache, "devstride-plugin", "workflows")), done.stderr)


def section_reporting():
    module = load()
    vector = FIX["definitionHash"]
    definition = FIX["definitions"][vector["definition"]]
    run = Driver(definition=vector["definition"], plain=True)
    check("the definition's hash is the reporting helper's, on a shared test vector",
          run.answer["definitionHash"] == vector["sha256"] == module.REPORT.definition_hash(definition)
          == hashlib.sha256(module.REPORT.canonical_json(run.answer["reports"][0]["definition"])).hexdigest(), run.answer["definitionHash"])
    run = Driver(definition="mostly-off", plain=True)
    calls = run.answer["reports"]
    check("one command that switches five steps off journals them all for one send, the definition with the run's first event",
          len(calls) == 1 and calls[0]["definition"] == FIX["definitions"]["mostly-off"]
          and [event["type"] for event in calls[0]["events"]] == ["run-started"] + ["step-decided"] * 5 + ["step-issued"]
          and [r["status"] for r in calls[0]["reports"]] == ["skipped"] * 5 + ["running"]
          and calls[0]["reports"][0]["ran"] == {"source": "off"} and calls[0]["events"][1]["payload"]["decision"] == "off"
          and [event["actor"] for event in calls[0]["events"]] == ["agent"] + ["script"] * 5 + ["agent"], calls)
    final = run.done()
    journal = history(run.cache, final["runId"])
    faults = [fault for event in journal for fault in SC.schema_faults(event, SCHEMA)]
    check("every event of the run is one the schema allows, and the last one ends it as the run table names it",
          not faults and [event["clientSequence"] for event in journal] == list(range(1, len(journal) + 1))
          and (journal[-1]["type"], journal[-1]["payload"]["outcome"], journal[-1]["payload"]["trackerOutcome"]) == ("run-finished", "completed", "completed")
          and final["reports"][-1]["run"] == {"outcome": "completed", "endedAt": journal[-1]["occurredAt"]}, faults[:3])
    check("the runner hands out no step reports and has no command that takes what became of one",
          "reported" not in module.COMMANDS and "unsent" not in module.COMMANDS and not hasattr(module, "replay_reports")
          and all(refused(run.call(command, {"item": "I123", "ok": True}), "bad-request") for command in ("reported", "unsent")))
    check("the runner keeps no second copy of the helper's rules",
          not re.search(r"def (canonical_json|definition_hash|normalize_repository|clean_verdict|clean_evidence|clean_links|build_report_arguments)\b|sort_keys=True, separators=\(\",\", \":\"\), ensure_ascii=False|VERDICT_MAX|EVIDENCE_MAX",
                        open(os.path.join(ROOT, RUNNER)).read()))


def history(cache, run_id):
    """Every event a run has journaled and not sent, in order."""
    return [event for box in SC.outboxes(cache).values() if box["runId"] == run_id for event in box["events"]]


def state_files(folder):
    """The state files of a state folder: the outboxes beside them are not runs."""
    return sorted(name for name in os.listdir(folder) if not name.endswith(".outbox.json"))


class Sent:
    """A run driven in this process whose one network call is answered by a stand-in tracker."""

    def __init__(self, module, tracker=None, definition="build", environ=None, config=None, session="s1", cache=None, cwd=None, start=None, clock=0):
        self.module, self.tracker = module, tracker if tracker is not None else SC.Tracker(SCHEMA, catalogs=[module.catalog_hash()])
        self.cache = cache or fresh("cache")
        self.repo = cwd or new_repo()
        if config is not None:
            os.makedirs(os.path.join(self.repo, ".claude"))
            with open(os.path.join(self.repo, ".claude", "ds-config.json"), "w") as out:
                json.dump(config, out)
        self.world = SC.scripted_world(module, self.tracker, self.cache, environ=environ)
        self.session, self.clock, self.said = session, clock, []
        definition = definition if isinstance(definition, dict) else FIX["definitions"][definition]
        self.answer = self.call("start", dict({"definition": definition, "context": dict(FIX["context"], cwd=self.repo)}, **(start or {})))
        self.run_id = self.answer["runId"]

    def call(self, command, request, after=1):
        self.clock += after
        answer = self.module.run_command(command, dict(request, session=self.session, now="2026-03-04T%02d:%02d:%02d.000Z" % (
            self.clock // 3600, self.clock // 60 % 60, self.clock % 60)), self.world)
        if answer.get("say"):
            self.said.append(answer["say"])
        return answer

    def done(self, output=None, after=1):
        step = self.answer["step"]
        self.answer = self.call("done", {"item": "I123", "stepId": step["id"], "attempt": step["attempt"],
                                         "output": output or canned(step["contract"], self.repo)}, after)
        return self.answer

    def to_end(self):
        while self.answer["action"] == "run":
            self.done()
        return self.answer

    def folder(self):
        return os.path.join(self.cache, "devstride-plugin", "workflows")

    def state(self):
        with open(os.path.join(self.folder(), "%s.I123.json" % self.session)) as handle:
            return json.load(handle)

    def unsent(self):
        return [event["clientSequence"] for event in history(self.cache, self.run_id)]

    def held(self):
        return [event["clientSequence"] for event in self.tracker.events(self.run_id)]

    def records(self):
        return [arguments for tool, arguments in self.tracker.calls if tool == SC.RECORD_TOOL]


def section_history():
    """The run's history: one event a transition, kept in an outbox beside the state and sent by the
    runner itself; every way sending can go, none of which stops a step."""
    module = load()
    catalog = hashlib.sha256(SC.canonical(REAL_CATALOG)).hexdigest()
    check("the catalog's hash is the hash of its canonical form, read without a command having run", module.catalog_hash() == catalog, module.catalog_hash())

    # reached: a tracker that does not hold this plugin's step contracts yet
    run = Sent(module, SC.Tracker(SCHEMA))
    first = [(tool, sorted(arguments)) for tool, arguments in run.tracker.calls]
    check("the first send meets a tracker with no catalog: the catalog goes up once, then the same batch again, with the definition",
          first == [(SC.RECORD_TOOL, ["definition", "events", "itemNumber", "machine", "runId", "sessionId"]), (SC.CATALOG_TOOL, ["catalog", "pluginVersion"]),
                    (SC.RECORD_TOOL, ["definition", "events", "itemNumber", "machine", "runId", "sessionId"])]
          and run.tracker.calls[1][1]["catalog"] == REAL_CATALOG and run.tracker.calls[2][1]["definition"] == FIX["definitions"]["build"]
          and run.held() == [1, 2] and run.unsent() == [] and "say" not in run.answer, first)
    check("... and the catalog's hash on run-started is the hash the tracker gives the document it was sent",
          run.tracker.events(run.run_id)[0]["payload"]["catalogHash"] == catalog and catalog in run.tracker.catalogs, catalog)
    final = run.to_end()
    events = run.tracker.events(run.run_id)
    check("a Build run to the end sends every event in order, each command's as it happens, and leaves no outbox",
          final["action"] == "finished" and run.held() == list(range(1, 25)) and not SC.outboxes(run.cache) and run.said == []
          and [tool for tool, _ in run.tracker.calls].count(SC.CATALOG_TOOL) == 1 and run.tracker.refusals == [], (run.held(), run.said, run.tracker.refusals))
    check("... the definition goes only with the batch that holds the run's first event, the machine and the item with every batch",
          ["definition" in call for call in run.records()] == [True, True] + [False] * (len(run.records()) - 2)
          and all(call["machine"] == "scenario-machine" and call["itemNumber"] == "I123" and call["sessionId"] == "s1" for call in run.records()))
    opens = {}
    for event in events:
        opens.setdefault(event["payload"]["command"]["n"], event["clientSequence"])
    check("... every event names its command, and what a command read is on its first event only",
          all(opens[event["payload"]["command"]["n"]] == event["clientSequence"] for event in events if "observed" in event["payload"])
          and [event["payload"]["command"]["name"] for event in events[:3]] == ["start", "start", "done"]
          and any(event["payload"].get("observed", {}).get("head") for event in events), [e["payload"]["command"] for e in events][:4])
    text = json.dumps([call["events"] for call in run.records()])
    check("... and nothing sent names a folder of this machine: not the checkout, not the state folder",
          run.repo not in text and run.cache not in text and os.path.realpath(run.repo) not in text and '"cwd"' not in text)
    users = "/" + "Users"  # spelled in two parts: this file ships, and names no real home folder
    homes = module.fit_event({"payload": {"result": {"receipt": users + "/jane/app/.git/devstride/verification/a1.json"},
                                          "proof": {"receipt": "C:\\Users\\Jane Smith\\app\\r.json", "page": "https://example.com" + users + "/pat"},
                                          "evidence": ["receipt at (/mnt/c" + users + "/Jane Smith/app/r.json)", "dir C:\\Users\\jane /b and 3/4 passed"]}})["payload"]
    check("... and a path under a home folder is kept from ~ on, so no event names the machine's account; a web address is left alone",
          homes == {"result": {"receipt": "~/app/.git/devstride/verification/a1.json"},
                    "proof": {"receipt": "~\\app\\r.json", "page": "https://example.com" + users + "/pat"},
                    "evidence": ["receipt at (~/app/r.json)", "dir ~ /b and 3/4 passed"]}, homes)
    status = run.call("status", {"item": "I123"})
    before = len(run.tracker.calls)
    check("status says how much history the run has and how much is unsent, and sends nothing itself",
          status["history"] == {"events": 24, "unsent": 0, "stopped": None, "off": False, "lost": None, "dropped": 0} and len(run.tracker.calls) == before and "reports" not in status, status["history"])

    # one event a transition, by kind
    run = Sent(module)
    run.done()
    run.done()
    run.done()
    waited = run.call("wait", {"item": "I123", "stepId": "build", "attempt": 1, "reason": "the tests are running"})
    parked = run.done("BUILD: NEEDS DECISION keep the old export format?\n")
    resumed = run.call("resume", {"item": "I123", "answer": "yes, keep it"})
    run.answer = resumed
    failed = run.done("BUILD: BLOCKED the tests cannot be made to pass\n")
    run.answer = run.call("resume", {"item": "I123"})
    kinds = [(event["type"], event.get("stepId"), event.get("attempt"), event["actor"]) for event in run.tracker.events(run.run_id)][7:]
    check("a wait, a question for a person, the person's answer, a failed answer and a resume are each their own events, in order",
          kinds == [("step-issued", "build", 1, "agent"), ("step-waiting", "build", 1, "agent"), ("step-answered", "build", 1, "agent"),
                    ("run-stopped", None, None, "agent"), ("run-resumed", None, None, "person"), ("step-issued", "build", 2, "agent"),
                    ("step-answered", "build", 2, "agent"), ("run-stopped", None, None, "agent"), ("run-resumed", None, None, "agent"),
                    ("step-issued", "build", 3, "agent")], kinds)
    by_kind = dict((event["clientSequence"], event["payload"]) for event in run.tracker.events(run.run_id))
    stops = [event["payload"] for event in run.tracker.events(run.run_id) if event["type"] == "run-stopped"]
    answers = [event["payload"] for event in run.tracker.events(run.run_id) if event["type"] == "run-resumed"]
    check("... the wait carries its reason, the question leaves the run open, the failure ends it as failed, and the person's answer is kept",
          by_kind[9]["reason"] == "the tests are running" and by_kind[10]["status"] == "waiting"
          and (stops[0]["kind"], stops[0].get("trackerOutcome")) == ("needs-person", None) and (stops[1]["kind"], stops[1]["trackerOutcome"]) == ("failed", "failed")
          and answers[0]["answer"] == "yes, keep it" and answers[1]["answer"] is None, (stops, answers))
    check("... and the steps the events show are the steps the runner's own status shows",
          [(row["stepId"], row["status"], row["attempt"]) for row in SC.step_reports(run.tracker.events(run.run_id)) if row["stepId"] == "build"]
          == [("build", "waiting", 1), ("build", "failed", 2), ("build", "running", 3)]
          and [row for row in run.call("status", {"item": "I123"})["rows"] if row["stepId"] == "build"][0]["attempt"] == 3)
    secret = run.call("wait", {"item": "I123", "stepId": "build", "attempt": 3, "reason": "waiting on token ghp_" + "a1B2" * 9})
    last = run.tracker.events(run.run_id)[-1]
    check("a wait reason that looks like a credential is withheld from the history", last["type"] == "step-waiting" and "ghp_" not in json.dumps(last), last["payload"])

    # a step that waits on its person hands DevStride the question; resume reads the person's answer back
    run = Sent(module)
    run.done()
    run.done()
    run.done()
    run.done("BUILD: NEEDS DECISION keep the old export format, or move to the new one?\n")
    asked = [event for event in run.tracker.events(run.run_id) if event["type"] == "step-answered" and event["payload"]["status"] == "waiting"][-1]
    check("a step that waits on its person carries what it asks: the question, whole, no choices, a person at the terminal",
          asked["payload"].get("question") == {"text": "keep the old export format, or move to the new one?", "whole": True,
                                                "choices": [], "freeText": True, "unattended": False}, asked["payload"].get("question"))
    before = len(run.tracker.calls)
    run.tracker.answers[(run.run_id, "build", 1)] = "switch it over this week"
    run.answer = run.call("resume", {"item": "I123"})
    read = [arguments for tool, arguments in run.tracker.calls[before:] if tool == SC.ANSWER_TOOL]
    check("resume with no answer reads the one the person gave in DevStride, once, for the waiting step and attempt",
          read == [{"runId": run.run_id, "stepId": "build", "attempt": 1}], read)
    check("... and hands it to the step, issued again", run.answer["action"] == "run" and run.answer["step"]["id"] == "build"
          and run.answer["payload"].get("answer") == "switch it over this week", run.answer)
    resumed = [event for event in run.tracker.events(run.run_id) if event["type"] == "run-resumed"][-1]
    check("... while the history's resume never repeats the person's words", resumed["payload"]["answer"] is None
          and "switch it over this week" not in json.dumps(run.tracker.events(run.run_id)), resumed["payload"])
    check("... and is still the person's, saying they answered in DevStride, which the tracker takes: the history is not stuck",
          resumed["actor"] == "person" and resumed["payload"].get("answeredIn") == "devstride" and run.tracker.refusals == []
          and run.unsent() == [], (resumed, run.tracker.refusals))
    run.done("BUILD: NEEDS DECISION which export folder?\n")
    run.answer = run.call("resume", {"item": "I123"})
    check("a question nobody has answered yet is issued again with no answer, as before",
          run.answer["action"] == "run" and run.answer["payload"].get("answer") is None, run.answer)
    run.done("BUILD: NEEDS DECISION which export folder?\n")
    run.tracker.answers[(run.run_id, "build", 3)] = "ignored"
    before = len(run.tracker.calls)
    run.answer = run.call("resume", {"item": "I123", "answer": "the shared one"})
    check("an answer given to resume itself wins, and DevStride is not asked",
          run.answer["payload"].get("answer") == "the shared one"
          and [tool for tool, _ in run.tracker.calls[before:]].count(SC.ANSWER_TOOL) == 0, run.answer)
    run.done("BUILD: NEEDS DECISION use token ghp_" + "a1B2" * 9 + "?\n")
    asked = [event for event in run.tracker.events(run.run_id) if event["type"] == "step-answered"][-1]
    check("a question that looks like a credential is withheld whole and marked not whole",
          asked["payload"]["question"]["text"] == "[withheld]" and asked["payload"]["question"]["whole"] is False
          and "ghp_" not in json.dumps(asked), asked["payload"]["question"])
    run.tracker.down = True
    run.answer = run.call("resume", {"item": "I123"})
    check("a DevStride that cannot be reached reads as no answer: the step is issued again",
          run.answer["action"] == "run" and run.answer["payload"].get("answer") is None, run.answer)
    run = Sent(module, environ={"DEVSTRIDE_UNATTENDED": "1"})
    run.done()
    run.done()
    run.done()
    step = run.answer["step"]
    handed = run.call("hand-back", {"item": "I123", "stepId": step["id"], "attempt": step["attempt"],
                                    "reason": "The session ended its turn with this step still open: which spec?", "question": True})
    asked = [event for event in run.tracker.events(run.run_id) if event["type"] == "step-answered"][-1]
    check("a hand-back the launcher marks as a question carries its reason as the question, and says nobody is at the terminal",
          handed["action"] == "stopped" and asked["payload"].get("question") == {
              "text": "The session ended its turn with this step still open: which spec?", "whole": True, "choices": [],
              "freeText": True, "unattended": True}, asked["payload"])
    run = Sent(module, environ={"DEVSTRIDE_UNATTENDED": "1"})
    run.done()
    run.done()
    run.done()
    step = run.answer["step"]
    whole = "Built the parser; the tests pass.\n\nShould the importer read the v2 format\tor the v1?\x07"
    run.call("hand-back", {"item": "I123", "stepId": step["id"], "attempt": step["attempt"], "question": True,
                           "reason": "The session ended its turn with this step still open: Built the parser; the tests pass.",
                           "questionText": whole})
    asked = [event for event in run.tracker.events(run.run_id) if event["type"] == "step-answered"][-1]
    check("a hand-back with the session's last message asks the person that whole message, line breaks and tabs kept",
          (asked["payload"].get("question") or {}).get("text") == whole[:-1].strip()
          and asked["payload"]["question"]["whole"] is True, asked["payload"].get("question"))
    run = Sent(module, environ={"DEVSTRIDE_UNATTENDED": "1"})
    run.done()
    run.done()
    run.done()
    step = run.answer["step"]
    run.call("hand-back", {"item": "I123", "stepId": step["id"], "attempt": step["attempt"], "question": True,
                           "reason": "The session ended its turn with this step still open: Report.", "questionText": "Report. " + "y" * 1400})
    asked = [event for event in run.tracker.events(run.run_id) if event["type"] == "step-answered"][-1]
    check("... cut to the tracker's 1,000 characters and marked not whole when it is longer",
          len((asked["payload"].get("question") or {}).get("text") or "") == 1000 and asked["payload"]["question"]["whole"] is False,
          asked["payload"].get("question"))
    for label, said, expected, whole_ in (
            ("a credential past the part shown withholds nothing: the shown part is asked, marked not whole",
             "Report. " + "y" * 1400 + " AKIAIOSFODNN7EXAMPLE", "Report. " + "y" * 992, False),
            ("a credential the cut would split in two: the step's one-line reason is asked, none of it shown",
             "Report. " + "y" * 982 + " AKIAIOSFODNN7EXAMPLE and more", "The session ended its turn with this step still open: Use it?", False),
            ("a credential in the part shown: the step's one-line reason is asked instead of a bare withheld",
             "Use AKIAIOSFODNN7EXAMPLE to deploy?", "The session ended its turn with this step still open: Use it?", False)):
        other = Sent(module, environ={"DEVSTRIDE_UNATTENDED": "1"})
        other.done()
        other.done()
        other.done()
        at = other.answer["step"]
        other.call("hand-back", {"item": "I123", "stepId": at["id"], "attempt": at["attempt"], "question": True,
                                 "reason": "The session ended its turn with this step still open: Use it?",
                                 "questionText": said})
        put = ([event for event in other.tracker.events(other.run_id) if event["type"] == "step-answered"][-1]["payload"]
               .get("question") or {})
        check("... " + label, put.get("text") == expected and put.get("whole") is whole_, put)
    try:
        run.call("hand-back", {"item": "I123", "stepId": step["id"], "attempt": step["attempt"], "question": True,
                               "reason": "x", "questionText": 7})
        code = None
    except module.Refuse as refusal:
        code = refusal.code
    check("... and a question text that is not text is refused", code == "bad-request", code)
    for flag in ({}, {"question": False}):
        other = Sent(module, environ={"DEVSTRIDE_UNATTENDED": "1"})
        other.done()
        other.done()
        other.done()
        step = other.answer["step"]
        handed = other.call("hand-back", dict({"item": "I123", "stepId": step["id"], "attempt": step["attempt"],
                                             "reason": "Reached the turn limit (40 turns) with nobody to ask"}, **flag))
        asked = [event for event in other.tracker.events(other.run_id) if event["type"] == "step-answered"][-1]
        check("a hand-back not marked as a question (%s) still stops the run for a person, but asks nothing" % (flag or "no flag"),
              handed["action"] == "stopped" and asked["payload"]["status"] == "waiting" and "question" not in asked["payload"], asked["payload"])

    # a confirm's question takes only its yes or no, and an answer given in DevStride is the person's
    confirming = load(plugin_copy("plugin-confirm", confirm_catalog()))

    def confirm_run():
        run = Sent(confirming, tracker=SC.Tracker(SCHEMA, catalogs=[confirming.catalog_hash()]), definition=confirm_definition())
        run.done("CHECK: NOT RUN\nthe hook's file is missing\n```json\n{\"state\": \"not run\"}\n```\n")
        return run

    other = confirm_run()
    asked = [event for event in other.tracker.events(other.run_id) if event["type"] == "step-answered"][-1]
    check("a confirm asks with its yes and no as the only answers: no words are taken",
          asked["payload"].get("question", {}).get("choices") == ["yes", "no"] and asked["payload"]["question"]["freeText"] is False,
          asked["payload"].get("question"))
    other.tracker.answers[(other.run_id, "check", 1)] = "yes"
    other.answer = other.call("resume", {"item": "I123"})
    resumed = [event for event in other.tracker.events(other.run_id) if event["type"] == "run-resumed"][-1]
    check("a yes given in DevStride accepts the confirm: the resume is the person's, says where they answered, and the tracker takes it",
          other.answer["action"] == "run" and other.answer["step"]["id"] == "after" and resumed["actor"] == "person"
          and resumed["payload"]["answer"] is None and resumed["payload"]["answeredIn"] == "devstride" and resumed["payload"]["confirm"] == "yes"
          and other.tracker.refusals == [] and other.unsent() == [], (other.answer, resumed, other.tracker.refusals))
    other = confirm_run()
    other.tracker.answers[(other.run_id, "check", 1)] = "maybe later"
    other.answer = other.call("resume", {"item": "I123"})
    check("an answer from DevStride a confirm cannot use is read as no answer: the step is asked again, nothing refused",
          other.answer["action"] == "run" and other.answer["step"]["id"] == "check" and other.answer["step"]["attempt"] == 2
          and other.tracker.refusals == [], (other.answer, other.tracker.refusals))

    # a session a machine's supervisor started for a command from DevStride (DEVSTRIDE_COMMAND_ID)
    def command_events(value):
        if value is None:
            os.environ.pop("DEVSTRIDE_COMMAND_ID", None)
        else:
            os.environ["DEVSTRIDE_COMMAND_ID"] = value
        try:
            run = Sent(module)
            run.done()
            run.done()
            run.done()
            run.done("BUILD: NEEDS DECISION keep the old export format?\n")
            run.answer = run.call("resume", {"item": "I123", "answer": "yes"})
            events = run.tracker.events(run.run_id)
        finally:
            os.environ.pop("DEVSTRIDE_COMMAND_ID", None)
        return ([e["payload"] for e in events if e["type"] == "run-started"][0],
                [e["payload"] for e in events if e["type"] == "run-resumed"][0])
    started, resumed = command_events("cmd-0001")
    check("run-started and run-resumed carry the command's id when the supervisor set it",
          started.get("commandId") == "cmd-0001" and resumed.get("commandId") == "cmd-0001", (started, resumed))
    started, resumed = command_events(None)
    bad_started, bad_resumed = command_events("not an id!")
    check("... and no command id otherwise, nor one that is not a command's id",
          "commandId" not in started and "commandId" not in resumed and "commandId" not in bad_started
          and "commandId" not in bad_resumed, (started, resumed, bad_started))

    # a refusal writes nothing
    held, state, calls = list(run.held()), open(os.path.join(run.folder(), "s1.I123.json")).read(), len(run.tracker.calls)
    refusals = 0
    for command, request in (("done", {"item": "I123", "stepId": "review", "attempt": 1, "output": "REVIEW: PASSED"}),
                             ("done", {"item": "I123", "stepId": "build", "attempt": 9, "output": "BUILD: BUILT"}),
                             ("wait", {"item": "I123", "stepId": "merge", "attempt": 1, "reason": "x"}), ("resume", {"item": "I999"}), ("next", {"item": "I999"})):
        try:
            run.call(command, request)
        except module.Refuse:
            refusals += 1
    check("a refused command journals nothing, sends nothing and leaves the state as it was",
          refusals == 5 and run.held() == held and run.unsent() == [] and len(run.tracker.calls) == calls
          and open(os.path.join(run.folder(), "s1.I123.json")).read() == state, refusals)

    # not reached, then reached: the outbox survives and drains in order
    tracker = SC.Tracker(SCHEMA, catalogs=[catalog])
    tracker.down = True
    again = Sent(module, tracker)
    check("a send that fails keeps the events in the outbox, says the one line, and the step is handed out all the same",
          is_run(again.answer, "claim", 1) and again.answer["say"] == HISTORY_LINE and again.unsent() == [1, 2] and again.held() == []
          and again.state()["sendAfter"] == "2026-03-04T00:01:01.000Z" and again.state()["historySaid"] is True, again.answer.get("say"))
    mode = stat.S_IMODE(os.stat(os.path.join(again.folder(), "s1.I123.outbox.json")).st_mode)
    check("the outbox is an owner-only file beside the state, and no temporary file is left", mode == 0o600 and sorted(os.listdir(again.folder())) == ["s1.I123.json", "s1.I123.outbox.json"], oct(mode))
    tries = len(again.tracker.calls)
    again.done()
    again.done(after=58)
    check("for the next 60 seconds nothing is sent and nothing more is said, while the outbox keeps growing in order",
          len(again.tracker.calls) == tries and again.said == [HISTORY_LINE] and again.unsent() == [1, 2, 3, 4, 5, 6] and is_run(again.answer, "branch", 1), again.said)
    again.done(after=1)
    check("... and after them one more try is made, which fails again without a second line",
          len(again.tracker.calls) == tries + 1 and again.said == [HISTORY_LINE] and again.state()["sendAfter"] == "2026-03-04T00:02:01.000Z", again.state().get("sendAfter"))
    again.tracker.down = False
    again.done(after=30)
    check("a tracker that is back is not tried before the minute is up", again.held() == [] and len(again.unsent()) == 10)
    again.done(after=31)
    check("once it is, the whole outbox goes in order with the definition, the file is gone and the wait is over",
          again.held() == list(range(1, 13)) and again.unsent() == [] and not SC.outboxes(again.cache) and "sendAfter" not in again.state()
          and "definition" in again.records()[-1] and again.tracker.refusals == [], (again.held(), again.tracker.refusals))
    again.to_end()
    check("... and the run ends with its whole history held, having said its one line once", again.held() == list(range(1, 25)) and again.said == [HISTORY_LINE])

    # an older server: no such tool
    old = Sent(module, SC.Tracker(SCHEMA, tools=()), cwd=new_repo(remote="https://example.com/acme/app.git"))
    old.to_end()
    listed = old.call("status", {"all": True, "unsent": True})
    check("an older DevStride with no such tool never stops a step: the run finishes, says its one line once, and keeps its history to send later",
          old.answer["action"] == "finished" and old.said == [HISTORY_LINE] and old.unsent() == list(range(1, 25))
          and old.tracker.refusals and all("Unknown tool" in reason for reason in old.tracker.refusals), old.said)
    check("status for every run lists the history DevStride does not hold yet",
          listed["unsent"] == [{"runId": old.run_id, "sessionId": "s1", "item": "I123", "events": 24, "since": "2026-03-04T00:00:01.000Z", "ended": True}], listed.get("unsent"))
    # ... which a later run of the same checkout sends once DevStride is reached
    later = Sent(module, SC.Tracker(SCHEMA, catalogs=[catalog]), cache=old.cache, cwd=old.repo, session="s2", clock=1000)
    check("a later run that reaches DevStride sends the ended run's history too, from its first event, and its outbox goes",
          [e["clientSequence"] for e in later.tracker.events(old.run_id)] == list(range(1, 25)) and later.tracker.events(old.run_id)[-1]["type"] == "run-finished"
          and sorted(SC.outboxes(later.cache)) == [] and later.held() == [1, 2], sorted(SC.outboxes(later.cache)))

    # history kept for one organization is never sent to another
    home = SC.Tracker(SCHEMA, tools=())
    home.org = "org-a"
    kept = Sent(module, home, cwd=new_repo(remote="https://example.com/acme/app.git"))
    kept.to_end()
    other = SC.Tracker(SCHEMA, catalogs=[catalog])
    other.org = "org-b"
    elsewhere = Sent(module, other, cache=kept.cache, cwd=kept.repo, session="s2", clock=1000)
    check("an ended run's history kept for one organization is not sent when the same checkout signs in to another",
          other.events(kept.run_id) == [] and len(history(kept.cache, kept.run_id)) == 24 and elsewhere.held() == [1, 2]
          and all(box["org"] == ("org-a" if box["runId"] == kept.run_id else "org-b") for box in SC.outboxes(kept.cache).values()), sorted(SC.outboxes(kept.cache)))
    theirs = SC.Tracker(SCHEMA, catalogs=[catalog])
    theirs.org = "org-b"
    fetched = Sent(module, theirs, start={"fetched": {"match": None, "organizationId": "org-a"}})
    fetched.done()
    check("a run whose workflow was fetched from one organization sends no history under a key that signs in to another, from its first event on",
          theirs.calls == [] and fetched.held() == [] and fetched.unsent() == [1, 2, 3, 4]
          and all(box["org"] == "org-a" for box in SC.outboxes(fetched.cache).values()), (len(theirs.calls), fetched.unsent()))
    wrapped = Sent(module, theirs, start={"fetched": {"data": {"match": None, "organizationId": "org-a"}}})
    check("... the same when the fetch's answer came wrapped, as the route gives it", theirs.calls == [] and wrapped.unsent() == [1, 2])
    theirs.org = "org-a"
    fetched.done(after=120)
    check("... and all of it once the key signs in to the organization the workflow came from", fetched.held() == [1, 2, 3, 4, 5, 6] and fetched.unsent() == [], fetched.held())
    moved = SC.Tracker(SCHEMA, catalogs=[catalog])
    moved.org, moved.down = "org-a", True
    owned = Sent(module, moved)
    tries = len(moved.calls)
    moved.org, moved.down = "org-b", False
    owned.done(after=120)
    check("a run's own waiting history is not sent either, once its checkout signs in to another organization",
          len(moved.calls) == tries and owned.held() == [] and owned.unsent() == [1, 2, 3, 4])
    moved.org = "org-a"
    owned.done(after=120)
    check("... and is sent, in order, when it signs in to the first again", owned.held() == [1, 2, 3, 4, 5, 6] and owned.unsent() == [], owned.held())

    # switched off while some history waits: what waits is not sent
    quiet = SC.Tracker(SCHEMA, catalogs=[catalog])
    quiet.down = True
    late = Sent(module, quiet)
    tries, quiet.down = len(quiet.calls), False
    late.world = SC.scripted_world(module, quiet, late.cache, environ={"DEVSTRIDE_WORKFLOWS": "0"})
    late.done(after=120)
    status = late.call("status", {"item": "I123"})
    check("history switched off while some of it waits: nothing more is kept and what waits is not sent, though DevStride is back",
          len(quiet.calls) == tries and late.held() == [] and late.unsent() == [1, 2] and status["history"] == {"events": 2, "unsent": 2, "stopped": None, "off": True, "lost": None, "dropped": 0},
          (len(quiet.calls), late.unsent(), status["history"]))
    late.world = SC.scripted_world(module, quiet, late.cache)
    late.done(after=1)
    check("... and switched on again, what waited goes with what follows", late.held() == [1, 2, 3, 4] and late.unsent() == [], late.held())
    below = Sent(module, config={"workflows": None})
    os.makedirs(os.path.join(below.repo, "frontend"))
    inner = Sent(module, cwd=os.path.join(below.repo, "frontend"))
    check("the switch in the checkout's config is honoured by a run started in a folder below its top",
          inner.tracker.calls == [] and not inner.state().get("eventSeq"), inner.tracker.calls[:1])

    # out of order
    class Behind(SC.Tracker):
        """Holds events 1 and 2 already, and says so once the way the tracker names the event it expects."""
        told = False

        def call(self, tool, arguments):
            if tool == SC.RECORD_TOOL and not self.told and arguments["events"][-1]["clientSequence"] >= 4:
                self.told = True
                self.calls.append((tool, copy.deepcopy(arguments)))
                super().call(tool, dict(arguments, events=arguments["events"][:2]))
                del self.calls[-1]
                return {"outcome": "OUT_OF_ORDER", "expectedClientSequence": 3}
            return super().call(tool, arguments)

    tracker = Behind(SCHEMA, catalogs=[catalog])
    tracker.down = True
    behind = Sent(module, tracker)
    tracker.down = False
    behind.done(after=61)
    sent = [[event["clientSequence"] for event in call["events"]] for call in behind.records()]
    check("told the event DevStride expects, the runner drops what it already holds and sends again from that event",
          behind.tracker.told and sent[-2:] == [[1, 2, 3, 4], [3, 4]] and behind.held() == [1, 2, 3, 4] and behind.unsent() == []
          and behind.said == [HISTORY_LINE], sent)
    gone = Sent(module, SC.Tracker(SCHEMA, catalogs=[catalog]))
    gone.tracker.runs[gone.run_id]["events"] = gone.tracker.runs[gone.run_id]["events"][:1]  # DevStride lost what this machine no longer holds
    gone.done()
    check("when DevStride expects an event this machine no longer holds, the run's history stops with its own line and the run carries on",
          is_run(gone.answer, "start", 1) and gone.answer["say"] == module.HISTORY_STOPPED["gap"] and gone.state()["historyStopped"] == "gap" and gone.unsent() == [], gone.answer.get("say"))
    told = gone.tracker.deliveries.get(gone.run_id)
    lost = gone.call("status", {"all": True, "unsent": True})["lost"]
    check("... DevStride is told why and how many events were not kept, and the run is listed as one that lost history",
          told == [{"history": {"lost": "gap", "droppedEvents": gone.state()["historyDropped"]}}] and gone.state()["historyDropped"] >= 1
          and [(row["runId"], row["item"], row["reason"], row["dropped"], row["ended"], row["told"]) for row in lost]
          == [(gone.run_id, "I123", "gap", gone.state()["historyDropped"], False, True)], (told, lost))
    first, records = gone.state()["historyDropped"], len(gone.records())
    gone.done()
    check("... a later command counts the events it would have kept, and tells DevStride nothing new",
          gone.state()["historyDropped"] > first and len(gone.tracker.deliveries[gone.run_id]) == 1, gone.state()["historyDropped"])
    gone.to_end()
    status = gone.call("status", {"item": "I123"})
    check("... and nothing more of it is sent or said; the final count goes once, when the run ends",
          gone.answer["action"] == "finished" and len(gone.records()) == records and gone.said == [module.HISTORY_STOPPED["gap"]]
          and gone.tracker.deliveries[gone.run_id][1:] == [{"history": {"lost": "gap", "droppedEvents": gone.state()["historyDropped"]}}]
          and status["history"]["lost"] == "gap" and status["history"]["dropped"] == gone.state()["historyDropped"]
          and gone.call("status", {"all": True, "unsent": True})["lost"][0]["ended"] is True, (gone.tracker.deliveries, status["history"]))

    # history full
    full = Sent(module, SC.Tracker(SCHEMA, catalogs=[catalog], limit=4))
    full.done()
    full.done()
    check("a run DevStride holds as much of as it keeps is told so once, in its own line, and the step is handed out",
          is_run(full.answer, "branch", 1) and full.answer["say"] == module.HISTORY_STOPPED["history-full"] and full.held() == [1, 2, 3, 4]
          and full.state()["historyStopped"] == "history-full" and not SC.outboxes(full.cache), full.answer.get("say"))
    records = len(full.records())
    check("... DevStride is told its history is full, with the events it did not take",
          full.tracker.deliveries.get(full.run_id) == [{"history": {"lost": "history-full", "droppedEvents": full.state()["historyDropped"]}}]
          and full.state()["historyDropped"] >= 1, full.tracker.deliveries)
    full.to_end()
    status = full.call("status", {"item": "I123"})
    check("... after which the run sends no more history, says no more and finishes",
          full.answer["action"] == "finished" and len(full.records()) == records and full.said == [module.HISTORY_STOPPED["history-full"]]
          and status["history"]["stopped"] == "history-full" and status["history"]["unsent"] == 0
          and status["history"]["lost"] == "history-full" and status["history"]["dropped"] == full.state()["historyDropped"]
          and len(full.tracker.deliveries[full.run_id]) == 2, status["history"])

    # a full outbox
    limit = module.OUTBOX_MAX_BYTES
    try:
        small = Sent(module, SC.Tracker(SCHEMA, tools=()))
        module.OUTBOX_MAX_BYTES = len(open(os.path.join(small.folder(), "s1.I123.outbox.json"), "rb").read()) + 2500
        while small.answer["action"] == "run" and len(small.said) < 2:
            small.done()
        kept = small.unsent()
        check("an outbox that has outgrown its size keeps what it holds, says its own line once, and the run carries on",
              small.said == [HISTORY_LINE, module.HISTORY_STOPPED["outbox-full"]] and small.state()["historyStopped"] == "outbox-full"
              and kept == list(range(1, len(kept) + 1)) and small.state()["eventSeq"] == len(kept), (small.said, kept))
        dropped = small.state().get("historyDropped") or 0
        small.done()
        check("... no later event is kept or counted", small.answer["action"] == "run"
              and small.unsent() == kept and small.state()["eventSeq"] == len(kept), small.unsent())
        lost = small.call("status", {"all": True, "unsent": True})
        check("... the events it did not keep are counted, and the run is listed both as unsent and as one that lost history",
              dropped >= 1 and small.state()["historyDropped"] > dropped
              and [row["runId"] for row in lost["unsent"]] == [small.run_id]
              and [(row["reason"], row["dropped"], row["told"]) for row in lost["lost"]] == [("outbox-full", small.state()["historyDropped"], False)],
              (dropped, lost))
        small.tracker.tools = (SC.RECORD_TOOL, SC.CATALOG_TOOL)
        small.tracker.catalogs.add(catalog)
        small.done(after=61)
        check("... what it held still goes once DevStride is reached, and the run finishes having said its two lines once",
              small.held() == kept and small.unsent() == [] and small.to_end()["action"] == "finished" and small.held() == kept and len(small.said) == 2,
              (small.held(), small.tracker.refusals))
    finally:
        module.OUTBOX_MAX_BYTES = limit

    # an outbox that cannot be written: the events are lost, counted and said, and the history carries on
    torn = Sent(module, SC.Tracker(SCHEMA, catalogs=[catalog]))
    writes, real = [], module.write_file

    def failing(folder, name, data):
        if name.endswith(module.OUTBOX_SUFFIX) and not writes:
            writes.append(name)
            raise OSError("disk full")
        return real(folder, name, data)
    module.write_file = failing
    try:
        before = torn.state()["eventSeq"]
        torn.done()
    finally:
        module.write_file = real
    state = torn.state()
    check("events this machine could not write are counted and said once, and the step is handed out",
          is_run(torn.answer, "start", 1) and torn.said == [module.HISTORY_DROPPED_LINE] and state["historyWriteFailed"] is True
          and state["historyDropped"] >= 1 and state["eventSeq"] == before and not state.get("historyStopped"), (torn.said, state.get("historyDropped")))
    check("... DevStride is told part of the history was lost, though the history carries on",
          torn.tracker.deliveries.get(torn.run_id) == [{"history": {"lost": "write-failed", "droppedEvents": state["historyDropped"]}}],
          torn.tracker.deliveries)
    torn.to_end()
    status = torn.call("status", {"item": "I123"})
    check("... the events that follow are kept and sent as before, the count does not grow, and the line is not said again",
          torn.answer["action"] == "finished" and torn.unsent() == [] and torn.held() == list(range(1, torn.state()["eventSeq"] + 1))
          and torn.state()["historyDropped"] == state["historyDropped"] and torn.said == [module.HISTORY_DROPPED_LINE]
          and status["history"] == {"events": torn.state()["eventSeq"], "unsent": 0, "stopped": None, "off": False,
                                    "lost": "write-failed", "dropped": state["historyDropped"]}
          and len(torn.tracker.deliveries[torn.run_id]) == 1, (status["history"], torn.tracker.deliveries))

    # a DevStride with no delivery call (an older one): asked once, then no more
    old = Sent(module, SC.Tracker(SCHEMA, catalogs=[catalog], limit=4, tools=(SC.RECORD_TOOL, SC.CATALOG_TOOL, SC.ANSWER_TOOL)))
    old.done()
    old.done()
    tries = lambda sent: len([tool for tool, _ in sent.tracker.calls if tool == SC.DELIVERY_TOOL])
    check("a DevStride that has no delivery call is asked once, and the step is handed out with only the history's own line",
          old.answer["action"] == "run" and old.state()["historyStopped"] == "history-full" and tries(old) == 1
          and old.said == [module.HISTORY_STOPPED["history-full"]] and old.state().get("deliveryOff") is True, (tries(old), old.said))
    while old.answer["action"] == "run":
        old.done(after=61)
    listed = old.call("status", {"all": True, "unsent": True})["lost"]
    check("... it is never asked again, and the run stays listed as lost and not told",
          old.answer["action"] == "finished" and tries(old) == 1
          and [(row["reason"], row["told"], row["ended"]) for row in listed] == [("history-full", False, True)], (tries(old), listed))

    # a delivery report that fails for any other reason waits a minute, and is told once DevStride is back
    class Flaky(SC.Tracker):
        def call(self, tool, arguments):
            if tool == SC.DELIVERY_TOOL and self.flaky:
                self.calls.append((tool, arguments))
                raise SC.Refused("unreachable")
            return SC.Tracker.call(self, tool, arguments)
    away = Sent(module, Flaky(SCHEMA, catalogs=[catalog], limit=4))
    away.tracker.flaky = True
    away.done()
    away.done()
    check("a delivery report that fails is kept owed, and the step is handed out",
          away.answer["action"] == "run" and tries(away) == 1 and away.state().get("deliveryFailedSince")
          and away.state().get("deliveryAfter") and not away.state().get("deliveryOff") and not away.tracker.deliveries, tries(away))
    away.done()
    away.done()
    check("... for the next minute it is not tried again, however many commands run", tries(away) == 1, tries(away))
    away.tracker.flaky = False
    away.done(after=61)
    check("... and once DevStride is back the report goes, and the run is listed as told",
          tries(away) == 2 and [report["history"]["lost"] for report in away.tracker.deliveries[away.run_id]] == ["history-full"]
          and "deliveryAfter" not in away.state() and away.call("status", {"all": True, "unsent": True})["lost"][0]["told"] is True,
          away.tracker.deliveries)

    # a long outage: another run's commands spend none of an ended run's tries, and its report goes once DevStride is back
    tracker = SC.Tracker(SCHEMA, catalogs=[catalog])
    repo = new_repo(remote="https://example.com/acme/app.git")
    owed = Sent(module, tracker, cwd=repo)
    owed.done()
    tracker.down = True
    limit = module.OUTBOX_MAX_BYTES
    try:
        module.OUTBOX_MAX_BYTES = 6000
        while owed.answer["action"] == "run" and owed.state().get("historyStopped") != "outbox-full":
            owed.done()
        owed.to_end()
    finally:
        module.OUTBOX_MAX_BYTES = limit
    other = Sent(module, tracker, cwd=repo, session="s2", cache=owed.cache, clock=owed.clock + 120)
    for _ in range(12):
        other.call("next", {"item": "I123"}, after=61)
    offline = owed.state()
    tracker.down = False
    other.call("next", {"item": "I123"}, after=61)
    check("during a long outage another run's commands do not give up an ended run's report, and once DevStride is back its loss is told",
          owed.answer["action"] == "finished" and offline["historyStopped"] == "outbox-full" and not offline.get("deliveryOff")
          and [report["history"]["lost"] for report in tracker.deliveries.get(owed.run_id, [])] == ["outbox-full"],
          (offline.get("deliveryOff"), tracker.deliveries.get(owed.run_id)))
    # ... the same with a run that has nothing of its own to send: its commands reach for DevStride only for the ended run
    tracker = SC.Tracker(SCHEMA, catalogs=[catalog])
    repo = new_repo(remote="https://example.com/acme/app.git")
    owed = Sent(module, tracker, cwd=repo)
    owed.done()
    idle = Sent(module, tracker, cwd=repo, session="s2", cache=owed.cache, clock=owed.clock + 1)
    tracker.down = True
    limit = module.OUTBOX_MAX_BYTES
    try:
        module.OUTBOX_MAX_BYTES = 6000
        while owed.answer["action"] == "run" and owed.state().get("historyStopped") != "outbox-full":
            owed.done()
        owed.to_end()
    finally:
        module.OUTBOX_MAX_BYTES = limit
    idle.clock = owed.clock + 120
    for _ in range(12):
        idle.call("next", {"item": "I123"}, after=61)
    offline = owed.state()
    tracker.down = False
    idle.call("next", {"item": "I123"}, after=61)
    check("... and an idle run's commands, with nothing of their own to send, do not give it up either",
          idle.unsent() == [] and offline["historyStopped"] == "outbox-full" and not offline.get("deliveryOff")
          and [report["history"]["lost"] for report in tracker.deliveries.get(owed.run_id, [])] == ["outbox-full"],
          (idle.unsent(), offline.get("deliveryOff"), tracker.deliveries.get(owed.run_id)))
    # a report not taken for a week since its first failure is given up then, before another call is made
    reports = lambda: len([1 for tool, arguments in tracker.calls if tool == SC.DELIVERY_TOOL and arguments.get("runId") == owed.run_id])
    made = []
    for age in (module.KEEP_SECONDS - 60, module.KEEP_SECONDS):
        at = module.epoch_of("2026-03-04T00:00:00.000Z") + idle.clock + 61  # when idle's next command runs
        stale = dict(owed.state(), deliverySent=None, deliveryFailedSince=module.stamp(at - age))
        for key in ("deliveryAfter", "deliveryOff"):
            stale.pop(key, None)
        module.store_state(owed.folder(), stale)
        before = reports()
        tracker.down = True
        idle.call("next", {"item": "I123"}, after=61)
        tracker.down = False
        made.append((reports() - before, owed.state().get("deliveryOff")))
    check("... a report not taken for a week since its first failure is tried until then, and given up at the week without another call",
          made == [(1, None), (0, True)], made)

    # a run DevStride does not hold yet is told again later, and that uses none of its tries
    class Unheld(SC.Tracker):
        def call(self, tool, arguments):
            if tool == SC.DELIVERY_TOOL and self.unheld:
                self.calls.append((tool, arguments))
                return {"outcome": "RUN_UNKNOWN"}
            return SC.Tracker.call(self, tool, arguments)
    unknown = Sent(module, Unheld(SCHEMA, catalogs=[catalog], limit=4))
    unknown.tracker.unheld = True
    unknown.done()
    unknown.done()
    unknown.done()
    waiting = unknown.state()
    unknown.tracker.unheld = False
    unknown.done(after=61)
    check("a report on a run DevStride does not hold yet is not marked told, and goes a minute later",
          tries(unknown) == 2 and "deliverySent" not in waiting and waiting.get("deliveryAfter") and not waiting.get("deliveryOff")
          and [report["history"]["lost"] for report in unknown.tracker.deliveries.get(unknown.run_id, [])] == ["history-full"]
          and unknown.state().get("deliverySent"),
          (tries(unknown), [waiting.get(key) for key in ("deliverySent", "deliveryAfter", "deliveryOff")], unknown.tracker.deliveries))

    # a run DevStride never holds takes its turn: the other ended runs' reports still go
    class Partly(SC.Tracker):
        def call(self, tool, arguments):
            if tool == SC.DELIVERY_TOOL and (self.refuse or arguments.get("runId") in self.unheld):
                self.calls.append((tool, arguments))
                if self.refuse:
                    raise SC.Refused("unreachable")
                return {"outcome": "RUN_UNKNOWN"}
            return SC.Tracker.call(self, tool, arguments)
    tracker = Partly(SCHEMA, catalogs=[catalog], limit=4)
    tracker.refuse, tracker.unheld = True, set()
    repo = new_repo(remote="https://example.com/acme/app.git")
    never = Sent(module, tracker, cwd=repo)
    never.to_end()
    known = Sent(module, tracker, cwd=repo, session="s2", cache=never.cache, clock=never.clock + 120)
    known.to_end()
    tracker.refuse, tracker.unheld = False, {never.run_id}
    sweeper = Sent(module, tracker, cwd=repo, session="s3", cache=never.cache, clock=known.clock + 120)
    for _ in range(4):
        sweeper.call("next", {"item": "I123"}, after=61)
    check("a run DevStride never holds does not keep the next ended run's report from going",
          [report["history"]["lost"] for report in tracker.deliveries.get(known.run_id, [])] == ["history-full"]
          and not tracker.deliveries.get(never.run_id) and never.state().get("deliveryAfter"),
          (tracker.deliveries.get(known.run_id), tracker.deliveries.get(never.run_id)))

    # a command whose time is spent reads no other run's state, though no failed send holds it back
    ready = dict(owed.state())
    for key in ("sendAfter", "deliveryAfter"):
        ready.pop(key, None)
    reads, real_states = [], module.own_states
    module.own_states = lambda *args: reads.append(1) or real_states(*args)
    try:
        module.send_delivery(owed.world, owed.folder(), ready, time.monotonic() + module.SEND_SECONDS)
        timely = len(reads)
        module.send_delivery(owed.world, owed.folder(), ready, time.monotonic() - 1)
    finally:
        module.own_states = real_states
    check("a command with no time left reads no other run's state to tell DevStride about it", timely == 1 and len(reads) == 1, (timely, len(reads)))

    # history switched off after it stopped: nothing more is counted
    muted = Sent(module, SC.Tracker(SCHEMA, catalogs=[catalog], limit=4))
    muted.done()
    muted.done()
    counted = muted.state()["historyDropped"]
    muted.world.env["DEVSTRIDE_WORKFLOWS"] = "0"
    muted.done()
    muted.done()
    check("with history switched off after it stopped, no further event is counted as dropped",
          muted.state()["historyStopped"] == "history-full" and muted.state()["historyDropped"] == counted, (counted, muted.state()["historyDropped"]))

    # a run that lost nothing tells DevStride nothing
    plain = Sent(module, SC.Tracker(SCHEMA, catalogs=[catalog]))
    plain.to_end()
    check("a run that lost nothing makes no delivery call and is not listed",
          plain.answer["action"] == "finished" and not plain.tracker.deliveries
          and not [tool for tool, _ in plain.tracker.calls if tool == SC.DELIVERY_TOOL]
          and plain.call("status", {"all": True, "unsent": True})["lost"] == [], plain.tracker.deliveries)

    # switched off
    for label, environ, config in (("the machine variable DEVSTRIDE_WORKFLOWS=0", {"DEVSTRIDE_WORKFLOWS": "0"}, None), ("workflows set to null in the config", None, {"workflows": None})):
        off = Sent(module, environ=environ, config=config)
        off.to_end()
        status = off.call("status", {"item": "I123"})
        check("switched off by %s: nothing is kept, nothing is sent, nothing is said, and the run finishes" % label,
              off.answer["action"] == "finished" and off.tracker.calls == [] and os.listdir(off.folder()) == ["s1.I123.json"] and off.said == []
              and not off.state().get("eventSeq") and status["history"] == {"events": 0, "unsent": 0, "stopped": None, "off": True, "lost": None, "dropped": 0}, (off.tracker.calls[:1], os.listdir(off.folder())))
    # switched off, then on: a run with no history yet opens it where it stands
    carried = Sent(module, environ={"DEVSTRIDE_WORKFLOWS": "0"})
    carried.done()
    carried.world = SC.scripted_world(module, carried.tracker, carried.cache)
    carried.done()
    opened = carried.tracker.events(carried.run_id)
    check("a run that kept no history until now opens it where it stands: run-started numbered 1, marked carried over, with the definition",
          [event["type"] for event in opened] == ["run-started", "step-answered", "step-issued"] and opened[0]["payload"]["carriedOver"] is True
          and opened[0]["clientSequence"] == 1 and "definition" in carried.records()[0] and carried.tracker.refusals == [], [e["type"] for e in opened])

    # a start that replaces a run ends the old one in its own history
    first = Sent(module)
    first.done()
    second = Sent(module, first.tracker, cache=first.cache, cwd=first.repo, start={"replace": True}, clock=100)
    ended = first.tracker.events(first.run_id)
    check("a run replaced by a new start ends in its own history as interrupted, and the new run names the one it replaced",
          second.run_id != first.run_id and ended[-1]["type"] == "run-finished" and ended[-1]["payload"]["trackerOutcome"] == "interrupted"
          and [e["clientSequence"] for e in ended] == list(range(1, len(ended) + 1))
          and second.tracker.events(second.run_id)[0]["payload"]["replacedRunId"] == first.run_id and not SC.outboxes(first.cache), [e["type"] for e in ended])

    # another session adopts a run: its unsent history moves with it
    owner = Sent(module, SC.Tracker(SCHEMA, tools=()), cwd=new_repo(remote="https://example.com/acme/app.git"))
    owner.done()
    owner.done()
    owner.done()
    owner.done("BUILD: NEEDS DECISION keep the old export format?\n")
    taken = SC.Tracker(SCHEMA, catalogs=[catalog])
    adopted = module.run_command("resume", {"item": "I123", "workflow": "build", "answer": "yes", "cwd": owner.repo, "session": "s9", "now": "2026-03-04T05:00:00.000Z"},
                                 SC.scripted_world(module, taken, owner.cache))
    moved = taken.events(owner.run_id)
    check("a run another session adopts takes its unsent history with it: one state file, no outbox left, the history sent in order under the new session",
          is_run(adopted, "build", 2) and sorted(os.listdir(owner.folder())) == ["s9.I123.json"] and [e["clientSequence"] for e in moved] == list(range(1, len(moved) + 1))
          and [e["type"] for e in moved][-3:] == ["run-adopted", "run-resumed", "step-issued"] and moved[-3]["payload"]["toSessionId"] == "s9"
          and taken.runs[owner.run_id]["sessionId"] == "s9" and taken.refusals == [], (sorted(os.listdir(owner.folder())), [e["type"] for e in moved][-3:], taken.refusals))

    # two commands on one run close together: neither loses nor repeats an event
    quick = Sent(module)
    quick.done(after=0)
    quick.call("wait", {"item": "I123", "stepId": "start", "attempt": 1, "reason": "one"}, after=0)
    quick.call("wait", {"item": "I123", "stepId": "start", "attempt": 1, "reason": "two"}, after=0)
    quick.done(after=0)
    check("commands in the same second are numbered on from each other: no event lost, none twice",
          quick.held() == list(range(1, 9)) and [e["payload"]["command"]["n"] for e in quick.tracker.events(quick.run_id)] == [1, 1, 2, 2, 3, 4, 5, 5]
          and quick.tracker.refusals == [], quick.held())

    # what became of a send never puts back a state another command has written since
    class Meanwhile(SC.Tracker):
        """Fails the send, and while it is out another command of the same run is answered."""
        inner, nested = None, None

        def call(self, tool, arguments):
            if self.inner and self.nested is None:
                self.nested = False
                self.nested = self.inner()
            raise SC.Refused("unreachable")

    race = Sent(module, Meanwhile(SCHEMA))
    race.clock += 61
    race.tracker.inner = lambda: race.call("wait", {"item": "I123", "stepId": "claim", "attempt": 1, "reason": "written meanwhile"}, after=0)
    race.tracker.nested = None
    outer = race.call("next", {"item": "I123"}, after=0)
    state = race.state()
    check("a command written while another one's send was out is not undone by that send's bookkeeping",
          race.tracker.nested and state["steps"]["claim"]["waiting"] is not None and is_run(outer, "claim", 1), state["steps"]["claim"])
    check("... and its event is in the outbox, numbered on, with none lost", race.unsent() == [1, 2, 3] and history(race.cache, race.run_id)[-1]["type"] == "step-waiting", race.unsent())

    # the real network call, against a server of this machine only: reached, and one that never finishes answering
    import http.server, threading

    class Local(http.server.BaseHTTPRequestHandler):
        tracker, hang, release, seen = SC.Tracker(SCHEMA, catalogs=[catalog]), False, threading.Event(), []

        def log_message(self, *args):
            pass

        def do_POST(self):
            body = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)))
            Local.seen.append((self.path, self.headers.get("X-DevStride-Api-Key"), self.headers.get("X-DevStride-Organization-Id")))
            if Local.hang:
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", "100000")
                self.end_headers()
                self.wfile.write(b'{"jsonrpc": "2.0", ')  # the headers and a first part arrive; the rest never does
                self.wfile.flush()
                Local.release.wait(60)
                return
            try:
                text, failed = json.dumps(Local.tracker.call(body["params"]["name"], body["params"]["arguments"])), False
            except SC.Refused as error:
                text, failed = str(error), True
            data = json.dumps({"jsonrpc": "2.0", "id": 1, "result": {"content": [{"type": "text", "text": text}], "isError": failed}}).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Local)
    server.daemon_threads = True
    threading.Thread(target=server.serve_forever, daemon=True).start()
    try:
        key = {"DEVSTRIDE_PLUGIN_TEST_URL": "http://127.0.0.1:%d" % server.server_address[1], "DEVSTRIDE_API_KEY": "test-key",
               "DEVSTRIDE_API_SECRET": "test-secret", "DEVSTRIDE_ORG_ID": "test-org", "DEVSTRIDE_MACHINE_NAME": "test-machine"}
        cache, repo = fresh("cache"), new_repo()
        rc, answer, _, err = cli(ROOT, "start", {"definition": FIX["definitions"]["build"], "context": dict(FIX["context"], cwd=repo)}, cache, cwd=repo, env=key)
        held = Local.tracker.events(answer["runId"]) if answer else []
        check("through the real call, with the machine's key and name, a command's events reach the server and the outbox is gone",
              rc == 0 and is_run(answer, "claim", 1) and "say" not in answer and [e["clientSequence"] for e in held] == [1, 2] and not SC.outboxes(cache)
              and Local.seen[0] == ("/mcp", "test-key", "test-org") and Local.tracker.runs[answer["runId"]]["machine"] == "test-machine"
              and "reports" not in answer, (rc, err, Local.seen[:1]))
        Local.hang = True
        began = time.time()
        rc, slow, _, err = cli(ROOT, "done", {"item": "I123", "stepId": "claim", "attempt": 1, "output": canned("claim@1", repo)}, cache, cwd=repo, env=key)
        took = time.time() - began
        check("a server that starts answering and never finishes is given up on inside the time limit: the step is handed out, the events are kept (%.1fs)" % took,
              rc == 0 and is_run(slow, "start", 1) and slow["say"] == HISTORY_LINE and 4 <= took < 9
              and [e["clientSequence"] for e in history(cache, slow["runId"])] == [3, 4], (rc, took, err))
        Local.hang = False
        Local.release.set()
        rc, late, _, err = cli(ROOT, "done", {"item": "I123", "stepId": "start", "attempt": 1, "output": canned("start@1", repo), "now": "2099-01-01T00:00:00Z"}, cache, cwd=repo, env=key)
        check("... and they go with a later command, in order, once the server answers again",
              rc == 0 and [e["clientSequence"] for e in Local.tracker.events(late["runId"])] == [1, 2, 3, 4, 5, 6] and not SC.outboxes(cache) and Local.tracker.refusals == [],
              (rc, err, Local.tracker.refusals))
        asked = len(Local.seen)
        step = late["step"]
        rc, other, _, err = cli(ROOT, "done", {"item": "I123", "stepId": step["id"], "attempt": step["attempt"], "output": canned(step["contract"], repo),
                                               "now": "2099-01-01T00:10:00Z"}, cache, cwd=repo, env=dict(key, DEVSTRIDE_ORG_ID="other-org"))
        with open(os.path.join(cache, "devstride-plugin", "workflows", "s1.I123.json")) as handle:
            kept_for = json.load(handle).get("historyOrg")
        check("the real key's organization is the one the history is kept for: the same run under another organization's key asks the server nothing",
              rc == 0 and kept_for == "test-org" and len(Local.seen) == asked and [e["clientSequence"] for e in history(cache, other["runId"])] == [7, 8],
              (rc, err, kept_for, len(Local.seen) - asked))
    finally:
        Local.release.set()
        server.shutdown()
        server.server_close()


def section_records():
    """A repaired step's attempt and the completeness check."""
    run = Driver()
    run.until("review")
    stopped = run.done(canned("review@1", run.repo).replace('"cycles"', '"rounds"'))
    failed = run.step_reports([stopped])[-1]
    repaired = run.done_by_hand("review", 1)
    fixed = [r for r in run.step_reports([repaired]) if r["stepId"] == "review"]
    check("a step repaired by hand is reported as a later attempt, so the tracker's finished failure does not hide it",
          is_stopped(stopped, "failed", "review") and (failed["status"], failed["attempt"]) == ("failed", 1)
          and is_run(repaired, "merge", 1) and [(r["status"], r["attempt"]) for r in fixed] == [("done", 2)]
          and repaired["recorded"]["attempt"] == 1, (failed, fixed))

    module = load()
    definition = FIX["definitions"]["build"]
    ids = [step["id"] for phase in definition["phases"] for step in phase["steps"]]
    tracked = lambda statuses, state="ended": {"runs": [{"state": state, "workflow": {"hash": "h"}, "reports": [
        {"stepId": step, "attempt": attempt, "status": status} for step, attempt, status in statuses]}], "definitions": {"h": definition}}
    judge = lambda answer: run.call("judge", {"item": "I123", "answer": answer})[1]
    done = [(step, 1, "done") for step in ids]
    check("every step done is complete", judge(tracked(done)) == {"item": "I123", "verdict": "complete", "gaps": [], "line": "I123: complete"})
    missing = judge(tracked([entry for entry in done if entry[0] not in ("risk-check", "review")]))
    check("a required step never reported is named", missing["verdict"] == "incomplete"
          and missing["gaps"] == [{"stepId": "risk-check", "reason": "missing"}, {"stepId": "review", "reason": "missing"}]
          and missing["line"] == "I123: incomplete (never reported: risk-check, review)", missing)
    check("a later attempt that passed overrides an earlier failure",
          judge(tracked(done + [("review", 1, "failed"), ("review", 2, "done")]))["verdict"] == "complete")
    check("a newest attempt that failed is a gap",
          judge(tracked(done + [("merge", 2, "failed")]))["gaps"] == [{"stepId": "merge", "reason": "failed"}])
    check("a step still running in an ended run never finished",
          judge(tracked(done[:4] + [("risk-check", 1, "running")]))["gaps"][0] == {"stepId": "risk-check", "reason": "unfinished"})
    check("a run still going is running, not incomplete", judge(tracked(done[:4] + [("risk-check", 1, "running")], "open"))["verdict"] == "running")
    check("an item with no run was not reported", judge({"runs": [], "definitions": {}})["verdict"] == "not-reported")
    check("a run whose definition the tracker does not hold cannot be judged",
          judge({"runs": [{"state": "ended", "workflow": {"hash": "x"}, "reports": []}], "definitions": {}})["verdict"] == "unknown")
    check("a run still going with every step done is complete", judge(tracked(done, "open"))["verdict"] == "complete")
    early = lambda statuses: dict(tracked(statuses), runs=[dict(tracked(statuses)["runs"][0], outcome="ended-early")])
    check("a run that ended early by design (a dry run) is complete without its later steps, as the tracker says",
          judge(early(done[:4]))["verdict"] == "complete")
    check("a run that ended early still names a step that failed or never finished",
          judge(early(done[:3] + [("risk-check", 1, "running")]))["gaps"] == [{"stepId": "risk-check", "reason": "unfinished"}])
    odd = run.call("judge", {"item": "I123", "answer": {"runs": [{"workflow": {"hash": ["x"]}, "reports": 3}], "definitions": {}}})
    worse = run.call("judge", {"item": "I123", "answer": {"runs": [{"workflow": {"hash": "h"}, "reports": [7]}], "definitions": {"h": {"phases": [{"name": "p", "steps": [3]}]}}}})
    check("an answer that is not the tracker's never crashes the runner",
          odd[0] == 0 and odd[1]["verdict"] == "unknown" and (worse[0] == 0 and worse[1]["verdict"] == "unknown" or refused(worse, "bad-request")), (odd, worse))
    check("judge needs the item and the tracker's answer", refused(run.call("judge", {"item": "I123"}), "bad-request")
          and refused(run.call("judge", {"answer": {"runs": []}}), "bad-request"))
    check("the completeness rule skips a step that is switched off or does not always run",
          module.judge_run({"reports": []}, {"phases": [{"name": "p", "steps": [
              {"id": "a", "run": {"source": "off"}, "when": {"mode": "always"}, "onFail": "stop"},
              {"id": "b", "run": {"source": "builtin"}, "when": {"mode": "manual"}, "onFail": "stop"}]}]}) == ("complete", []))


def section_repository():
    module = load()
    for case in FIX["repository"]:
        repo = new_repo(case["remote"])
        run = Driver(definition="claim-only", repo=repo)
        got = run.answer["reports"][0].get("repository")
        check("repository: %s -> %s" % (case["remote"], case["expect"]),
              got == case["expect"] == module.REPORT.read_repository(repo) and run.state()["context"]["repository"] == case["expect"], got)
    run = Driver(definition="claim-only", plain=True)
    check("repository: a directory with no git -> none", "repository" not in run.answer["reports"][0] and run.state()["context"]["repository"] is None)


def section_static():
    path = os.path.join(ROOT, RUNNER)
    source = open(path, encoding="utf-8").read()
    out = os.path.join(WORK, "compiled.pyc")
    done = subprocess.run([sys.executable, "-B", "-c", "import py_compile, sys; py_compile.compile(sys.argv[1], cfile=sys.argv[2], doraise=True)", path, out], capture_output=True, text=True)
    check("the runner compiles", done.returncode == 0 and os.path.isfile(out), done.stderr)
    tree = ast.parse(source)
    try:
        ast.parse(source, feature_version=(3, 8))
        old = True
    except (SyntaxError, TypeError):
        old = False
    check("the runner's syntax is valid for Python 3.8", old)
    imported = sorted(set(a.name.split(".")[0] for n in ast.walk(tree) if isinstance(n, ast.Import) for a in n.names)
                      | set((n.module or "").split(".")[0] for n in ast.walk(tree) if isinstance(n, ast.ImportFrom)))
    allowed = ["datetime", "hashlib", "importlib", "json", "os", "re", "secrets", "stat", "subprocess", "sys", "threading", "time"]
    check("the runner imports the standard library only (%s)" % " ".join(imported), imported == allowed, imported)
    check("the runner imports no network module", not set(imported) & {"socket", "http", "urllib", "ssl", "ftplib", "smtplib", "xmlrpc", "asyncio", "requests"}
          and not re.search(r"\b(socket|urllib|http\.client|ssl|requests)\b", source))
    helpers = re.findall(r'for name in \(([^)]*)\):\n\s+spec = importlib\.util\.spec_from_file_location', source)
    check("the three helpers, the library skill cache, the DevStride connection, the conversation reader, "
          "the approved runners' reader, the step engine's client and the unattended result are loaded by file path, and nothing else is",
          helpers == ['"workflow_report", "claim_record", "session_stop"'] and source.count("spec_from_file_location") == 7
          and 'spec_from_file_location("devstride_run_result", os.path.join(HERE, "run_result.py"))' in source
          and 'spec_from_file_location("library_skill", LIBRARY_PATH)' in source
          and 'spec_from_file_location("step_runner", os.path.join(HERE, "step_runner.py"))' in source
          and 'spec_from_file_location("run_conversation", os.path.join(HERE, "run_conversation.py"))' in source
          and 'spec_from_file_location("workflow_engine", os.path.join(HERE, "workflow_engine.py"))' in source
          and "__import__" not in source
          and len(re.findall(r'spec_from_file_location\("devstride_connection", ', source)) == 1, helpers)
    sends = [n for n in ast.walk(tree) if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute) and n.func.attr == "call_tool"]
    check("one place calls DevStride, through the connection helper, once and inside a time limit",
          len(sends) == 1 and ast.get_source_segment(source, sends[0]) == 'module.call_tool(tool, arguments, key, timeout=seconds, attempts=1)'
          and module_constant(tree, "SEND_SECONDS") == 5, [ast.get_source_segment(source, n) for n in sends])
    # A run DevStride hands out (workflow_engine.py) makes its worker calls in one place too, one
    # attempt each inside a time limit, tried again only while DevStride cannot be reached.
    engine_source = open(os.path.join(ROOT, "skills/run-workflow/scripts/workflow_engine.py")).read()
    engine_tree = ast.parse(engine_source)
    engine_sends = [n for n in ast.walk(engine_tree) if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute) and n.func.attr == "call_tool"]
    check("the step engine's calls go through the connection helper in one place, once and inside a time limit",
          len(engine_sends) == 1 and ast.get_source_segment(engine_source, engine_sends[0]) == 'module.call_tool(tool, arguments, key, timeout=CALL_SECONDS, attempts=1)'
          and module_constant(engine_tree, "CALL_SECONDS") == 20 and "subprocess" not in engine_source,
          [ast.get_source_segment(engine_source, n) for n in engine_sends])
    started = [n for n in ast.walk(tree) if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute) and isinstance(n.func.value, ast.Name) and n.func.value.id == "subprocess"]
    check("one place starts a process, and it starts git, never in literal-pathspec mode", len(started) == 1 and started[0].func.attr == "run" and ast.get_source_segment(source, started[0].args[0]).startswith('["git", "-C", cwd, "--no-literal-pathspecs"]')
          and "os.system" not in source and "os.popen" not in source and "os.exec" not in source and "os.spawn" not in source, len(started))
    calls = [n for n in ast.walk(tree) if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute) and n.func.attr == "git"]
    named = [n.args[1].value if len(n.args) > 1 and isinstance(n.args[1], ast.Constant) else None for n in calls]
    check("every git command the runner runs is read-only (%s)" % " ".join(sorted(set(str(n) for n in named))),
          len(calls) >= 4 and set(named) <= {"rev-parse", "diff", "patch-id", "ls-tree", "cat-file"}, named)
    module = load()
    check("... and the one place refuses any other", module.GIT_READ_ONLY == ("rev-parse", "diff", "patch-id", "ls-tree", "cat-file"))
    for command in (("commit", "-m", "x"), ("push",), ("fetch",), ("checkout", "main"), ("reset", "--hard"), ()):
        try:
            module.run_git(WORK, *command)
            stopped = False
        except module.GitFailed:
            stopped = True
        check("git %s is not run" % (command[0] if command else "(nothing)"), stopped)
    check("the runner never writes to a repository, a network or a skill", not re.search(r"\b(push|fetch|pull|commit|checkout|reset|merge)\b\"", source))
    diff = [n for n in calls if len(n.args) > 2 and isinstance(n.args[1], ast.Constant) and n.args[1].value == "diff"
            and isinstance(n.args[2], ast.Constant) and n.args[2].value == "--no-color"]
    flags = [a.value for a in diff[0].args[2:] if isinstance(a, ast.Constant)] if len(diff) == 1 else []
    check("the patch id's diff has fixed flags: no colour, no external diff, no text converter, no relative paths, fixed prefixes, "
          "submodules shown, three lines of context, no renames, one algorithm", flags == DIFF[1:] + ["--"], flags)
    patch = [n for n in calls if len(n.args) > 2 and isinstance(n.args[1], ast.Constant) and n.args[1].value == "patch-id"]
    check("... and the patch id counts every byte (--verbatim)", len(patch) == 1 and isinstance(patch[0].args[2], ast.Constant) and patch[0].args[2].value == "--verbatim")

    def fake(cwd, *args, **options):
        if args[0] == "patch-id":
            raise module.GitFailed("git patch-id failed")
        return b"diff"

    try:
        module.World(env={}, git=fake).patch_id(WORK, "main", "c" * 40)
        said = ""
    except module.GitFailed as error:
        said = str(error)
    check("a git that cannot do --verbatim stops the check with a reason that says so", "--verbatim" in said, said)


def module_constant(tree, name):
    for node in tree.body:
        if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == name for t in node.targets) and isinstance(node.value, ast.Constant):
            return node.value.value
    return None


def confirm_catalog():
    """The real catalog plus three test contracts: a check a person may confirm, a step that reads
    what was confirmed, and nothing else."""
    def entry(label, values, payload, requires=()):
        return {"summary": "A test-only step.", "builtinSkill": "stand-in", "payload": payload, "argument": None,
                "verdict": {"label": label, "values": [{"value": v, "detail": "none", "class": c} for v, c in values]},
                "result": {"required": [], "types": {"state": "string", "answer": "string"}}, "proof": {"binding": "none"},
                "requires": list(requires), "claimPhase": None, "shipIntentStage": None}
    catalog = copy.deepcopy(REAL_CATALOG)
    catalog["contracts"]["confirm-check@1"] = entry("CHECK", [("CLEAR", "continue"), ("NOT RUN", "confirm"), ("HOLD", "stop")], {"answer": "step.answer?"})
    catalog["contracts"]["after-check@1"] = entry("AFTER", [("DONE", "continue")], {"said": "result:confirm-check@1.answer?", "state": "result:confirm-check@1.state?"},
                                                  ["confirm-check@1"])
    return catalog


def confirm_definition():
    definition = copy.deepcopy(FIX["definitions"]["claim-only"])
    definition.update(id="confirm-then-read", name="Confirm, then read", startsWhen="on-demand")
    step = definition["phases"][0]["steps"][0]
    steps = []
    for step_id, contract in (("check", "confirm-check@1"), ("after", "after-check@1")):
        steps.append(dict(copy.deepcopy(step), id=step_id, name=step_id.capitalize(), contract=contract,
                          run={"source": "builtin", "ref": "stand-in", "version": None}))
    definition["phases"][0]["steps"] = steps
    return definition


def section_additions():
    module = load()
    root = plugin_copy("plugin-confirm", confirm_catalog())
    definition = confirm_definition()

    def start(cache, item="I123", session="s1", cwd=None):
        cwd = cwd or fresh("plain")
        return cli(root, "start", {"definition": definition, "context": dict(FIX["context"], cwd=cwd, item=item)}, cache, cwd=cwd, session=session)[1]

    def state_of(cache, name):
        with open(os.path.join(cache, "devstride-plugin", "workflows", name)) as handle:
            return json.load(handle)

    def reports_of(answer):
        return [report for call in answer.get("reports", []) for report in call.get("reports", [])]

    # --- the confirm class ---
    check("the test catalog with a confirm verdict is sound, and so is the shipped one",
          module.check_catalog(confirm_catalog()) == [] and module.check_catalog(REAL_CATALOG) == [], module.check_catalog(confirm_catalog()))
    check("the shipped NOT RUN verdicts a person may accept are confirm, and no other verdict is",
          sorted((name, value["value"]) for name, entry in REAL_CATALOG["contracts"].items() for value in entry["verdict"]["values"] if value["class"] == "confirm")
          == [("post-deploy-check@1", "NOT RUN"), ("pre-merge-at-checks@1", "NOT RUN"), ("pre-merge-check@1", "NOT RUN"), ("pre-merge-recheck@1", "NOT RUN")])
    broken = confirm_catalog()
    broken["contracts"]["confirm-check@1"]["proof"] = {"binding": "tree", "required": ["tree"], "types": {"tree": "string"}}
    check("a confirm verdict in a contract that takes a proof is refused by the catalog check", any(f.startswith("confirm-proof: confirm-check@1") for f in module.check_catalog(broken)), module.check_catalog(broken))
    for label, types, required in (("no answer key", {"state": "string"}, []), ("an answer that is not text", {"answer": "count"}, []), ("a required answer", {"answer": "string"}, ["answer"])):
        broken = confirm_catalog()
        broken["contracts"]["confirm-check@1"]["result"] = {"required": required, "types": types}
        broken["contracts"]["after-check@1"]["payload"] = {}
        check("a confirm verdict whose result has %s is refused by the catalog check" % label,
              any(f.startswith("confirm-result: confirm-check@1") for f in module.check_catalog(broken)), module.check_catalog(broken))

    cache = fresh("cache")
    answer = start(cache)
    check("(the confirm run starts at the check)", is_run(answer, "check", 1), answer)
    rc, answer, _, _ = cli(root, "done", {"item": "I123", "stepId": "check", "attempt": 1, "output": "CHECK: NOT RUN\nthe hook's file is missing\n```json\n{\"state\": \"not run\"}\n```\n"}, cache)
    check("a confirm verdict stops the run waiting for the person, and says the stop is a confirmation",
          is_stopped(answer, "needs-person", "check") and answer.get("confirm") is True and answer["reason"] == "CHECK: NOT RUN"
          and answer["recorded"] == {"stepId": "check", "attempt": 1, "verdict": "CHECK: NOT RUN", "class": "confirm", "status": "waiting"}
          and reports_of(answer)[-1]["status"] == "waiting" and not ends_run(answer), answer)
    before = open(os.path.join(cache, "devstride-plugin", "workflows", "s1.I123.json")).read()
    for words in ("maybe later", "yesterday it ran", "", "nothing to add"):
        check("an answer of %r is neither yes nor no: refused, nothing changed" % words,
              refused(cli(root, "resume", {"item": "I123", "answer": words}, cache), "confirm-answer")
              and open(os.path.join(cache, "devstride-plugin", "workflows", "s1.I123.json")).read() == before)
    yes = "Yes, go on without it " + "x" * 2100  # longer than an event may carry
    rc, answer, _, _ = cli(root, "resume", {"item": "I123", "answer": yes}, cache)
    check_state = state_of(cache, "s1.I123.json")["steps"]["check"]
    sent = dict((e["type"], e["payload"]) for call in answer.get("reports", []) for e in call["events"])
    check("the person's reply is cut to an event's limit in both events that carry it: the resume and the step's result",
          sent["run-resumed"]["answer"] == yes[:2000] and sent["step-answered"]["result"] == {"state": "not run", "answer": yes[:2000]},
          (len(sent["run-resumed"]["answer"]), len(sent["step-answered"]["result"]["answer"])))
    check("a yes records the verdict as accepted without running the step again",
          is_run(answer, "after", 1) and check_state["attempt"] == 1 and check_state["status"] == "done" and check_state["accepted"] is True
          and check_state["verdict"] == "CHECK: NOT RUN (accepted)"
          and [(r["stepId"], r["attempt"], r["status"], r.get("verdict")) for r in reports_of(answer)]
          == [("check", 1, "done", "CHECK: NOT RUN (accepted)"), ("after", 1, "running", None)], (answer, check_state))
    check("the accepted answer's text reaches a later step through the result, beside what the step gave",
          answer["payload"]["said"] == yes and answer["payload"]["state"] == "not run", answer["payload"])
    rc, answer, _, _ = cli(root, "done", {"item": "I123", "stepId": "after", "attempt": 1, "output": "AFTER: DONE\n"}, cache)
    check("the run then finishes, and the accepted step's result carries the answer",
          answer["action"] == "finished" and answer["outcome"] == "completed"
          and answer["results"]["confirm-check@1"] == {"state": "not run", "answer": yes}, answer)

    cache = fresh("cache")
    start(cache)
    cli(root, "done", {"item": "I123", "stepId": "check", "attempt": 1, "output": "CHECK: NOT RUN\n"}, cache)
    rc, answer, _, _ = cli(root, "resume", {"item": "I123", "answer": "no"}, cache)
    ended = state_of(cache, "s1.I123.json")
    check("a no ends the run as declined: the step is not run again and the next one is never issued",
          rc == 0 and answer["action"] == "finished" and answer["outcome"] == "declined" and closes(answer, "interrupted")
          and ended["outcome"] == "declined" and ended["steps"]["check"]["attempt"] == 1 and ended["steps"]["check"]["verdict"] == "CHECK: NOT RUN (declined)"
          and ended["steps"]["check"]["accepted"] is False and ended["steps"]["after"]["status"] == "pending"
          and "answer" not in ended["steps"]["check"]["result"], answer)
    check("a declined run is over", refused(cli(root, "resume", {"item": "I123", "answer": "yes"}, cache), "no-run"))

    cache = fresh("cache")
    start(cache)
    cli(root, "done", {"item": "I123", "stepId": "check", "attempt": 1, "output": "CHECK: NOT RUN\n"}, cache)
    rc, answer, _, _ = cli(root, "resume", {"item": "I123"}, cache)
    check("a resume with no answer runs the check again instead", is_run(answer, "check", 2), answer)
    rc, answer, _, _ = cli(root, "done", {"item": "I123", "stepId": "check", "attempt": 2, "output": "CHECK: CLEAR\n"}, cache)
    check("... and a check that then passes hands no answer on", is_run(answer, "after", 1) and answer["payload"]["said"] is None, answer)

    # --- runs with no item are keyed by their run id, and a session holds one open of a workflow ---
    cache = fresh("cache")
    folder = os.path.join(cache, "devstride-plugin", "workflows")
    another = dict(copy.deepcopy(definition), id="confirm-then-read-again", name="Confirm, then read again")

    def begin(cache, definition=definition, cwd=None, session="s1", **more):
        """A start with no item, as the command line answers it."""
        cwd = cwd or fresh("plain")
        request = dict({"definition": definition, "context": dict(FIX["context"], cwd=cwd, item=None)}, **more)
        return cli(root, "start", request, cache, cwd=cwd, session=session)

    first = start(cache, item=None)
    a = first["runId"]
    result = begin(cache)
    check("a second start with no item of the same workflow is refused while the first is open: one such run to a session, as before run ids",
          is_run(first, "check", 1) and refused(result, "run-open") and "no item" in result[3] and state_files(folder) == ["s1.%s.json" % a],
          (result[3], state_files(folder)))
    rc, again, _, _ = begin(cache, fetched={"match": None})
    check("... with the tracker's answer the open run comes back where it is, with no notice, and no second run starts",
          rc == 0 and again["runId"] == a and is_run(again, "check", 1) and again["notice"] is None and state_files(folder) == ["s1.%s.json" % a], again)
    rc, replaced, _, _ = begin(cache, replace=True)
    check("... and replace ends it as interrupted, in its own file, and starts another",
          rc == 0 and replaced["runId"] != a and (replaced["reports"][0]["runId"], replaced["reports"][0]["run"]["outcome"]) == (a, "interrupted")
          and state_of(cache, "s1.%s.json" % a)["outcome"] == "interrupted" and state_of(cache, "s1.%s.json" % a)["current"] is None
          and state_of(cache, "s1.%s.json" % replaced["runId"])["outcome"] is None
          and [run["runId"] for run in cli(root, "status", {"all": True}, cache)[1]["runs"]] == [replaced["runId"]], replaced)
    check("the replaced run is over: it is not resumed", refused(cli(root, "resume", {"runId": a}, cache), "no-run"))
    cache = fresh("cache")
    folder = os.path.join(cache, "devstride-plugin", "workflows")
    first = start(cache, item=None)
    rc, second, _, _ = begin(cache, definition=another)
    a, b = first["runId"], second["runId"]
    check("a run with no item of another workflow starts beside the first: two runs, one file each, named by run id",
          rc == 0 and is_run(first, "check", 1) and is_run(second, "check", 1) and a != b
          and state_files(folder) == sorted(["s1.%s.json" % a, "s1.%s.json" % b]), state_files(folder))
    check("... and each workflow's own second start is still refused", refused(begin(cache), "run-open") and refused(begin(cache, definition=another), "run-open"))
    check("with two open runs, a command that names neither is refused", refused(cli(root, "next", {}, cache), "ambiguous-run"))
    rc, listed, _, _ = cli(root, "status", {"all": True}, cache)
    check("status with all lists both unfinished runs, oldest first, each with where it is",
          rc == 0 and [run["runId"] for run in listed["runs"]] == sorted([a, b], key=lambda r: (state_of(cache, "s1.%s.json" % r)["startedAt"], r))
          and dict((run["runId"], run["workflowId"]) for run in listed["runs"]) == {a: "confirm-then-read", b: "confirm-then-read-again"}
          and all(run["item"] is None and run["state"] == "running"
                  and run["position"] == {"stepId": "check", "index": 1, "of": 2} for run in listed["runs"]), listed)
    rc, answer, _, _ = cli(root, "done", {"runId": a, "stepId": "check", "attempt": 1, "output": "CHECK: CLEAR\n"}, cache)
    check("the first run is driven by its run id", is_run(answer, "after", 1) and answer["runId"] == a, answer)
    rc, answer, _, _ = cli(root, "done", {"runId": b, "stepId": "check", "attempt": 1, "output": "CHECK: NOT RUN\n"}, cache)
    check("... then the second, which stops for its person and stays open", is_stopped(answer, "needs-person", "check") and answer["runId"] == b
          and not ends_run(answer), answer)
    rc, status, _, _ = cli(root, "status", {"runId": a}, cache)
    check("status takes a run id", rc == 0 and status["runId"] == a and status["position"]["stepId"] == "after", status)
    rc, listed, _, _ = cli(root, "status", {"all": True}, cache)
    check("the list shows one run running and the other stopped, with its stop",
          dict((run["runId"], (run["state"], (run["stopped"] or {}).get("kind"), run["position"]["stepId"])) for run in listed["runs"])
          == {a: ("running", None, "after"), b: ("stopped", "needs-person", "check")}, listed)
    rc, answer, _, _ = cli(root, "resume", {"runId": b, "answer": "yes"}, cache)
    check("resume takes a run id and the answer reaches that run only",
          is_run(answer, "after", 1) and answer["runId"] == b and state_of(cache, "s1.%s.json" % a)["steps"]["check"]["answer"] is None, answer)
    rc, answer, _, _ = cli(root, "done", {"runId": a, "stepId": "after", "attempt": 1, "output": "AFTER: DONE\n"}, cache)
    check("the first run finishes while the second is still open", answer["action"] == "finished" and answer["runId"] == a, answer)
    check("... which leaves the second as the session's only open run", is_run(cli(root, "next", {}, cache)[1], "after", 1)
          and [run["runId"] for run in cli(root, "status", {"all": True}, cache)[1]["runs"]] == [b])
    third = start(cache, item="I123")
    check("a run for an item is listed beside the one with none",
          sorted((run["item"] or "", run["runId"]) for run in cli(root, "status", {"all": True}, cache)[1]["runs"]) == sorted([("", b), ("I123", third["runId"])]))
    check("another session's list does not show them", cli(root, "status", {"all": True}, cache, session="s2")[1] == {"runs": []})
    cli(root, "done", {"runId": b, "stepId": "after", "attempt": 1, "output": "AFTER: DONE\n"}, cache)
    cli(root, "resume", {"item": "I123", "close": True}, cache)
    check("a session with nothing unfinished lists nothing, also before any run exists",
          cli(root, "status", {"all": True}, cache)[1] == {"runs": []} and cli(root, "status", {"all": True}, fresh("cache"))[1] == {"runs": []})
    for label, request in (("all: false", {"all": False}), ("all with an item", {"all": True, "item": "I123"}), ("all with a run id", {"all": True, "runId": a})):
        check("status with %s is refused" % label, refused(cli(root, "status", request, cache), "bad-request"))

    # beside: a second run of the same workflow with no item, started on purpose
    cache = fresh("cache")
    folder = os.path.join(cache, "devstride-plugin", "workflows")
    a = start(cache, item=None)["runId"]
    rc, second, _, _ = begin(cache, beside=True)
    check("a start that says beside begins a second run of the same workflow while the first is open",
          rc == 0 and is_run(second, "check", 1) and second["runId"] != a and len(state_files(folder)) == 2
          and state_of(cache, "s1.%s.json" % a)["outcome"] is None, (second, state_files(folder)))
    check("... after which a plain start, a replace and a start with the tracker's answer are each refused: nothing says which run is meant",
          all(refused(begin(cache, **more), "ambiguous-run") for more in ({}, {"replace": True}, {"fetched": {"match": None}})) and len(state_files(folder)) == 2)
    cli(root, "resume", {"runId": a, "close": True}, cache)
    check("... until one of them is over: then the other is the session's one open run again", refused(begin(cache), "run-open"))
    for label, more, item in (("with an item", {"beside": True}, "I123"), ("with replace", {"beside": True, "replace": True}, None), ("as text", {"beside": "yes"}, None)):
        cwd = fresh("plain")
        result = cli(root, "start", dict({"definition": definition, "context": dict(FIX["context"], cwd=cwd, item=item)}, **more), fresh("cache"), cwd=cwd)
        check("beside %s is refused" % label, refused(result, "bad-request"), result[3])

    # a run with no item that an earlier plugin wrote (<session>.run.json) is carried on under its run id
    cache = fresh("cache")
    folder = os.path.join(cache, "devstride-plugin", "workflows")
    here = fresh("plain")
    old = start(cache, item=None, cwd=here)["runId"]
    os.rename(os.path.join(folder, "s1.%s.json" % old), os.path.join(folder, "s1.run.json"))
    check("the list shows a run kept under the earlier name", [run["runId"] for run in cli(root, "status", {"all": True}, cache)[1]["runs"]] == [old])
    rc, answer, _, _ = cli(root, "next", {}, cache)
    check("... and the next command carries it on in one file named by its run id",
          is_run(answer, "check", 1) and answer["runId"] == old and state_files(folder) == ["s1.%s.json" % old], state_files(folder))
    os.rename(os.path.join(folder, "s1.%s.json" % old), os.path.join(folder, "s1.run.json"))
    rc, answer, _, err = cli(root, "resume", {"runId": old, "cwd": here}, cache, cwd=here, session="s2")
    check("... and another session adopts it by its run id", rc == 0 and answer["runId"] == old and sorted(os.listdir(folder)) == ["s2.%s.json" % old, "s2.%s.outbox.json" % old], (err, os.listdir(folder)))
    # start meets a run kept under the earlier name exactly as it meets any other: refused, handed back, replaced
    for label, more, good in (
            ("is refused", {}, lambda result, files: refused(result, "run-open") and files == ["s1.%s.json" % old]),
            ("hands it back with the tracker's answer", {"fetched": {"match": None}},
             lambda result, files: result[0] == 0 and result[1]["runId"] == old and files == ["s1.%s.json" % old]),
            ("replaces it", {"replace": True},
             lambda result, files: result[0] == 0 and result[1]["runId"] != old and result[1]["reports"][0]["runId"] == old
             and files == sorted(["s1.%s.json" % old, "s1.%s.json" % result[1]["runId"]]) and state_of(cache, "s1.%s.json" % old)["outcome"] == "interrupted")):
        cache = fresh("cache")
        folder = os.path.join(cache, "devstride-plugin", "workflows")
        old = start(cache, item=None, cwd=here)["runId"]
        os.rename(os.path.join(folder, "s1.%s.json" % old), os.path.join(folder, "s1.run.json"))
        result = begin(cache, cwd=here, **more)
        check("a start with no item that meets a run kept under the earlier name %s, and it is kept in one file under its run id" % label,
              good(result, state_files(folder)), (result[3], state_files(folder)))
    # a finished run kept under the earlier name still owes its history, and is listed as one run
    cache = fresh("cache")
    folder = os.path.join(cache, "devstride-plugin", "workflows")
    old = start(cache, item=None, cwd=here)["runId"]
    cli(root, "done", {"stepId": "check", "attempt": 1, "output": "CHECK: CLEAR\n"}, cache, cwd=here)
    cli(root, "done", {"stepId": "after", "attempt": 1, "output": "AFTER: DONE\n"}, cache, cwd=here)
    os.rename(os.path.join(folder, "s1.%s.json" % old), os.path.join(folder, "s1.run.json"))
    listed = cli(root, "status", {"all": True, "unsent": True, "others": True, "cwd": here}, cache, cwd=here, session="s2")[1]
    check("a finished run kept under the earlier name, whose history DevStride does not hold, is listed once with what it owes",
          [(run["runId"], run["sessionId"], run["item"], run["events"], run["ended"]) for run in listed["unsent"]] == [(old, "s1", None, 6, True)]
          and sorted(os.listdir(folder)) == ["s1.%s.outbox.json" % old, "s1.run.json"], (listed.get("unsent"), os.listdir(folder)))
    rc, again, _, err = cli(root, "status", {"all": True, "unsent": True}, cache, cwd=here)
    check("... listing it changes nothing, and with no unsent asked for none is listed",
          rc == 0 and again["unsent"] == listed["unsent"] and "unsent" not in cli(root, "status", {"all": True}, cache, cwd=here)[1]
          and sorted(os.listdir(folder)) == ["s1.%s.outbox.json" % old, "s1.run.json"], (rc, err))
    # adoption keeps the same rule: one open run with no item of a workflow to a session
    cache = fresh("cache")
    theirs = start(cache, item=None, cwd=here, session="s1")["runId"]
    mine = start(cache, item=None, cwd=here, session="s2")["runId"]
    result = cli(root, "resume", {"runId": theirs, "cwd": here}, cache, cwd=here, session="s2")
    check("a run with no item is not adopted while this session has its own open run of that workflow",
          refused(result, "run-open") and state_of(cache, "s1.%s.json" % theirs)["sessionId"] == "s1", result[3])
    cli(root, "resume", {"runId": mine, "close": True}, cache, cwd=here, session="s2")
    rc, answer, _, err = cli(root, "resume", {"runId": theirs, "cwd": here}, cache, cwd=here, session="s2")
    check("... and is once that run is over", rc == 0 and answer["runId"] == theirs and answer["adoptedFrom"]["sessionId"] == "s1", err)

    # --- a person's answers never count against the cap on automatic re-issues ---
    run = Driver()
    run.until("build")
    for attempt in range(1, 8):
        answer = run.done("BUILD: NEEDS DECISION question %d?\n" % attempt)
        rc, answer, _, _ = run.call("resume", {"item": "I123", "answer": "answer %d" % attempt})
        run.answer = answer
    check("seven answers to a step's questions re-issue it seven times: none is counted as an automatic re-issue",
          is_run(answer, "build", 8) and answer["payload"]["answer"] == "answer 7" and run.state()["steps"]["build"]["autoRedo"] == 0, answer)
    run.until("local-checks")
    for attempt in range(1, 5):
        answer = run.done(**{"proof.tree": "1" * 40})
    check("... while the default still stops at the fifth automatic re-issue",
          is_run(answer, "local-checks", 5) and is_stopped(run.done(**{"proof.tree": "1" * 40}), "attempts-exhausted", "local-checks"), run.answer)
    raised = dict((name, entry["maxAutoRedo"]) for name, entry in REAL_CATALOG["contracts"].items() if "maxAutoRedo" in entry)
    check("every raised cap in the shipped catalog is above the default of %d" % module.AUTO_REDO_LIMIT,
          raised and all(module.AUTO_REDO_LIMIT < cap <= module.AUTO_REDO_MAX for cap in raised.values()), raised)

    # --- wait: a step that waits inside itself ---
    run = Driver(definition="claim-only", plain=True)
    reason = "waiting for the release ahead to finish deploying"
    rc, answer, _, _ = run.call("wait", {"item": "I123", "stepId": "claim", "attempt": 1, "reason": reason})
    check("wait reports the issued step as waiting, with the reason, on the same attempt",
          rc == 0 and answer["waiting"] == {"stepId": "claim", "attempt": 1, "reason": reason}
          and [(r["stepId"], r["attempt"], r["status"], r["verdict"]) for r in run.step_reports([answer])] == [("claim", 1, "waiting", reason)]
          and "endedAt" not in run.step_reports([answer])[0] and "run" not in answer["reports"][-1], answer)
    status = run.call("status", {"item": "I123"})[1]
    check("a step waiting inside itself never says a person is asked: its verdict names what it waits for",
          all("waitingOn" not in r for r in run.step_reports([answer])), answer)
    check("status shows the step waiting while the run is still running",
          status["state"] == "running" and status["rows"][0]["status"] == "waiting" and run.state()["current"] == {"stepId": "claim", "attempt": 1}, status)
    check("the list of runs carries what it waits for", run.call("status", {"all": True})[1]["runs"][0]["waiting"] == reason)
    answer = run.next()
    check("the step asked for again is handed back as it was, still waiting in the run's history, with no new event",
          is_run(answer, "claim", 1) and "reports" not in answer and history(run.cache, answer["runId"])[-1]["type"] == "step-waiting", answer)
    rc, answer, _, _ = run.call("wait", {"item": "I123", "stepId": "claim", "attempt": 1})
    check("a wait with no reason says Waiting", rc == 0 and answer["waiting"]["reason"] == "Waiting", answer)
    rc, answer, _, _ = run.call("wait", {"item": "I123", "stepId": "claim", "attempt": 1, "reason": "waiting with gh" + "p_abcdefghijklmnop"})
    check("a reason that holds what looks like a credential is withheld", rc == 0 and answer["waiting"]["reason"] == "[withheld]"
          and "abcdefghijklmnop" not in json.dumps(answer) + open(run.state_path()).read(), answer)
    for label, request in (("another attempt", {"stepId": "claim", "attempt": 2}), ("another step", {"stepId": "start", "attempt": 1})):
        check("wait for %s is refused" % label, refused(run.call("wait", dict(request, item="I123")), "not-current-step"))
    for label, request in (("no step", {"attempt": 1}), ("an attempt that is not a number", {"stepId": "claim", "attempt": "1"}),
                           ("a reason that is not text", {"stepId": "claim", "attempt": 1, "reason": 7}), ("an empty reason", {"stepId": "claim", "attempt": 1, "reason": " \n"})):
        check("wait with %s is refused" % label, refused(run.call("wait", dict(request, item="I123")), "bad-request"))
    answer = run.done()
    check("the step's answer ends the wait: it is reported done and the run goes on to its end",
          answer["action"] == "finished" and run.step_reports([answer])[0]["status"] == "done" and run.state()["steps"]["claim"]["waiting"] is None, answer)
    check("a run that is over takes no wait", refused(run.call("wait", {"item": "I123", "stepId": "claim", "attempt": 1}), "not-current-step")
          or refused(run.call("wait", {"item": "I123", "stepId": "claim", "attempt": 1}), "no-run"))
    run = Driver()
    run.until("build")
    run.done("BUILD: BLOCKED cannot build\n")
    check("a stopped run takes no wait", refused(run.call("wait", {"item": "I123", "stepId": "build", "attempt": 1}), "not-current-step"))
    check("wait is a command the runner names", "wait" in module.COMMANDS)

    # --- hand-back: something outside the session records that the issued step now waits on a person ---
    run = Driver()
    run.until("build")
    reason = "Refused with nobody to ask: Bash: npm publish"
    rc, answer, _, err = run.call("hand-back", {"item": "I123", "stepId": "build", "attempt": 1, "reason": reason})
    check("hand-back stops the run for a person, with the reason, exactly as a step that asked a question",
          rc == 0 and is_stopped(answer, "needs-person", "build") and answer["reason"] == reason and "mayHaveLanded" not in answer, (answer, err))
    record = run.state()["steps"]["build"]
    check("... the step is recorded waiting, class ask, its verdict the reason, and nothing is issued",
          (record["status"], record["class"], record["verdict"], run.state()["current"]) == ("waiting", "ask", reason, None), record)
    events = history(run.cache, run.state()["runId"])
    tail = [(e["type"], e.get("stepId"), (e["payload"].get("status") if e["type"] == "step-answered" else e["payload"].get("kind")), e["actor"],
             e["payload"]["command"]["name"]) for e in events[-2:]]
    check("... it writes a step-answered (waiting, by the script) and a run-stopped (needs-person), each stamped hand-back",
          tail == [("step-answered", "build", "waiting", "script", "hand-back"), ("run-stopped", None, "needs-person", "agent", "hand-back")]
          and events[-1]["payload"].get("trackerOutcome") is None, tail)
    rc, status, _, _ = run.call("status", {"item": "I123"})
    check("... status shows the run stopped for a person with the reason",
          rc == 0 and status["state"] == "stopped" and [r["status"] for r in status["rows"] if r["stepId"] == "build"] == ["waiting"], status)
    rc, answer, _, _ = run.call("resume", {"item": "I123", "answer": "allowed it; go on"})
    check("... and resume issues the step again, with the person's reply", rc == 0 and is_run(answer, "build", 2)
          and answer["payload"].get("answer") == "allowed it; go on", answer)
    check("hand-back of a step the run has already moved past is refused",
          refused(run.call("hand-back", {"item": "I123", "stepId": "build", "attempt": 1, "reason": reason}), "not-current-step"))
    unmapped = Driver()
    unmapped.until("local-checks")
    check("(local-checks' contract maps no answer of its own)",
          "answer" not in unmapped.answer["payload"], unmapped.answer["payload"])
    unmapped.call("hand-back", {"item": "I123", "stepId": "local-checks", "attempt": 1, "question": True,
                                "reason": "The session ended its turn with this step still open: which suite?"})
    rc, answer, _, _ = unmapped.call("resume", {"item": "I123", "answer": "run the unit suite only"})
    check("a step whose contract maps no answer is resumed with the person's answer in its payload all the same",
          rc == 0 and is_run(answer, "local-checks", 2) and answer["payload"].get("answer") == "run the unit suite only", answer)
    unmapped.answer = answer
    answer = unmapped.done()
    check("... for that attempt only", unmapped.state()["steps"]["local-checks"]["answer"] is None, (answer, unmapped.state()["steps"]["local-checks"]))
    for label, request in (("no reason", {"stepId": "build", "attempt": 2}), ("a blank reason", {"stepId": "build", "attempt": 2, "reason": "  "}),
                           ("an attempt that is not a whole number", {"stepId": "build", "attempt": "2", "reason": reason}),
                           ("no step", {"attempt": 2, "reason": reason})):
        check("hand-back with %s is refused" % label, refused(run.call("hand-back", dict(request, item="I123")), "bad-request"))
    check("hand-back for an item with no run is refused", refused(run.call("hand-back", {"item": "I999", "stepId": "build", "attempt": 1, "reason": reason}), "no-run"))
    run = Driver()
    run.until("build")
    rc, answer, _, _ = run.call("hand-back", {"item": "I123", "stepId": "build", "attempt": 1,
                                              "reason": "The session ended on an error: token ghp_" + "A1b2C3d4E5f6G7h8I9j0K1l2M3n4O5p6Q7r8"})
    check("a reason that looks like a credential is withheld", is_stopped(answer, "needs-person", "build") and answer["reason"] == "[withheld]"
          and run.state()["steps"]["build"]["verdict"] == "[withheld]", answer)
    run = Driver()
    run.until("merge")
    issued = run.state()["steps"]["merge"]["issuedHead"]
    rc, answer, _, _ = run.call("hand-back", {"item": "I123", "stepId": "merge", "attempt": 1, "reason": "The session's process ended (exit code 1) with this step still open"})
    check("a handed-back merge may have landed first: the stop says so, naming the commit it was handed",
          is_stopped(answer, "needs-person", "merge") and answer.get("mayHaveLanded") is True and answer.get("commit") == issued, answer)
    rc, answer, _, _ = run.call("resume", {"item": "I123"})
    check("... resume answers with that stop until told it did not land", is_stopped(answer, "needs-person", "merge") and answer.get("mayHaveLanded") is True, answer)
    rc, answer, _, _ = run.call("resume", {"item": "I123", "landed": False})
    check("... then issues it again", rc == 0 and answer["action"] == "run", answer)
    check("hand-back is a command the runner names", "hand-back" in module.COMMANDS)

    # --- rewind:<contract>: back to an earlier step, and through every step after it ---
    for label, target in (("a contract the catalog does not hold", "rewind:no-such@1"), ("its own contract", "rewind:merge@1")):
        faults = module.check_catalog(merge_catalog(refreshed=target))
        check("a rewind to %s is refused by the catalog check" % label, any(f.startswith("rewind: merge@1") for f in faults), faults)
    check("a rewind to another catalog contract is a sound catalog", module.check_catalog(merge_catalog(refreshed="rewind:local-checks@1")) == [])
    check("the shipped hotfix catch-up sends the release back to its review when the tree changed",
          next(v["class"] for v in REAL_CATALOG["contracts"]["hotfix-catch-up@1"]["verdict"]["values"] if v["value"] == "MERGED")
          == "rewind:release-review@1")
    nowhere = Driver("rewindNowhere")
    check("start refuses a step that can rewind to a contract no earlier step provides (rewind-missing)", refused(nowhere.result, "rewind-missing"), nowhere.result)
    run = Driver("rewind")
    run.until("merge")
    answer = run.done("MERGE: REFRESHED\n")
    check("a rewind verdict runs the earlier step again first", is_run(answer, "local-checks", 2) and answer["recorded"]["class"] == "rewind:local-checks@1", answer)
    check("... then the step that rewound: the review, whose patch proof still holds, is checked and kept",
          is_run(run.done(), "merge", 2) and run.state()["steps"]["review"]["attempt"] == 1
          and "recheck" not in run.state()["steps"]["review"], run.answer)
    check("... where a passing answer carries the run on, with nothing counted against the earlier step",
          is_run(run.done(), "complete", 1) and run.state()["steps"]["local-checks"]["autoRedo"] == 0, run.answer)

    # --- a step's own request to run again counts only where its contract sets maxAutoRedo ---
    run = Driver("countedRedo")
    run.until("merge")
    for n in range(1, 6):
        answer = run.done("MERGE: REFRESHED\n")
        if not is_run(answer, "merge", n + 1):
            break
    check("maxAutoRedo 6: the merge asks to run again five times and is issued again each time", is_run(answer, "merge", 6), answer)
    answer = run.done("MERGE: REFRESHED\n")
    check("... and the sixth request stops the run", is_stopped(answer, "attempts-exhausted", "merge")
          and "asked to run again 6 times in a row" in answer["reason"], answer)


def section_outcomes():
    module = load()
    for case in FIX["outcomes"]["starts"]:
        run = Driver(edits=case["edits"], context=case["context"])
        if case["expect"] == "as-before":
            # only a rollup's trigger is held to its definition: any other start reads as it always has
            check("start: %s starts as it always has" % case["name"], is_run(run.answer, "claim", 1)
                  and "claim" not in run.state()["context"] and run.state()["context"]["trigger"] == case["context"]["trigger"], run.result[3])
        elif case["expect"] == "ok":
            check("rollup start: %s" % case["name"], is_run(run.answer, "claim", 1)
                  and run.state()["context"]["claim"] == {"kind": "story", "key": "I123"}, run.result[3])
        else:
            check("rollup start: %s -> %s" % (case["name"], case["expect"]), refused(run.result, case["expect"])
                  and case.get("message", "") in run.result[3] and not os.listdir(run.cache), run.result[3])
    wanted = sorted(["completed", "failed", "interrupted", "landed", "handed-up", "shipped", "ended-early"])
    check("the runner's tracker outcomes are the literal list, kept once: the shared helper holds no copy",
          sorted(module.TRACKER_OUTCOMES) == wanted and not hasattr(module.REPORT, "RUN_OUTCOMES")
          and module.RECORDED_OUTCOMES == ("landed", "handed-up", "shipped"))
    for case in FIX["outcomes"]["ends"]:
        fetched = {"match": None} if "runOutcomes" not in case else {"match": None, "runOutcomes": case["runOutcomes"]}
        run = Driver(definition=case["definition"], fetched=fetched)
        while run.answer and run.answer["action"] == "run":
            contract = run.answer["step"]["contract"]
            line = case["answer"].get(contract)
            run.done(line + "\n" + canned(contract, run.repo).split("\n", 1)[1] if line else None)
        answer = run.answer
        if case["outcome"] is None:
            ended = answer["action"] == "stopped" and answer["kind"] == "failed"
        else:
            ended = (answer["action"] == "finished" and answer["outcome"] == case["outcome"]
                     and answer["recordedOutcome"] == case["recordedOutcome"])
        check("run end: %s" % case["name"], ended and closes(answer, case["reported"]), (answer, answer.get("reports", [])[-1:]))
    # the wrapped form of the tracker's answer reads the same, and the run's history names the same end
    run = Driver(fetched={"data": {"match": None, "runOutcomes": ["landed"]}})
    while run.answer["action"] == "run":
        run.done("COMPLETE: LANDED\n" + canned("complete@1").split("\n", 1)[1] if run.answer["step"]["contract"] == "complete@1" else None)
    check("a wrapped answer's runOutcomes count, and the run closes landed", closes(run.answer, "landed"), run.answer.get("reports"))
    ended = history(run.cache, run.answer["runId"])[-1]
    check("the run's last event closes it landed too, and says how the run itself ended",
          (ended["type"], ended["payload"]["trackerOutcome"], ended["payload"]["outcome"]) == ("run-finished", "landed", run.state()["outcome"]), ended)
    # the latest recording step wins: a later continue verdict that records another outcome
    catalog = copy.deepcopy(REAL_CATALOG)
    catalog["contracts"]["capture@1"]["verdict"]["values"][1]["recordsOutcome"] = "handed-up"  # FINDINGS: NONE, its canned answer
    root = plugin_copy("plugin-later-record", catalog)
    cache, repo = fresh("cache"), new_repo()
    request = {"definition": FIX["definitions"]["build"], "context": dict(FIX["context"], cwd=repo),
               "fetched": {"match": None, "runOutcomes": ["landed", "handed-up"]}}
    rc, answer, _, err = cli(root, "start", request, cache, cwd=repo)
    while rc == 0 and answer["action"] == "run":
        contract = answer["step"]["contract"]
        output = canned(contract, repo)
        if contract == "complete@1":
            output = "COMPLETE: LANDED\n" + output.split("\n", 1)[1]
        rc, answer, _, err = cli(root, "done", {"item": "I123", "stepId": answer["step"]["id"], "attempt": answer["step"]["attempt"],
                                                "output": output}, cache, cwd=repo)
    check("the latest recording step's outcome wins", rc == 0 and answer["recordedOutcome"] == "handed-up" and closes(answer, "handed-up"), (rc, err, answer))


def section_stopped():
    """A session a person stopped from DevStride gets no step; its run is as it was once it may go on."""
    module = load()
    stops = module.STOPS
    check("the helpers' folder is on the module search path only while they load (the stop record's helper imports its neighbour by name)",
          stops is not None and not [entry for entry in sys.path if entry.replace(os.sep, "/").endswith("build-item/scripts")], sys.path)
    run = Driver()
    run.until("build")
    issued = run.answer["step"]
    kept = {"XDG_CACHE_HOME": run.cache}
    asked = {"id": "stop-1", "by": {"userId": "u-1", "name": "Jane Doe"}, "at": "2026-11-25T20:14:00.000Z",
             "reason": "Wrong branch", "scope": "session"}
    folder = os.path.dirname(run.state_path())
    before, files = open(run.state_path(), "rb").read(), sorted(os.listdir(folder))
    moving = {
        "start": {"definition": FIX["definitions"]["claim-only"], "context": dict(FIX["context"], cwd=run.cwd, item="I124")},
        "next": {"item": "I123"},
        "done": {"item": "I123", "stepId": issued["id"], "attempt": issued["attempt"], "output": canned(issued["contract"], run.repo)},
        "wait": {"item": "I123", "stepId": issued["id"], "attempt": issued["attempt"], "reason": "the queue"},
        "hand-back": {"item": "I123", "stepId": issued["id"], "attempt": issued["attempt"], "reason": "Refused with nobody to ask: Bash"},
        "resume": {"item": "I123"},
    }
    check("the commands that move a run on are exactly the six", module.MOVING == tuple(moving), module.MOVING)
    stops.write("s1", stops.stop_of(asked), False, kept)
    line = stops.line(stops.read("s1", kept))
    check("the line names who stopped the session, when and why, and how it may go on",
          re.match(r"^Stopped from DevStride by Jane Doe at \d{1,2}:\d\d [AP]M \S.*: Wrong branch\. This session runs no more tools "
                   r"or workflow steps until a person allows it to continue on Agents → Fleet\.$", line) is not None, line)
    for command, request in moving.items():
        result = run.call(command, request)
        check("%s is refused for a stopped session, with the line" % command,
              refused(result, "stopped-by-director") and result[3] == "workflow: stopped-by-director: %s\n" % line, result)
    stops.write("s1", stops.stop_of(asked), True, kept)
    check("... and as much once the server knows this machine heard the stop", refused(run.call("next", {"item": "I123"}), "stopped-by-director"))
    check("nothing changed: the run's state is what it was, and no file appeared beside it",
          open(run.state_path(), "rb").read() == before and sorted(os.listdir(folder)) == files, sorted(os.listdir(folder)))
    rc, status, _, err = run.call("status", {"item": "I123"})
    check("status still answers, and shows the step the run waits at", rc == 0 and status is not None
          and [row["stepId"] for row in status["rows"] if row["status"] == "issued"] == [issued["id"]], err)
    check("status of every run, with the history not sent yet, and judge still answer",
          run.call("status", {"all": True})[0] == 0 and run.call("status", {"all": True, "unsent": True, "cwd": run.cwd})[0] == 0
          and run.call("judge", {"item": "I123", "answer": {"runs": []}})[1]["verdict"] == "not-reported")
    check("repository still answers", cli(run.root, "repository", {}, run.cache, cwd=run.cwd)[0] == 0)

    def ask(command, request, own):
        """One command whose calling agent's own session is `own`."""
        env = dict((k, v) for k, v in os.environ.items() if k not in ("CLAUDE_CODE_SESSION_ID", "CODEX_THREAD_ID"))
        env.update({"XDG_CACHE_HOME": run.cache, "CLAUDE_CODE_SESSION_ID": own})
        done = subprocess.run([sys.executable, "-B", os.path.join(run.root, RUNNER), command], input=json.dumps(request),
                              capture_output=True, text=True, env=env, cwd=run.cwd)
        return done.returncode, None, done.stdout, done.stderr

    check("a stopped session that names another session is still refused",
          refused(ask("next", {"item": "I123", "session": "s2"}, "s1"), "stopped-by-director"))
    check("another session that names the stopped one is refused too",
          refused(ask("next", {"item": "I123", "session": "s1"}, "s2"), "stopped-by-director"))
    check("a session with no stop is not: it is told it has no run", refused(ask("next", {"item": "I123"}, "s2"), "no-run"))
    with open(stops.path("s1", kept), "w") as out:
        out.write("{not json")
    result = run.call("next", {"item": "I123"})
    check("a stop record that cannot be read counts as a stop",
          refused(result, "stopped-by-director") and "cannot be read, which counts as a stop" in result[3], result)
    os.unlink(stops.path("s1", kept))
    os.symlink(run.state_path(), stops.path("s1", kept))
    check("... and so does a link in its place", refused(run.call("resume", {"item": "I123"}), "stopped-by-director"))
    check("still nothing changed", open(run.state_path(), "rb").read() == before)
    stops.remove("s1", kept)
    rc, answer, _, err = run.call("resume", {"item": "I123"})
    check("once a person allows the session to continue, resume hands out the step the run stopped at",
          rc == 0 and is_run(answer, issued["id"], issued["attempt"]) and answer["runId"] == run.answer["runId"], err)
    run.answer = answer
    answer = run.done()
    check("... and the run goes on from there", answer is not None and answer["action"] == "run" and answer["recorded"]["stepId"] == issued["id"]
          and answer["recorded"]["status"] == "done", answer)
    reason = dict(asked, reason="token = abcdefgh1234")
    stops.write("s1", stops.stop_of(reason), True, kept)
    result = run.call("next", {"item": "I123"})
    check("a reason that looks like a credential is never echoed, and the session is refused all the same",
          refused(result, "stopped-by-director") and "abcdefgh1234" not in result[3], result)


def lessons_repo(config):
    """A repository whose base carries .claude/ds-config.json (`config`, or none at all) and a
    lessons store, with the feature branch one commit ahead of it."""
    repo = new_repo()
    git(repo, "checkout", "-q", "main")
    os.makedirs(os.path.join(repo, ".claude"), exist_ok=True)
    if config is not None:
        with open(os.path.join(repo, ".claude", "ds-config.json"), "w") as out:
            json.dump(config, out)
    commit(repo, ".claude/ds-lessons.md", "# Lessons\n", "the lessons store")
    git(repo, "checkout", "-q", "feature")
    git(repo, "rebase", "-q", "main")
    return repo


def section_bookkeeping():
    module = load()
    check("the lessons store is the one bookkeeping file, from lessonsDoc or its fallback",
          module.bookkeeping_paths({}) == (".claude/ds-lessons.md",)
          and module.bookkeeping_paths({"lessonsDoc": "docs/lessons.md"}) == ("docs/lessons.md",))
    check("no config, a null lessonsDoc or a path that leaves the repository names none",
          all(module.bookkeeping_paths(c) == () for c in (None, [], {"lessonsDoc": None}, {"lessonsDoc": "/etc/x"},
                                                           {"lessonsDoc": "../x.md"}, {"lessonsDoc": "a//b"}, {"lessonsDoc": "a/./b"},
                                                           {"lessonsDoc": ":(glob)*"}, {"lessonsDoc": 7})))

    # a lessons note after the checks and the review: nothing is run again
    run = Driver(repo=lessons_repo({}))
    run.until("review")
    commit(run.repo, ".claude/ds-lessons.md", "# Lessons\nL-001 recurrences: 2\n", "chore(review): distill lessons")
    answer = run.done()
    check("a lessons-only commit after the local checks keeps the risk check and the local checks: the merge is next",
          is_run(answer, "merge", 1) and run.state()["steps"]["risk-check"]["attempt"] == 1
          and run.state()["steps"]["local-checks"]["attempt"] == 1, answer)
    commit(run.repo, ".claude/ds-lessons.md", "# Lessons\nL-001 recurrences: 3\n", "chore(review): distill lessons")
    answer = run.done("MERGE: REFRESHED\n")
    attempts = dict((name, record["attempt"]) for name, record in run.state()["steps"].items())
    check("another lessons-only commit after the review keeps the review too: only the merge is asked again",
          is_run(answer, "merge", 2) and attempts["review"] == 1 and attempts["local-checks"] == 1 and attempts["risk-check"] == 1, answer)

    # the same commit touching any other file voids them as before
    commit(run.repo, ".claude/ds-lessons.md", "# Lessons\nL-001 recurrences: 4\n", "lessons")
    commit(run.repo, "export.txt", "export\nchanged\n", "and code")
    answer = run.done("MERGE: REFRESHED\n")
    check("a lessons change beside a code change re-runs the risk check, then the rest", is_run(answer, "risk-check", 2), answer)
    answer = run.done()
    check("... then the local checks", is_run(answer, "local-checks", 2), answer)
    answer = run.done()
    check("... and the review", is_run(answer, "review", 2), answer)
    commit(run.repo, ".claude/ds-lessons.md", "# Lessons\nL-001 recurrences: 5\n", "lessons after the fix")
    answer = run.done()
    check("a lessons-only commit keeps a risk check whose own head already carried lessons",
          is_run(answer, "merge", 3) and run.state()["steps"]["risk-check"]["attempt"] == 2, answer)

    # git's literal-pathspec mode never turns the lessons exclusion into "compare nothing"
    os.environ["GIT_LITERAL_PATHSPECS"] = "1"
    try:
        run = Driver(repo=lessons_repo({}))
        run.until("review")
        commit(run.repo, "export.txt", "export\nliteral\n", "code")
        answer = run.done()
        check("under git's literal-pathspec mode a code commit still re-runs the risk check", is_run(answer, "risk-check", 2), answer)
    finally:
        del os.environ["GIT_LITERAL_PATHSPECS"]

    # a code-only commit dressed up in the lessons path's directory is still code
    run = Driver(repo=lessons_repo({}))
    run.until("review")
    commit(run.repo, ".claude/other.md", "not lessons\n", "beside the lessons")
    answer = run.done()
    check("a file beside the lessons store is not bookkeeping", is_run(answer, "risk-check", 2), answer)

    # with no lessons store named, the lessons file binds like any other
    for config, why in (({"lessonsDoc": None}, "a null lessonsDoc"), (None, "no config at all")):
        run = Driver(repo=lessons_repo(config))
        run.until("review")
        commit(run.repo, ".claude/ds-lessons.md", "# Lessons\nL-001 recurrences: 2\n", "lessons")
        answer = run.done()
        check("with %s a lessons commit voids the proofs as before" % why, is_run(answer, "risk-check", 2), answer)

    # the landing gate leaves out exactly the files the runner does
    spec = importlib.util.spec_from_file_location("review_gate_under_test", os.path.join(ROOT, "skills/build-item/scripts/review-gate.py"))
    gate = importlib.util.module_from_spec(spec); spec.loader.exec_module(gate)
    configs = ({}, None, [], {"lessonsDoc": None}, {"lessonsDoc": "docs/lessons.md"}, {"lessonsDoc": ".claude/ds-config.json"},
               {"lessonsDoc": "src/app.ts"}, {"lessonsDoc": "../x.md"}, {"lessonsDoc": "a//b.md"}, {"lessonsDoc": 7})
    check("the landing gate's lessons store is the runner's, for every config",
          all(tuple(gate.bookkeeping_paths(c)) == tuple(module.bookkeeping_paths(c)) for c in configs))

    # the lessons store must be a Markdown file other than the config, and never a directory
    check("a lessonsDoc that names the config or a file that is not Markdown names none",
          module.bookkeeping_paths({"lessonsDoc": ".claude/ds-config.json"}) == ()
          and module.bookkeeping_paths({"lessonsDoc": "src/app.ts"}) == ())
    run = Driver(repo=lessons_repo({"lessonsDoc": ".claude/ds-config.json"}))
    run.until("review")
    commit(run.repo, ".claude/ds-config.json", json.dumps({"lessonsDoc": ".claude/ds-config.json", "x": 1}), "config only")
    answer = run.done()
    check("a config naming itself as the lessons store voids the proofs as before", is_run(answer, "risk-check", 2), answer)
    run = Driver(repo=lessons_repo({}))
    run.until("review")
    git(run.repo, "rm", "-q", ".claude/ds-lessons.md")
    os.makedirs(os.path.join(run.repo, ".claude", "ds-lessons.md"))
    commit(run.repo, ".claude/ds-lessons.md/evil.txt", "code\n", "code under a directory named like the store")
    answer = run.done()
    check("code under a directory named like the lessons store re-runs the risk check", is_run(answer, "risk-check", 2), answer)

    # a review proof that never matched its own head is not rescued by the rule
    run = Driver(repo=lessons_repo({}))
    run.until("review")
    answer = run.done(**{"proof.patchId": "2" * 40})
    check("a review proof whose patch id is not the real one still fails", is_run(answer, "review", 2) and answer["recorded"]["status"] == "failed", answer)


SECTIONS = {"catalog": section_catalog, "validation": section_validation, "verdicts": section_verdicts,
            "proof-fixtures": section_proof_fixtures, "lifecycle": section_lifecycle, "proofs": section_proofs,
            "stand-in": section_stand_in, "evidence": section_evidence, "state": section_state,
            "reporting": section_reporting, "history": section_history, "records": section_records, "repository": section_repository, "static": section_static,
            "additions": section_additions, "outcomes": section_outcomes, "stopped": section_stopped,
            "bookkeeping": section_bookkeeping}
SECTIONS[SECTION]()
print("ran %d" % counter[0])
PY

# The two sections that time themselves by the wall clock (evidence: a 400 KB line held to a
# one-second secret scan; history: a server that never answers, given up on inside a 4 to 9 second
# window) run alone, from workflow-runner-timed.sh on run.sh's SERIAL list, because side-by-side
# scripts on a busy machine push them past their limits. Every other section runs here, beside the
# other scripts, so the long rest of this file no longer holds up the end of the run.
# WORKFLOW_RUNNER_TIMED=1 runs only the timed two.
TIMED=" evidence history "

# section <name> <at least this many cases>
section() {
  local out rc n
  case "$TIMED" in
    *" $1 "*) [ "${WORKFLOW_RUNNER_TIMED:-}" = 1 ] || return 0 ;;
    *) [ "${WORKFLOW_RUNNER_TIMED:-}" = 1 ] && return 0 ;;
  esac
  out="$(python3 -B "$WORK/cases.py" "$ROOT" "$WORK" "$1" 2>&1)"; rc=$?
  printf '%s\n' "$out" | grep -v '^ran [0-9]*$' | sed 's/^/  /'
  n="$(printf '%s\n' "$out" | sed -n 's/^ran \([0-9]*\)$/\1/p')"
  if [ $rc -ne 0 ] || [ -z "$n" ] || printf '%s\n' "$out" | grep -q '^FAIL'; then bad "$1: a case failed or the section did not finish (exit $rc)"
  elif [ "$n" -lt "$2" ]; then bad "$1: only $n cases ran, expected at least $2"
  else ok "($1: all $n cases passed)"; fi
}
section catalog 49
section validation 140
section verdicts 76
section proof-fixtures 25
section lifecycle 59
section proofs 71
section stand-in 3
section evidence 79
section state 29
section reporting 5
section history 40
section records 12
section repository 7
section static 18
section additions 85
section outcomes 24
section stopped 22
section bookkeeping 17
exit $FAIL
