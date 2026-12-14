#!/usr/bin/env python3
"""The checks the promotion workflow runs before, while and after it merges a release commit into
the production branch through a pull request.

Written by `/devstride:setup ci` from the devstride plugin's template to
`.github/scripts/promotion-checks.py`, verbatim, beside `.github/workflows/promote-production.yaml`.
Every value it needs is read at run time from `.claude/ds-config.json` in the checkout (the release
source's reviewed copy) and from GitHub; nothing here is filled in by setup.

Each command prints one verdict line first and exits:

  source --ref <github.ref> --repo <owner/name> --actor <github.triggering_actor>
      PROMOTION CHECK source: PASS | REFUSED <reason>                     0 · 1
  ancestry --commit <sha>
      PROMOTION CHECK ancestry: PASS | ALREADY | REFUSED <reason>         0 · 3 · 1
  dev-deploy --commit <sha>
      PROMOTION CHECK dev-deploy: PASS | REFUSED <reason>                 0 · 1
  tested --commit <sha> --repo <owner/name>
      PROMOTION CHECK tested: PASS | REFUSED <reason>                     0 · 1
  post-deploy --repo <owner/name> [--override]
      PROMOTION CHECK post-deploy: PASS | REFUSED <reason>                0 · 1
  open --commit <sha> --repo <owner/name> [--release <name>]
      PROMOTION CHECK open: PASS | REFUSED <reason>                       0 · 1
  checks --commit <sha> --pr <n> --repo <owner/name>
      PROMOTION CHECK checks: PASS | REFUSED <reason>                     0 · 1
  merged --commit <sha> --pr <n> --repo <owner/name>
      PROMOTION CHECK merged: PASS | REFUSED <reason>                     0 · 1

A refusal also prints a GitHub annotation titled `promotion` carrying the reason, which the
plugin's promote script reads back, and every verdict is added to the job summary. Anything this
script cannot read is a refusal, never a pass.

- source: the run's ref must be the release source (`release.releaseSource`, default develop), the
  repository must release by promotion (`release.clearance.scope` single-hop and a
  `release.promotion` block), and the person who started the run (or ran it again) must have the
  admin or maintain role on the repository, read with the workflow's own token: write access lets
  anyone dispatch the workflow, and the run merges into production as the merging identity.
- ancestry: the commit must be on the release source's first-parent history, and the production
  branch (`release.productionBranch`, default master) must hold nothing the commit lacks: its tree
  equals the tree of its merge base with the commit (production is an ancestor of the commit, or
  its newest commits are only earlier promotions' merges, whose files the commit already holds), so
  merging the commit into production gives exactly the commit's files. Production already holding
  the commit is ALREADY (exit 3), so a retry is safe. Writes `production=<branch>`,
  `token_secret=<release.promotion.tokenSecret, default PROMOTION_TOKEN>`,
  `environment=<release.promotion.environment, default empty>` and `already=true|false` to
  $GITHUB_OUTPUT.
- dev-deploy: `release.devDeployVerification`, run with RELEASE_COMMIT, must exit 0. Exit 2 (not
  yet) is asked again every PROMOTION_POLL_SECONDS (60) for at most
  `release.promotion.devDeployWaitMinutes` (45); exit 1, any other exit, or the end of the wait
  refuses. Unset: REFUSED, since promotion moves production only to a commit staging serves.
- tested: the commit must be the merge of a release's own pull request into the release source
  (its head a release-train snapshot, `.../release-train-<date>`, or the sync of production into
  the source, `.../sync-<production>-into-<source>...`). Then `release.promotion.testedTreeScript`,
  run with RELEASE_COMMIT, must exit 0; unset, the commit must hold exactly the files of that pull request's head (no
  other change reached the source in between), and every status check the production branch's rules
  require (but `release-tower`, which gates only pull requests into production) must have finished
  on that pull request's head: the newest check run of that name (from the app the rules name, when
  they name one) concluded success, or skipped or neutral in a workflow run that succeeded (a job
  its workflow chose not to run, never one skipped because a job it needs failed; pending while
  that workflow run is still going), or, with no such run and no app named, a commit status of that
  context is success; with such a run and no app named, a commit status of that context must be
  success or absent too, as GitHub requires (pending waits, failure or error fails). At least one must
  be a success; rules that require no check at all refuse (set testedTreeScript). Failed, missing or
  pending never passes.
- post-deploy: only under `release.clearance.scope` cut-to-deploy, merge-and-deploy or single-hop (the scopes
  whose releases post the status; otherwise PASS, saying so). Walking the production branch's newest PROMOTION_HISTORY (30) first-parent commits,
  the first that is a release decides: a promotion's merge (its second parent on the release
  source's first-parent history), or one carrying a `release/post-deploy` status (a release merged the older
  way). Its status must be success; absent means the check never ran, and holds too (`--override`
  passes a failure or an absence, naming the override; a check still pending is never overridden). No release found passes, saying so.
- open: with GH_TOKEN the token of the identity that merges (the secret
  `release.promotion.tokenSecret` names, never the workflow's own token, whose pull request and
  merge start no workflow), points the promotion ref `promote/<first 12 of the commit>` at the
  commit (created, or found already there) and opens the pull request from it into the production
  branch, or reuses the open one; its head must be the commit. Writes `pr=<number>` to
  $GITHUB_OUTPUT.
- checks: waits, every PROMOTION_POLL_SECONDS for at most PROMOTION_CHECKS_MINUTES (75), until
  every status check the production branch's rules require (`release-tower` included) has finished
  on the pull request's head after the pull request opened, by the rule `tested` reads them with,
  a GitHub Actions run counting only from the newest pull-request workflow run of its workflow for
  the promotion ref (never the release source's own push of the same commit, which GitHub does not
  read for the pull request, nor an older run of a workflow whose newest run has not reported the
  job yet, which waits); one failed refuses at once, and the end of the wait refuses. Then production must still hold
  nothing the commit lacks, and GitHub's merge state decides how the identity merges: clean (or
  only an optional check unstable) merges plainly; behind (production holds earlier promotions'
  merges the commit lacks, which change no file) or blocked (the rules let only a bypass merge)
  merges as an administrator; a conflict or anything else refuses. An administrator's merge
  happens only when every rule on production is one this script models (update, deletion,
  non_fast_forward, creation, required_status_checks, and pull_request with no approval, no
  required conversation resolution and a merge commit allowed) and no classic branch protection
  requires reviews, status checks, linear history or resolved conversations; otherwise it refuses, naming the rule. Writes `admin=true|false` to $GITHUB_OUTPUT.
- merged: the pull request must have merged at the commit, and its merge commit must hold exactly
  the commit's files (the same tree): otherwise production now differs from what was checked, and
  the refusal names both. Then the promotion ref is deleted. Writes `merge=<sha>` to
  $GITHUB_OUTPUT.

Needs git (a checkout with the full history of both branches) and `gh` with GH_TOKEN.
"""
import json
import os
import re
import subprocess
import sys
import time
import urllib.parse

