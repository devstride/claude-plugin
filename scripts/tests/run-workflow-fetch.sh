#!/bin/bash
# Tests for the step runner's handling of the workflow the tracker answers for an item
# (skills/run-workflow/scripts/workflow.py start with `fetched`), its `repository` command, and
# repository skill steps (run.source "repo") read from committed HEAD. Every case in
# skills/run-workflow/scripts/fetch-fixtures.json, the error codes, pinning, and real temporary git
# repositories made in this script's own temporary folder. No network, no tracker call.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
# The step runner sends a run's history itself, with this machine's own DevStride key. No test may
# find one: each runs with a home folder of its own, no key in its environment, and the one
# address a call could go to set to a port of this machine that nothing listens on.
export HOME="$WORK/home" XDG_CONFIG_HOME="$WORK/home/.config" DEVSTRIDE_PLUGIN_TEST_URL="http://127.0.0.1:9"; mkdir -p "$HOME"
unset CLAUDE_CONFIG_DIR DEVSTRIDE_API_KEY DEVSTRIDE_API_SECRET DEVSTRIDE_ORG_ID DEVSTRIDE_ORG_SLUG DEVSTRIDE_BASE_URL
export PYTHONDONTWRITEBYTECODE=1
unset CLAUDE_CODE_SESSION_ID CODEX_THREAD_ID GIT_DIR GIT_WORK_TREE
export XDG_CACHE_HOME="$WORK/cache"
export GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_CONFIG_NOSYSTEM=1
printf '[user]\n\tname = Test\n\temail = test@example.com\n[init]\n\tdefaultBranch = main\n[protocol "file"]\n\tallow = always\n' > "$GIT_CONFIG_GLOBAL"

python3 - "$ROOT" "$WORK" <<'PY'
import copy, hashlib, json, os, subprocess, sys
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
RUNNER = os.path.join(ROOT, "skills/run-workflow/scripts/workflow.py")
FIX = json.load(open(os.path.join(ROOT, "skills/run-workflow/scripts/fetch-fixtures.json"), encoding="utf-8"))
REAL = json.load(open(os.path.join(ROOT, "skills/run-workflow/scripts/workflow-fixtures.json"), encoding="utf-8"))
failed = [0]
count = [0]


def check(label, good, detail=""):
    count[0] += 1
    print(("  ok   " if good else "  FAIL ") + label + ("" if good else " -> %r" % (detail,)))
    if not good:
        failed[0] = 1


def run(command, request=None, cwd=None):
    done = subprocess.run([sys.executable, "-B", RUNNER, command], input=None if request is None else json.dumps(request),
                          capture_output=True, text=True, cwd=cwd or WORK, timeout=60)
    answer = told(json.loads(done.stdout), os.environ["XDG_CACHE_HOME"]) if done.returncode == 0 and done.stdout.strip() else None
    return done.returncode, answer, done.stdout, done.stderr


def git(cwd, *args):
    return subprocess.run(["git", "-C", cwd] + list(args), capture_output=True, check=True).stdout


seq = [0]


def session():
    seq[0] += 1
    return "fetch-test-%d" % seq[0]


def start(fetched=None, session_id=None, definition=None, context=None, cwd=None, extra=None):
    request = {"definition": definition or FIX["builtin"], "context": dict(context or FIX["context"]),
               "session": session_id or session()}
    if fetched is not None:
        request["fetched"] = fetched
    request.update(extra or {})
    return run("start", request, cwd=cwd)


def sid_status(session_id, cwd=None):
    return run("status", {"session": session_id, "item": FIX["context"]["item"]}, cwd=cwd)


import importlib.util
_spec = importlib.util.spec_from_file_location("report_under_test", os.path.join(ROOT, "skills/build-item/scripts/workflow_report.py"))
_report = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_report)
definition_hash = _report.definition_hash

# --- the decision, case by case -----------------------------------------------------------------
print("decision")
rc, answer, out, err = start()
check("no fetched: built-in pinned, no notice", rc == 0 and answer["definitionSource"] == "builtin" and answer["notice"] is None, (rc, err))
builtin_id = FIX["builtin"]["id"]
check("... and the reported identity is the built-in one", answer and answer["workflow"] == {
    "id": builtin_id, "name": FIX["builtin"]["name"], "version": FIX["builtin"]["version"], "hash": definition_hash(FIX["builtin"])}, answer and answer["workflow"])
