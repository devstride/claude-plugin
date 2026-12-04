#!/usr/bin/env python3
"""A fake `gh` for scripts/tests/clearance-github.sh: the few calls the built-in release clearance
provider makes to GitHub beyond git itself, served from a state directory (FAKE_GH_STATE) and
logged to calls.log. The ref, the tag objects and every push go to a real bare repository.

State files:
  prs.json       a list of {number, headRefName, state, isDraft, createdAt, mergedAt}
  user           the signed-in login (default alice)
  issues.json    a list of {number, title, labels, state, comments}; `issue list|create|comment`
                 read and write it
  gh-issue-down  its presence makes every `issue` call fail
"""
import json, os, sys

STATE = os.environ["FAKE_GH_STATE"]
args = sys.argv[1:]


def log(line):
    with open(os.path.join(STATE, "calls.log"), "a") as handle:
        handle.write(line + "\n")


def read(name, default=None):
    try:
        with open(os.path.join(STATE, name)) as handle:
            return handle.read()
    except OSError:
        return default


def prs():
    try:
        return json.loads(read("prs.json") or "[]")
    except ValueError:
        return []


log(" ".join(args))

if os.path.exists(os.path.join(STATE, "gh-down")):
    sys.stderr.write("gh: error connecting to api.github.com\n")
    sys.exit(1)

if args[:3] == ["repo", "view", "--json"]:
    print("o/r")
    sys.exit(0)

if args[:2] == ["api", "user"]:
    print(read("user", "alice").strip())
    sys.exit(0)

if args[:2] == ["pr", "view"]:
    number = int(args[2])
    for pr in prs():
        if pr["number"] == number:
            print(pr["state"])
            sys.exit(0)
    sys.stderr.write("gh: Could not resolve to a PullRequest (HTTP 404)\n")
    sys.exit(1)

if args[:2] == ["pr", "list"]:
    state = args[args.index("--state") + 1]
    fields = args[args.index("--json") + 1].split(",")
    rows = [pr for pr in prs() if pr["state"].lower() == state]
    if "--search" in args:
        search = args[args.index("--search") + 1]
        if search.startswith("merged:>="):
            rows = [pr for pr in rows if (pr.get("mergedAt") or "")[:10] >= search[len("merged:>="):]]
    rows = [{k: pr.get(k) for k in fields} for pr in rows]
    print(json.dumps(rows))
    sys.exit(0)

if args[:2] == ["label", "create"]:
    try:
        labels = json.loads(read("labels.json") or "[]")
    except ValueError:
        labels = []
    if args[2] not in labels:
        labels.append(args[2])
    with open(os.path.join(STATE, "labels.json"), "w") as handle:
        json.dump(labels, handle)
    sys.exit(0)

if args[:1] == ["issue"]:
    if os.path.exists(os.path.join(STATE, "gh-issue-down")):
        sys.stderr.write("gh: error connecting to api.github.com\n")
        sys.exit(1)
    try:
        issues = json.loads(read("issues.json") or "[]")
    except ValueError:
        issues = []
    def value(name):
        return args[args.index(name) + 1] if name in args else None
    if args[1] == "list":
        label = value("--label")
        rows = [i for i in issues if i["state"] == "open" and (label is None or label in i["labels"])]
        print(json.dumps([{"number": i["number"], "title": i["title"]} for i in rows]))
        sys.exit(0)
    if args[1] == "create":
        # As GitHub does: an issue under a label the repository does not have is refused.
        if os.path.exists(os.path.join(STATE, "gh-labels-strict")):
            try:
                known = json.loads(read("labels.json") or "[]")
            except ValueError:
                known = []
            if value("--label") not in known:
                sys.stderr.write("could not add label: '%s' not found\n" % value("--label"))
                sys.exit(1)
        issues.append({"number": len(issues) + 1, "title": value("--title"), "labels": [value("--label")],
                       "state": "open", "body": value("--body"), "comments": []})
    elif args[1] == "comment":
        for i in issues:
            if i["number"] == int(args[2]):
                i["comments"].append(value("--body"))
    with open(os.path.join(STATE, "issues.json"), "w") as handle:
        json.dump(issues, handle)
    sys.exit(0)

sys.stderr.write("fake gh: unexpected call: %s\n" % " ".join(args))
sys.exit(9)
