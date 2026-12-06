#!/bin/bash
# Tests for skills/build-item/scripts/held-epics.py: which held epic releases the backstop reads,
# and which may resume their merge. No git, no network.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HELPER="$ROOT/skills/build-item/scripts/held-epics.py"
OUT="$(python3 - "$HELPER" <<'PY'
import json, subprocess, sys
helper = sys.argv[1]

def run(req):
    p = subprocess.run([sys.executable, helper, "decide"], input=json.dumps(req), capture_output=True, text=True)
    return p.returncode, (json.loads(p.stdout) if p.returncode == 0 else None), p.stderr

def say(good, label, extra=""):
    print(("ok   " if good else "FAIL ") + label + ("" if good else " -> " + str(extra)))

T = "train/release"
held = {"name": "release-held"}
prs = [
    {"number": 11, "headRefName": "jane/26-03-14/epic-I20100-checkout-flow", "baseRefName": T, "isDraft": False, "labels": [held]},
    {"number": 12, "headRefName": "jane/26-03-14/epic-I20110-billing", "baseRefName": T, "isDraft": True, "labels": [held]},
    {"number": 13, "headRefName": "jane/26-03-14/epic-I20111-reports", "baseRefName": T, "isDraft": False, "labels": []},
    {"number": 14, "headRefName": "jane/26-03-14/epic-I20112-search", "baseRefName": "main", "isDraft": False, "labels": ["release-held"]},
    {"number": 15, "headRefName": "jane/26-03-14/I20130-old-shape", "baseRefName": T, "isDraft": False, "labels": ["release-held"]},
    {"number": 16, "headRefName": "jane/26-03-14/fix-typo", "baseRefName": T, "isDraft": False, "labels": [held]},
    {"number": 17, "headRefName": "jane/26-03-14/other-typo", "baseRefName": T, "isDraft": True, "labels": [held]},
]
rc, out, err = run({"target": T, "pullRequests": prs})
by = {r["pullRequest"]: r for r in (out or {}).get("epics", [])}
say(rc == 0 and out["readHolds"] == ["I20100", "I20130"], "only ready, labelled pull requests into the target are read", out or err)
say(by.get(12, {}).get("action") == "not-reviewed", "a draft is still its release run's: not reviewed", by.get(12))
say(by.get(17, {}).get("action") == "not-reviewed", "a draft whose branch names no epic is not reviewed either, never one to resume", by.get(17))
say(13 not in by and 14 not in by, "an unlabelled one, or one into another base, is not looked at", by)
say(by.get(15, {}).get("epic") == "I20130", "a head without the epic- marker still names its epic", by.get(15))
say(by.get(16, {}).get("action") == "wait" and by[16]["epic"] is None, "a head naming no epic waits for a person", by.get(16))

holds = {"I20100": {"held": False, "holds": [], "reason": "every release hold is met"},
         "I20130": {"held": True, "holds": [], "reason": "held: I20130: until check catalog passes (it exited 1, so it holds)"}}
rc, out, err = run({"target": T, "pullRequests": prs, "holds": holds})
by = {r["pullRequest"]: r for r in (out or {}).get("epics", [])}
say(rc == 0 and out["readHolds"] == [], "with every answer given nothing is left to read", out or err)
say(by.get(11, {}).get("action") == "resume" and by[11]["claim"] == {"kind": "epic-release", "key": "I20100"},
    "holds lifted and reviewed: resume, under one epic-release claim", by.get(11))
say(by.get(15, {}).get("action") == "wait" and "catalog" in by[15]["reason"] and "claim" not in by[15],
    "a hold still standing waits, with its readings, and claims nothing", by.get(15))
rc, out, err = run({"target": T, "pullRequests": prs[:1], "holds": {"I20100": {"error": "release-holds: does not parse"}}})
say(rc == 0 and out["epics"][0]["action"] == "wait", "unreadable holds hold", out or err)
for name, req, want in [
    ("an empty target", {"target": " ", "pullRequests": []}, "target"),
    ("pull requests not a list", {"target": T, "pullRequests": {}}, "pullRequests"),
    ("an answer that is neither held nor not", {"target": T, "pullRequests": prs[:1], "holds": {"I20100": {}}}, "held true or false"),
]:
    rc, out, err = run(req)
    say(rc == 2 and err.startswith("held-epics: ") and want in err, "refuses: " + name, err)
rc, out, err = run({"pullRequests": prs})
say(rc == 0 and out["readHolds"] == ["I20100", "I20112", "I20130"], "with no target, a held one into any base is read", out or err)

# the comment that records a hold, and the backstop reading it back with no tracker
import importlib.util; sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("held_epics", helper); mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod)
req = {"items": [{"number": "I20100", "description": {"html": "<p>Plan</p><p>Release hold: until check catalog passes</p><p>Start hold: not before 2026-01-01</p>"}},
                 {"number": "I20101", "description": "<p>Release hold: after I20102 is live</p>"},
                 {"number": "I20102", "description": "<p>No hold here.</p>"}],
       "readings": ["I20100: until check catalog passes (it exited 1, so it holds)"]}
p = subprocess.run([sys.executable, helper, "comment"], input=json.dumps(req), capture_output=True, text=True)
body = p.stdout
say(p.returncode == 0 and body.startswith("<!-- release-held -->\n") and "Start hold" not in body and "Readings now:" in body,
    "the comment records every release hold over the items, and the readings", body + p.stderr)
got = mod.recorded_items(body)
say(got == [{"number": "I20100", "description": "Release hold: until check catalog passes"},
            {"number": "I20101", "description": "Release hold: after I20102 is live"}],
    "read back: the hold lines per item, never the readings", got)
say(mod.recorded_items("Some other comment\n- I20100: Release hold: not before 2099-01-01") is None, "a comment without the mark records nothing")
p = subprocess.run([sys.executable, helper, "comment"], input=json.dumps(dict(req, epic="I20100")), capture_output=True, text=True)
say(p.returncode == 0 and mod.recorded_epic(p.stdout) == "I20100" and mod.recorded_items(p.stdout) == got and mod.recorded_epic(body) is None,
    "the epic recorded on its own line reads back, and changes no recorded hold", p.stdout + p.stderr)
p = subprocess.run([sys.executable, helper, "comment"], input=json.dumps({"items": [req["items"][2]]}), capture_output=True, text=True)
say(p.returncode == 2 and "nothing to record" in p.stderr, "refuses: a comment with no hold to record", p.stderr)
p = subprocess.run([sys.executable, helper, "decide"], input="{", capture_output=True, text=True)
say(p.returncode == 2 and p.stderr.startswith("held-epics: "), "refuses: not JSON", p.stderr)
PY
)"; RC=$?
echo "$OUT"
[ "$RC" -eq 0 ] || { echo "held-epics: the test driver itself failed (exit $RC)"; exit 1; }
FAILS=$(printf '%s\n' "$OUT" | grep -c '^FAIL')
[ "$FAILS" -eq 0 ] || { echo "held-epics: $FAILS failed"; exit 1; }