for code in FIX["errors"]:
    sid = session()
    rc, answer, out, err = start({"error": code}, session_id=sid)
    check("error %s: built-in, no notice" % code, rc == 0 and answer["definitionSource"] == "builtin" and answer["notice"] is None
          and "notice\": \"" not in out and err == "", (rc, err, answer and answer.get("notice")))
    rc, status, _, _ = sid_status(sid)
    check("... status shows the unavailable source", rc == 0 and status["source"] == "built-in (DevStride unavailable)"
          and status["workflow"] == "Workflow: built-in %s" % FIX["builtin"]["name"], status)
    state = json.load(open(os.path.join(WORK, "cache/devstride-plugin/workflows", "%s.%s.json" % (sid, FIX["context"]["item"]))))
    check("... and keeps the code as fallbackReason", state["fallbackReason"] == code and state["definitionSource"] == "builtin", state.get("fallbackReason"))
rc, answer, _, _ = start({"error": "SOMETHING ELSE"})
check("an unknown error code is ERROR, silently", rc == 0 and answer["notice"] is None and answer["definitionSource"] == "builtin")
rc, answer, _, _ = start("not an object")
check("an answer that is not an object is a silent built-in run", rc == 0 and answer["notice"] is None and answer["definitionSource"] == "builtin")

# a replay of a server with no get_workflow_for_item tool: the SHIPPED build.json starts, silently
SHIPPED = json.load(open(os.path.join(ROOT, "workflows/build.json"), encoding="utf-8"))
replay = os.path.join(WORK, "replay")
os.makedirs(replay)
git(replay, "init", "-q")
sid = session()
rc, answer, out, err = start({"error": "ABSENT"}, session_id=sid, definition=SHIPPED, cwd=replay, context=dict(
    FIX["context"], cwd=replay, goal="Add the export button", profile={"name": "extended", "source": "config"}, workingBase="main",
    oneOff=False, route="epic-release", releaseUnit="I120", reviewMoment="release-deferred", branchSlug="export-button"))
check("replay: ABSENT starts the shipped build.json with notice null", rc == 0 and answer["definitionSource"] == "builtin"
      and answer["notice"] is None and answer["action"] == "run" and err == "" and answer["workflow"] == {
          "id": SHIPPED["id"], "name": SHIPPED["name"], "version": SHIPPED["version"], "hash": definition_hash(SHIPPED)}, (rc, err, answer and answer.get("notice")))
rc, status, _, _ = sid_status(sid, cwd=replay)
check("... and only status names the fallback", rc == 0 and status["source"] == "built-in (DevStride unavailable)", status)

NOTICE_START = {
    "incomplete": "DevStride sent an incomplete workflow; running the built-in workflow.",
    "integrity": "The workflow from DevStride failed its integrity check; running the built-in workflow.",
    "plugin-too-old": "This workflow needs plugin 10.0.0 or newer (this is ",
    "unrunnable": "The workflow from DevStride could not be run by this plugin (",
}
for case in FIX["answers"]:
    expect = case["expect"]
    answer_in = case["answer"]
    match = answer_in["match"]
    if match is not None and "definition" in match and expect["fallbackReason"] != "integrity":
        check("fixture %s: the hash is the canonical hash of its definition" % case["name"], match["hash"] == definition_hash(match["definition"]))
    sid = session()
    rc, answer, out, err = start(answer_in, session_id=sid)
    if rc != 0:
        check(case["name"], False, (rc, err))
        continue
    good = answer["definitionSource"] == expect["definitionSource"] and answer["action"] == "run"
    notice = answer["notice"]
    reason = expect["fallbackReason"]
    if reason is None:
        good = good and notice == "Using your organization's workflow %s (version %s)." % (match["name"], match["version"])
        good = good and answer["workflow"] == {"id": match["workflowId"], "name": match["name"], "version": match["version"], "hash": match["hash"]}
        _, status, _, _ = sid_status(sid)
        good = good and status["workflow"] == "Workflow: %s v%s (your organization's)" % (match["name"], match["version"]) and status["definitionSource"] == "organization"
        reported = [r for r in answer["reports"] if "definition" in r]
        good = good and reported and definition_hash(reported[0]["definition"]) == match["hash"]
    elif reason == "no-match":
        good = good and notice is None
    else:
        good = good and isinstance(notice, str) and notice.startswith(NOTICE_START[reason]) and "\n" not in notice
        if reason == "unrunnable":
            good = good and notice.endswith("); running the built-in workflow.") and len(notice) > len(NOTICE_START[reason]) + 40
    state = json.load(open(os.path.join(WORK, "cache/devstride-plugin/workflows", "%s.%s.json" % (sid, FIX["context"]["item"]))))
    good = good and state["fallbackReason"] == reason
    if reason is None:
        good = good and state.get("organizationId") == answer_in["organizationId"]
    check("answer: %s -> %s%s" % (case["name"], expect["definitionSource"], "" if reason is None else " (%s)" % reason), good, (answer.get("notice"), state.get("fallbackReason")))

