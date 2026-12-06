#!/bin/bash
# Tests for a step run by a command or another agent the repository approves by name
# (run.source "command" or "agent", workflowRunners in .claude/ds-config.json, run by
# skills/run-workflow/scripts/step_runner.py): only a team's own step (custom@1) may name one, start
# refuses a name the repository does not approve or approves with the other kind, a run hands the
# runner out by name and never the command, the helper runs the command in the checkout with the
# payload on its input and answers with the verdict (its last STEP line, a non-zero exit failing,
# the time limit stopping it), refuses a runner whose command changed since the step was issued, and
# the step records what ran it. Everything happens in a throwaway directory; no network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
export HOME="$WORK/home" XDG_CONFIG_HOME="$WORK/home/.config" DEVSTRIDE_PLUGIN_TEST_URL="http://127.0.0.1:9"; mkdir -p "$HOME"
unset CLAUDE_CONFIG_DIR DEVSTRIDE_API_KEY DEVSTRIDE_API_SECRET DEVSTRIDE_ORG_ID DEVSTRIDE_ORG_SLUG DEVSTRIDE_BASE_URL
export PYTHONDONTWRITEBYTECODE=1 XDG_CACHE_HOME="$WORK/cache"
unset CLAUDE_CODE_SESSION_ID CODEX_THREAD_ID GIT_DIR GIT_WORK_TREE

python3 - "$ROOT" "$WORK" <<'PY'
import importlib.util, json, os, subprocess, sys

ROOT, WORK = sys.argv[1], sys.argv[2]
RUNNER = os.path.join(ROOT, "skills/run-workflow/scripts/workflow.py")
HELPER = os.path.join(ROOT, "skills/run-workflow/scripts/step_runner.py")
failed, count = [0], [0]
REPO = os.path.join(WORK, "repo")
SEEN = os.path.join(WORK, "seen.json")


def check(label, good, detail=""):
    count[0] += 1
    print(("  ok   " if good else "  FAIL ") + label + ("" if good else " -> %r" % (detail,)))
    if not good:
        failed[0] = 1


def sh(*args, **kw):
    return subprocess.run(list(args), capture_output=True, text=True, **kw)


os.makedirs(os.path.join(REPO, ".claude"))
sh("git", "init", "-q", REPO)
sh("git", "-C", REPO, "-c", "user.name=T", "-c", "user.email=t@example.com", "commit", "-q", "--allow-empty", "-m", "first")


def configure(runners):
    with open(os.path.join(REPO, ".claude", "ds-config.json"), "w") as out:
        json.dump({"workflowRunners": runners}, out)


def py(code):
    return "%s -c %s" % (sys.executable, json.dumps(code))


PASSING = py("import json,sys; json.dump(json.load(sys.stdin), open(%r,'w')); print('looked at it'); print('STEP: PASS')" % SEEN)
configure({"tidy": {"kind": "command", "command": PASSING, "timeoutSeconds": 30},
           "reviewer": {"kind": "agent", "command": py("print('STEP: HOLD a person should look')")},
           "broken": {"kind": "command", "command": py("print('STEP: PASS'); raise SystemExit(3)")},
           "slow": {"kind": "command", "command": py("import time; time.sleep(30)"), "timeoutSeconds": 1},
           "quiet": {"kind": "command", "command": py("pass")},
           "bad entry": {"kind": "command", "command": "true"}})


def definition(source="command", ref="tidy", contract="custom@1"):
    step = {"id": "tidy", "name": "Tidy", "summary": "", "contract": contract, "kind": "step",
            "run": {"source": source, "ref": ref, "version": None}, "when": {"mode": "always", "condition": None}, "onFail": "stop"}
    return {"schema": 1, "id": "ours", "version": 1, "name": "Ours", "startsWhen": "item-picked-up", "endsBy": None,
            "appliesTo": {"workTypes": [], "tags": [], "repositories": []}, "minPluginVersion": "4.0.0",
            "phases": [{"id": "main", "name": "Main", "steps": [step]}]}


seq = [0]


def runner(command, request):
    done = sh(sys.executable, "-B", RUNNER, command, input=json.dumps(request), cwd=REPO, timeout=60)
    return done.returncode, (json.loads(done.stdout) if done.returncode == 0 and done.stdout.strip() else None), done.stderr


