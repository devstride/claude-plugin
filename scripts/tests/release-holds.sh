#!/bin/bash
# Tests for skills/build-item/scripts/release-holds.py: every case in release-holds-fixtures.json
# through the helper's own command line (git-free), then a real repository for "after I... is live"
# under a configuration that records no post-deploy status. No network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HELPER="$ROOT/skills/build-item/scripts/release-holds.py"; FIX="$ROOT/skills/build-item/scripts/release-holds-fixtures.json"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
OUT="$(python3 - "$HELPER" "$FIX" "$WORK" <<'PY'
import json, os, subprocess, sys
helper, fx, work = sys.argv[1], json.load(open(sys.argv[2])), sys.argv[3]

def run(req, cwd=None):
    return subprocess.run([sys.executable, helper, "decide"], input=json.dumps(req), capture_output=True, text=True, cwd=cwd)

def say(good, label, extra=""):
    print(("ok   " if good else "FAIL ") + label + ("" if good else " -> " + extra))

def strip(out):
    out = dict(out); good = isinstance(out.pop("reason", None), str)
    holds = []
    for h in out.get("holds", []):
        h = dict(h); good = good and isinstance(h.pop("reason", None), str); holds.append(h)
    out["holds"] = holds
    return good, out

for c in fx["cases"]:
    p = run(c["request"])
    good, out = strip(json.loads(p.stdout)) if p.returncode == 0 else (False, None)
    say(good and out == c["expect"], c["name"], "rc=%d %s %s" % (p.returncode, p.stdout.strip(), p.stderr.strip()))
for c in fx["errors"]:
    p = run(c["request"])
    lines = p.stderr.splitlines()
    good = p.returncode == 2 and p.stdout == "" and len(lines) == 1 and lines[0].startswith("release-holds: ") and c["contains"] in lines[0]
    say(good, "refuses: " + c["name"], "rc=%d %r" % (p.returncode, p.stderr))
p = subprocess.run([sys.executable, helper, "decide"], input="[", capture_output=True, text=True)
say(p.returncode == 2 and p.stderr.startswith("release-holds: "), "refuses: not JSON", p.stderr)

repo = os.path.join(work, "repo")
def git(*a): subprocess.run(["git", "-C", repo] + list(a), check=True, capture_output=True)
os.makedirs(os.path.join(repo, ".claude"))
git("init", "-q", "-b", "master"); git("config", "user.email", "t@example.com"); git("config", "user.name", "t")
json.dump({"release": {"productionBranch": "master", "holdTimeZone": "America/Chicago"}}, open(os.path.join(repo, ".claude", "ds-config.json"), "w"))
git("add", "-A"); git("commit", "-qm", "base")
req = {"items": [{"number": "I20102", "description": "<p>Release hold: after I20101 is live</p>"}], "productionRef": "master"}
p = run(req, cwd=repo); out = json.loads(p.stdout) if p.returncode == 0 else {}
say(out.get("held") is True, "git: nothing names I20101 on master: held", p.stdout + p.stderr)
longer = "I20101" + "0"  # the number plus a digit, built here so no new example number ships
git("commit", "-q", "--allow-empty", "-m", "feat: x [%s]" % longer)
p = run(req, cwd=repo); out = json.loads(p.stdout) if p.returncode == 0 else {}
say(out.get("held") is True, "git: the number plus a digit is not the number", p.stdout + p.stderr)
git("commit", "-q", "--allow-empty", "-m", "chore: I20101ABC")
p = run(req, cwd=repo); out = json.loads(p.stdout) if p.returncode == 0 else {}
say(out.get("held") is True, "git: I20101ABC is not I20101", p.stdout + p.stderr)
git("commit", "-q", "--allow-empty", "-m", "fix(y): z [I20101]")
p = run(req, cwd=repo); out = json.loads(p.stdout) if p.returncode == 0 else {}
say(out.get("held") is False and "no post-deploy status" in out["holds"][0]["reason"], "git: merged, with no post-deploy status recorded: met, and says so", p.stdout + p.stderr)
# under cut-to-deploy, an item commit inside a merged branch is found through the merge (no gh here:
# the lookup fails, which must refuse, never read as live or as "not on production")
git("checkout", "-q", "-b", "side"); git("commit", "-q", "--allow-empty", "-m", "feat: a [I20110]"); git("commit", "-q", "--allow-empty", "-m", "feat: b")
git("checkout", "-q", "master"); git("merge", "-q", "--no-ff", "side", "-m", "merge side")
cfg = os.path.join(repo, ".claude", "ds-config.json")
json.dump({"release": {"productionBranch": "master", "clearance": {"scope": "cut-to-deploy"}}}, open(cfg, "w"))
env = dict(os.environ, PATH="/usr/bin:/bin", GH_HOST="invalid.example")
q = subprocess.run([sys.executable, helper, "decide"], input=json.dumps({"items": [{"number": "I20102", "description": "<p>Release hold: after I20110 is live</p>"}], "productionRef": "master"}),
                   capture_output=True, text=True, cwd=repo, env=env)
