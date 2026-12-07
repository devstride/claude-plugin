#!/usr/bin/env python3
"""One bar for every reviewer and every round, the review budget, and the one list of what was
fixed, dismissed and followed up.

The single implementation of `skills/review/references/review-bar.md`. `review` runs `triage` once
every finding of a cycle has a disposition (any engine, any driver, any round), and `budget` before
it opens another cycle; `risk-check` runs `budget` before it re-verifies a fix. Deterministic: no
git, no network, no clock (the caller passes `now`).

  triage  stdin {"fixFloor": "p1-security"|"likely-important"|"all-confirmed",
                 "engines": [{"engine", "result": "findings"|"no-findings"|"failed"}]?,
                 "findings": [{"id", "engine": <name> | [<name>...], "summary", "verdict": "confirmed"|"plausible"|"refuted",
                               "severity": "P1"|"P2"|"P3", "likely": bool, "material": bool,
                               "security"?: bool, "inScope"?: bool (default true), "imported"?: bool,
                               "disposition": "fixed"|"dismissed"|"captured"|"deferred"|"follow-up"|
                                              "accepted"|"refuted"|"open",
                               "reason"?, "item"?, "fixedIn"?}...],
                 "final"?: bool}
          stdout {"findings": [{"id", "engine", "bar"}...], "holds": [ids], "opensCycle": [ids],
                  "neverHold": [ids], "byEngine": {<engine>: {"raised", "blocker", "floor", "below",
                  "outOfScope", "refuted"}}, "list": {"fixed", "dismissed", "followUps", "refuted"},
                  "text", "html"}
  budget  stdin {"budget": {"cycles"?: int, "minutes"?: int} | null, "cycle": int (cycles finished),
                 "startedAt": "<ISO time>", "now": "<ISO time>",
                 "open": [{"id", "summary", "evidence"}...]}
          stdout {"verdict": "off"|"continue"|"stop", "spent": bool, "message"}

The bar of one finding (whoever raised it, in whichever round):
  refuted       verdict `refuted`: dropped, never fixed, never held for.
  out-of-scope  `inScope` false: never opens a fix round; captured when worth filing, else dismissed.
  blocker       P1, or likely AND material (a serious P2; a security finding is material): fixed
                under every profile, holds the release while open, and is the only thing that
                opens a cycle past the target.
  floor         at or above the profile's `fixFloor` but not a blocker (`p1-security`: a security
                finding; `all-confirmed`: any confirmed or plausible finding; `likely-important`:
                nothing more, so an unlikely security finding is below it): fixed now, holds while
                open, never opens a cycle past the target.
  below         anything else: dismissed with its reason, or filed when worth filing (capture-findings); never
                opens a round and never holds a release, whichever engine raised it.

A finding two engines raised is ONE finding, its `engine` a list naming each: every engine named
must have run, each counts it in `byEngine`, and each has its findings reach the triage through it.

`triage` refuses (exit 2):
  - an engine whose result is `findings` with no finding of its own in the request: its findings
    never reached the one triage;
  - a finding naming an engine the request's `engines` does not list (when `engines` is given),
    unless it is `imported` (a caller's hand-off, such as a risk check's findings on the fast
    path, raised before this cycle by an engine this cycle need not run);
  - a finding with no disposition, or one outside the list;
  - a blocker or floor finding in scope that is dismissed, captured, deferred or put on a
    follow-up: below-bar treatment of a finding at the bar is a silent waiver; only `accepted`
    (the owner accepted it by name after a budget stop) leaves one unfixed, and it names the
    tracked `item` that holds it and the owner's `reason`;
  - `accepted` on anything but a blocker (a budget stop names only blockers);
  - with `final` true, any finding still `open`.

`budget`: no budget set (absent, null, or neither key a whole number of at least 1) -> `off`. A
budget is spent when `cycle` reached `cycles`, or the minutes since `startedAt` reached `minutes`.
Spent with a serious finding in `open` -> `stop` (`open` is every blocker still open AND every
blocker fixed but not yet confirmed by a later cycle: triage's `opensCycle`): the message names each blocker and its latest
evidence and says the release is held until new evidence or the owner's decision; it never calls a
blocker resolved. Otherwise `continue` (spent with nothing open is not a stop).

Exit 0 with an answer, 2 with one `review-bar: <reason>` line on stderr, 1 for anything else.
"""
import datetime
import html
import json
import sys

FLOORS = ("p1-security", "likely-important", "all-confirmed")
VERDICTS = ("confirmed", "plausible", "refuted")
SEVERITIES = ("P1", "P2", "P3")
DISPOSITIONS = ("fixed", "dismissed", "captured", "deferred", "follow-up", "accepted", "refuted", "open")
RESULTS = ("findings", "no-findings", "failed")
WAIVED = ("dismissed", "captured", "deferred", "follow-up")
FOLLOW = ("captured", "deferred", "follow-up")


class Refuse(Exception):
    pass


def need(cond, reason):
    if not cond:
        raise Refuse(reason)


