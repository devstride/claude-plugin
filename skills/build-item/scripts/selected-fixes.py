#!/usr/bin/env python3
"""May these reviewed fixes ship ahead of their unfinished epic? `references/selected-fixes.md`.

The owner picks a few stories already landed on a release unit's integration branch; this check
says exactly which changes would ship, and refuses a set that leans on work left behind.

  check  stdin {"branch": "<integration branch>", "target": "<release target>", "selected": ["I20101"...],
                "ref"?: "origin", "mergeFormat"?: "<commitConventions.epicMergeFormat>"}
         stdout {"ok", "ships": [{"item", "sha", "subject", "files"}], "leftBehind": [{"item", "sha"}],
                 "cherryPick": ["<sha>"...], "refusals": ["<line>"...]}

The landings are the first-parent merges on `<ref>/<branch>` that are not on `<ref>/<target>`, each
named as a release names it (the number where `mergeFormat` puts `<itemNumber>`, `merge: I20101 ...`
by default, or starting a pull request's branch name); a commit made on the branch directly is
never shipped, only left behind. A landing whose patch the target gained since the branch was cut
already has (shipped ahead earlier) is neither. A merge whose second parent
is already on the target (the branch brought up to date with it) is not a landing: what it brought
in has shipped. A landing's changes are its diff against its first parent. A set is refused when:

- a selected item has no landing there (never landed, or already on the target), or shipped ahead
  already;
- a selected landing changes a file that an EARLIER landing left behind also changed: it may depend
  on that work, so a person decides (select both, or wait for the epic).

`cherryPick` is the selected merges, oldest first, for `git cherry-pick -m 1` onto the target.
Whatever review a landing had on the epic branch, the set that ships gets its own landing review
and checks (`selected-fixes.md`). It reads git only (the caller fetches first). Exit 0 with an answer (ok or not), 2 with one
`selected-fixes:` line on stderr, 1 for anything else.
"""
import json
import re
import subprocess
import sys

ITEM = re.compile(r"^I\d+$")


class Refuse(Exception):
    pass


def need(cond, reason):
    if not cond:
        raise Refuse(reason)


def git(*args):
    p = subprocess.run(["git"] + list(args), capture_output=True)
    need(p.returncode == 0, "git %s failed: %s" % (" ".join(args[:2]), p.stderr.decode("utf-8", "replace").strip()[:200]))
    return p.stdout.decode("utf-8", "replace")


def is_ancestor(commit, of):
    return subprocess.run(["git", "merge-base", "--is-ancestor", commit, of], capture_output=True).returncode == 0


FROM_BRANCH = re.compile(r"\bfrom [^ ]+/(I\d+)-")
DEFAULT_FORMAT = "merge: <itemNumber> [<N>] <short scope> into <epic-slug> integration"


def leading(fmt):
    """The fast merge's subject pattern up to its item number, from `commitConventions.epicMergeFormat`
    (any other `<placeholder>` before it matches any text)."""
    if not isinstance(fmt, str) or "<itemNumber>" not in fmt:
        fmt = DEFAULT_FORMAT
    prefix = fmt.split("<itemNumber>", 1)[0]
    parts = re.split(r"<[^>]+>", prefix)
    return re.compile("^" + ".*?".join(re.escape(part) for part in parts) + r"(I\d+)\b")


def item_of(subject, lead):
    """The number that identifies a merge, read as a release reads it: the one the configured fast
    merge subject leads with, or the one starting the branch name in a pull-request merge subject."""
    m = lead.search(subject) or FROM_BRANCH.search(subject)
    return m.group(1) if m else None


def patch_id(diff_text):
    p = subprocess.run(["git", "patch-id", "--verbatim"], input=diff_text.encode("utf-8", "replace"), capture_output=True)
    first = p.stdout.decode("utf-8", "replace").split()
    return first[0] if first else None


def shipped_patches(fork, base):
    """Patch ids of the commits the target gained since the epic branch was cut (`fork`, never the
    latest merge base: a refresh after a fix shipped ahead must not forget it): a landing shipped
    ahead by cherry-pick is on the target with another commit id but the same patch."""
    found = set()
    for sha in git("rev-list", "--no-merges", "%s..%s" % (fork, base)).split():
        pid = patch_id(git("show", "--no-renames", "--format=", sha))
        if pid:
            found.add(pid)
    return found


