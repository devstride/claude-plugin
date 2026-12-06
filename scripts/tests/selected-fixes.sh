#!/bin/bash
# Tests for skills/build-item/scripts/selected-fixes.py: which landings of an unfinished epic would
# ship ahead, and the refusals (unlanded, already shipped, leaning on work left behind). A temporary
# repository whose origin carries the target and an epic branch with four landings. No network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HELPER="$ROOT/skills/build-item/scripts/selected-fixes.py"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
OUT="$(python3 - "$HELPER" "$WORK" <<'PY'
import json, os, subprocess, sys
helper, work = sys.argv[1], sys.argv[2]
repo, origin = os.path.join(work, "repo"), os.path.join(work, "origin.git")

def git(*a):
    return subprocess.run(["git", "-C", repo] + list(a), check=True, capture_output=True, text=True).stdout.strip()

def say(good, label, extra=""):
    print(("ok   " if good else "FAIL ") + label + ("" if good else " -> " + str(extra)))

def run(req):
    p = subprocess.run([sys.executable, helper, "check"], input=json.dumps(req), capture_output=True, text=True, cwd=repo)
    return p.returncode, (json.loads(p.stdout) if p.returncode == 0 else None), p.stderr

subprocess.run(["git", "init", "-q", "--bare", origin], check=True)
os.makedirs(repo); git("init", "-q", "-b", "train"); git("config", "user.email", "t@example.com"); git("config", "user.name", "t")
def write(path, text):
    full = os.path.join(repo, path); os.makedirs(os.path.dirname(full), exist_ok=True); open(full, "w").write(text)
write("app/a.txt", "a\n"); write("app/b.txt", "b\n"); git("add", "-A"); git("commit", "-qm", "base")
git("remote", "add", "origin", origin); git("push", "-q", "origin", "train")
git("checkout", "-q", "-b", "epic")
def land(item, path):
    git("checkout", "-q", "-b", "s-" + item, "epic")
    write(path, open(os.path.join(repo, path)).read() + item + "\n" if os.path.exists(os.path.join(repo, path)) else item + "\n")
    git("add", "-A"); git("commit", "-qm", "feat: %s" % item)
    git("checkout", "-q", "epic")
    body = "merge: %s story into epic" % item
    git("merge", "-q", "--no-ff", "s-" + item, "-m", body)
    return git("rev-parse", "HEAD")
s1 = land("I20101", "app/a.txt")              # reviewed, its own file
s2 = land("I20102", "app/b.txt")              # left behind: touches b
s3 = land("I20103", "app/b.txt")              # reviewed, but on top of the file I20102 changed
s4 = land("I20104", "app/c.txt")
git("push", "-q", "origin", "epic")
req = {"branch": "epic", "target": "train"}

rc, out, err = run(dict(req, selected=["I20101"]))
say(rc == 0 and out["ok"] and out["cherryPick"] == [s1] and out["ships"][0]["files"] == ["app/a.txt"]
    and [b["item"] for b in out["leftBehind"]] == ["I20102", "I20103", "I20104"], "a reviewed fix on its own files ships, the rest named as left behind", out or err)
rc, out, err = run(dict(req, selected=["I20103"]))
say(rc == 0 and not out["ok"] and any("app/b.txt" in r and "I20102" in r for r in out["refusals"]),
    "refused: it changes a file an earlier landing left behind also changed", out or err)
rc, out, err = run(dict(req, selected=["I20102", "I20103"]))
say(rc == 0 and out["ok"] and out["cherryPick"] == [s2, s3], "selecting both ships both, oldest first", out or err)
rc, out, err = run(dict(req, selected=["I20101", "I20104"]))
say(rc == 0 and out["ok"] and out["cherryPick"] == [s1, s4], "two independent fixes ship together", out or err)
git("checkout", "-q", "-b", "t2", "train"); write("app/b.txt", "b\ntrain change\n"); git("add", "-A"); git("commit", "-qm", "train work")
git("push", "-q", "origin", "t2:train"); git("checkout", "-q", "epic")
git("merge", "-q", "--no-ff", "-X", "ours", "t2", "-m", "Merge remote-tracking branch origin/train into epic"); git("push", "-q", "origin", "epic")
rc, out, err = run(dict(req, selected=["I20101"]))
say(rc == 0 and out["ok"] and [b["item"] for b in out["leftBehind"]] == ["I20102", "I20103", "I20104"],
    "bringing the branch up to date with the target is not a landing", out or err)