say(q.returncode == 2 and "release/post-deploy" in q.stderr, "git: a commit inside a merged branch reaches the status lookup; an unreadable status refuses", q.stdout + q.stderr)
# merge-and-deploy records the same status, so it is the checked scope too
json.dump({"release": {"productionBranch": "master", "clearance": {"scope": "merge-and-deploy"}}}, open(cfg, "w"))
q = subprocess.run([sys.executable, helper, "decide"], input=json.dumps({"items": [{"number": "I20102", "description": "<p>Release hold: after I20110 is live</p>"}], "productionRef": "master"}),
                   capture_output=True, text=True, cwd=repo, env=env)
say(q.returncode == 2 and "release/post-deploy" in q.stderr, "git: under merge-and-deploy the status is looked up as under cut-to-deploy", q.stdout + q.stderr)
p = run(dict(req, productionRef="origin/nowhere"), cwd=repo)
say(p.returncode == 2, "git: an unknown production ref refuses", p.stderr)
# a named check runs for real, from the top folder of the repository, once however many items name it
sub = os.path.join(repo, "sub"); os.makedirs(sub)
with open(os.path.join(repo, "probe.sh"), "w") as f:
    f.write("echo ran >> runs.log\necho looking\necho \"$PROBE_RESULT\"\n")
checks = {"probe": {"command": "PROBE_RESULT=READY sh probe.sh", "passLine": "READY"},
          "failing": {"command": "sh probe.sh; exit 3", "passLine": "READY"},
          "slow": {"command": "sleep 5; echo READY", "passLine": "READY", "timeoutSeconds": 1},
          "deep": {"command": "sh -c 'sleep 41.7'; echo READY", "passLine": "READY", "timeoutSeconds": 1},
          "patient": {"command": "sleep 5; echo READY", "passLine": "READY", "timeoutSeconds": 60}}
cfg = {"release": {"holdChecks": checks}}
two = [{"number": "I20102", "description": "<p>Release hold: until check probe passes</p>"},
       {"number": "I20103", "description": "<p>Release hold: until check probe passes</p>"}]
p = run({"items": two, "config": cfg}, cwd=sub); out = json.loads(p.stdout) if p.returncode == 0 else {}
runs = open(os.path.join(repo, "runs.log")).read().split() if os.path.exists(os.path.join(repo, "runs.log")) else []
say(out.get("held") is False and len(runs) == 1 and "READY" in out["holds"][0]["reason"],
    "check: a passing command lifts the hold, run once from the top folder", p.stdout + p.stderr + repr(runs))
p = run({"items": [{"number": "I20102", "description": "<p>Release hold: until check failing passes</p>"}], "config": cfg}, cwd=repo)
out = json.loads(p.stdout) if p.returncode == 0 else {}
say(out.get("held") is True and "exited 3" in out["holds"][0]["reason"], "check: a failing command holds, saying how it ended", p.stdout + p.stderr)
p = run({"items": [{"number": "I20102", "description": "<p>Release hold: until check slow passes</p>"}], "config": cfg}, cwd=repo)
out = json.loads(p.stdout) if p.returncode == 0 else {}
say(out.get("held") is True and "past 1 s" in out["holds"][0]["reason"], "check: a command past its time holds", p.stdout + p.stderr)
p = run({"items": [{"number": "I20102", "description": "<p>Release hold: until check deep passes</p>"}], "config": cfg}, cwd=repo)
pg = subprocess.run(["pgrep", "-f", "sleep 41.7"], capture_output=True, text=True); left = pg.stdout.split()
say("past 1 s" in p.stdout and pg.returncode == 1 and not left, "check: past its time, everything the command started is stopped too", p.stdout + repr(left))
p = run({"items": [{"number": "I20102", "description": "<p>Release hold: until check patient passes</p>"}], "config": cfg, "budgetSeconds": 2}, cwd=repo)
out = json.loads(p.stdout) if p.returncode == 0 else {}
say(out.get("held") is True and "past 1 s" in out["holds"][0]["reason"], "check: the caller's budget cuts a check's own longer time", p.stdout + p.stderr)
PY
)"; RC=$?
echo "$OUT"
[ "$RC" -eq 0 ] || { echo "release-holds: the test driver itself failed (exit $RC)"; exit 1; }
FAILS=$(printf '%s\n' "$OUT" | grep -c '^FAIL')
[ "$FAILS" -eq 0 ] || { echo "release-holds: $FAILS failed"; exit 1; }