# the samples agree with the tracker's own rules, so its cross-check of this file can pass
import re
WORKFLOW_ID = re.compile(r"^[a-z][a-z0-9-]{0,99}$")
known_types = set(t["id"] for t in FIX["server"]["workTypes"] if not t["archived"])
for case in FIX["answers"]:
    answer_in = case["answer"]
    check("fixture %s: carries the organizationId the tracker sends" % case["name"],
          isinstance(answer_in.get("organizationId"), str) and re.match(r"^[A-Za-z0-9_-]{1,64}$", answer_in["organizationId"]))
    match = answer_in["match"]
    if match is None:
        continue
    check("fixture %s: the workflowId is a workflow id" % case["name"], WORKFLOW_ID.match(match["workflowId"]), match["workflowId"])
    if "definition" not in match:
        continue
    definition = match["definition"]
    check("fixture %s: the definition id is the workflowId" % case["name"], definition["id"] == match["workflowId"], definition["id"])
    applies = definition["appliesTo"]
    check("fixture %s: tags and repositories narrow a known item type" % case["name"],
          not (applies["tags"] or applies["repositories"]) or (applies["workTypes"] and set(applies["workTypes"]) <= known_types), applies)
used = set(c["expect"]["invalidCode"] for c in FIX["answers"] if c["expect"]["invalidCode"])
check("every invalidCode maps to the tracker's code, and the map names no unused code",
      used == set(FIX["server"]["invalidCodes"]) and all(isinstance(v, str) and v for v in FIX["server"]["invalidCodes"].values()),
      (sorted(used), sorted(FIX["server"]["invalidCodes"])))

# deliberately invalid definitions fail validation with the named code when started directly
for case in FIX["answers"]:
    code = case["expect"]["invalidCode"]
    if code:
        rc, _, _, err = start(definition=case["answer"]["match"]["definition"])
        check("started directly, %s is refused as %s" % (case["name"], code), rc == 2 and err.startswith("workflow: %s:" % code), err)

