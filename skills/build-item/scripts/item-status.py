#!/usr/bin/env python3
"""Which status a leaf item moves to, and what it is told, as a build starts and lands.

The single implementation of the status moves in `skills/story-lifecycle/references/start.md` and
`complete.md` (the Build workflow's start and complete steps) and
`skills/build-item/references/next-unblocked.md` ("At the merge"). Claude follows those documents; any other agent or tool (a repository's own
CLI, Codex, a script) runs this file and gets the same answer. Deterministic: no
network, no clock, no DevStride call. The caller reads the item and the workspace, runs this, then
does the `update_item` / `add_comment` itself and reads the item back.

  decide  stdin {"event": "start"|"landed"|"no-change",
                 "item": {"number", "statusId", "statusCollectionId"?},
                 "workspace": {"statuses": [{"id", "name", "type"}…],
                               "statusCollections": [{"id", "statusIds": […]}…]},
                 "target"?: {"kind": "epic"|"plan"|"train"|"base"|"integration"|"explicit", "branch",
                             "sha"?, "pullRequest"?, "releaseUnit"?, "releaseTarget"?},
                 "noChange"?: {"conclusion", "evidence"?: [str…], "checks"?: [str…]},
                 "mergedStatusName"?: str|null, "startStatusName"?: str}
          stdout {"statusId"?, "statusName"?, "comment"?, "message"}

No `statusId` in the answer means: leave the status as it is. A `comment` is posted whatever the
status does — on an epic, plan or train landing it is the landed record recovery reads.

Rules:
- An item in a done-type status never moves; it still gets the landed comment below.
- start  -> `startStatusName` (absent: "In Progress").
- landed on an epic or plan integration branch, or on the release train -> the merged status,
  `mergedStatusName` (absent: "Review"; null: none), plus the landed comment. `target` is required.
- landed on routing's `integration` or `explicit` branch -> the merged status plus "merged onto
  <branch> at <sha> (<pull request>); Done when it reaches <releaseTarget>": a branch that is not
  the base is not live, and a wrong Done could never be undone. A caller that knows the explicit
  branch is the item's epic branch passes `kind: epic` instead.
- landed on the base branch (`kind: base`, its own pull request) -> a done-type status ("Done" by
  name among them, else the collection's only one). No comment: the pull request links itself.
- no-change (investigated, nothing needed changing, so nothing landed) -> the same done-type status,
  plus "Closed with no change needed: <conclusion>", then the evidence and the checks run, one
  sentence each. `noChange.conclusion` is required.
- A status resolves BY NAME, exactly, and only inside the item's status collection: the one
  `statusCollectionId` names (an item on a board: that board's `statusCollectionId`; off every
  board: its team's, if it has a team), else the organization's default collection (`"default": true`), which must hold the item's current
  status. Missing, ambiguous or already current -> no move, with the reason in `message`.

Exit 0 with a decision (a move or none), 2 with one `item-status: <reason>` line on stderr for a
bad request, 1 for anything else. A caller never moves the item on a non-zero exit.
"""
import json
import sys

EVENTS = ("start", "landed", "no-change")
KINDS = ("epic", "plan", "train", "base", "integration", "explicit")
DONE_KINDS = ("base",)


class Refuse(Exception):
    pass


def need(cond, reason):
    if not cond:
        raise Refuse(reason)


def text(value):
    return isinstance(value, str) and value.strip() != ""


def parse(request):
    need(isinstance(request, dict), "the request must be a JSON object")
    event = request.get("event")
    need(event in EVENTS, 'event must be "start", "landed" or "no-change"')
    item = request.get("item")
    need(isinstance(item, dict) and text(item.get("number")) and text(item.get("statusId")),
         "item needs a number and a statusId")
    workspace = request.get("workspace")
    need(isinstance(workspace, dict), "workspace is required")
    statuses, collections = workspace.get("statuses"), workspace.get("statusCollections")
    need(isinstance(statuses, list) and all(isinstance(s, dict) and text(s.get("id")) and text(s.get("name"))
                                            and text(s.get("type")) for s in statuses),
         "workspace.statuses needs an id, a name and a type on each")
    need(isinstance(collections, list) and all(isinstance(c, dict) and text(c.get("id")) and isinstance(c.get("statusIds"), list)
                                               for c in collections), "workspace.statusCollections needs an id and statusIds on each")
    target = request.get("target")
    if event == "landed":
        need(isinstance(target, dict) and target.get("kind") in KINDS,
             "a landing needs target.kind: one of " + ", ".join(KINDS))
        need(text(target.get("branch")), "target.branch is required")
    if event == "no-change":
        found = request.get("noChange")
        need(isinstance(found, dict) and text(found.get("conclusion")), "a no-change close needs noChange.conclusion")
        for key in ("evidence", "checks"):
            need(isinstance(found.get(key, []), list) and all(text(line) for line in found.get(key, [])),
                 "noChange.%s must be a list of sentences" % key)
    if "mergedStatusName" in request:
        need(request["mergedStatusName"] is None or text(request["mergedStatusName"]), "mergedStatusName must be a name or null")
    if "startStatusName" in request:
        need(text(request["startStatusName"]), "startStatusName must be a name")
    return event, item, statuses, collections, target