CONTEXT = "release/post-deploy"
TOWER_CHECK = "release-tower"
SHA = re.compile(r"^[0-9a-f]{40}$")
SECRET_NAME = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
REF_PREFIX = "promote/"
DISPATCH_ROLES = ("admin", "maintain")
NAME = "?"


def config():
    try:
        with open(os.path.join(".claude", "ds-config.json"), encoding="utf-8") as handle:
            loaded = json.load(handle)
    except FileNotFoundError:
        return {}
    except (OSError, ValueError) as error:
        refuse(".claude/ds-config.json cannot be read (%s)" % error)
    return loaded if isinstance(loaded, dict) else {}


def section(data, key):
    value = data.get(key)
    return value if isinstance(value, dict) else {}


def branch(release, key, default):
    value = release.get(key)
    return value if isinstance(value, str) and value.strip() else default


def summary(line):
    path = os.environ.get("GITHUB_STEP_SUMMARY")
    if path:
        with open(path, "a", encoding="utf-8") as handle:
            handle.write("- %s\n" % line)


def output(key, value):
    path = os.environ.get("GITHUB_OUTPUT")
    if path:
        with open(path, "a", encoding="utf-8") as handle:
            handle.write("%s=%s\n" % (key, value))


def one_line(text):
    return " ".join(str(text).split())


def verdict(word, detail="", code=0):
    line = "PROMOTION CHECK %s: %s%s" % (NAME, word, (" " + one_line(detail)) if detail else "")
    print(line)
    summary(line)
    sys.exit(code)


def refuse(reason):
    reason = one_line(reason)
    line = "PROMOTION CHECK %s: REFUSED %s" % (NAME, reason)
    print(line)
    # The annotation is how the plugin's promote script reads the reason back.
    print("::error title=promotion::%s: %s" % (NAME, reason.replace("%", "%25")))
    summary(line)
    sys.exit(1)


def git(*args):
    done = subprocess.run(["git"] + list(args), capture_output=True, text=True)
    return done.returncode, done.stdout.strip()


def gh_call(*args):
    done = subprocess.run(["gh", "api"] + list(args), capture_output=True, text=True)
    return done.returncode, done.stdout, one_line(done.stderr)


def gh_json(path, *extra):
    code, out, err = gh_call(path, *extra)
    if code != 0:
        refuse("GitHub could not answer %s (%s)" % (path.split("?")[0], err[:200]))
    try:
        return json.loads(out or "null")
    except ValueError:
        refuse("GitHub's answer for %s is not JSON" % path.split("?")[0])


def gh_maybe(path):
    """The answer, or None when GitHub says it does not exist (404); anything else refuses."""
    code, out, err = gh_call(path)
    if code != 0:
        if "404" in err:
            return None
        refuse("GitHub could not answer %s (%s)" % (path.split("?")[0], err[:200]))
    try:
        return json.loads(out or "null")
    except ValueError:
        refuse("GitHub's answer for %s is not JSON" % path.split("?")[0])


def need_commit(commit):
    if not SHA.match(commit or ""):
        refuse("the commit must be a full 40-character commit id (got %r)" % commit)
    return commit


