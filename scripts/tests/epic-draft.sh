#!/bin/bash
# Tests for skills/build-item/scripts/epic-draft.py: the epic's early draft pull request opens once,
# at the first landing, is brought up to date at each later one, and is taken over by the release,
# never duplicated. No git, no network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HELPER="$ROOT/skills/build-item/scripts/epic-draft.py"
OUT="$(python3 - "$HELPER" <<'PY'
import json, subprocess, sys
helper = sys.argv[1]

def run(req):
    p = subprocess.run([sys.executable, helper, "decide"], input=json.dumps(req), capture_output=True, text=True)
    return p.returncode, (json.loads(p.stdout) if p.returncode == 0 else None), p.stderr

def say(good, label, extra=""):
    print(("ok   " if good else "FAIL ") + label + ("" if good else " -> " + str(extra)))

HOLD = {"openPullRequestsAsDraft": True, "readyForReviewReleasesCi": True, "ciHeldUntilReviewSettled": True}
MARK = "<!-- epic-release-draft -->"
CFG = {"epicIntegrationBranches": {"earlyDraftPullRequest": True}, "review": HOLD}
B, T = "jane/26-03-14/epic-I20100-checkout-flow", "train/release"
one = [{"number": "I20101", "title": "Cart totals", "sha": "a" * 40}]
two = one + [{"number": "I20102", "title": "Pay by card", "sha": "b" * 40}]
base = {"config": CFG, "epic": {"number": "I20100", "title": "Checkout flow"}, "branch": B, "target": T,
        "pullRequests": [], "landed": one, "remaining": 2}

rc, out, err = run(dict(base, config={"epicIntegrationBranches": {}, "review": HOLD}))
say(rc == 0 and out["action"] == "off", "the option off: nothing to do", out or err)
rc, out, err = run(dict(base, config={"epicIntegrationBranches": {"earlyDraftPullRequest": True}, "review": dict(HOLD, ciHeldUntilReviewSettled=False)}))
say(rc == 0 and out["action"] == "needs-draft-hold" and "starts no CI" in out["reason"], "no draft hold: never opened, so it cannot start CI early", out or err)
rc, out, err = run(base)
say(rc == 0 and out["action"] == "open" and out["title"] == "I20100 Checkout flow (epic release, in progress)"
    and out["body"].startswith("<!-- epic-release-draft -->\n") and "- I20101 Cart totals (aaaaaaaaaaaa)" in out["body"]
    and "Stories still to land: 2" in out["body"], "the first landing opens the draft, listing what landed", out or err)
rc, out, err = run(dict(base, landed=two, remaining=1, prep=["Release class so far: full (a migration)"],
                        pullRequests=[{"number": 7, "isDraft": True, "baseRefName": T, "body": MARK + "\nolder"}]))
say(rc == 0 and out["action"] == "update" and out["pullRequest"] == 7 and "I20102 Pay by card" in out["body"]
    and "- Release class so far: full (a migration)" in out["body"] and "retarget" not in out, "a later landing updates the same draft, never a second", out or err)
rc, out, err = run(dict(base, pullRequests=[{"number": 7, "isDraft": True, "baseRefName": T, "body": "the release's own body"}]))
say(rc == 0 and out["action"] == "leave" and "body" not in out, "a draft that is not the early draft (no marker) is never overwritten", out or err)
rc, out, err = run(dict(base, pullRequests=[{"number": 3, "isDraft": True, "baseRefName": "main", "body": MARK}]))
say(rc == 0 and out["action"] == "update" and out["pullRequest"] == 3 and out["retarget"] == T,
    "the early draft into an older target is moved to the new one, never a second opened", out or err)
rc, out, err = run(dict(base, targetExists=False, pullRequests=[{"number": 3, "isDraft": True, "baseRefName": "main", "body": MARK}]))
say(rc == 0 and out["action"] == "wait" and "body" not in out, "a moved target not on the remote yet: the draft keeps its base this time", out or err)
rc, out, err = run(dict(base, targetExists=False))
say(rc == 0 and out["action"] == "wait" and T in out["reason"], "a release target not on the remote yet: nothing opened this time", out or err)
rc, out, err = run(dict(base, pullRequests=[{"number": 7, "isDraft": False, "baseRefName": T}]))
say(rc == 0 and out["action"] == "leave" and "body" not in out, "once marked ready the release owns it: left alone", out or err)
rc, out, err = run(dict(base, pullRequests=[{"number": 7, "isDraft": True, "baseRefName": T}, {"number": 8, "isDraft": True, "baseRefName": T}]))
say(rc == 2 and "#7, #8" in err and "closes all but one" in err, "refuses: two open pull requests from one branch, for a person", err)
for name, req, want in [
    ("no landed story", dict(base, landed=[]), "landed"),
    ("a bad epic number", dict(base, epic={"number": "20100", "title": "x"}), "epic needs"),
    ("remaining not a number", dict(base, remaining="2"), "remaining"),
]:
    rc, out, err = run(req)
    say(rc == 2 and err.startswith("epic-draft: ") and want in err, "refuses: " + name, err)
PY
)"; RC=$?
echo "$OUT"
[ "$RC" -eq 0 ] || { echo "epic-draft: the test driver itself failed (exit $RC)"; exit 1; }
FAILS=$(printf '%s\n' "$OUT" | grep -c '^FAIL')
[ "$FAILS" -eq 0 ] || { echo "epic-draft: $FAILS failed"; exit 1; }
