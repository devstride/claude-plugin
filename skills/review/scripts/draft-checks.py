#!/usr/bin/env python3
"""Read, ONCE, the checks that run while a pull request is still a draft, and say which failed.

Under the draft hold (`review.openPullRequestsAsDraft`) most checks wait for the ready flip, but a
repository may deliberately run a few on drafts straight away: a dependency licence check, a secret
scan, a static security scan. Their failures need a person or a fix, so `review` reads them once, in
cycle 1 (SKILL.md step 3, `references/draft-checks.md`), instead of meeting them at the flip, hours
later. This is one read, never a wait or a poll: a check still running is left to step 7's settle,
which reads every check on the final head anyway.

  draft-checks.py <pr>

Run in the repository; `gh` resolves `{owner}/{repo}`. Reads the pull request's state and head, then
both kinds of result on that head, each read on its own: its check runs (the newest run of each
check, a check being one app's run of one name in one check suite, so a rerun replaces only its own
earlier attempt) and its commit statuses (the newest per context, as GitHub combines them). A
failure either one shows is FAILED even when the other could not be read. A workflow run again on
the same commit (a new run, not a retry of the old one) keeps the old run's result too, as GitHub's
own checks list does: read the log before acting on it. One line on stdout:

  DRAFT CHECKS: FAILED <n> at <sha7>: <name> [<title>] <url>; ...   exit 1
  DRAFT CHECKS: CLEAN at <sha7>: <p> passed, <r> still running (not waited for)[, <c> cancelled
                (not completed)], <h> held for the ready flip        exit 0
  DRAFT CHECKS: NONE at <sha7>: no check runs on a draft here        exit 0
  DRAFT CHECKS: NOT A DRAFT #<pr> (step 7 settles its checks)        exit 0
  DRAFT CHECKS: UNREADABLE <reason> (step 7 settles them)            exit 0 (fail open)
  usage error                                                        exit 2

A check the draft gate held reports `skipped` (or `stale`): held, not a failure. A `cancelled` run
(superseded, or stopped by a time limit) is not completed: named, never read as passed or held, and
step 7 reads it again. A commit status that is `failure` or `error` failed, `pending` is still running,
`success` passed.
"""
import json
import subprocess
import sys

FAILED = {"failure", "timed_out", "action_required", "startup_failure"}
PASSED = {"success", "neutral"}


def gh(args):
    p = subprocess.run(["gh"] + args, capture_output=True, text=True)
    if p.returncode != 0:
        raise RuntimeError(((p.stderr or p.stdout or "").strip().splitlines() or ["gh failed"])[-1][:200])
    return p.stdout


def newest_per_check(runs):
    """The newest run of each check: one app's run of one name in one check suite (a workflow's run).
    GitHub names a check run after its job, so two workflows, or two apps, can share a name: a rerun
    replaces only its own earlier attempt, never another suite's result, and a held or superseded
    run never hides a real result."""
    best = {}
    for r in runs:
        suite = (r.get("check_suite") or {}).get("id")
        check = (((r.get("app") or {}).get("slug")) or "?", suite if suite is not None else "?", r.get("name") or "?")
        real = r.get("status") != "completed" or r.get("conclusion") not in ("skipped", "cancelled", "stale")
        key = (real, r.get("started_at") or "", r.get("id") or 0)
        if check not in best or key > best[check][0]:
            best[check] = (key, r)
    return [v[1] for _, v in sorted(best.items())]


def main(argv):
    if len(argv) != 1 or not argv[0].isdigit():
        sys.stderr.write("usage: draft-checks.py <pr>\n")
        return 2
    pr = argv[0]
    try:
        view = json.loads(gh(["pr", "view", pr, "--json", "isDraft,headRefOid,state"]))
    except (RuntimeError, ValueError, OSError) as e:
        print("DRAFT CHECKS: UNREADABLE pull request #%s: %s (step 7 settles them)" % (pr, e))
        return 0
    if view.get("state") != "OPEN" or not view.get("isDraft"):
        print("DRAFT CHECKS: NOT A DRAFT #%s (step 7 settles its checks)" % pr)
        return 0
    sha = view.get("headRefOid") or ""
    unreadable = []

    def read(kind, path, field):
        """One source's results, or none with the reason it could not be read: each is read on its
        own, since a repository may grant one and refuse the other."""
        try:
            out = gh(["api", "--paginate", "repos/{owner}/{repo}/commits/%s/%s" % (sha, path), "--jq", field])
            return [json.loads(line) for line in out.splitlines() if line.strip()]
        except (RuntimeError, ValueError, OSError) as e:
            unreadable.append("%s: %s" % (kind, e))
            return []

    # filter=all: every attempt, not only GitHub's latest, so a cancelled retry cannot hide the failure
    # it retried (newest_per_check never lets a held or cancelled attempt replace a real result).
    runs = read("check runs", "check-runs?per_page=100&filter=all", ".check_runs[]")
    statuses = read("commit statuses", "status?per_page=100", ".statuses[]")
    failed, passed, running, cancelled, held = [], 0, 0, 0, 0
    for st in statuses:  # the combined status: already the newest per context
        state = st.get("state")
        if state in ("failure", "error"):
            desc = (st.get("description") or "").strip()
            failed.append("%s%s %s" % (st.get("context") or "?", " [%s]" % desc if desc else "", st.get("target_url") or ""))
        elif state == "success":
            passed += 1
        else:  # pending
            running += 1
    for r in newest_per_check(runs):
        status, conclusion = r.get("status"), r.get("conclusion")
        if status != "completed":
            running += 1
        elif conclusion in FAILED:
            title = ((r.get("output") or {}).get("title") or "").strip()
            failed.append("%s%s %s" % (r.get("name") or "?", " [%s]" % title if title else "", r.get("html_url") or ""))
        elif conclusion in PASSED:
            passed += 1
        elif conclusion == "cancelled":
            cancelled += 1
        else:  # skipped (held by the draft gate), stale
            held += 1
    if failed:
        also = " (unreadable, %s)" % "; ".join(unreadable) if unreadable else ""
        print("DRAFT CHECKS: FAILED %d at %s: %s%s" % (len(failed), sha[:7], "; ".join(f.strip() for f in failed), also))
        return 1
    if unreadable:
        print("DRAFT CHECKS: UNREADABLE %s on %s (step 7 settles them)" % ("; ".join(unreadable), sha[:7]))
        return 0
    if passed + running + cancelled == 0:
        print("DRAFT CHECKS: NONE at %s: no check runs on a draft here" % sha[:7])
        return 0
    print("DRAFT CHECKS: CLEAN at %s: %d passed, %d still running (not waited for)%s, %d held for the ready flip"
          % (sha[:7], passed, running, ", %d cancelled (not completed)" % cancelled if cancelled else "", held))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except Exception as e:  # never read as FAILED: fail open, as the header says
        print("DRAFT CHECKS: UNREADABLE %s (step 7 settles them)" % (str(e).splitlines() or [type(e).__name__])[0][:200])
        sys.exit(0)