def need_pr(value):
    if not (value or "").isdigit():
        refuse("--pr must be a pull request number (got %r)" % value)
    return int(value)


def arg(argv, name, default=None):
    if name in argv:
        index = argv.index(name)
        if index + 1 < len(argv):
            return argv[index + 1]
    return default


def token_secret(cfg):
    name = section(section(cfg, "release"), "promotion").get("tokenSecret", "PROMOTION_TOKEN")
    if not isinstance(name, str) or not SECRET_NAME.match(name):
        refuse("release.promotion.tokenSecret must name an Actions secret (got %r)" % (name,))
    return name


ENVIRONMENT_NAME = re.compile(r"^[A-Za-z0-9_.-]+( [A-Za-z0-9_.-]+)*$")


def environment(cfg):
    """release.promotion.environment: the environment the merge job runs in and reads the token
    from, or "" when the token is a repository or organization secret."""
    name = section(section(cfg, "release"), "promotion").get("environment")
    if name is None or name == "":
        return ""
    if not isinstance(name, str) or len(name) > 255 or not ENVIRONMENT_NAME.match(name):
        refuse("release.promotion.environment must name a GitHub environment (got %r)" % (name,))
    return name


def need_token(cfg):
    if not os.environ.get("GH_TOKEN"):
        refuse("the secret %s (release.promotion.tokenSecret) is empty or not set: it holds the token of "
               "the identity that merges the promotion pull request" % token_secret(cfg))


def tree_of(repo, sha):
    found = gh_json("repos/%s/git/commits/%s" % (repo, sha)) or {}
    tree = (found.get("tree") or {}).get("sha")
    if not tree:
        refuse("the files of %s cannot be read from GitHub" % sha[:12])
    return tree


# ---------------------------------------------------------------------------------------------


def check_source(argv, cfg):
    source = branch(section(cfg, "release"), "releaseSource", "develop")
    ref = arg(argv, "--ref", "")
    scope = section(section(cfg, "release"), "clearance").get("scope")
    if scope != "single-hop":
        refuse("release.clearance.scope is %r; only a single-hop release is promoted" % (scope,))
    if not isinstance(section(cfg, "release").get("promotion"), dict):
        refuse("release.promotion is not set: this repository does not release by promotion")
    if ref != "refs/heads/" + source:
        refuse("the workflow ran from %s; it promotes only from the release source, %s" % (ref or "no ref", source))
    repo, actor = arg(argv, "--repo", ""), arg(argv, "--actor", "")
    if not repo or not actor:
        refuse("--repo and --actor (the person who started the run) are required")
    found = gh_maybe("repos/%s/collaborators/%s/permission" % (repo, urllib.parse.quote(actor, safe=""))) or {}
    role = found.get("role_name") or found.get("permission") or "none"
    if role not in DISPATCH_ROLES:
        refuse("%s started the run with the %s role on %s; only the admin or maintain role may promote into "
               "production" % (actor, role, repo))
    verdict("PASS", "running from %s, started by %s (%s)" % (source, actor, role))


def check_ancestry(argv, cfg):
    release = section(cfg, "release")
    source = branch(release, "releaseSource", "develop")
    production = branch(release, "productionBranch", "master")
    commit = need_commit(arg(argv, "--commit"))
    output("production", production)
    output("token_secret", token_secret(cfg))
    output("environment", environment(cfg))
    output("already", "false")
    code, _ = git("cat-file", "-e", commit + "^{commit}")
    if code != 0:
        refuse("commit %s is not in this checkout; is it on %s?" % (commit[:12], source))
    code, tip = git("rev-parse", "--verify", "origin/%s^{commit}" % production)
    if code != 0:
        refuse("origin/%s cannot be read in this checkout" % production)
    if tip == commit or git("merge-base", "--is-ancestor", commit, tip)[0] == 0:
        output("already", "true")
        verdict("ALREADY", "%s already contains %s (at %s); nothing to merge" % (production, commit[:12], tip[:12]), 3)
    code, first_parent = git("rev-list", "--first-parent", "origin/%s" % source)
    if code != 0:
        refuse("origin/%s cannot be read in this checkout" % source)
    if commit not in first_parent.split():
        refuse("%s is not on %s's first-parent history: only a commit the release source itself "
               "moved to (a merged pull request) is promoted" % (commit[:12], source))
    code, base = git("merge-base", tip, commit)
    if code != 0:
        refuse("%s and %s share no history" % (production, commit[:12]))
    code, trees = git("rev-parse", tip + "^{tree}", base + "^{tree}")
    trees = trees.split()
    if code != 0 or len(trees) != 2 or trees[0] != trees[1]:
        _, missing = git("log", "--no-merges", "--format=%h %s", "%s..%s" % (commit, tip))
        rows = [row for row in missing.splitlines() if row.strip()]
        refuse("%s holds changes %s does not: %d commit(s) this release lacks (newest: %s); a hotfix "
               "must reach %s first" % (production, commit[:12], len(rows), rows[0] if rows else "?", source))
    how = "is its ancestor" if base == tip else "holds only earlier promotions' merges beyond it"
    verdict("PASS", "%s is on %s's first-parent history, and %s (at %s) %s, so merging it gives exactly its files"
            % (commit[:12], source, production, tip[:12], how))