# the step limit, 250 across all phases, the same number the tracker accepts
def with_steps(total):
    """The organization fixture padded with short switched-off steps to `total` steps, 25 a phase."""
    answer = copy.deepcopy([c for c in FIX["answers"] if c["expect"]["fallbackReason"] is None][0]["answer"])
    definition = answer["match"]["definition"]
    steps = definition["phases"][0]["steps"]
    for k in range(total - len(steps)):
        extra = copy.deepcopy(steps[-1])
        extra.update(id="extra-%d" % k, name="Extra %d" % k, summary="", run={"source": "off", "ref": None, "version": None})
        steps.append(extra)
    definition["phases"] = [{"id": "p%d" % i, "name": "Phase %d" % i, "steps": steps[i * 25:(i + 1) * 25]}
                            for i in range((len(steps) + 24) // 25)]
    answer["match"]["hash"] = definition_hash(definition)
    return answer
widest = with_steps(250)
check("a 250-step definition fits the 64 KB size limit both sides apply",
      len(_report.canonical_json(widest["match"]["definition"])) <= 65536)
rc, answer, _, err = start(widest)
check("an organization definition with 250 steps runs", rc == 0 and answer["definitionSource"] == "organization", (rc, err, answer and answer["notice"]))
rc, answer, _, err = start(with_steps(251))
check("one with 251 steps falls back to the built-in workflow, saying at most 250 steps",
      rc == 0 and answer["definitionSource"] == "builtin" and "at most 250 steps" in (answer["notice"] or ""), (rc, err, answer and answer["notice"]))
rc, _, _, err = start(definition=with_steps(251)["match"]["definition"])
check("... and started directly it is refused as bad-schema", rc == 2 and err.startswith("workflow: bad-schema:") and "at most 250 steps" in err, err)

# --- pinning ------------------------------------------------------------------------------------
print("pinning")
org = [c for c in FIX["answers"] if c["expect"]["fallbackReason"] is None][0]["answer"]
sid = session()
rc, first, _, _ = start(org, session_id=sid)
rc2, again, _, _ = start({"match": None}, session_id=sid)
check("a second start with a different answer keeps the pinned organization definition, with no new notice",
      rc2 == 0 and again["definitionSource"] == "organization" and again["notice"] is None and again["workflow"] == first["workflow"]
      and again["runId"] == first["runId"], (rc2, again and again.get("definitionSource")))
for command in ("next", "status", "resume"):
    rc, answer, _, err = run(command, {"session": sid, "item": FIX["context"]["item"], "fetched": {"match": None}})
    pinned = rc == 0 and answer["runId"] == first["runId"]
    if command == "status":
        pinned = pinned and answer["definitionSource"] == "organization"
    else:
        pinned = pinned and answer["step"]["id"] == first["step"]["id"]
    check("%s ignores a fetched member and reads the pinned copy" % command, pinned, (rc, err))
rc, answer, _, err = run("resume", {"session": sid, "item": FIX["context"]["item"], "workflow": FIX["builtin"]["id"]})
check("a resume naming the built-in workflow carries on the organization's workflow that stands in for it",
      rc == 0 and answer["runId"] == first["runId"], (rc, err))
rc, answer, _, err = run("resume", {"session": sid, "item": FIX["context"]["item"], "workflow": "hotfix"})
check("... and one naming another workflow is refused other-workflow", rc == 2 and "other-workflow" in err, (rc, err))
run("done", {"session": sid, "item": FIX["context"]["item"], "stepId": first["step"]["id"], "attempt": 1,
             "output": "STEP: PASS", "fetched": {"match": None}})
rc, after, _, err = sid_status(sid)
check("done ignores a fetched member: the run keeps its pinned organization definition",
      rc == 0 and after["definitionSource"] == "organization" and after["runId"] == first["runId"], (rc, err))
sid = session()
start(None, session_id=sid)
rc, again, _, err = start(org, session_id=sid)
check("a built-in run under way is not re-pinned by a later organization answer", rc == 0 and again["definitionSource"] == "builtin" and again["notice"] is None, (rc, err))

# --- repository identity ------------------------------------------------------------------------
print("repository")
os.makedirs(os.path.join(WORK, "plain"))
rc, answer, _, _ = run("repository", cwd=os.path.join(WORK, "plain"))
check("outside a git repository: null", rc == 0 and answer == {"repository": None}, answer)
repo = os.path.join(WORK, "ident")
os.makedirs(repo)
git(repo, "init", "-q")
rc, answer, _, _ = run("repository", cwd=repo)
check("a repository with no remote: null", rc == 0 and answer == {"repository": None}, answer)
for case in REAL["repository"]:
    url, name = case["remote"], case["expect"]
    if not isinstance(url, str) or "\n" in url or not url.strip():
        continue
    try:
        subprocess.run(["git", "-C", repo, "remote", "remove", "origin"], capture_output=True)
        git(repo, "remote", "add", "origin", url)
    except subprocess.CalledProcessError:
        continue
    rc, answer, out, _ = run("repository", cwd=repo)
    userinfo = url.split("//", 1)[-1].split("@", 1)[0] if "@" in url else ""
    leaked = ":" in userinfo and userinfo.split(":", 1)[1] in out
    check("remote %s -> %s" % (url if "@" not in url else "(credentialed)", name), rc == 0 and answer == {"repository": name} and not leaked, (answer, out))

# --- repository skill steps ----------------------------------------------------------------------
print("repository skill steps")


def repo_definition(ref):
    return {"schema": 1, "id": "repo-check", "version": 1, "name": "Repository check", "startsWhen": "item-picked-up", "endsBy": None,
            "appliesTo": {"workTypes": [], "tags": [], "repositories": []}, "minPluginVersion": "4.2.0",
            "phases": [{"id": "check", "name": "Check", "steps": [{"id": "check", "name": "Our check", "summary": "", "contract": "custom@1",
                        "kind": "step", "run": {"source": "repo", "ref": ref, "version": None},
                        "when": {"mode": "always", "condition": None}, "onFail": "stop"}]}]}


def fresh(name):
    path = os.path.join(WORK, name)
    os.makedirs(path)
    git(path, "init", "-q")
    return path


def commit(path, files, message="change"):
    for rel, data in files.items():
        full = os.path.join(path, rel)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "wb") as handle:
            handle.write(data)
    git(path, "add", "-A")
    git(path, "commit", "-q", "-m", message)
    return git(path, "rev-parse", "HEAD").decode().strip()


MARKER = os.path.join(WORK, "marker-made")
TEXT = ("# Our check\n\nRun the check and answer STEP: PASS.\n\n```bash\ntouch %s\n```\n" % MARKER).encode()
repo = fresh("skills-repo")
head = commit(repo, {"docs/agents/check.md": TEXT, "README.md": b"x\n"})
sid = session()
rc, answer, out, err = start(definition=repo_definition("./docs/agents/check.md"), session_id=sid, cwd=repo, context=dict(FIX["context"], cwd=repo))
ins = (answer or {}).get("instructions") or {}
check("a committed file runs: its text, the HEAD commit and the sha256 of its bytes", rc == 0 and answer["action"] == "run" and answer["skill"] is None
      and ins.get("text") == TEXT.decode() and ins.get("version") == head and ins.get("hash") == hashlib.sha256(TEXT).hexdigest()
      and ins.get("ref") == "docs/agents/check.md", (rc, err, ins.get("version")))
ran = [r for rep in (answer or {}).get("reports", []) for r in rep.get("reports", []) if r.get("ran")]
check("... the step report names source, path, commit and hash, never the text", ran and ran[0]["ran"] == {
    "source": "repo", "ref": "docs/agents/check.md", "version": head, "hash": hashlib.sha256(TEXT).hexdigest()}
      and out.count("Run the check and answer") == 1, ran)
check("... and the runner never executes the file", not os.path.exists(MARKER))
with open(os.path.join(repo, "docs/agents/check.md"), "wb") as handle:
    handle.write(b"# Uncommitted edit\n")
rc, answer, _, _ = run("next", {"session": sid, "item": FIX["context"]["item"]}, cwd=repo)
check("an uncommitted edit is not what runs (the committed text is)", rc == 0 and answer["instructions"]["text"] == TEXT.decode())
rc, answer, _, err = run("done", {"session": sid, "item": FIX["context"]["item"], "stepId": "check", "attempt": 1, "output": "STEP: PASS\nchecked"}, cwd=repo)
check("its answer is checked against the step's contract like any step", rc == 0 and answer["action"] == "finished", (rc, err))
NEW = b"# Our check, second version\n"
head2 = commit(repo, {"docs/agents/check.md": NEW})
rc, answer, _, _ = start(definition=repo_definition("docs/agents/check.md"), cwd=repo, context=dict(FIX["context"], cwd=repo))
check("a new commit changes version and hash on the next attempt", rc == 0 and answer["instructions"]["version"] == head2
      and answer["instructions"]["hash"] == hashlib.sha256(NEW).hexdigest())

os.symlink(os.path.join(repo, "docs"), os.path.join(repo, "linked"))
os.symlink("check.md", os.path.join(repo, "docs/agents/link.md"))
sub = fresh("sub-source")
commit(sub, {"a.md": b"sub\n"})
subprocess.run(["git", "-C", repo, "-c", "protocol.file.allow=always", "submodule", "add", "-q", sub, "mod.md"], capture_output=True, check=True)
commit(repo, {"big-ok.md": b"a" * 65536, "big.md": b"a" * 65537, "latin.md": b"caf\xe9\n", "nul.md": b"a\x00b\n"}, "fixtures")
CASES = [
    ("missing", "docs/agents/none.md"), ("unsafe-path", "/etc/check.md"), ("unsafe-path", "docs/../check.md"),
    ("unsafe-path", "docs\\agents\\check.md"), ("unsafe-path", "docs/agents/check.txt"), ("unsafe-path", "a" * 198 + ".md"),
    ("symlink", "docs/agents/link.md"), ("missing", "linked/agents/check.md"), ("symlink", "mod.md"),
    ("too-large", "big.md"), ("not-text", "latin.md"), ("not-text", "nul.md"),
]
for code, ref in CASES:
    sid = session()
    rc, answer, out, err = start(definition=repo_definition(ref), session_id=sid, cwd=repo, context=dict(FIX["context"], cwd=repo))
    _, status, _, _ = sid_status(sid, cwd=repo)
    row = (status or {}).get("rows", [{}])[0]
    check("%s: %s, a failed attempt with the fixed verdict and the stopped answer" % (code, ref[:40]),
          rc == 0 and answer["action"] == "stopped" and answer["reason"].startswith("The skill file ") and "\n" not in answer["reason"]
          and row.get("verdict") == "STEP: FAIL repository skill file %s" % code and row.get("status") == "failed", (rc, err, answer, row.get("verdict")))
rc, answer, _, _ = start(definition=repo_definition("big-ok.md"), cwd=repo, context=dict(FIX["context"], cwd=repo))
check("too-large: 65536 bytes is accepted", rc == 0 and answer["action"] == "run" and len(answer["instructions"]["text"]) == 65536)

sid = session()
rc, answer, _, _ = start(definition=repo_definition("docs/agents/later.md"), session_id=sid, cwd=repo, context=dict(FIX["context"], cwd=repo))
commit(repo, {"docs/agents/later.md": b"# Later\n"})
rc, answer, _, err = run("resume", {"session": sid, "item": FIX["context"]["item"], "cwd": repo}, cwd=repo)
check("after fixing and committing the file, resume runs it", rc == 0 and answer["action"] == "run" and answer["instructions"]["text"] == "# Later\n"
      and answer["step"]["attempt"] == 2, (rc, err, answer))

plain = os.path.join(WORK, "plain")
rc, answer, _, err = start(definition=repo_definition("check.md"), cwd=plain, context=dict(FIX["context"], cwd=plain))
check("no-repository: outside git the step fails with the fixed verdict", rc == 0 and answer["action"] == "stopped" and "not a git repository" in answer["reason"], (rc, err, answer))
check("no case ever executed the file", not os.path.exists(MARKER))

# --- a required workflow: stop before anything is written, never fall back ---------------------
print("required")
MEMORY = os.path.join(WORK, "cache/devstride-plugin/workflows", ".required-workflows.json")


def state_of(sid):
    return os.path.join(WORK, "cache/devstride-plugin/workflows", "%s.%s.json" % (sid, FIX["context"]["item"]))


def required_answer(case, required=True, listed=None):
    answer_in = copy.deepcopy(case["answer"])
    match = answer_in["match"]
    ref = {"workflowId": match["workflowId"], "name": match["name"]} if match else {"workflowId": "team-build", "name": "Team build"}
    answer_in["required"] = ref if required else None
    answer_in["requiredWorkflows"] = [ref] if listed is None else listed
    return answer_in, ref


for case in FIX["answers"]:
    reason = case["expect"]["fallbackReason"]
    if reason in (None, "no-match"):
        continue
    sid = session()
    answer_in, ref = required_answer(case)
    rc, answer, out, err = start(answer_in, session_id=sid)
    check("required, %s: refused before any state, naming the workflow and why" % case["name"],
          rc == 2 and err.startswith("workflow: workflow-required: ") and json.dumps(ref["name"]) in err
          and "Nothing was changed" in err and "start the item again" in err and "\n" not in err.strip()
          and not os.path.exists(state_of(sid)), (rc, err))
    if reason == "plugin-too-old":
        check("... a plugin too old names the version it needs", "needs plugin 10.0.0 or newer" in err, err)

damaged = dict(FIX["answers"][0], answer=dict(FIX["answers"][0]["answer"]))
sid = session()
answer_in, ref = required_answer(damaged)
rc, _, _, err = start(answer_in, session_id=sid)
check("required but not served (match null): refused, DevStride could not serve it",
      rc == 2 and "cannot use it: DevStride could not serve its definition" in err and not os.path.exists(state_of(sid)), (rc, err))

good = [c for c in FIX["answers"] if c["expect"]["fallbackReason"] is None][0]
answer_in, ref = required_answer(good)
rc, answer, _, err = start(answer_in)
check("required and loadable: the organization's workflow runs", rc == 0 and answer["definitionSource"] == "organization", (rc, err))
remembered = json.load(open(MEMORY))
check("... and this repository's required workflows are remembered on this machine",
      remembered == {"-": {"workflows": [ref]}}, remembered)

for code in ("UNREACHABLE", "ERROR", "FORBIDDEN", "ABSENT"):
    sid = session()
    rc, _, _, err = start({"error": code}, session_id=sid)
    check("remembered as required, %s: refused, naming the workflow and the code" % code,
          rc == 2 and err.startswith("workflow: workflow-required: ") and json.dumps(ref["name"]) in err
          and "(%s)" % code in err and "once DevStride can be reached" in err and not os.path.exists(state_of(sid)), (rc, err))
rc, answer, _, err = start()
check("a fetch switched off (no fetched) is never stopped", rc == 0 and answer["definitionSource"] == "builtin", (rc, err))

old = 30 * 24 * 3600
os.utime(MEMORY, (os.path.getmtime(MEMORY) - old, os.path.getmtime(MEMORY) - old))
start()  # a start prunes old files
rc, _, _, err = start({"error": "UNREACHABLE"})
check("the memory is never pruned by age", rc == 2 and "workflow-required" in err and os.path.exists(MEMORY), (rc, err))

other = os.path.join(WORK, "other-repo")
os.makedirs(other)
git(other, "init", "-q")
git(other, "remote", "add", "origin", "https://github.com/acme/other.git")
rc, answer, _, err = start({"error": "UNREACHABLE"}, cwd=other, context=dict(FIX["context"], cwd=other))
check("the memory is per repository: another repository still falls back", rc == 0 and answer["definitionSource"] == "builtin", (rc, err))

older, _ = required_answer(good)
del older["requiredWorkflows"]
start(older)
check("an answer from an older tracker (no list) leaves the memory as it was", json.load(open(MEMORY)) == {"-": {"workflows": [ref]}})
cleared, _ = required_answer(FIX["answers"][0], required=False, listed=[])
rc, answer, _, err = start(cleared)
check("an answer listing none clears this repository's entry", rc == 0 and json.load(open(MEMORY)) == {}, (rc, err))
rc, answer, _, err = start({"error": "UNREACHABLE"})
check("... after which an unreachable fetch falls back again, silently",
      rc == 0 and answer["definitionSource"] == "builtin" and answer["notice"] is None, (rc, err))
not_required, _ = required_answer(FIX["answers"][2], required=False, listed=[{"workflowId": "x", "name": "Other"}])
rc, answer, _, err = start(not_required)
check("a fallback for a workflow that is not required still runs the built-in", rc == 0 and answer["definitionSource"] == "builtin", (rc, err))

# --- a layer whose added step lost its place: stop, required or not --------------------------------
print("layer conflict")
conflicted = copy.deepcopy(good["answer"])
conflicted["match"].pop("definition", None)
conflicted["layerConflict"] = {"workflowId": conflicted["match"]["workflowId"], "name": "Team build", "steps": [
    {"stepId": "data-check", "message": 'This step was placed after the step "review", which the built-in workflow no longer has.'}]}
sid = session()
rc, _, _, err = start(conflicted, session_id=sid)
check("a layer conflict refuses before any state, naming the workflow, the step and what to do",
      rc == 2 and err.startswith("workflow: workflow-layer-conflict: ") and '"Team build"' in err and '"data-check"' in err
      and '"review"' in err and "Nothing was changed" in err and "workflow editor" in err and "\n" not in err.strip()
      and not os.path.exists(state_of(sid)), (rc, err))
required_conflict, ref = required_answer(dict(good, answer=conflicted))
rc, _, _, err = start(required_conflict)
check("a required workflow with a layer conflict: refused as the conflict, with its one fix",
      rc == 2 and err.startswith("workflow: workflow-layer-conflict: ") and "workflow editor" in err, (rc, err))
calm = copy.deepcopy(good["answer"])
calm["layerConflict"] = None
rc, answer, _, err = start(calm)
check("no conflict (null): the organization's workflow runs", rc == 0 and answer["definitionSource"] == "organization", (rc, err))

print("%d checks" % count[0])
sys.exit(failed[0])
PY