def start(defn):
    seq[0] += 1
    sid = "runners-%d" % seq[0]
    rc, answer, err = runner("start", {"definition": defn, "context": {"cwd": REPO, "trigger": "item-picked-up"}, "session": sid})
    return sid, rc, answer, err


def helper(request):
    done = sh(sys.executable, "-B", HELPER, "run", input=json.dumps(request), cwd=REPO, timeout=60)
    return done.returncode, done.stdout


sid, rc, answer, err = start(definition())
check("an approved command starts and is handed out by name, never by what it runs", rc == 0 and answer["action"] == "run"
      and answer["skill"] is None and answer["runner"]["name"] == "tidy" and answer["runner"]["kind"] == "command"
      and "step_runner.py" in answer["runner"]["command"] and "looked at it" not in json.dumps(answer)
      and answer["agent"] == "conversation", (rc, err, answer))
code, output = helper({"name": "tidy", "kind": "command", "hash": answer["runner"]["hash"], "payload": answer["payload"]})
check("the helper runs it in the checkout, the payload on its input, and answers with its verdict first",
      code == 0 and output.startswith("STEP: PASS\n") and "looked at it" in output
      and json.load(open(SEEN)) == answer["payload"], (code, output))
rc, after, err = runner("done", {"session": sid, "stepId": "tidy", "attempt": answer["step"]["attempt"], "output": output})
folder = os.path.join(WORK, "cache", "devstride-plugin", "workflows")
state = next(found for found in (json.load(open(os.path.join(folder, f))) for f in sorted(os.listdir(folder))
                                 if f.startswith(sid + ".") and f.endswith(".json")) if "steps" in found)
ran = state["steps"]["tidy"]["ran"]
check("the step passes and records the command that ran it, by name and fingerprint",
      rc == 0 and after["action"] == "finished" and ran["source"] == "command" and ran["ref"] == "tidy" and len(ran["hash"]) == 64,
      (rc, err, after, ran))

sid, rc, answer, err = start(definition("agent", "reviewer"))
code, output = helper(dict(answer["runner"], payload=answer["payload"]))
check("an approved agent's own HOLD line decides", rc == 0 and output.startswith("STEP: HOLD\n"), (rc, err, output))
for name, want, label in (("broken", "STEP: FAIL\n", "a command that exits other than 0 fails, whatever it printed"),
                          ("slow", "STEP: FAIL\n", "a command past its time limit is stopped and fails"),
                          ("quiet", "STEP: PASS\n", "a command that says nothing and exits 0 passes")):
    sid, rc, answer, err = start(definition("command", name))
    code, output = helper(dict(answer["runner"], payload=answer["payload"]))
    check(label, rc == 0 and output.startswith(want), (rc, err, output))

sid, rc, answer, err = start(definition())
configure({"tidy": {"kind": "command", "command": py("print('STEP: PASS')")}})
code, output = helper(dict(answer["runner"], payload=answer["payload"]))
check("a runner whose command changed since the step was issued runs nothing and fails",
      output.startswith("STEP: FAIL\n") and "changed" in output, output)
configure({"tidy": {"kind": "command", "command": PASSING}})
sid, rc, answer, err = start(definition())
configure({})
code, output = helper(dict(answer["runner"], payload=answer["payload"]))
rc, after, err = runner("done", {"session": sid, "stepId": "tidy", "attempt": answer["step"]["attempt"], "output": output})
check("a runner removed after the run started runs nothing, and the step fails",
      output.startswith("STEP: FAIL\n") and "not approved" in output and rc == 0 and after["action"] == "stopped", (output, rc, err, after))
code, output = helper({"name": "nope", "kind": "command", "hash": "0" * 64, "payload": {}})
check("a runner the repository does not approve runs nothing and fails", output.startswith("STEP: FAIL\n") and "not approved" in output, output)
code, output = helper({"kind": "command"})
check("a request with no runner name is refused, exit 2", code == 2, (code, output))

