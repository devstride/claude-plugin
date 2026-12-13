#!/usr/bin/env python3
"""Which task a research loop takes next, or why it stops — deterministic, standard library only, no
network, no git, no configuration file.

The rule is `skills/build-item/references/next-unblocked.md`, as its paragraph "Callers with no
repository" applies it; `skills/research/references/research-loop.md` says where each input comes
from. Claude follows those documents; any other agent runs this file for the same answer.

  decide  stdin {"items": [{"number": "I101", "title": "[1] ...", "leaf"?: true, "done": bool,
                            "clearsBlockers": bool, "priority"?: n|null, "startDate"?: "YYYY-MM-DD"|null,
                            "blockedBy"?: ["I100", ...],
                            "latestRun"?: {"state": "open"|"ended"|..., "outcome": "..."|null,
                                           "waitingOn": "person"|null} | null}, ...],
                 "deferred"?: ["I190", ...], "held"?: [{"item": "I103", "by": "<who>"}, ...]}
          -> {"action": "pick", "item": "I102", "message": "..."}
           | {"action": "stop", "reason": "..."}

`items` are the plan's items below its root: every leaf (a task the loop may run) and every
`blockedBy` target that is not a leaf (`leaf` false), read with their relationships. A blocker is
satisfied by `done` or `clearsBlockers` and by nothing else. A leaf is passed over when it is done or
its status clears blockers (finished), when it is in `deferred` (never counted), when its newest run
waits for a person (open, `waitingOn` "person"), when its newest run ended `in-review` or `completed`
(awaiting review: research never marks anything Done), when another agent holds it (`held`), or when
a blocker is not satisfied. The rest are ordered by `priority` (1 the highest; none last), then the
earlier `startDate` (none last), then the `[N]` title number (`[2]` before `[10]`, `[3.1]` after
`[3]`; none last), then the item number. Bad input exits 2 with one `research-pick:` line on stderr
and nothing on stdout.
"""
import json
import re
import sys

NUMBER = re.compile(r"^I[0-9]+$")
TITLE_NUMBER = re.compile(r"^\s*\[([0-9]+(?:\.[0-9]+)*)\]")
DATE = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}")
AWAITING_REVIEW = ("in-review", "completed")


class Refuse(Exception):
    pass


def need(condition, reason):
    if not condition:
        raise Refuse(reason)


def number_key(number):
    return int(number[1:])


def parse(request):
    need(isinstance(request, dict), "the request must be a JSON object")
    items = request.get("items")
    need(isinstance(items, list), "items must be a list")
    by_number = {}
    for item in items:
        need(isinstance(item, dict) and isinstance(item.get("number"), str) and NUMBER.match(item["number"]),
             "each item needs a number such as I101")
        number = item["number"]
        need(number not in by_number, "%s is listed twice" % number)
        need(isinstance(item.get("title", ""), str), "%s: title must be text" % number)
        for flag in ("done", "clearsBlockers"):
            need(isinstance(item.get(flag), bool), "%s: %s must be true or false" % (number, flag))
        need(isinstance(item.get("leaf", True), bool), "%s: leaf must be true or false" % number)
        priority = item.get("priority")
        need(priority is None or (isinstance(priority, int) and not isinstance(priority, bool) and priority >= 1),
             "%s: priority is a whole number from 1 (the highest), or null" % number)
        start = item.get("startDate")
        need(start is None or (isinstance(start, str) and DATE.match(start)), "%s: startDate is a date or null" % number)
        blocked = item.get("blockedBy", [])
        need(isinstance(blocked, list) and all(isinstance(b, str) and NUMBER.match(b) for b in blocked),
             "%s: blockedBy is a list of item numbers" % number)
        run = item.get("latestRun")
        need(run is None or isinstance(run, dict), "%s: latestRun is the newest run or null" % number)
        by_number[number] = item
    for item in items:
        for blocker in item.get("blockedBy", []):
            need(blocker in by_number, "%s is blocked by %s, which is not in items: read it and pass it" % (
                item["number"], blocker))
    deferred = request.get("deferred", [])
    need(isinstance(deferred, list) and all(isinstance(d, str) and NUMBER.match(d) for d in deferred),
         "deferred is a list of item numbers")
    held = request.get("held", [])
    need(isinstance(held, list) and all(isinstance(h, dict) and isinstance(h.get("item"), str)
                                        and isinstance(h.get("by", ""), str) for h in held),
         "held is a list of {item, by}")
    return items, by_number, set(deferred), dict((h["item"], h.get("by") or "another agent") for h in held)


