#!/usr/bin/env python3
"""Which held epic releases can resume their merge? The backstop's half of `held-epic-release.md`.

An epic whose release pull request was opened, reviewed and tested while a release hold stood waits
at its merge, its pull request open, ready and labelled `release-held`. Every backstop check asks
this file which of those to look at, then which may resume:

  decide  stdin {"target"?: "<release target branch>", "pullRequests": [{"number", "headRefName",
                 "baseRefName", "isDraft", "labels": ["<name>" | {"name"}...]}...],
                 "holds"?: {"<epic>": <release-holds.py decide answer> | {"error": "<line>"}}}
          stdout {"epics": [{"epic", "pullRequest", "head", "action", "reason", "claim"?}],
                  "readHolds": ["<epic>"...]}

`pullRequests` is the open pull requests (`gh pr list --label release-held --state open --json
number,headRefName,baseRefName,isDraft,labels`). Only those labelled `release-held` are read, and
with `target` only those into it. The epic is the item number that opens the last segment of the head branch, after an
optional `epic-` marker (`.../epic-I20100-checkout-flow`). `action` is one of:

  read-holds    no hold answer was given for it: read the epic, its ancestors and every leaf it
                carries, run release-holds.py over them, and ask again with `holds`
  wait          a hold still stands (its readings are the reason), or the answer was an error
  not-reviewed  still a draft: the release run that opened it has not settled its review; it owns it
  resume        every hold is met and it is reviewed: claim `claim` (one winner), then resume the
                epic's release at its merge

  comment stdin {"items": [{"number", "description"}...], "readings": ["<line>"...], "epic"?: "I20100"}
          stdout the pull request comment that records the hold: a first line `<!-- release-held -->`,
                 an `Epic: <number>` line when given (read back by `recorded_epic` for a branch
                 whose name names no epic), then one `- <item>: <its Release hold line>` per hold over the items, then the
                 readings. The backstop re-decides those recorded lines with no tracker to read
                 (`recorded_items`), and wakes a session to read the items afresh only once they
                 read met.

Deterministic: no git, no network, no clock. Exit 0 with an answer, 2 with one `held-epics:` line
on stderr (a bad request), 1 for anything else.
"""
import importlib.util
import json
import os
import re
import sys

LABEL = "release-held"
MARK = "<!-- release-held -->"
EPIC = re.compile(r"^(?:epic-)?(I\d+)-", re.I)
RECORDED = re.compile(r"^- (I\d+): (release hold\s*:.*\S)\s*$", re.I)


