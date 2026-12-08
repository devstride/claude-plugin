#!/bin/bash
# Tests for skills/review/scripts/review-bar.py: one bar for every engine and round (triage), the
# review budget (budget) and the one list. No git, no network, no clock.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; SC="$ROOT/skills/review/scripts/review-bar.py"
python3 - "$SC" <<'PY'
import json, subprocess, sys
sc = sys.argv[1]
fails = []

def run(cmd, req):
    p = subprocess.run([sys.executable, sc, cmd], input=json.dumps(req) if not isinstance(req, str) else req,
                       capture_output=True, text=True)
    return p.returncode, (json.loads(p.stdout) if p.returncode == 0 else None), p.stderr.strip()

def check(label, good, extra=""):
    print(("  ok   " if good else "  FAIL ") + label + ("" if good else " -> " + extra))
    if not good:
        fails.append(label)

def f(fid, engine, sev="P3", likely=False, material=False, verdict="confirmed", disp="dismissed", **kw):
    d = {"id": fid, "engine": engine, "summary": "finding " + fid, "verdict": verdict, "severity": sev,
         "likely": likely, "material": material, "disposition": disp, "reason": "why " + fid}
    d.update(kw)
    return d

ENG = [{"engine": "claude", "result": "findings"}, {"engine": "codex", "result": "findings"},
       {"engine": "copilot", "result": "no-findings"}]

# The same finding gets the same bar whichever engine raised it, in any round.
for engine in ("claude", "codex"):
    rc, out, err = run("triage", {"fixFloor": "likely-important", "engines": ENG, "findings": [
        f("R1", engine, disp="dismissed"), f("R2", "codex" if engine == "claude" else "claude", sev="P1", disp="fixed", fixedIn="abc1234567890")]})
    check("a below-bar finding from %s never holds or opens a round" % engine,
          rc == 0 and out["neverHold"] == ["R1"] and out["holds"] == [] and out["opensCycle"] == ["R2"], str((rc, out, err)))

rc, out, err = run("triage", {"fixFloor": "likely-important", "engines": ENG, "findings": [
    f("R1", "codex", sev="P2", likely=True, material=True, disp="open"),
    f("R2", "claude", sev="P2", likely=True, material=False, disp="dismissed"),
    f("R3", "codex", sev="P3", security=True, disp="dismissed"),
    f("R4", "claude", verdict="refuted", disp="refuted")]})
check("a serious P2 holds and may open a cycle; an unlikely security P3 under likely-important is below the bar",
      rc == 0 and out["holds"] == ["R1"] and out["opensCycle"] == ["R1"] and out["findings"][2]["bar"] == "below"
      and "R3" in out["neverHold"], str((rc, out, err)))
check("refuted findings are listed apart and never hold",
      rc == 0 and "R4" not in out["holds"] and len(out["list"]["refuted"]) == 1, str(out))
check("per-engine counts", rc == 0 and out["byEngine"]["codex"]["blocker"] == 1 and out["byEngine"]["codex"]["floor"] == 0
      and out["byEngine"]["codex"]["below"] == 1 and out["byEngine"]["copilot"]["raised"] == 0, str(out and out["byEngine"]))
rc, out, err = run("triage", {"fixFloor": "likely-important", "final": True, "findings": [
    f("R1", "codex", sev="P3", security=True, disp="captured", item="I9")]})
check("likely-important: an unlikely security P3 worth fixing is captured, never held",
      rc == 0 and out["findings"][0]["bar"] == "below" and out["holds"] == [] and "-> I9" in out["list"]["followUps"][0],
      str((rc, out, err)))

# Two engines reporting the same defect: one id, every source kept, each engine counted.
rc, out, err = run("triage", {"fixFloor": "likely-important", "engines": ENG[:2], "findings": [
    f("R1", ["claude", "codex"], sev="P1", disp="fixed", fixedIn="abc1234567890")]})
check("a finding both engines raised settles once and counts under each engine",
      rc == 0 and out["byEngine"]["claude"]["raised"] == 1 and out["byEngine"]["codex"]["raised"] == 1
      and out["byEngine"]["claude"]["blocker"] == 1 and out["byEngine"]["codex"]["blocker"] == 1
      and out["opensCycle"] == ["R1"] and "R1 (claude, codex)" in out["list"]["fixed"][0], str((rc, out, err)))

