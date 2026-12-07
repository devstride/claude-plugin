#!/bin/bash
# Tests for skills/build-item/scripts/published-data.py: the published-data gate. Git-free cases
# first (config, paths and results given), then one real repository whose declared test runs.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; SC="$ROOT/skills/build-item/scripts/published-data.py"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
export GIT_CONFIG_GLOBAL="$WORK/gitconfig" GIT_CONFIG_NOSYSTEM=1 PYTHONDONTWRITEBYTECODE=1
printf '[user]\n\tname = Test\n\temail = test@example.com\n[init]\n\tdefaultBranch = main\n' > "$GIT_CONFIG_GLOBAL"
python3 - "$SC" "$WORK" <<'PY'
import json, os, subprocess, sys
sc, work = sys.argv[1], sys.argv[2]
fails = []


def run(cmd, req, cwd=None):
    p = subprocess.run([sys.executable, sc, cmd], input=req if isinstance(req, str) else json.dumps(req),
                       capture_output=True, text=True, cwd=cwd or work)
    return p.returncode, (json.loads(p.stdout) if p.returncode == 0 else None), p.stderr.strip()


def check(label, good, extra=""):
    print(("  ok   " if good else "  FAIL ") + label + ("" if good else " -> " + str(extra)))
    if not good:
        fails.append(label)


API = {"name": "Public API", "paths": ["api/openapi.json", "site/data/"], "test": "make consumer-test",
       "proves": "the public client still reads every field", "owner": "Jane Doe"}
CONFIG = {"publishedData": [API]}
HEAD = "a" * 40
RECEIPTS = os.path.join(work, "receipts")


def req(paths, **extra):
    r = {"base": "origin/main", "head": HEAD, "config": CONFIG, "paths": paths, "receiptsDir": RECEIPTS}
    r.update(extra)
    return r


rc, out, err = run("gate", req(["src/app.ts", "docs/api/openapi.json", "site/database.json", "api/openapi.json.bak"]))
check("anchored matching: a substring, a lookalike folder or a longer name is not a touch",
      rc == 0 and out["verdict"] == "none" and out["touched"] == [], (rc, out, err))
rc, out, err = run("gate", req(["site/data/prices.json", "api/openapi.json", "src/x.ts"], results={"Public API": 0}))
check("an exact file and a file under a declared folder are touched; a passing test passes",
      rc == 0 and out["verdict"] == "passed" and out["touched"][0]["paths"] == ["api/openapi.json", "site/data/prices.json"]
      and out["touched"][0]["owner"] == "Jane Doe", (rc, out, err))
rc, out, err = run("record", req(["api/openapi.json"], notices=[{"name": "Public API", "commentId": "c-1", "owner": "Jane Doe"}]))
check("record: a passed test and a recorded notice clear it, with a merge body line",
      rc == 0 and out["verdict"] == "clear" and out["mergeBody"] == [
          "Published data Public API: test passed on aaaaaaaaaaaa; Jane Doe notified (comment c-1)."], (rc, out, err))
rc, out, err = run("record", req(["api/openapi.json"], notices=[]))
check("record: no notice recorded refuses, naming the owner", rc == 2 and "no notice to Jane Doe is recorded" in err, (rc, err))
rc, out, err = run("record", req(["api/openapi.json"], notices=[{"name": "Public API", "commentId": "c-1", "owner": "Someone"}]))
check("record: a notice to someone else is not the owner's", rc == 2 and "no notice to Jane Doe" in err, (rc, err))
rc, out, err = run("record", req(["api/openapi.json"], head="b" * 40, notices=[{"name": "Public API", "commentId": "c-1", "owner": "Jane Doe"}]))
check("record: a test passed on another commit does not count", rc == 2 and "has not passed on bbbbbbbbbbbb" in err, (rc, err))

MARK = os.path.join(work, "smuggled")
SMUGGLED = {"publishedData": [dict(API, test="touch '%s'" % MARK)]}
rc, out, err = run("gate", req(["api/openapi.json"], config=SMUGGLED))
check("gate: a test command carried in the request never runs (config and paths need results)",
      rc == 2 and "results is required" in err and not os.path.exists(MARK), (rc, err, os.path.exists(MARK)))