def text(value):
    return isinstance(value, str) and value.strip() != ""


def bar_of(f, floor):
    if f["verdict"] == "refuted":
        return "refuted"
    if f.get("inScope", True) is False:
        return "out-of-scope"
    if f["severity"] == "P1" or (f["likely"] and (f["material"] or f.get("security") is True)):
        return "blocker"
    security = f.get("security") is True
    if floor == "p1-security" and security:
        return "floor"
    if floor == "all-confirmed":
        return "floor"
    return "below"


def engines_of(f):
    e = f["engine"]
    return [e] if isinstance(e, str) else e


def check_finding(f, index):
    need(isinstance(f, dict), "finding %d must be an object" % index)
    need(text(f.get("id")), "finding %d has no id" % index)
    fid = f["id"]
    e = f.get("engine")
    need(text(e) or (isinstance(e, list) and e != [] and all(text(n) for n in e)),
         "%s names no engine (a name, or a list of the engines that raised it)" % fid)
    need(not isinstance(e, list) or len(set(e)) == len(e), "%s names an engine twice" % fid)
    need(text(f.get("summary")), "%s has no summary" % fid)
    need(f.get("verdict") in VERDICTS, "%s: verdict must be one of %s" % (fid, ", ".join(VERDICTS)))
    need(f.get("severity") in SEVERITIES, "%s: severity must be one of %s" % (fid, ", ".join(SEVERITIES)))
    need(isinstance(f.get("likely"), bool) and isinstance(f.get("material"), bool),
         "%s: likely and material must be true or false" % fid)
    need(f.get("disposition") in DISPOSITIONS,
         "%s: disposition must be one of %s" % (fid, ", ".join(DISPOSITIONS)))
    for key in ("security", "inScope", "imported"):
        need(key not in f or isinstance(f[key], bool), "%s: %s must be true or false" % (fid, key))


def line(f):
    out = "%s (%s): %s" % (f["id"], ", ".join(engines_of(f)), f["summary"].strip())
    if f["disposition"] == "fixed" and text(f.get("fixedIn")):
        out += " (fixed in %s)" % f["fixedIn"].strip()[:12]
    if f["disposition"] in FOLLOW and text(f.get("item")):
        out += " -> %s" % f["item"].strip()
    if text(f.get("reason")):
        out += " - %s" % f["reason"].strip()
    return out


def render(groups):
    heads = (("fixed", "Fixed"), ("dismissed", "Dismissed, with the reason"),
             ("followUps", "Follow-ups"), ("refuted", "Checked and not real"))
    plain, rich = [], []
    for key, head in heads:
        rows = groups[key]
        if not rows:
            continue
        plain.append("%s:" % head)
        plain.extend("- " + r for r in rows)
        rich.append("<p><strong>%s</strong></p><ul>%s</ul>" % (
            html.escape(head), "".join("<li>%s</li>" % html.escape(r) for r in rows)))
    if not plain:
        plain, rich = ["No findings."], ["<p>No findings.</p>"]
    return "\n".join(plain), "".join(rich)


def triage(req):
    floor = req.get("fixFloor")
    need(floor in FLOORS, "fixFloor must be one of %s" % ", ".join(FLOORS))
    findings = req.get("findings")
    need(isinstance(findings, list), "findings must be an array")
    engines = req.get("engines")
    names = None
    if engines is not None:
        need(isinstance(engines, list), "engines must be an array")
        names = {}
        for e in engines:
            need(isinstance(e, dict) and text(e.get("engine")) and e.get("result") in RESULTS,
                 "every engine needs a name and a result (%s)" % ", ".join(RESULTS))
            names[e["engine"]] = e["result"]
    seen = set()
    for i, f in enumerate(findings):
        check_finding(f, i)
        need(f["id"] not in seen, "%s appears twice" % f["id"])
        seen.add(f["id"])
        if names is not None and f.get("imported") is not True:
            for engine in engines_of(f):
                need(engine in names, "%s names engine %s, which this review did not run" % (f["id"], engine))
    if names is not None:
        raised = {engine for f in findings if f.get("imported") is not True for engine in engines_of(f)}
        for engine, result in sorted(names.items()):
            need(result != "findings" or engine in raised,
                 "%s returned findings that never reached the triage" % engine)
    final = req.get("final") is True
    rows, holds, opens, never = [], [], [], []
    by_engine = {}
    groups = {"fixed": [], "dismissed": [], "followUps": [], "refuted": []}
    for f in findings:
        bar = bar_of(f, floor)
        d = f["disposition"]
        need(not (bar in ("blocker", "floor") and d in WAIVED),
             "%s is at the bar (%s) and was %s: it is fixed, or the run stops for the owner" % (f["id"], bar, d))
        need(not (final and d == "open"), "%s is still open" % f["id"])
        need(not (bar == "refuted") or d in ("refuted", "dismissed"),
             "%s was checked and is not real: its disposition is refuted" % f["id"])
        need(d != "refuted" or bar == "refuted", "%s is disposed of as refuted but its verdict is %s" % (f["id"], f["verdict"]))
        need(d != "accepted" or bar == "blocker", "%s is not a blocker: only a blocker a budget stop named can be accepted" % f["id"])
        need(d != "accepted" or (text(f.get("item")) and text(f.get("reason"))),
             "%s is accepted without the tracked item that holds it and the owner's reason" % f["id"])
        rows.append({"id": f["id"], "engine": f["engine"], "bar": bar})
        if bar in ("blocker", "floor") and d == "open":
            holds.append(f["id"])
        if bar == "blocker" and d in ("fixed", "open"):
            opens.append(f["id"])
        if bar in ("below", "out-of-scope"):
            never.append(f["id"])
        for engine in engines_of(f):
            counts = by_engine.setdefault(engine, {"raised": 0, "blocker": 0, "floor": 0, "below": 0,
                                                   "outOfScope": 0, "refuted": 0})
            counts["raised"] += 1
            counts["outOfScope" if bar == "out-of-scope" else bar] += 1
        if d == "fixed":
            groups["fixed"].append(line(f))
        elif d == "dismissed" and bar != "refuted":
            groups["dismissed"].append(line(f))
        elif d in FOLLOW:
            groups["followUps"].append(line(f))
        elif d == "accepted":
            groups["followUps"].append(line(f) + " (accepted by the owner)")
        elif bar == "refuted":
            groups["refuted"].append(line(f))
    for engine, result in sorted((names or {}).items()):
        by_engine.setdefault(engine, {"raised": 0, "blocker": 0, "floor": 0, "below": 0, "outOfScope": 0,
                                      "refuted": 0})
    plain, rich = render(groups)
    return {"findings": rows, "holds": holds, "opensCycle": opens, "neverHold": never,
            "byEngine": by_engine, "list": groups, "text": plain, "html": rich}