def wait_minutes(cfg):
    value = section(section(cfg, "release"), "promotion").get("devDeployWaitMinutes", 45)
    return value if isinstance(value, int) and not isinstance(value, bool) and 0 <= value <= 80 else 45


def check_dev_deploy(argv, cfg):
    commit = need_commit(arg(argv, "--commit"))
    command = section(cfg, "release").get("devDeployVerification")
    if not isinstance(command, str) or not command.strip():
        refuse("release.devDeployVerification is not set, so nothing proves the development environment "
               "serves %s; promotion needs it" % commit[:12])
    poll = int(os.environ.get("PROMOTION_POLL_SECONDS", "60"))
    deadline = time.time() + wait_minutes(cfg) * 60
    env = dict(os.environ, RELEASE_COMMIT=commit)
    while True:
        done = subprocess.run(["bash", "-c", command], env=env, capture_output=True, text=True)
        said = one_line((done.stdout + " " + done.stderr).strip())[-300:]
        if done.returncode == 0:
            verdict("PASS", "the development environment serves %s (%s)" % (commit[:12], said or "exit 0"))
        if done.returncode == 1:
            refuse("the development deploy of %s failed (%s)" % (commit[:12], said or "exit 1"))
        if done.returncode != 2:
            refuse("release.devDeployVerification exited %d, outside its contract (%s)" % (done.returncode, said))
        if time.time() + poll > deadline:
            refuse("the development environment still does not serve %s after %d minute(s) (%s)"
                   % (commit[:12], wait_minutes(cfg), said or "exit 2"))
        print("waiting: %s" % (said or "not deployed yet"))
        sys.stdout.flush()
        time.sleep(poll)


def production_rules(repo, production):
    rules = gh_json("repos/%s/rules/branches/%s?per_page=100" % (repo, production)) or []
    return rules if isinstance(rules, list) else []


def required_checks(rules, tower=False):
    names = {}
    for rule in rules:
        if rule.get("type") != "required_status_checks":
            continue
        for item in (rule.get("parameters") or {}).get("required_status_checks") or []:
            name = item.get("context")
            if name and (tower or name != TOWER_CHECK) and name not in names:
                names[name] = item.get("integration_id")
    return names


ACTIONS_APP = "github-actions"


def current_suites(repo, head, branch):
    """The check suite of the newest workflow run of each workflow on `branch` at `head`, whatever
    started it (the pull request, the pull_request_target gate, the branch's own push): GitHub reads
    only that run of a workflow, so a job an older run reported never stands in for one the newest
    run has not reported yet. Also every check suite of a run on `branch`, so a superseded run is
    told apart from another branch's."""
    newest = {}
    every = set()
    page = 1
    while True:
        answer = gh_json("repos/%s/actions/runs?head_sha=%s&branch=%s&per_page=100&page=%d"
                         % (repo, head, urllib.parse.quote(branch, safe=""), page)) or {}
        batch = answer.get("workflow_runs") or []
        for run in batch:
            workflow = run.get("workflow_id")
            if run.get("head_branch") != branch or workflow is None:
                continue
            if run.get("check_suite_id"):
                every.add(run.get("check_suite_id"))
            if workflow not in newest or (run.get("id") or 0) > (newest[workflow].get("id") or 0):
                newest[workflow] = run
        if len(batch) < 100 or page >= 10:
            break
        page += 1
    return {run.get("check_suite_id") for run in newest.values() if run.get("check_suite_id")}, every


