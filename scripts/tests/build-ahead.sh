#!/bin/bash
# Tests for skills/build-item/scripts/build-ahead.py — building a story ahead on a sibling's branch:
# `pick` chooses a story only when its one unsatisfied blocker is a sibling under the same release
# unit that another agent holds with its branch pushed, never one built ahead itself, never across
# release units, never a story with two open blockers, and names why nothing was picked; `mark`
# refuses a blocker branch that holds nothing beyond the base (a branch just pushed at the
# integration tip, whose recorded commit would read as landed at once) and otherwise records the
# branch it was cut from and the base tip it saw, which the claim record then carries; `status` says
# WAITING until the blocker's code is on the integration branch and LANDED after, so the story lands
# once, after its blocker, and never LANDED for a commit the base already held when it was marked;
# `wait` returns at once with no time left; bad input exits 2 with one line and no traceback. Real
# git repositories in a temporary folder; no network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HELPER="$ROOT/skills/build-item/scripts/build-ahead.py"
RECORD="$ROOT/skills/build-item/scripts/claim_record.py"
FAIL=0; bad() { echo "  FAIL $1"; FAIL=1; }
export PYTHONDONTWRITEBYTECODE=1
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

OUT="$(python3 - "$HELPER" "$RECORD" "$TMP" <<'PY'
import hashlib, json, os, subprocess, sys
helper, record, tmp = sys.argv[1], sys.argv[2], sys.argv[3]
digest = lambda s: hashlib.sha256(s.encode()).hexdigest()
ME, OTHER = digest("me-secret"), digest("other-secret")
NOW = "2026-01-15T15:14:00Z"

def check(name, ok, detail=""):
    print(("  ok   " if ok else "  FAIL ") + name + ("" if ok else "  -- %r" % (detail,)))

def run(args, text=None, cwd=None):
    return subprocess.run([sys.executable, helper] + args, input=text, capture_output=True, text=True, cwd=cwd)

def pick(candidates, rows, heads, me=ME):
    p = run(["pick"], json.dumps({"candidates": candidates, "rows": rows, "heads": heads, "me": me, "now": NOW,
                                  "tz": "America/Chicago"}))
    assert p.returncode == 0, p.stderr
    return json.loads(p.stdout)

def row(key, holder=OTHER, branch=None, ahead=None):
    payload = {"branch": branch}
    if ahead:
        payload["buildAhead"] = ahead
    return {"kind": "story", "key": key, "holderDigest": holder, "machine": "mac-one", "sessionName": "beta",
            "takenAt": "2026-01-15T14:00:00Z", "expiresAt": "2026-01-15T19:00:00Z", "releasedAt": None,
            "state": "live", "payload": payload}

blocked = lambda item, unit, *blockers: {"item": item, "releaseUnit": unit, "blockers": list(blockers)}
b = lambda item, unit="I20100", satisfied=False: {"item": item, "releaseUnit": unit, "satisfied": satisfied}
BR = "jane/26-01-15/I20101-first"

got = pick([blocked("I20102", "I20100", b("I20101"), b("I20110", satisfied=True))], [row("I20101", branch=BR)], [BR])
check("(1) a story whose one open blocker is a sibling another agent builds, branch pushed, is picked",
      got["pick"] and got["pick"]["item"] == "I20102" and got["pick"]["blocker"] == "I20101"
      and got["pick"]["branch"] == BR and "beta on mac-one" in got["pick"]["by"], got)
got = pick([blocked("I20102", "I20100", b("I20101", unit="I20111"))], [row("I20101", branch=BR)], [BR])
check("(2) never across release units", got["pick"] is None and "another release unit" in got["message"], got)
got = pick([blocked("I20102", "I20100", b("I20101"))], [row("I20101", branch=BR)], [])
check("(3) never on a branch not pushed yet", got["pick"] is None and "not pushed" in got["message"], got)
got = pick([blocked("I20102", "I20100", b("I20101"))], [row("I20101", branch=BR, ahead={"on": "I20112"})], [BR])
check("(4) one level deep: never on a story that is itself built ahead",
      got["pick"] is None and "one level" in got["message"], got)
