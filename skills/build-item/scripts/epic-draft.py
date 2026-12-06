#!/usr/bin/env python3
"""The epic's early draft pull request: open it at the first landing, keep it current, never two.

The single implementation of `references/epic-early-draft.md`. Run after every story landing onto
a release unit's integration branch when `epicIntegrationBranches.earlyDraftPullRequest` is true.

  decide  stdin {"config": <.claude/ds-config.json>, "epic": {"number", "title"}, "branch": "<epic
                 branch>", "target": "<release target>", "targetExists"?: <bool>, "pullRequests":
                 [{"number", "isDraft", "baseRefName", "body"}...], "landed": [{"number", "title",
                 "sha"}...], "remaining": <int>, "prep"?: ["<line>"...]}
          stdout {"action", "reason", "pullRequest"?, "title"?, "body"?, "retarget"?}

`pullRequests` is `gh pr list --head <branch> --state open --json number,isDraft,baseRefName,body`
(every base: one opened before the release target changed is still the epic's).
`action` is one of:

  off               the option is not on: nothing to do, nothing said
  needs-draft-hold  pull requests here do not open as drafts that hold CI until they are marked
                    ready, so opening one early could start CI: say `reason` once, open nothing
  wait              the release target is not on the remote yet (`targetExists` false): open
                    nothing this time
  open              no pull request yet: open `title` and `body` as a DRAFT into the target
  update            the early draft is open: replace its body with `body`, and its base with
                    `retarget` when that is set
  leave             the open pull request is no longer a draft, or is not the early draft (its body
                    lacks the marker): the release has it, never touched here

`landed` lists the release unit's stories landed so far, oldest first; `prep` the lines the
landing's repeatable release preparation produced (the release class so far, documentation
drafted, migration approvals owed). Two open pull requests from the branch refuse: a person closes
one. Deterministic: no git, no network, no clock. Exit 0 with an answer,
2 with one `epic-draft:` line on stderr, 1 for anything else.
"""
import json
import re
import sys

MARK = "<!-- epic-release-draft -->"
ITEM = re.compile(r"^I\d+$")
HOLD_KEYS = ("openPullRequestsAsDraft", "readyForReviewReleasesCi", "ciHeldUntilReviewSettled")


class Refuse(Exception):
    pass


def need(cond, reason):
    if not cond:
        raise Refuse(reason)


def text(value):
    return isinstance(value, str) and value.strip()


def body_of(epic, landed, remaining, prep):
    lines = [MARK, "**Epic release, in progress: %s %s.**" % (epic["number"], epic["title"].strip()), "",
             "This draft opened at the epic's first landing and is brought up to date at each one. Its one "
             "full review, and the CI run that starts when it is marked ready, happen once the last story "
             "has landed.", "", "Stories landed so far (%d):" % len(landed)]
    lines += ["- %s %s (%s)" % (s["number"], s["title"].strip(), s["sha"][:12]) for s in landed]
    lines += ["", "Stories still to land: %d" % remaining]
    if prep:
        lines += ["", "Release preparation so far:"] + ["- " + line.strip() for line in prep]
    return "\n".join(lines) + "\n"


def decide(req):
    need(isinstance(req, dict), "the request must be a JSON object")
    config = req.get("config")
    need(isinstance(config, dict), "config must be the repository's configuration")
    epics = config.get("epicIntegrationBranches") if isinstance(config.get("epicIntegrationBranches"), dict) else {}
    if epics.get("earlyDraftPullRequest") is not True:
        return {"action": "off", "reason": "epicIntegrationBranches.earlyDraftPullRequest is not on"}
    review = config.get("review") if isinstance(config.get("review"), dict) else {}
    if not all(review.get(key) is True for key in HOLD_KEYS):
        return {"action": "needs-draft-hold",
                "reason": "the early draft needs review.%s all true, so that a draft starts no CI; it was not opened"
                          % ", review.".join(HOLD_KEYS)}
    epic = req.get("epic")
    need(isinstance(epic, dict) and isinstance(epic.get("number"), str) and ITEM.match(epic["number"]) and text(epic.get("title")),
         "epic needs a number like I20100 and a title")
    branch, target = req.get("branch"), req.get("target")
    need(text(branch) and text(target), "branch and target must name the epic branch and its release target")
    landed = req.get("landed")
    need(isinstance(landed, list) and landed, "landed must list the stories landed so far, the newest included")
    for story in landed:
        need(isinstance(story, dict) and isinstance(story.get("number"), str) and ITEM.match(story["number"])
             and text(story.get("title")) and text(story.get("sha")), "each landed story needs a number, a title and its merge sha")
    remaining = req.get("remaining")
    need(isinstance(remaining, int) and not isinstance(remaining, bool) and remaining >= 0, "remaining must be a whole number")
    prep = req.get("prep", [])
    need(isinstance(prep, list) and all(isinstance(line, str) for line in prep), "prep must be lines of text")
    prs = req.get("pullRequests")
    need(isinstance(prs, list), "pullRequests must list the open pull requests from the epic branch")
    open_ = [p for p in prs if isinstance(p, dict)]
    need(all(isinstance(p.get("number"), int) for p in open_), "each pull request needs a number")
    need(len(open_) <= 1, "%d open pull requests from %s (%s): a person closes all but one"
         % (len(open_), branch, ", ".join("#%d" % p["number"] for p in open_)))
    body = body_of(epic, landed, remaining, prep)
    if not open_:
        if req.get("targetExists") is False:
            return {"action": "wait", "reason": "%s is not on the remote yet, so the early draft waits for it" % target}
        return {"action": "open", "reason": "no pull request from %s yet" % branch,
                "title": "%s %s (epic release, in progress)" % (epic["number"], epic["title"].strip()), "body": body}
    pr = open_[0]
    if pr.get("isDraft") is not True:
        return {"action": "leave", "pullRequest": pr["number"],
                "reason": "#%d is no longer a draft: the release has taken it over" % pr["number"]}
    if MARK not in (pr.get("body") if isinstance(pr.get("body"), str) else ""):
        return {"action": "leave", "pullRequest": pr["number"],
                "reason": "#%d is not the early draft (the release's own): left as it is" % pr["number"]}
    answer = {"action": "update", "pullRequest": pr["number"], "reason": "#%d is the epic's draft" % pr["number"], "body": body}
    if pr.get("baseRefName") != target:
        if req.get("targetExists") is False:
            return {"action": "wait", "pullRequest": pr["number"],
                    "reason": "%s is not on the remote yet, so #%d keeps its base this time" % (target, pr["number"])}
        answer["retarget"] = target
    return answer


def main(argv):
    if len(argv) != 2 or argv[1] != "decide":
        sys.stderr.write("epic-draft: usage: epic-draft.py decide < request.json\n")
        return 2
    try:
        request = json.loads(sys.stdin.read())
    except ValueError as err:
        sys.stderr.write("epic-draft: the request is not JSON: %s\n" % err)
        return 2
    try:
        result = decide(request)
    except Refuse as err:
        sys.stderr.write("epic-draft: %s\n" % str(err).replace("\n", " "))
        return 2
    sys.stdout.write(json.dumps(result, ensure_ascii=False) + "\n")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except Exception as err:  # never a traceback on the caller's screen
        sys.stderr.write("epic-draft: internal error: %s\n" % err)
        sys.exit(1)