def landings(ref, branch, target, lead):
    head, base = "%s/%s" % (ref, branch), "%s/%s" % (ref, target)
    git("rev-parse", "--verify", "%s^{commit}" % head)
    git("rev-parse", "--verify", "%s^{commit}" % base)
    lines = list(reversed(git("rev-list", "--first-parent", "--parents", "%s..%s" % (base, head)).splitlines()))
    if not lines:
        return []
    shipped = shipped_patches(lines[0].split()[1], base)   # the first parent of the oldest: where the branch was cut
    out = []
    for line in lines:
        sha, parents = line.split()[0], line.split()[1:]
        if len(parents) > 1 and is_ancestor(parents[1], base):
            continue  # the branch brought up to date with the target: already shipped
        diff = git("diff", "--no-renames", "%s^1" % sha, sha)
        files = [f for f in git("diff", "--no-renames", "--name-only", "%s^1" % sha, sha).splitlines() if f]
        message = git("log", "-1", "--format=%B", sha)
        subject = message.splitlines()[0] if message.strip() else ""
        out.append({"item": item_of(subject, lead) if len(parents) > 1 else None, "sha": sha, "subject": subject,
                    "files": files, "shipped": bool(diff.strip()) and patch_id(diff) in shipped})
    return out


def check(req):
    need(isinstance(req, dict), "the request must be a JSON object")
    branch, target, ref = req.get("branch"), req.get("target"), req.get("ref", "origin")
    need(isinstance(branch, str) and branch and isinstance(target, str) and target, "branch and target must name branches")
    need(isinstance(ref, str) and ref, "ref must name a remote")
    selected = req.get("selected")
    need(isinstance(selected, list) and selected and all(isinstance(n, str) and ITEM.match(n) for n in selected),
         "selected must list item numbers like I20101")
    fmt = req.get("mergeFormat")
    need(fmt is None or isinstance(fmt, str), "mergeFormat must be the configured epicMergeFormat")
    landed = landings(ref, branch, target, leading(fmt))
    by_item = {}
    for landing in landed:
        if landing["item"]:
            by_item.setdefault(landing["item"], []).append(landing)
    refusals, ships, behind = [], [], []
    for number in selected:
        if number not in by_item:
            refusals.append("%s has no landing on %s that is not already on %s" % (number, branch, target))
        elif all(landing["shipped"] for landing in by_item[number]):
            refusals.append("%s already shipped ahead onto %s" % (number, target))
    chosen = set(selected)
    left_files = {}
    for landing in landed:
        if landing["shipped"]:
            continue  # shipped ahead before: on the target already, neither shipped again nor left behind
        if landing["item"] in chosen:
            for f in landing["files"]:
                if f in left_files:
                    refusals.append("%s changes %s, which %s (left behind) changed before it: select both, or wait for the epic"
                                    % (landing["item"], f, left_files[f]))
            ships.append({k: landing[k] for k in ("item", "sha", "subject", "files")})
        else:
            behind.append({"item": landing["item"], "sha": landing["sha"]})
            for f in landing["files"]:
                left_files.setdefault(f, landing["item"] or "commit %s" % landing["sha"][:12])
    return {"ok": not refusals and bool(ships), "ships": ships, "leftBehind": behind,
            "cherryPick": [s["sha"] for s in ships], "refusals": refusals}


def main(argv):
    if len(argv) != 2 or argv[1] != "check":
        sys.stderr.write("selected-fixes: usage: selected-fixes.py check < request.json\n")
        return 2
    try:
        request = json.loads(sys.stdin.read())
    except ValueError as err:
        sys.stderr.write("selected-fixes: the request is not JSON: %s\n" % err)
        return 2
    try:
        result = check(request)
    except Refuse as err:
        sys.stderr.write("selected-fixes: %s\n" % str(err).replace("\n", " "))
        return 2
    sys.stdout.write(json.dumps(result, ensure_ascii=False) + "\n")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except Exception as err:  # never a traceback on the caller's screen
        sys.stderr.write("selected-fixes: internal error: %s\n" % err)
        sys.exit(1)