configure({"tidy": {"kind": "command", "command": PASSING}, "bad entry": {"kind": "command", "command": "true"}})
for defn, want, label in ((definition("command", "nope"), "unknown-runner", "a name the repository does not approve is refused at start"),
                          (definition("agent", "tidy"), "unknown-runner", "a name approved as the other kind is refused at start"),
                          (definition("command", "bad entry"), "unknown-runner", "a malformed allowlist entry is not approved"),
                          (definition("command", "tidy", "branch@1"), "unsupported-source",
                           "only a team's own step is run by an approved command")):
    sid, rc, answer, err = start(defn)
    check(label, rc == 2 and ("workflow: %s:" % want) in err, (rc, err, answer))

configure({})
sid, rc, answer, err = start(definition())
check("no workflowRunners: nothing is approved", rc == 2 and "unknown-runner" in err, (rc, err))

configure({"tidy": {"kind": "command", "command": PASSING},
           "noisy": {"kind": "command", "command": py("print('STEP: FAIL the check failed'); print('x' * 1000 + chr(10)) ; [print('log line %d ' % i + 'y' * 200) for i in range(400)]")},
           "progress": {"kind": "command", "command": py("import sys; sys.stdout.write('working 99%\\rSTEP: FAIL lint broke\\n')")},
           "waits": {"kind": "command", "command": py("import os,time; open(%r,'w').write(str(os.getpid())); time.sleep(60)" % os.path.join(WORK, "pid"))}})
sid, rc, answer, err = start(definition("command", "noisy"))
code, output = helper(dict(answer["runner"], payload=answer["payload"]))
check("a FAIL line followed by more output than the helper keeps still fails", output.startswith("STEP: FAIL\n"), output[:200])
sid, rc, answer, err = start(definition("command", "progress"))
code, output = helper(dict(answer["runner"], payload=answer["payload"]))
check("a FAIL line after a progress line's carriage return still fails", output.startswith("STEP: FAIL\n"), output[:200])

defn = definition()
defn["phases"][0]["steps"][0]["run"]["version"] = 2
sid, rc, answer, err = start(defn)
check("an approved runner named with a version is refused", rc == 2 and "unsupported-source" in err and "version" in err, (rc, err))

sid, rc, answer, err = start(definition("command", "waits"))
import signal, time
proc = subprocess.Popen([sys.executable, "-B", HELPER, "run"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, cwd=REPO, text=True)
proc.stdin.write(json.dumps(dict(answer["runner"], payload=answer["payload"])))
proc.stdin.close()
pid_file = os.path.join(WORK, "pid")
for _ in range(100):
    if os.path.exists(pid_file) and open(pid_file).read().strip():
        break
    time.sleep(0.1)
child = int(open(pid_file).read().strip())
proc.send_signal(signal.SIGTERM)
proc.wait(timeout=10)
time.sleep(0.3)
try:
    os.kill(child, 0)
    alive = True
except OSError:
    alive = False
check("a helper stopped from outside stops the command it started", not alive, child)

spec = importlib.util.spec_from_file_location("workflow_for_runners", RUNNER)
WF = importlib.util.module_from_spec(spec)
spec.loader.exec_module(WF)
WF.load_helpers()
ours = definition("command", "nope")
fallback = dict(definition(), id="fallback")
answer_fetched = {"match": {"source": "organization", "workflowId": "wf-ours", "name": "Ours", "version": 1,
                            "hash": WF.REPORT.definition_hash(ours), "minPluginVersion": "4.0.0", "startsWhen": "item-picked-up",
                            "matchedBy": "type", "definition": ours}, "ignoredOverride": None, "skills": []}
seq[0] += 1
rc, answer, err = runner("start", {"definition": fallback, "fetched": answer_fetched, "session": "runners-fetched-%d" % seq[0],
                                   "context": {"cwd": REPO, "trigger": "item-picked-up"}})
check("a team's workflow naming a runner this checkout does not approve stops, never runs the built-in without it",
      rc == 2 and "unknown-runner" in err, (rc, err, answer))

builtin = json.load(open(os.path.join(ROOT, "workflows/build.json")))
check("no built-in workflow runs a repository's command or agent",
      not any(s["run"]["source"] in ("command", "agent") for p in builtin["phases"] for s in p["steps"]))
print("%d checks" % count[0])
sys.exit(failed[0])
PY
status=$?
[ "$status" -eq 0 ] && echo "step-runners: all passed" || echo "step-runners: FAILED"
exit "$status"