def landed_comment(target):
    kind, branch = target["kind"], target["branch"]
    sha, pr = target.get("sha"), target.get("pullRequest")
    if kind == "train":
        need(text(pr) or text(sha), "a train landing needs target.pullRequest or target.sha")
        return "merged to the release train %s (%s); ships with the next release" % (branch, pr if text(pr) else sha)
    need(text(sha), "an %s landing needs target.sha" % kind)
    need(text(target.get("releaseTarget")), "an %s landing needs target.releaseTarget" % kind)
    where = "merged onto %s at %s%s" % (branch, sha, " (%s)" % pr if text(pr) else "")
    if kind in ("integration", "explicit"):
        return "%s; Done when it reaches %s" % (where, target["releaseTarget"])
    need(text(target.get("releaseUnit")), "an %s landing needs target.releaseUnit" % kind)
    return "%s; Done when the %s release pull request reaches %s" % (where, target["releaseUnit"], target["releaseTarget"])


def no_change_comment(found):
    """The record a no-change close leaves: the conclusion, then what showed it and what was run."""
    # One line, as every comment this script writes: a plain-text comment becomes a single paragraph.
    parts = ["Closed with no change needed: %s" % found["conclusion"].strip().rstrip(".")]
    for label, key in (("Evidence", "evidence"), ("Checks run", "checks")):
        given = [line.strip().rstrip(".") for line in found.get(key, [])]
        parts.append("%s: %s" % (label, "; ".join(given) if given else "none"))
    return ". ".join(parts) + "."


def decide(request):
    event, item, statuses, collections, target = parse(request)
    by_id = {s["id"]: s for s in statuses}
    current = by_id.get(item["statusId"])
    current_name = current["name"] if current else "an unknown status"
    comment = None
    if event == "landed" and target["kind"] not in DONE_KINDS:
        comment = landed_comment(target)
    elif event == "no-change":
        comment = no_change_comment(request["noChange"])
    if current and current.get("type") == "done":
        out = {"message": "%s is already %s, a done status: left as it is" % (item["number"], current_name)}
        if comment:
            out["comment"] = comment
        return out

    wanted_done = False
    if event == "start":
        wanted = request.get("startStatusName", "In Progress")
    elif event == "no-change" or target["kind"] in DONE_KINDS:
        wanted, wanted_done = "Done", True
    else:
        wanted = request.get("mergedStatusName", "Review")

    def answer(message, status=None):
        out = {"message": message}
        if status:
            out["statusId"], out["statusName"] = status["id"], status["name"]
        if comment:
            out["comment"] = comment
        return out

    if wanted is None:
        return answer("no merged status is configured: %s keeps %s" % (item["number"], current_name))

    given = item.get("statusCollectionId")
    if given is not None:
        need(text(given), "item.statusCollectionId must be an id")
        scope = [c for c in collections if c["id"] == given]
        need(scope, "item.statusCollectionId %s is not in workspace.statusCollections" % given)
    else:
        scope = [c for c in collections if c.get("default") is True]
        if len(scope) != 1 or item["statusId"] not in scope[0]["statusIds"]:
            return answer("%s's status collection is unknown (pass its board's statusCollectionId): left as %s"
                          % (item["number"], current_name))
    inside = [by_id[i] for i in scope[0]["statusIds"] if i in by_id]

    if wanted_done:
        inside = [s for s in inside if s.get("type") == "done"]
    found = [s for s in inside if s["name"] == wanted]
    if not found and wanted_done:
        found = inside
    if len(found) != 1:
        why = "no status named %s" % wanted if not found else "%d statuses named %s" % (len(found), wanted)
        return answer("%s in %s's status collection: left as %s" % (why, item["number"], current_name))
    status = found[0]
    if status["id"] == item["statusId"]:
        return answer("%s is already %s" % (item["number"], status["name"]))
    return answer("move %s from %s to %s" % (item["number"], current_name, status["name"]), status)


def main(argv):
    if len(argv) != 2 or argv[1] != "decide":
        sys.stderr.write("item-status: usage: item-status.py decide < request.json\n")
        return 2
    try:
        request = json.loads(sys.stdin.read())
    except ValueError as err:
        sys.stderr.write("item-status: the request is not JSON: %s\n" % err)
        return 2
    try:
        result = decide(request)
    except Refuse as err:
        sys.stderr.write("item-status: %s\n" % err)
        return 2
    sys.stdout.write(json.dumps(result, ensure_ascii=False) + "\n")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except Exception as err:  # never a traceback on the caller's screen
        sys.stderr.write("item-status: internal error: %s\n" % err)
        sys.exit(1)