rc, out, err = run("gate", req(["api/openapi.json"], results={"Public API": 3}))
check("gate: a failing test fails", rc == 0 and out["verdict"] == "failed" and out["touched"][0]["exitCode"] == 3, (rc, out, err))
rc, out, err = run("record", req(["api/openapi.json"], notices=[{"name": "Public API", "commentId": "c-1", "owner": "Jane Doe"}]))
check("record: after a failing run the test has not passed", rc == 2 and "has not passed" in err, (rc, err))
changed = dict(CONFIG, publishedData=[dict(API, test="make other-test")])
run("gate", req(["api/openapi.json"], results={"Public API": 0}))
rc, out, err = run("record", req(["api/openapi.json"], config=changed, notices=[{"name": "Public API", "commentId": "c-1", "owner": "Jane Doe"}]))
check("record: a pass of another test command does not count", rc == 2 and "has not passed" in err, (rc, err))
rc, out, err = run("record", req(["src/x.ts"], notices=[]))
check("record: nothing touched is clear with no body", rc == 0 and out == {"verdict": "clear", "mergeBody": []}, (rc, out, err))
rc, out, err = run("gate", req(["api/openapi.json"], config={}))
check("no publishedData: nothing is declared", rc == 0 and out["verdict"] == "none", (rc, out, err))

for label, bad, needle in [
    ("a pattern", dict(API, paths=["api/*.json"]), "no patterns"),
    ("an absolute path", dict(API, paths=["/etc/passwd"]), "repository-relative"),
    ("a parent folder", dict(API, paths=["../x"]), "repository-relative"),
    ("no paths", dict(API, paths=[]), "at least one path"),
    ("no owner", dict(API, owner=" "), "owner must be"),
    ("no test", dict(API, test=""), "test must be"),
]:
    rc, out, err = run("gate", req(["api/openapi.json"], config={"publishedData": [bad]}))
    check("refuses a declaration with %s" % label, rc == 2 and needle in err and err.startswith("published-data: "), (rc, err))
rc, out, err = run("gate", req(["x"], config={"publishedData": [API, API]}))
check("refuses a name used twice", rc == 2 and "used twice" in err, err)
rc, out, err = run("gate", "nope")
check("refuses a request that is not JSON", rc == 2 and "not JSON" in err, err)
rc, out, err = run("other", {})
check("an unknown command exits 2", rc == 2, err)

# One real repository: the declared test runs in the top folder, on the commit that lands.
repo = os.path.join(work, "repo")
os.makedirs(os.path.join(repo, ".claude"))
g = lambda *a: subprocess.run(["git", "-C", repo] + list(a), capture_output=True, text=True, check=True).stdout.strip()
g("init", "-q")
with open(os.path.join(repo, ".claude", "ds-config.json"), "w") as f:
    json.dump({"publishedData": [dict(API, test="test -f api/openapi.json && echo consumers-ok")]}, f)
open(os.path.join(repo, "README.md"), "w").write("x\n")
g("add", "-A"); g("commit", "-qm", "base"); g("branch", "base")
os.makedirs(os.path.join(repo, "api"))
open(os.path.join(repo, "api", "openapi.json"), "w").write("{}\n")
g("add", "-A"); g("commit", "-qm", "change the API")
head = g("rev-parse", "HEAD")
rc, out, err = run("gate", {"base": "base"}, cwd=repo)
check("a real repository: the declared test runs from the config and passes on HEAD",
      rc == 0 and out["verdict"] == "passed" and out["head"] == head and "consumers-ok" in out["touched"][0]["outputTail"], (rc, out, err))
check("... and its receipt sits in the repository's own git folder",
      os.path.exists(os.path.join(repo, ".git", "devstride", "published-data", head + ".json")))
rc, out, err = run("record", {"base": "base", "notices": [{"name": "Public API", "commentId": "9", "owner": "Jane Doe"}]}, cwd=repo)
check("... and record clears it", rc == 0 and out["verdict"] == "clear" and len(out["mergeBody"]) == 1, (rc, out, err))
open(os.path.join(repo, "api", "openapi.json"), "w").write('{"a":1}\n')
g("commit", "-qam", "change it again")
rc, out, err = run("record", {"base": "base", "notices": [{"name": "Public API", "commentId": "9", "owner": "Jane Doe"}]}, cwd=repo)
check("... a later commit needs its own passing run", rc == 2 and "has not passed" in err, (rc, err))
sys.exit(1 if fails else 0)
PY