rc, out, err = run("triage", {"fixFloor": "p1-security", "findings": [f("R1", "codex", sev="P3", security=True, disp="fixed")]})
check("p1-security: a security finding is at the floor", rc == 0 and out["findings"][0]["bar"] == "floor", str(out))
rc, out, err = run("triage", {"fixFloor": "all-confirmed", "findings": [f("R1", "codex", verdict="plausible", disp="fixed")]})
check("all-confirmed: every real finding is at the floor", rc == 0 and out["findings"][0]["bar"] == "floor", str(out))
rc, out, err = run("triage", {"fixFloor": "all-confirmed", "findings": [f("R1", "codex", sev="P1", inScope=False, disp="captured", item="I1")]})
check("out of scope never opens a round, even a P1", rc == 0 and out["opensCycle"] == [] and out["neverHold"] == ["R1"], str(out))

rc, out, err = run("triage", {"fixFloor": "likely-important", "findings": [
    f("R1", "claude", sev="P1", disp="fixed", fixedIn="0123456789abcdef"),
    f("R2", "codex", disp="dismissed"),
    f("R3", "codex", disp="captured", item="I42"),
    f("R4", "claude", verdict="refuted", disp="refuted")]})
check("the one list groups fixed, dismissed, follow-ups and not real",
      rc == 0 and [len(out["list"][k]) for k in ("fixed", "dismissed", "followUps", "refuted")] == [1, 1, 1, 1]
      and "(fixed in 0123456789ab)" in out["list"]["fixed"][0] and "-> I42" in out["list"]["followUps"][0]
      and out["text"].startswith("Fixed:") and "<ul>" in out["html"], str(out))
rc, out, err = run("triage", {"fixFloor": "likely-important", "findings": [f("R1", "claude", summary="<b>x</b>")]})
check("the html list escapes finding text", rc == 0 and "&lt;b&gt;" in out["html"] and "<b>" not in out["html"], str(out))
rc, out, err = run("triage", {"fixFloor": "likely-important", "findings": []})
check("no findings reads plainly", rc == 0 and out["text"] == "No findings.", str(out))

rc, out, err = run("triage", {"fixFloor": "likely-important", "findings": [f("R1", "codex", sev="P2", likely=True, security=True, disp="open")]})
check("a likely security finding is a blocker (security is material): it may open a cycle",
      rc == 0 and out["findings"][0]["bar"] == "blocker" and out["opensCycle"] == ["R1"], str(out))
rc, out, err = run("triage", {"fixFloor": "likely-important", "final": True, "findings": [
    f("R1", "codex", sev="P1", disp="accepted", item="I77", reason="owner: ship, fix next week")]})
check("a blocker the owner accepted after a budget stop settles, listed as accepted by the owner",
      rc == 0 and out["holds"] == [] and "accepted by the owner" in out["list"]["followUps"][0], str((rc, out, err)))

refusals = [
    ("an accepted blocker with no tracked item", {"fixFloor": "likely-important",
     "findings": [f("R1", "codex", sev="P1", disp="accepted", reason="ok")]}, "without the tracked item"),
    ("an accepted finding below the bar", {"fixFloor": "likely-important",
     "findings": [f("R1", "codex", disp="accepted", item="I7")]}, "not a blocker"),
    ("an accepted floor finding (a stop never names one)", {"fixFloor": "all-confirmed",
     "findings": [f("R1", "codex", disp="accepted", item="I7")]}, "not a blocker"),
    ("an engine's findings that never reached the triage", {"fixFloor": "likely-important", "engines": ENG,
     "findings": [f("R1", "claude")]}, "codex returned findings"),
    ("a finding from an engine that did not run", {"fixFloor": "likely-important", "engines": ENG[:1],
     "findings": [f("R1", "claude"), f("R2", "gemini")]}, "did not run"),
    ("a shared finding naming an engine that did not run", {"fixFloor": "likely-important", "engines": ENG[:1],
     "findings": [f("R1", ["claude", "gemini"])]}, "gemini, which this review did not run"),
    ("an empty engine list", {"fixFloor": "likely-important", "findings": [f("R1", [])]}, "names no engine"),
    ("an engine named twice on one finding", {"fixFloor": "likely-important",
     "findings": [f("R1", ["codex", "codex"])]}, "engine twice"),
    ("a serious finding dismissed (a silent waiver)", {"fixFloor": "likely-important",
     "findings": [f("R1", "codex", sev="P1", disp="dismissed")]}, "at the bar"),
    ("a floor finding captured instead of fixed", {"fixFloor": "all-confirmed",
     "findings": [f("R1", "codex", disp="captured", item="I42")]}, "at the bar"),
    ("a finding filed as deferred work, which no longer exists", {"fixFloor": "likely-important",
     "findings": [f("R1", "codex", inScope=False, disp="deferred", item="I42")]}, "disposition must be one of"),
    ("an open finding at the end", {"fixFloor": "likely-important", "final": True,
     "findings": [f("R1", "codex", disp="open")]}, "still open"),
    ("a refuted disposition on a confirmed finding", {"fixFloor": "likely-important",
     "findings": [f("R1", "codex", disp="refuted")]}, "refuted"),
    ("a missing disposition", {"fixFloor": "likely-important", "findings": [f("R1", "codex", disp=None)]}, "disposition"),
    ("an unknown floor", {"fixFloor": "everything", "findings": []}, "fixFloor"),
    ("a repeated id", {"fixFloor": "likely-important", "findings": [f("R1", "a"), f("R1", "b")]}, "twice"),
    ("not JSON", "nope", "not JSON"),
]
for label, req, needle in refusals:
    rc, out, err = run("triage", req)
    check("refuses %s" % label, rc == 2 and needle in err and err.startswith("review-bar: "), "rc=%s %s" % (rc, err))