def holds_module():
    sys.dont_write_bytecode = True  # leave no compiled file in the plugin directory
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "release-holds.py")
    spec = importlib.util.spec_from_file_location("release_holds", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class Refuse(Exception):
    pass


def need(cond, reason):
    if not cond:
        raise Refuse(reason)


def labels_of(pr):
    labels = pr.get("labels") or []
    need(isinstance(labels, list), "pull request %s: labels must be a list" % pr.get("number"))
    return {(label.get("name") if isinstance(label, dict) else label) for label in labels}


def epic_of(head):
    m = EPIC.match(head.rsplit("/", 1)[-1])
    return m.group(1).upper() if m else None


def decide(req):
    need(isinstance(req, dict), "the request must be a JSON object")
    target = req.get("target")
    need(target is None or isinstance(target, str) and target.strip(), "target must name the release target branch")
    prs = req.get("pullRequests")
    need(isinstance(prs, list), "pullRequests must list the open pull requests into the target")
    holds = req.get("holds")
    need(holds is None or isinstance(holds, dict), "holds must map epics to release-holds.py answers")
    epics, read = [], []
    for pr in prs:
        need(isinstance(pr, dict) and isinstance(pr.get("number"), int) and isinstance(pr.get("headRefName"), str),
             "each pull request needs a number and a headRefName")
        if LABEL not in labels_of(pr) or (target is not None and pr.get("baseRefName") != target):
            continue
        epic = epic_of(pr["headRefName"])
        row = {"epic": epic, "pullRequest": pr["number"], "head": pr["headRefName"]}
        if pr.get("isDraft") is not False:
            row.update(action="not-reviewed", reason="still a draft: its review has not settled")
        elif epic is None:
            row.update(action="wait", reason="its head branch names no epic, so a person resumes it")
        elif holds is None or epic not in holds:
            row.update(action="read-holds", reason="its holds have not been read")
            read.append(epic)
        else:
            answer = holds[epic]
            need(isinstance(answer, dict), "holds.%s must be an object" % epic)
            if "error" in answer:
                row.update(action="wait", reason="its holds could not be read (%s), so it holds" % answer["error"])
            elif answer.get("held") is False:
                row.update(action="resume", reason=answer.get("reason") or "every release hold is met",
                           claim={"kind": "epic-release", "key": epic})
            elif answer.get("held") is True:
                row.update(action="wait", reason=answer.get("reason") or "held")
            else:
                raise Refuse("holds.%s needs held true or false" % epic)
        epics.append(row)
    return {"epics": epics, "readHolds": read}


def comment(req):
    need(isinstance(req, dict), "the request must be a JSON object")
    items, readings = req.get("items"), req.get("readings", [])
    need(isinstance(items, list) and items, "items must list the release unit, its ancestors and its leaves")
    need(isinstance(readings, list) and all(isinstance(r, str) for r in readings), "readings must be lines of text")
    holds = holds_module()
    lines = []
    for item in items:
        need(isinstance(item, dict) and isinstance(item.get("number"), str), "each item needs a number")
        desc = item.get("description")
        desc = desc.get("html") if isinstance(desc, dict) else desc
        for line in holds.lines_of(desc or ""):
            m = holds.HOLD.match(line)
            if m and m.group(1).lower() == "release":
                lines.append("- %s: %s" % (item["number"], line.strip()))
    need(lines, "no release hold over these items: nothing to record")
    epic = req.get("epic")
    need(epic is None or (isinstance(epic, str) and re.match(r"^I\d+$", epic)), "epic must be an item number like I20100")
    body = [MARK, "Release held: reviewed and tested, it merges once these holds lift."]
    body += (["Epic: %s" % epic] if epic else []) + [""] + lines
    if readings:
        body += ["", "Readings now:"] + ["- " + r for r in readings]
    return "\n".join(body) + "\n"


def recorded_epic(body):
    """-> the epic a recording comment names (its `Epic:` line), for a branch whose name names none."""
    lines = (body or "").splitlines()
    if not lines or lines[0].strip() != MARK:
        return None
    for line in lines[1:]:
        m = re.match(r"^Epic: (I\d+)\s*$", line.strip())
        if m:
            return m.group(1)
    return None


def recorded_items(body):
    """-> release-holds.py items from a recording comment, or None when the body is not one."""
    lines = (body or "").splitlines()
    if not lines or lines[0].strip() != MARK:
        return None
    grouped = {}
    for line in lines[1:]:
        m = RECORDED.match(line.strip())
        if m:
            grouped.setdefault(m.group(1).upper(), []).append(m.group(2))
    return [{"number": n, "description": "\n".join(rules)} for n, rules in grouped.items()] or None


def main(argv):
    if len(argv) != 2 or argv[1] not in ("decide", "comment"):
        sys.stderr.write("held-epics: usage: held-epics.py decide|comment < request.json\n")
        return 2
    try:
        request = json.loads(sys.stdin.read())
    except ValueError as err:
        sys.stderr.write("held-epics: the request is not JSON: %s\n" % err)
        return 2
    try:
        if argv[1] == "comment":
            sys.stdout.write(comment(request))
            return 0
        result = decide(request)
    except Refuse as err:
        sys.stderr.write("held-epics: %s\n" % str(err).replace("\n", " "))
        return 2
    sys.stdout.write(json.dumps(result, ensure_ascii=False) + "\n")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except Exception as err:  # never a traceback on the caller's screen
        sys.stderr.write("held-epics: internal error: %s\n" % err)
        sys.exit(1)