def read_checks(repo, head, names, since="", branch=""):
    """Each required check on `head`: ("passed" | "quiet" | "pending" | "failed", what it was). Only
    runs that started, and statuses set, at or after `since` (an ISO time) count; with `branch`, a
    GitHub Actions run counts only from the newest workflow run of its workflow on that branch, so
    neither a run the same commit started on another branch (the release source's own push) nor an
    older run of a workflow whose newest run lacks the job stands in for it: a required job that
    newest run has not reported waits, and a commit status of its name never stands in for it. Other apps' runs are read as they are."""
    suites = {}
    current, on_branch = current_suites(repo, head, branch) if branch else (None, set())

    def suite(run):
        """The run's check suite (its workflow run), read once; {} when the run names none."""
        found = (run.get("check_suite") or {}).get("id")
        if not found:
            return {}
        if found not in suites:
            suites[found] = gh_json("repos/%s/check-suites/%s" % (repo, found)) or {}
        return suites[found]

    def newest(run):
        """GitHub reads only the newest check suite of a workflow, so the newer suite decides, and
        within one suite the newer run (a re-run)."""
        return ((run.get("check_suite") or {}).get("id") or 0, run.get("id") or 0)

    runs = {}
    superseded = set()  # names an Actions job carries in a run its workflow's newest run replaced
    page = 1
    while True:
        answer = gh_json("repos/%s/commits/%s/check-runs?per_page=100&page=%d" % (repo, head, page)) or {}
        batch = answer.get("check_runs") or []
        for run in batch:
            name = run.get("name")
            if name not in names or (names[name] and (run.get("app") or {}).get("id") != names[name]):
                continue  # a check the rules pin to one app counts only from that app
            if since and (run.get("started_at") or "") < since:
                continue  # a run from before the pull request opened tested something else
            if current is not None and (run.get("app") or {}).get("slug") == ACTIONS_APP \
                    and (run.get("check_suite") or {}).get("id") not in current:
                if (run.get("check_suite") or {}).get("id") in on_branch:
                    superseded.add(name)  # an older run on the promotion branch, never another branch's
                continue  # another branch's run, or an older run of a workflow: GitHub reads only its newest
            if name not in runs or newest(run) > newest(runs[name]):
                runs[name] = run
        if len(batch) < 100 or page >= 10:
            break
        page += 1
    statuses = {}
    for status in (gh_json("repos/%s/commits/%s/status?per_page=100" % (repo, head)) or {}).get("statuses") or []:
        if since and (status.get("updated_at") or "") < since:
            continue
        statuses.setdefault(status.get("context"), status.get("state"))
    found = {}
    for name in names:
        run = runs.get(name)
        if run and run.get("status") == "completed" and run.get("conclusion") == "success":
            found[name] = ("passed", "success")
        elif run and run.get("status") == "completed" and run.get("conclusion") in ("skipped", "neutral"):
            # A job its own workflow chose not to run; at least one other must have passed. A job
            # skipped because a job it needs failed leaves its workflow run failed; one whose
            # workflow run is still going waits for it.
            held = suite(run)
            if held and held.get("status") != "completed":
                found[name] = ("pending", "%s in a workflow run still %s" % (run.get("conclusion"), held.get("status") or "running"))
            elif held.get("conclusion") in ("success", "neutral", "skipped"):
                found[name] = ("quiet", run.get("conclusion"))
            else:
                found[name] = ("failed", "%s in a workflow run that did not succeed" % run.get("conclusion"))
        elif run and run.get("status") == "completed":
            found[name] = ("failed", run.get("conclusion") or "completed")
        elif run:
            found[name] = ("pending", run.get("status") or "pending")
        # A status counts only where no check run of that name exists and no app is pinned:
        # a status anyone may post never covers a run that failed.
        elif names[name]:
            found[name] = ("pending", "absent from the app the rules name")
        elif name in superseded:
            found[name] = ("pending", "the newest run of its workflow has not reported it")
        elif statuses.get(name) == "success":
            found[name] = ("passed", "success")
        elif statuses.get(name) in ("failure", "error"):
            found[name] = ("failed", statuses.get(name))
        else:
            found[name] = ("pending", statuses.get(name) or "absent")
        # GitHub requires a commit status of a required name to pass too, beside a check run of it,
        # unless the rules pin the check to one app.
        state = statuses.get(name)
        if run and not names[name] and found[name][0] in ("passed", "quiet") and state not in (None, "success"):
            found[name] = ("failed" if state in ("failure", "error") else "pending", "its commit status is %s" % state)
    return found


def check_tested(argv, cfg):
    release = section(cfg, "release")
    source = branch(release, "releaseSource", "develop")
    production = branch(release, "productionBranch", "master")
    commit = need_commit(arg(argv, "--commit"))
    repo = arg(argv, "--repo", "")
    pulls = gh_json("repos/%s/commits/%s/pulls?per_page=100" % (repo, commit)) or []
    merged = [p for p in pulls if isinstance(p, dict) and (p.get("base") or {}).get("ref") == source
              and p.get("merged_at") and p.get("merge_commit_sha") == commit]
    if not merged:
        refuse("%s is not the merge of a pull request into %s, so no tested run can be tied to it"
               % (commit[:12], source))
    pull = merged[0]
    head = (pull.get("head") or {}).get("sha") or ""
    ref = ((pull.get("head") or {}).get("ref") or "").rsplit("/", 1)[-1]
    sync = "sync-%s-into-%s" % (production, source)
    if not (re.match(r"^(release|support)-train-[0-9][0-9-]*$", ref) or ref.startswith(sync)):
        refuse("pull request #%s (head %s) is not a release: only a release-train snapshot's pull request, "
               "or the sync of %s into %s, is promoted" % (pull.get("number"), ref or "?", production, source))
    script = section(release, "promotion").get("testedTreeScript")
    if isinstance(script, str) and script.strip():
        done = subprocess.run(["bash", "-c", script], env=dict(os.environ, RELEASE_COMMIT=commit),
                              capture_output=True, text=True)
        said = one_line((done.stdout + " " + done.stderr).strip())[-300:]
        if done.returncode == 0:
            verdict("PASS", "release.promotion.testedTreeScript proved %s tested (%s)" % (commit[:12], said or "exit 0"))
        refuse("release.promotion.testedTreeScript did not prove %s tested (exit %d: %s)"
               % (commit[:12], done.returncode, said))
    code, trees = git("rev-parse", commit + "^{tree}", head + "^{tree}")
    if code != 0:
        refuse("pull request #%s's head %s is not in this checkout" % (pull.get("number"), head[:12] or "?"))
    trees = trees.split()
    if len(trees) != 2 or trees[0] != trees[1]:
        refuse("%s does not hold the files pull request #%s's head %s was tested with (%s merged it while "
               "%s had moved on)" % (commit[:12], pull.get("number"), head[:12], source, source))
    names = required_checks(production_rules(repo, production))
    if not names:
        refuse("%s's rules require no status checks, so nothing proves pull request #%s tested; set "
               "release.promotion.testedTreeScript" % (production, pull.get("number")))
    found = read_checks(repo, head, names)
    missing = ["%s (%s)" % (name, state) for name, (kind, state) in found.items() if kind in ("failed", "pending")]
    if missing:
        refuse("pull request #%s's head %s did not pass every check %s requires: %s"
               % (pull.get("number"), head[:12], production, ", ".join(missing)))
    if not any(kind == "passed" for kind, _ in found.values()):
        refuse("pull request #%s's head %s passed none of the checks %s requires: every one was skipped"
               % (pull.get("number"), head[:12], production))
    verdict("PASS", "pull request #%s merged as %s; its head %s passed %s"
            % (pull.get("number"), commit[:12], head[:12], ", ".join(list(names))))