def finished(item):
    return item["done"] or item["clearsBlockers"]


def waiting_for_person(item):
    run = item.get("latestRun") or {}
    return run.get("state") != "ended" and run.get("waitingOn") == "person"


def awaiting_review(item):
    run = item.get("latestRun") or {}
    return run.get("outcome") in AWAITING_REVIEW


def order(item):
    priority = item.get("priority")
    start = item.get("startDate")
    found = TITLE_NUMBER.match(item.get("title") or "")
    title_number = tuple(int(part) for part in found.group(1).split(".")) if found else None
    return ((0, priority) if priority is not None else (1, 0),
            (0, start[:10]) if start else (1, ""),
            (0, title_number) if title_number is not None else (1, ()),
            number_key(item["number"]))


def tasks(count, singular, plural):
    return "%d %s" % (count, singular if count == 1 else plural)


def listed(numbers):
    return ", ".join(sorted(numbers, key=number_key))


def decide(request):
    items, by_number, deferred, held = parse(request)
    leaves = [item for item in items if item.get("leaf", True) and item["number"] not in deferred]
    open_leaves = [item for item in leaves if not finished(item)]
    if not open_leaves:
        return {"action": "stop", "reason": "plan complete" if all(item["done"] for item in leaves) else
                "nothing left to research; %d approved, not yet Done: %s" % (
                    sum(1 for item in leaves if not item["done"]),
                    listed(item["number"] for item in leaves if not item["done"]))}
    review, person, taken, blocked, ready = [], [], [], [], []
    blockers = set()
    for item in open_leaves:
        number = item["number"]
        if waiting_for_person(item):
            person.append(number)
        elif awaiting_review(item):
            review.append(number)
        elif number in held:
            taken.append(number)
        else:
            missing = [b for b in item.get("blockedBy", []) if not finished(by_number[b])]
            if missing:
                blocked.append(number)
                blockers.update(missing)
            else:
                ready.append(item)
    if ready:
        pick = sorted(ready, key=order)[0]
        passed = []
        if review:
            passed.append("%d awaiting your review" % len(review))
        if person:
            passed.append("%d waiting for a person" % len(person))
        if taken:
            passed.append("%d held by other agents" % len(taken))
        message = "next: %s %s" % (pick["number"], (pick.get("title") or "").strip())
        return {"action": "pick", "item": pick["number"],
                "message": message.strip() + ("; passed over: " + ", ".join(passed) if passed else "")}
    parts = []
    if review:
        parts.append("%s for your review: %s" % (tasks(len(review), "task waits", "tasks wait"), listed(review)))
    if person:
        parts.append("%s for a person to answer in DevStride: %s" % (tasks(len(person), "task waits", "tasks wait"),
                                                                     listed(person)))
    if taken:
        parts.append("%s by other agents: %s" % (tasks(len(taken), "task is held", "tasks are held"),
                                                 ", ".join("%s (%s)" % (n, held[n]) for n in sorted(taken, key=number_key))))
    # Name only what holds the chain up: a blocker already named above, or itself a blocked task of
    # this plan, is not named again (a cycle, where every blocker is blocked, names them all).
    named = set(review) | set(person) | set(taken)
    unnamed = [b for b in blockers if b not in named and b not in blocked] or (
        [] if parts else sorted(blockers))
    if unnamed:
        parts.append("blocked by " + listed(unnamed))
    return {"action": "stop", "reason": "; ".join(parts)}


def main(argv):
    try:
        if len(argv) != 2 or argv[1] != "decide":
            raise Refuse("usage: research-pick.py decide   (one JSON object on stdin)")
        try:
            request = json.loads(sys.stdin.read())
        except (ValueError, RecursionError):
            raise Refuse("the request on stdin is not JSON")
        answer = decide(request)
    except Refuse as refusal:
        sys.stderr.write("research-pick: %s\n" % refusal)
        return 2
    sys.stdout.write(json.dumps(answer) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