# The fast path launches no engine: the risk check's findings arrive imported, and settle with an
# empty engines list; an imported finding never stands in for an engine of this cycle.
rc, out, err = run("triage", {"fixFloor": "likely-important", "engines": [], "final": True, "findings": [
    f("R1", "codex", sev="P1", disp="fixed", fixedIn="abc1234567890", imported=True),
    f("R2", "claude", disp="dismissed", imported=True)]})
check("a fast review with no engines settles the imported risk-check findings",
      rc == 0 and out["opensCycle"] == ["R1"] and out["neverHold"] == ["R2"], str((rc, out, err)))
rc, out, err = run("triage", {"fixFloor": "likely-important", "engines": [{"engine": "codex", "result": "findings"}],
                              "findings": [f("R1", "codex", disp="dismissed", imported=True)]})
check("an imported finding does not count as this cycle's engine's own",
      rc == 2 and "never reached the triage" in err, "rc=%s %s" % (rc, err))
rc, out, err = run("triage", {"fixFloor": "likely-important", "engines": [], "findings": [f("R1", "codex", disp="dismissed")]})
check("a finding that is not imported still needs its engine to have run", rc == 2 and "did not run" in err, "rc=%s %s" % (rc, err))

T0, T1 = "2026-12-06T10:00:00Z", "2026-12-06T10:45:00-00:00"
OPEN = [{"id": "R7", "summary": "sign-in skips the tenant check", "evidence": "repro on head abc"}]
for label, req, verdict in [
    ("no budget is off", {"budget": None, "cycle": 9, "startedAt": T0, "now": T1, "open": OPEN}, "off"),
    ("a budget with no whole numbers is off", {"budget": {"cycles": 0, "minutes": "x"}, "cycle": 9, "open": OPEN}, "off"),
    ("cycles left: continue", {"budget": {"cycles": 3}, "cycle": 2, "startedAt": T0, "now": T1, "open": OPEN}, "continue"),
    ("cycles spent, nothing serious open: continue", {"budget": {"cycles": 2}, "cycle": 2, "open": []}, "continue"),
    ("cycles spent with a blocker open: stop", {"budget": {"cycles": 2}, "cycle": 2, "open": OPEN}, "stop"),
    ("minutes spent with a blocker open: stop", {"budget": {"minutes": 30}, "cycle": 1, "startedAt": T0, "now": T1, "open": OPEN}, "stop"),
    ("minutes left: continue", {"budget": {"minutes": 60}, "cycle": 1, "startedAt": T0, "now": T1, "open": OPEN}, "continue"),
]:
    rc, out, err = run("budget", req)
    check("budget: " + label, rc == 0 and out["verdict"] == verdict, str((rc, out, err)))
rc, out, err = run("budget", {"budget": {"cycles": 2, "minutes": 30}, "cycle": 2, "startedAt": T0, "now": T1, "open": OPEN})
check("a stop names the blocker and its evidence, holds the release and never calls it resolved",
      rc == 0 and "R7: sign-in skips the tenant check" in out["message"] and "not yet confirmed fixed" in out["message"] and "repro on head abc" in out["message"]
      and "release is held" in out["message"] and "It is not resolved" in out["message"]
      and "2 of 2 cycles" in out["message"] and "45 of 30 minutes" in out["message"], str(out))
for label, req in [("a time with no zone", {"budget": {"minutes": 5}, "cycle": 0, "startedAt": "2026-12-06T10:00:00", "now": T1, "open": []}),
                   ("a negative cycle", {"budget": {"cycles": 2}, "cycle": -1, "open": []}),
                   ("an open finding with no summary", {"budget": {"cycles": 2}, "cycle": 0, "open": [{"id": "R1"}]})]:
    rc, out, err = run("budget", req)
    check("budget refuses " + label, rc == 2 and err.startswith("review-bar: "), "rc=%s %s" % (rc, err))
rc, out, err = run("other", {})
check("an unknown command exits 2", rc == 2, err)
sys.exit(1 if fails else 0)
PY