def check_post_deploy(argv, cfg):
    release = section(cfg, "release")
    scope = section(release, "clearance").get("scope", "release")
    if scope not in ("release", "cut-to-deploy", "merge-and-deploy", "single-hop"):
        refuse("release.clearance.scope is %r; it must be release, cut-to-deploy, merge-and-deploy or single-hop" % (scope,))
    if scope == "release":
        verdict("PASS", "release.clearance.scope is %s: no release posts a %s status, so none is read"
                % (scope, CONTEXT))
    production = branch(release, "productionBranch", "master")
    source = branch(release, "releaseSource", "develop")
    repo = arg(argv, "--repo", "")
    override = "--override" in argv
    depth = os.environ.get("PROMOTION_HISTORY", "30")
    code, listed = git("rev-list", "--first-parent", "--parents", "--max-count=%s" % depth, "origin/%s" % production)
    if code != 0:
        refuse("origin/%s cannot be read in this checkout" % production)
    code, promoted = git("rev-list", "--first-parent", "origin/%s" % source)
    if code != 0:
        refuse("origin/%s cannot be read in this checkout" % source)
    promoted = set(promoted.split())
    for line in listed.splitlines():
        ids = line.split()
        if not ids:
            continue
        sha = ids[0]
        statuses = (gh_json("repos/%s/commits/%s/status?per_page=100" % (repo, sha)) or {}).get("statuses") or []
        found = [s for s in statuses if s.get("context") == CONTEXT]
        if not found and not (len(ids) >= 3 and ids[2] in promoted):
            continue  # a hotfix, or production's own merge: not a release
        # Production's merge of a commit from the source's first-parent history is a promoted
        # release: its check must have run. Anything else carrying the status is a release merged
        # the older way.
        state = found[0].get("state") if found else "absent (the check never ran)"
        said = (found[0].get("description") or "") if found else ""
        if state == "success":
            verdict("PASS", "the previous release's post-deploy check on %s passed" % sha[:12])
        if state == "pending":
            refuse("the previous release's post-deploy check on %s is still pending; wait for it, an "
                   "override never passes a check that has not finished" % sha[:12])
        if override:
            verdict("PASS", "the previous release's post-deploy check on %s is %s; overridden by the "
                    "owner's recorded words (override_post_deploy)" % (sha[:12], state))
        refuse("the previous release's post-deploy check on %s is %s%s; the next release is promoted "
               "only once it is success" % (sha[:12], state, (" (%s)" % said) if said else ""))
    verdict("PASS", "no earlier release on %s's newest %s first-parent commits" % (production, depth))


def check_open(argv, cfg):
    release = section(cfg, "release")
    production = branch(release, "productionBranch", "master")
    commit = need_commit(arg(argv, "--commit"))
    repo = arg(argv, "--repo", "")
    name = arg(argv, "--release", "") or commit[:12]
    need_token(cfg)
    ref = REF_PREFIX + commit[:12]
    found = gh_maybe("repos/%s/git/ref/heads/%s" % (repo, ref))
    at = ((found or {}).get("object") or {}).get("sha")
    if found is None:
        code, _, err = gh_call("--method", "POST", "repos/%s/git/refs" % repo,
                               "-f", "ref=refs/heads/%s" % ref, "-f", "sha=%s" % commit)
        if code != 0:
            refuse("the promotion ref %s could not be created at %s (%s)" % (ref, commit[:12], err[:200]))
    elif at != commit:
        refuse("the promotion ref %s already points at %s, not %s; delete it and promote again"
               % (ref, (at or "?")[:12], commit[:12]))
    owner = repo.split("/")[0]
    pulls = gh_json("repos/%s/pulls?state=open&base=%s&head=%s:%s&per_page=100" % (repo, production, owner, ref)) or []
    pulls = [p for p in pulls if isinstance(p, dict) and (p.get("head") or {}).get("ref") == ref]
    if pulls:
        pull, how = pulls[0], "reused"
    else:
        body = ("Promotes %s, the release commit the release source moved to and the staging environment "
                "serves, to %s. Opened by the promotion workflow, which merges it once the checks %s "
                "requires have passed; never edit or push to it." % (commit, production, production))
        code, out, err = gh_call("--method", "POST", "repos/%s/pulls" % repo,
                                 "-f", "title=Promote %s to %s" % (name, production),
                                 "-f", "head=%s" % ref, "-f", "base=%s" % production, "-f", "body=%s" % body)
        if code != 0:
            refuse("the promotion pull request from %s into %s could not be opened (%s)" % (ref, production, err[:200]))
        try:
            pull = json.loads(out or "null") or {}
        except ValueError:
            refuse("GitHub's answer for the new pull request is not JSON")
        how = "opened"
    number = pull.get("number")
    if (pull.get("head") or {}).get("sha") != commit:
        refuse("pull request #%s from %s is at %s, not %s" % (number, ref, ((pull.get("head") or {}).get("sha") or "?")[:12], commit[:12]))
    output("pr", number)
    verdict("PASS", "pull request #%s (%s, %s) promotes %s into %s" % (number, ref, how, commit[:12], production))