got = pick([blocked("I20102", "I20100", b("I20101"), b("I20103"))],
           [row("I20101", branch=BR), row("I20103", branch="x")], [BR, "x"])
check("(5) a story with two open blockers is not picked", got["pick"] is None and "2 blockers" in got["message"], got)
got = pick([blocked("I20102", "I20100", b("I20101"))], [row("I20101", holder=ME, branch=BR)], [BR])
check("(6) a blocker nobody else is building (this session's own claim) is not built on",
      got["pick"] is None and "no other agent" in got["message"], got)
got = pick([blocked("I20102", "I20100", b("I20101")), blocked("I20104", "I20100", b("I20101"))],
           [row("I20101", branch=BR), row("I20102")], [BR])
check("(7) a candidate another agent already holds is passed over for the next",
      got["pick"] and got["pick"]["item"] == "I20104", got)
expired = dict(row("I20101", branch=BR), expiresAt="2026-01-15T15:00:00Z")
got = pick([blocked("I20102", "I20100", b("I20101"))], [expired], [BR])
check("(8) a blocker whose claim lapsed is not built on", got["pick"] is None, got)

def git(cwd, *args):
    p = subprocess.run(["git", "-C", cwd] + list(args), capture_output=True, text=True)
    assert p.returncode == 0, (args, p.stderr)
    return p.stdout.strip()

origin, work, sib = os.path.join(tmp, "origin.git"), os.path.join(tmp, "wt 2"), os.path.join(tmp, "wt1")
subprocess.run(["git", "init", "-q", "--bare", origin], check=True)
for path in (work, sib):
    subprocess.run(["git", "clone", "-q", origin, path], check=True, capture_output=True)
    git(path, "config", "user.email", "t@example.com"); git(path, "config", "user.name", "T")
open(os.path.join(sib, "a"), "w").write("1\n"); git(sib, "add", "a"); git(sib, "commit", "-qm", "base")
git(sib, "push", "-q", "origin", "HEAD:refs/heads/epic")
JUST_CUT = "jane/26-01-15/I20103-just-cut"  # a new blocker branch is pushed at the integration tip
git(sib, "push", "-q", "origin", "HEAD:refs/heads/" + JUST_CUT)
git(sib, "checkout", "-qb", BR); open(os.path.join(sib, "b"), "w").write("2\n"); git(sib, "add", "b")
git(sib, "commit", "-qm", "blocker work"); git(sib, "push", "-q", "origin", BR)
git(work, "fetch", "-q", "origin")
EPIC_TIP = git(work, "rev-parse", "origin/epic")
cfg = lambda branch, key: subprocess.run(["git", "-C", work, "config", "--get", "branch.%s.devstrideBuildAhead%s" % (
    branch, key)], capture_output=True, text=True).stdout.strip()
EARLY = "jane/26-01-15/I20104-early"
git(work, "checkout", "-q", "--no-track", "-b", EARLY, "origin/" + JUST_CUT)
p = run(["mark", "--branch", EARLY, "--on", "I20103", "--from", JUST_CUT, "--base", "epic"], cwd=work)
check("(9a) a blocker branch holding nothing beyond the base is refused, and nothing is recorded",
      p.returncode == 2 and "nothing to build on yet" in p.stderr and "Traceback" not in p.stderr
      and p.stderr.count("\n") == 1 and cfg(EARLY, "On") == "", (p.returncode, p.stdout, p.stderr))
for key, value in (("On", "I20103"), ("From", JUST_CUT), ("At", EPIC_TIP), ("Base", EPIC_TIP)):
    git(work, "config", "branch.%s.devstrideBuildAhead%s" % (EARLY, key), value)