s5 = land("I20111", "app/d.txt")
git("push", "-q", "origin", "epic")
rc, out, err = run(dict(req, selected=["I20111"]))
say(rc == 0 and out["ok"] and out["cherryPick"] == [s5], "a landing after the update still ships", out or err)
rc, out, err = run(dict(req, selected=["I20110"]))
say(rc == 0 and not out["ok"] and any("no landing" in r for r in out["refusals"]), "refused: an item that never landed there", out or err)
git("push", "-q", "-f", "origin", "%s:refs/heads/train" % s1)
rc, out, err = run(dict(req, selected=["I20101"]))
say(rc == 0 and not out["ok"] and any("already on train" in r for r in out["refusals"]), "refused: a fix already on the target", out or err)
# a fix shipped ahead by cherry-pick is on the target under another commit id: neither shipped again nor left behind
s6 = land("I20100", "app/c.txt"); git("push", "-q", "origin", "epic")
git("fetch", "-q", "origin"); git("checkout", "-q", "-b", "ship", "origin/train"); git("cherry-pick", "-m", "1", s4)
git("push", "-q", "origin", "ship:train"); git("checkout", "-q", "epic")
rc, out, err = run(dict(req, selected=["I20100"]))
say(rc == 0 and out["ok"] and "I20104" not in [b["item"] for b in out["leftBehind"]], "a fix shipped ahead earlier no longer holds back one after it", out or err)
rc, out, err = run(dict(req, selected=["I20104"]))
say(rc == 0 and not out["ok"] and any("already shipped ahead" in r for r in out["refusals"]), "refused: a fix already shipped ahead", out or err)
git("fetch", "-q", "origin"); git("merge", "-q", "--no-ff", "-X", "ours", "origin/train", "-m", "refresh from train"); git("push", "-q", "origin", "epic")
rc, out, err = run(dict(req, selected=["I20104"]))
rc2, out2, err2 = run(dict(req, selected=["I20100"]))
say(rc == 0 and any("already shipped ahead" in r for r in out["refusals"]) and rc2 == 0 and out2["ok"],
    "after the branch is refreshed from the target, a fix shipped ahead is still known as shipped", [out or err, out2 or err2])
git("checkout", "-q", "-b", "s-I20131", "epic"); write("app/g.txt", "g\n"); git("add", "-A"); git("commit", "-qm", "g")
git("checkout", "-q", "epic"); git("merge", "-q", "--no-ff", "s-I20131", "-m", "land: I20131 a note into epic"); git("push", "-q", "origin", "epic")
rc, out, err = run(dict(req, selected=["I20131"], mergeFormat="land: <itemNumber> <summary>"))
rc2, out2, err2 = run(dict(req, selected=["I20131"]))
say(rc == 0 and out["ok"] and out["ships"][0]["item"] == "I20131" and rc2 == 0 and not out2["ok"],
    "the landing subject is read in the repository's configured merge format", [out or err, out2 or err2])
# a commit made on the branch directly is left behind, and a rename is seen from both names
write("app/e.txt", "direct\n"); git("add", "-A"); git("commit", "-qm", "repair straight on the epic branch")
git("checkout", "-q", "-b", "s-I20112", "epic"); git("mv", "app/e.txt", "app/f.txt"); git("commit", "-qm", "rename")
git("checkout", "-q", "epic"); git("merge", "-q", "--no-ff", "s-I20112", "-m", "merge: I20112 rename into epic"); git("push", "-q", "origin", "epic")
rc, out, err = run(dict(req, selected=["I20112"]))
say(rc == 0 and not out["ok"] and any("app/e.txt" in r and "commit " in r for r in out["refusals"]),
    "refused: a rename of a file a direct commit left behind changed", out or err)
rc, out, err = run(dict(req, branch="nowhere", selected=["I20101"]))
say(rc == 2 and err.startswith("selected-fixes: "), "refuses: an unknown branch", err)
rc, out, err = run(dict(req, selected=["20101"]))
say(rc == 2 and "item numbers" in err, "refuses: a bad item number", err)
PY
)"; RC=$?
echo "$OUT"
[ "$RC" -eq 0 ] || { echo "selected-fixes: the test driver itself failed (exit $RC)"; exit 1; }
FAILS=$(printf '%s\n' "$OUT" | grep -c '^FAIL')
[ "$FAILS" -eq 0 ] || { echo "selected-fixes: $FAILS failed"; exit 1; }