def production_clear(repo, production, commit):
    """Production still holds nothing the commit lacks, read from GitHub (production may have moved
    since the checkout)."""
    tip = (((gh_json("repos/%s/git/ref/heads/%s" % (repo, production)) or {}).get("object")) or {}).get("sha")
    if not tip:
        refuse("%s's tip cannot be read from GitHub" % production)
    compare = gh_json("repos/%s/compare/%s...%s" % (repo, commit, tip)) or {}
    base_tree = (((compare.get("merge_base_commit") or {}).get("commit") or {}).get("tree") or {}).get("sha")
    if not base_tree or tree_of(repo, tip) != base_tree:
        refuse("%s moved to %s, which holds changes %s does not (a hotfix); it must reach the release source "
               "first" % (production, tip[:12], commit[:12]))


MODELLED_RULES = ("update", "deletion", "non_fast_forward", "creation", "required_status_checks", "pull_request")


def pull_request_unsafe(rule):
    """What a pull_request rule requires that an administrator's merge would skip, so the promotion
    refuses it: each as "<what> (ruleset id <n>)". The plugin's `promote.sh doctor` reports the same
    list, from this function."""
    p = rule.get("parameters") or {}
    where = "(ruleset id %s)" % rule.get("ruleset_id")
    found = []
    if (p.get("required_approving_review_count") or 0) > 0 or p.get("require_code_owner_review") \
            or p.get("require_last_push_approval") or p.get("required_reviewers"):
        found.append("an approval %s" % where)
    if p.get("required_review_thread_resolution"):
        found.append("resolved conversations %s" % where)
    methods = p.get("allowed_merge_methods")
    if isinstance(methods, list) and "merge" not in methods:
        found.append("a merge method other than a merge commit %s" % where)
    return found


def admin_merge_unsafe(repo, production, rules):
    """Why an administrator's merge of the promotion pull request would skip something this script
    does not check, or None. It merges as an administrator only past the rules it models: the
    up-to-date and update rules (the reason for the bypass), the required checks it waited for,
    branch creation, deletion and force-push rules, and a pull request rule that needs no approval,
    no resolved conversations and allows a merge commit. Classic branch protection that requires
    reviews, status checks, linear history or resolved conversations is never passed this way."""
    for rule in rules:
        kind = rule.get("type")
        if kind not in MODELLED_RULES:
            return "the rule %s (ruleset id %s)" % (kind, rule.get("ruleset_id"))
        unsafe = pull_request_unsafe(rule) if kind == "pull_request" else []
        if unsafe:
            return unsafe[0]
    code, out, err = gh_call("repos/%s/branches/%s/protection" % (repo, production))
    if code != 0:
        if "Branch not protected" in err:
            return None
        refuse("the classic branch protection of %s cannot be read (%s)" % (production, err[:200]))
    try:
        found = json.loads(out or "null") or {}
    except ValueError:
        refuse("GitHub's answer for the classic branch protection of %s is not JSON" % production)
    reviews = found.get("required_pull_request_reviews") or {}
    if (reviews.get("required_approving_review_count") or 0) > 0 or reviews.get("require_code_owner_reviews") \
            or reviews.get("require_last_push_approval"):
        return "classic branch protection requiring reviews"
    checks = found.get("required_status_checks") or {}
    if checks.get("contexts") or checks.get("checks"):
        return "classic branch protection requiring status checks"
    if (found.get("required_linear_history") or {}).get("enabled"):
        return "classic branch protection requiring linear history"
    if (found.get("required_conversation_resolution") or {}).get("enabled"):
        return "classic branch protection requiring resolved conversations"
    return None