p = run(["status", "--branch", EARLY, "--base", "epic"], cwd=work)
check("(9b) a recorded commit the base already held when marked is never LANDED",
      p.stdout.strip() == "BUILD-AHEAD: WAITING I20103 %s" % JUST_CUT, (p.stdout, p.stderr))
MINE = "jane/26-01-15/I20102-second"
git(work, "checkout", "-q", "--no-track", "-b", MINE, "origin/" + BR)
p = run(["mark", "--branch", MINE, "--on", "I20101", "--from", BR, "--base", "epic"], cwd=work)
check("(9) mark records the blocker, the commit the story was cut from and the base tip it saw",
      p.returncode == 0 and p.stdout.startswith("BUILD-AHEAD: MARKED I20101 ") and
      cfg(MINE, "On") == "I20101" and cfg(MINE, "Base") == EPIC_TIP, (p.stdout, p.stderr))
env = dict(os.environ, CLAUDE_CODE_SESSION_ID="s-1", DEVSTRIDE_MACHINE_NAME="mac-one")
rec = subprocess.run([sys.executable, record, "--dir", work], capture_output=True, text=True, env=env)
payload = json.loads(rec.stdout)["payload"] if rec.returncode == 0 else {}
check("(10) the claim record carries buildAhead, so other agents never build on it",
      payload.get("buildAhead") == {"on": "I20101", "from": BR} and payload.get("branch") == MINE, (rec.stdout, rec.stderr))
p = run(["status", "--branch", MINE, "--base", "epic"], cwd=work)
check("(11) before the blocker lands, landing waits and names it",
      p.stdout.strip() == "BUILD-AHEAD: WAITING I20101 %s" % BR, (p.stdout, p.stderr))
p = run(["wait", "--branch", MINE, "--base", "epic", "--minutes", "0", "--every", "5"], cwd=work)
check("(12) wait with no time left answers at once", p.returncode == 0 and "WAITING I20101" in p.stdout, (p.stdout, p.stderr))
git(sib, "checkout", "-q", "--detach", "origin/epic"); git(sib, "merge", "-q", "--no-ff", BR, "-m", "merge: I20101")
git(sib, "push", "-q", "origin", "HEAD:refs/heads/epic")
p = run(["wait", "--branch", MINE, "--base", "epic", "--minutes", "1", "--every", "5"], cwd=work)
check("(13) once the blocker has landed, the story may land", p.stdout.startswith("BUILD-AHEAD: LANDED I20101 "),
      (p.stdout, p.stderr))
p = run(["status", "--branch", EARLY, "--base", "epic"], cwd=work)
check("(13b) the base moving on never turns a commit it already held into LANDED",
      p.stdout.strip() == "BUILD-AHEAD: WAITING I20103 %s" % JUST_CUT, (p.stdout, p.stderr))
git(work, "checkout", "-qb", "plain", "origin/epic")
p = run(["status", "--branch", "plain", "--base", "epic"], cwd=work)
check("(14) a story not built ahead answers NONE", p.stdout.strip() == "BUILD-AHEAD: NONE", (p.stdout, p.stderr))
for args, text in ((["pick"], "not json"), (["pick"], "[1]"), (["pick"], '{"candidates": [], "rows": [], "heads": [], "me": "x"}'),
                   (["mark", "--branch"], None), (["mark", "--branch", "x", "--on", "y", "--from", "z"], None),
                   (["wait", "--branch", "x", "--base", "y", "--minutes", "999"], None),
                   (["nonsense"], None)):
    p = run(args, text or "", cwd=work)
    check("(15) bad input %s exits 2 with one line and no traceback" % args[0],
          p.returncode == 2 and "Traceback" not in p.stderr and p.stderr.count("\n") == 1, (p.returncode, p.stderr))
PY
)"
printf '%s\n' "$OUT"
printf '%s\n' "$OUT" | grep -q "^  FAIL" && FAIL=1
[ "$(printf '%s\n' "$OUT" | grep -c '^  ok')" -ge 24 ] || bad "fewer than 24 checks passed"
exit "$FAIL"