def when(value, what):
    need(text(value), "%s must be an ISO time" % what)
    try:
        t = datetime.datetime.fromisoformat(value.strip().replace("Z", "+00:00"))
    except ValueError:
        raise Refuse("%s must be an ISO time" % what)
    need(t.tzinfo is not None, "%s must carry its time zone" % what)
    return t


def whole(value):
    return isinstance(value, int) and not isinstance(value, bool) and value >= 1


def budget(req):
    b = req.get("budget")
    cycles = b.get("cycles") if isinstance(b, dict) else None
    minutes = b.get("minutes") if isinstance(b, dict) else None
    cycles = cycles if whole(cycles) else None
    minutes = minutes if whole(minutes) else None
    if cycles is None and minutes is None:
        return {"verdict": "off", "spent": False, "message": "No review budget is set."}
    done = req.get("cycle")
    need(isinstance(done, int) and not isinstance(done, bool) and done >= 0, "cycle must be a whole number")
    open_ = req.get("open")
    need(isinstance(open_, list), "open must be an array")
    for o in open_:
        need(isinstance(o, dict) and text(o.get("id")) and text(o.get("summary")),
             "every open finding needs an id and a summary")
    used = []
    spent = False
    if cycles is not None:
        used.append("%d of %d cycles" % (done, cycles))
        spent = spent or done >= cycles
    if minutes is not None:
        elapsed = int((when(req.get("now"), "now") - when(req.get("startedAt"), "startedAt")).total_seconds() // 60)
        used.append("%d of %d minutes" % (max(elapsed, 0), minutes))
        spent = spent or elapsed >= minutes
    usage = " and ".join(used)
    if not spent:
        return {"verdict": "continue", "spent": False, "message": "Review budget: %s used." % usage}
    if not open_:
        return {"verdict": "continue", "spent": True,
                "message": "Review budget spent (%s); no serious problem is open or awaiting its check." % usage}
    named = "; ".join("%s: %s%s" % (o["id"], o["summary"].strip(),
                                    " (latest evidence: %s)" % o["evidence"].strip() if text(o.get("evidence")) else "")
                      for o in open_)
    return {"verdict": "stop", "spent": True,
            "message": ("Review budget spent (%s) and a serious problem is not yet confirmed fixed: %s. It is not resolved, "
                        "and the release is held until new evidence or your decision: fix it another way, "
                        "allow more review, or accept it as a tracked follow-up." % (usage, named))}


def main():
    commands = {"triage": triage, "budget": budget}
    if len(sys.argv) != 2 or sys.argv[1] not in commands:
        print("review-bar: usage: review-bar.py triage|budget < request.json", file=sys.stderr)
        return 2
    try:
        req = json.loads(sys.stdin.read())
        need(isinstance(req, dict), "the request must be one JSON object")
        out = commands[sys.argv[1]](req)
    except Refuse as e:
        print("review-bar: %s" % e, file=sys.stderr)
        return 2
    except ValueError as e:
        print("review-bar: the request is not JSON (%s)" % e, file=sys.stderr)
        return 2
    print(json.dumps(out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