def check_checks(argv, cfg):
    release = section(cfg, "release")
    production = branch(release, "productionBranch", "master")
    commit = need_commit(arg(argv, "--commit"))
    number = need_pr(arg(argv, "--pr"))
    repo = arg(argv, "--repo", "")
    poll = int(os.environ.get("PROMOTION_POLL_SECONDS", "60"))
    minutes = int(os.environ.get("PROMOTION_CHECKS_MINUTES", "75"))
    deadline = time.time() + minutes * 60
    pull = gh_json("repos/%s/pulls/%d" % (repo, number)) or {}
    since = pull.get("created_at") or ""
    rules = production_rules(repo, production)
    names = required_checks(rules, tower=True)
    if not names:
        refuse("%s's rules require no status checks, so nothing would be checked on pull request #%d" % (production, number))
    while True:
        found = read_checks(repo, commit, names, since, REF_PREFIX + commit[:12])
        failed = ["%s (%s)" % (n, s) for n, (k, s) in found.items() if k == "failed"]
        if failed:
            refuse("pull request #%d did not pass every check %s requires: %s" % (number, production, ", ".join(failed)))
        waiting = ["%s (%s)" % (n, s) for n, (k, s) in found.items() if k == "pending"]
        if not waiting:
            break
        if time.time() + poll > deadline:
            refuse("pull request #%d's checks have not all finished after %d minute(s): %s"
                   % (number, minutes, ", ".join(waiting)))
        print("waiting: %s" % ", ".join(waiting))
        sys.stdout.flush()
        time.sleep(poll)
    if not any(kind == "passed" for kind, _ in found.values()):
        refuse("pull request #%d passed none of the checks %s requires: every one was skipped" % (number, production))
    production_clear(repo, production, commit)
    state = "unknown"
    for _ in range(10):
        pull = gh_json("repos/%s/pulls/%d" % (repo, number)) or {}
        state = pull.get("mergeable_state") or "unknown"
        if state != "unknown":
            break
        time.sleep(min(poll, 10))
    if pull.get("state") != "open" or (pull.get("head") or {}).get("sha") != commit:
        refuse("pull request #%d is %s at %s, not open at %s" % (number, pull.get("state"),
               ((pull.get("head") or {}).get("sha") or "?")[:12], commit[:12]))
    if state in ("clean", "unstable", "has_hooks"):
        output("admin", "false")
        verdict("PASS", "pull request #%d passed %s; GitHub reads it %s, so it merges plainly" % (number, ", ".join(names), state))
    if state in ("behind", "blocked"):
        unsafe = admin_merge_unsafe(repo, production, rules)
        if unsafe:
            refuse("pull request #%d is %s and %s requires %s, which an administrator's merge would skip: the "
                   "promotion merges as an administrator only past the rules it checks" % (number, state, production, unsafe))
        output("admin", "true")
        verdict("PASS", "pull request #%d passed %s; GitHub reads it %s (%s), so the identity merges it as an "
                "administrator" % (number, ", ".join(names), state,
                                   "production holds only earlier promotions' merges beyond it, which change no file"
                                   if state == "behind" else "the rules let only a bypass merge"))
    refuse("pull request #%d cannot merge: GitHub reads it %s" % (number, state))


def check_merged(argv, cfg):
    release = section(cfg, "release")
    production = branch(release, "productionBranch", "master")
    commit = need_commit(arg(argv, "--commit"))
    number = need_pr(arg(argv, "--pr"))
    repo = arg(argv, "--repo", "")
    pull = gh_json("repos/%s/pulls/%d" % (repo, number)) or {}
    merge = pull.get("merge_commit_sha") or ""
    if not pull.get("merged") or not SHA.match(merge):
        refuse("pull request #%d has not merged" % number)
    if (pull.get("head") or {}).get("sha") != commit:
        refuse("pull request #%d merged at %s, not %s" % (number, ((pull.get("head") or {}).get("sha") or "?")[:12], commit[:12]))
    output("merge", merge)
    merged_tree, checked_tree = tree_of(repo, merge), tree_of(repo, commit)
    if merged_tree != checked_tree:
        refuse("%s's merge commit %s holds the files %s, not the files %s of the checked commit %s: production "
               "now differs from what was checked; revert the merge" % (production, merge, merged_tree[:12],
                                                                        checked_tree[:12], commit))
    ref = REF_PREFIX + commit[:12]
    code, _, err = gh_call("--method", "DELETE", "repos/%s/git/refs/heads/%s" % (repo, ref))
    tidy = "deleted %s" % ref if code == 0 else (
        "%s was already gone" % ref if ("404" in err or "422" in err) else "could not delete %s (%s)" % (ref, err[:120]))
    verdict("PASS", "pull request #%d merged %s into %s as %s, with exactly its files; %s"
            % (number, commit[:12], production, merge, tidy))


COMMANDS = {
    "source": check_source,
    "ancestry": check_ancestry,
    "dev-deploy": check_dev_deploy,
    "tested": check_tested,
    "post-deploy": check_post_deploy,
    "open": check_open,
    "checks": check_checks,
    "merged": check_merged,
}


def main(argv):
    global NAME
    if not argv or argv[0] not in COMMANDS:
        sys.stderr.write("usage: promotion-checks.py %s ...\n" % "|".join(COMMANDS))
        return 2
    NAME = argv[0]
    COMMANDS[NAME](argv[1:], config())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
