#!/usr/bin/env python3
"""Promote a release commit to production through the repository's promotion workflow.

The release skill calls this once the release's one pull request has merged into the release
source and its commit is known. It never pushes or merges anything itself: it dispatches the
workflow `release.promotion.workflow` (setup writes it from the plugin's ci-templates), which
checks the commit, opens a pull request from it into the production branch and merges it as the
repository's merging identity, then waits for that run and reports.

  promote.sh <commit> [--release <name>] [--override-post-deploy]
      PROMOTION: PROMOTED <production> holds <commit> through pull request #<n>, merge commit <sha>
                                                                 exit 0
      PROMOTION: REFUSED <reason> (<run url>)                    exit 1
      PROMOTION: RUNNING <run url> | UNKNOWN <reason>           exit 2

  promote.sh production <commit>
      PRODUCTION: CLEAR <tip>            production holds nothing the commit lacks   exit 0
      PRODUCTION: HOLDS <tip>            production already holds the commit         exit 3
      PRODUCTION: AHEAD <tip> <newest>   production holds a change the commit lacks  exit 1
      PRODUCTION: UNKNOWN <reason>                                                    exit 2

  promote.sh doctor
      one `PROMOTION READY: <what>` or `PROMOTION GAP: <what>` line per requirement (and a
      `PROMOTION WARNING:` line when no environment fences the token), then
      PROMOTION DOCTOR: READY | GAPS <n>                         exit 0 · 1

Safe to call again: production already holding the commit is PROMOTED without a run (naming the
promotion pull request that merged it), and an active run for the same commit is waited on, never
dispatched twice. A refusal's reason is the workflow's own (its `promotion` annotation).
`--override-post-deploy` is passed only when the owner accepted a failed post-deploy check of the
previous release in words.

`production` reads the local checkout (it fetches the production branch first): production holds
nothing the commit lacks when its tree equals the tree of its merge base with the commit, so it is
an ancestor of the commit, or holds beyond it only earlier promotions' merges, which change no file.

Config: `release.promotion` (absent: REFUSED, not configured) with `workflow`
(promote-production.yaml), `tokenSecret` (PROMOTION_TOKEN), `environment` (none: the token is a
repository or organization secret), `devDeployWaitMinutes` (45);
`release.releaseSource` (develop) and `release.productionBranch` (master). Test seams:
PROMOTE_REPO (owner/name, else `gh repo view`), PROMOTE_POLL_SECONDS (30), PROMOTE_FIND_SECONDS
(90, how long a dispatched run may take to appear), PROMOTE_MARGIN_MINUTES (85, how long past
devDeployWaitMinutes a run is waited on before RUNNING: the workflow's wait of up to 75 minutes
for production's checks on its pull request, and 10 more), PROMOTE_NO_FETCH (1: `production` reads
the remote-tracking branch as it is).
"""
import base64
import importlib.util
import json
import os
import re
import subprocess
import sys
import time
import urllib.parse

SHA = re.compile(r"^[0-9a-f]{40}$")


def load_config():
    here = os.getcwd()
    while True:
        path = os.path.join(here, ".claude", "ds-config.json")
        if os.path.isfile(path):
            try:
                with open(path, encoding="utf-8") as handle:
                    loaded = json.load(handle)
            except (OSError, ValueError):
                return None
            return loaded if isinstance(loaded, dict) else {}
        parent = os.path.dirname(here)
        if parent == here:
            return {}
        here = parent


def section(data, key):
    value = (data or {}).get(key)
    return value if isinstance(value, dict) else {}


def text(data, key, default):
    value = data.get(key)
    return value if isinstance(value, str) and value.strip() else default


def gh(*args):
    done = subprocess.run(["gh"] + list(args), capture_output=True, text=True)
    return done.returncode, done.stdout.strip(), " ".join(done.stderr.split())


def gh_json(*args):
    code, out, _ = gh(*args)
    if code != 0:
        return None
    try:
        return json.loads(out or "null")
    except ValueError:
        return None


def say(line, code):
    print(line)
    return code


def settings():
    cfg = load_config()
    if cfg is None:
        return None, ".claude/ds-config.json cannot be read"
    release = section(cfg, "release")
    if "promotion" not in release or not isinstance(release.get("promotion"), dict):
        return None, "release.promotion is not configured: this repository has no promotion workflow"
    promotion = release["promotion"]
    wait = promotion.get("devDeployWaitMinutes", 45)
    if not isinstance(wait, int) or isinstance(wait, bool) or not 0 <= wait <= 80:
        wait = 45
    repo = os.environ.get("PROMOTE_REPO")
    if not repo:
        code, out, err = gh("repo", "view", "--json", "nameWithOwner", "-q", ".nameWithOwner")
        if code != 0 or not out:
            return None, "the repository cannot be read through gh (%s)" % (err[:200] or "no answer")
        repo = out
    return {
        "repo": repo,
        "workflow": text(promotion, "workflow", "promote-production.yaml"),
        "token": text(promotion, "tokenSecret", "PROMOTION_TOKEN"),
        "environment": text(promotion, "environment", ""),
        "tested": text(promotion, "testedTreeScript", ""),
        "wait": wait,
        "source": text(release, "releaseSource", "develop"),
        "production": text(release, "productionBranch", "master"),
    }, None


def production_tip(s):
    answer = gh_json("api", "repos/%s/git/ref/heads/%s" % (s["repo"], s["production"]))
    return ((answer or {}).get("object") or {}).get("sha")


def shipped(s, commit):
    """Production holds the commit: its promotion merged, perhaps with a hotfix on top since."""
    tip = production_tip(s)
    if not tip:
        return False
    if tip == commit:
        return True
    answer = gh_json("api", "repos/%s/compare/%s...%s" % (s["repo"], commit, tip))
    return isinstance(answer, dict) and answer.get("status") == "ahead"


def promoted(s, commit, url=""):
    """The PROMOTED line, naming the promotion pull request that merged the commit and its merge
    commit; UNKNOWN when no merged pull request into production has the commit as its head, or its
    merge commit's files cannot be read; REFUSED when that merge commit does not hold exactly the
    commit's files (the workflow's own check after the merge refused it). Found by
    its head ref, `promote/<first 12 of the commit>` (GitHub still lists it once the ref is deleted):
    the pull requests a commit belongs to, read by the commit, name only the one that brought it to
    the default branch, which for a release commit is its own pull request into the release source."""
    ref = "promote/" + commit[:12]
    pulls = gh_json("api", "repos/%s/pulls?state=closed&base=%s&head=%s:%s&per_page=100"
                    % (s["repo"], s["production"], s["repo"].split("/")[0], ref))
    if not isinstance(pulls, list):
        return say("PROMOTION: UNKNOWN %s holds %s, but its promotion pull request (from %s) cannot be read"
                   % (s["production"], commit[:12], ref), 2)
    merged = [p for p in pulls if isinstance(p, dict) and (p.get("base") or {}).get("ref") == s["production"]
              and (p.get("head") or {}).get("ref") == ref and p.get("merged_at")
              and (p.get("head") or {}).get("sha") == commit and SHA.match(p.get("merge_commit_sha") or "")]
    if not merged:
        return say("PROMOTION: UNKNOWN %s holds %s, but no merged promotion pull request from %s has it as its head"
                   % (s["production"], commit[:12], ref), 2)
    pull = merged[0]
    trees = [((gh_json("api", "repos/%s/git/commits/%s" % (s["repo"], sha)) or {}).get("tree") or {}).get("sha")
             for sha in (pull["merge_commit_sha"], commit)]
    if not all(trees):
        return say("PROMOTION: UNKNOWN %s holds %s through pull request #%s, but the files of its merge commit %s "
                   "cannot be read" % (s["production"], commit[:12], pull.get("number"), pull["merge_commit_sha"]), 2)
    if trees[0] != trees[1]:
        return say("PROMOTION: REFUSED %s's merge commit %s (pull request #%s) holds the files %s, not the files %s of "
                   "the release commit %s: production differs from what was checked; revert the merge%s"
                   % (s["production"], pull["merge_commit_sha"], pull.get("number"), trees[0][:12], trees[1][:12],
                      commit[:12], " (%s)" % url if url else ""), 1)
    return say("PROMOTION: PROMOTED %s holds %s through pull request #%s, merge commit %s%s"
               % (s["production"], commit[:12], pull.get("number"), pull["merge_commit_sha"],
                  " (%s)" % url if url else ""), 0)


def for_commit(run, s, commit):
    """The run promoting this commit: its title ends with the commit, and it ran on the source."""
    return ((run.get("displayTitle") or "").endswith("(%s)" % commit)
            and run.get("headBranch") == s["source"])


def runs(s):
    answer = gh_json("run", "list", "--repo", s["repo"], "--workflow", s["workflow"], "--limit", "30",
                     "--json", "databaseId,displayTitle,headBranch,status,conclusion,url")
    return answer if isinstance(answer, list) else None


def refusal_reason(s, run_id):
    view = gh_json("run", "view", str(run_id), "--repo", s["repo"], "--json", "jobs") or {}
    reasons = []
    for job in view.get("jobs") or []:
        notes = gh_json("api", "repos/%s/check-runs/%s/annotations" % (s["repo"], job.get("databaseId"))) or []
        for note in notes if isinstance(notes, list) else []:
            if note.get("title") == "promotion" and note.get("message"):
                reasons.append(" ".join(note["message"].split()))
    if reasons:
        return "; ".join(reasons)
    failed = [job.get("name") for job in view.get("jobs") or [] if job.get("conclusion") not in (None, "success", "skipped")]
    return "the promotion run failed (%s)" % (", ".join(n for n in failed if n) or "no reason given")


def promote(argv):
    if not argv or not SHA.match(argv[0]):
        return say("PROMOTION: REFUSED the commit must be a full 40-character commit id", 1)
    commit = argv[0]
    release = argv[argv.index("--release") + 1] if "--release" in argv and argv.index("--release") + 1 < len(argv) else ""
    override = "--override-post-deploy" in argv
    s, problem = settings()
    if problem:
        return say("PROMOTION: REFUSED %s" % problem, 1)
    if shipped(s, commit):
        return promoted(s, commit)

    listed = runs(s)
    if listed is None:
        return say("PROMOTION: UNKNOWN the runs of %s cannot be read" % s["workflow"], 2)
    active = [r for r in listed if r.get("status") != "completed" and for_commit(r, s, commit)]
    if active:
        run = active[0]
        print("Waiting on the promotion run already in progress for %s: %s" % (commit[:12], run.get("url")))
    else:
        known = {r.get("databaseId") for r in listed}
        args = ["workflow", "run", s["workflow"], "--repo", s["repo"], "--ref", s["source"],
                "-f", "commit=%s" % commit, "-f", "release=%s" % release]
        if override:
            args += ["-f", "override_post_deploy=true"]
        code, _, err = gh(*args)
        if code != 0:
            return say("PROMOTION: REFUSED %s could not be started (%s)" % (s["workflow"], err[:300]), 1)
        run = None
        deadline = time.time() + int(os.environ.get("PROMOTE_FIND_SECONDS", "90"))
        while run is None:
            fresh = [r for r in runs(s) or [] if r.get("databaseId") not in known and for_commit(r, s, commit)]
            if fresh:
                run = fresh[0]
                break
            if time.time() >= deadline:
                return say("PROMOTION: UNKNOWN %s was started for %s but its run has not appeared"
                           % (s["workflow"], commit[:12]), 2)
            time.sleep(min(5, int(os.environ.get("PROMOTE_POLL_SECONDS", "30"))))
        print("Promotion run started: %s" % run.get("url"))

    poll = int(os.environ.get("PROMOTE_POLL_SECONDS", "30"))
    deadline = time.time() + (s["wait"] + int(os.environ.get("PROMOTE_MARGIN_MINUTES", "85"))) * 60
    url = run.get("url") or ""
    while True:
        state = gh_json("run", "view", str(run.get("databaseId")), "--repo", s["repo"], "--json", "status,conclusion,url") or {}
        url = state.get("url") or url
        if state.get("status") == "completed":
            break
        if time.time() + poll > deadline:
            return say("PROMOTION: RUNNING %s" % url, 2)
        sys.stdout.flush()
        time.sleep(poll)
    if state.get("conclusion") == "success":
        if shipped(s, commit):
            return promoted(s, commit, url)
        return say("PROMOTION: UNKNOWN the run passed but %s does not hold %s (%s)" % (s["production"], commit[:12], url), 2)
    return say("PROMOTION: REFUSED %s (%s)" % (refusal_reason(s, run.get("databaseId")), url), 1)


def git(*args):
    done = subprocess.run(["git"] + list(args), capture_output=True, text=True)
    return done.returncode, done.stdout.strip(), " ".join(done.stderr.split())


def production(argv):
    """Does production hold anything the commit lacks? Read from the local checkout."""
    if not argv or not SHA.match(argv[0]):
        return say("PRODUCTION: UNKNOWN the commit must be a full 40-character commit id", 2)
    commit = argv[0]
    cfg = load_config()
    if cfg is None:
        return say("PRODUCTION: UNKNOWN .claude/ds-config.json cannot be read", 2)
    branch = text(section(cfg, "release"), "productionBranch", "master")
    if os.environ.get("PROMOTE_NO_FETCH") != "1":
        code, _, err = git("fetch", "-q", "origin", "+refs/heads/%s:refs/remotes/origin/%s" % (branch, branch))
        if code != 0:
            return say("PRODUCTION: UNKNOWN %s cannot be fetched (%s)" % (branch, err[:200]), 2)
    code, tip, _ = git("rev-parse", "--verify", "origin/%s^{commit}" % branch)
    if code != 0 or git("cat-file", "-e", commit + "^{commit}")[0] != 0:
        return say("PRODUCTION: UNKNOWN origin/%s or %s is not in this checkout" % (branch, commit[:12]), 2)
    if tip == commit or git("merge-base", "--is-ancestor", commit, tip)[0] == 0:
        return say("PRODUCTION: HOLDS %s (%s already holds %s)" % (tip, branch, commit[:12]), 3)
    code, base, _ = git("merge-base", tip, commit)
    code2, trees, _ = git("rev-parse", tip + "^{tree}", (base or tip) + "^{tree}")
    trees = trees.split()
    if code == 0 and code2 == 0 and len(trees) == 2 and trees[0] == trees[1]:
        return say("PRODUCTION: CLEAR %s (%s holds nothing %s lacks)" % (tip, branch, commit[:12]), 0)
    _, missing, _ = git("log", "--no-merges", "--format=%h %s", "%s..%s" % (commit, tip))
    rows = [row for row in missing.splitlines() if row.strip()]
    return say("PRODUCTION: AHEAD %s %s (%s holds %d commit(s) %s lacks)"
               % (tip, rows[0] if rows else "?", branch, len(rows), commit[:12]), 1)


ADMIN_ROLES = ("OrganizationAdmin", "RepositoryRole")


def is_admin(actor):
    return actor.get("actor_type") in ADMIN_ROLES and (actor.get("actor_type") != "RepositoryRole" or actor.get("actor_id") == 5)


def classic_protection(s):
    """(requirements, problem): what the production branch's classic branch protection requires
    that an administrator's merge would skip (reviews, status checks, linear history, resolved
    conversations), or why it cannot be read."""
    code, out, err = gh("api", "repos/%s/branches/%s/protection" % (s["repo"], s["production"]))
    if code != 0:
        if "Branch not protected" in err:
            return [], None
        return None, "the classic branch protection of %s cannot be read (%s; it needs admin access)" % (s["production"], err[:120] or "no answer")
    try:
        found = json.loads(out or "null") or {}
    except ValueError:
        return None, "the classic branch protection of %s cannot be read (not JSON)" % s["production"]
    needs = []
    reviews = found.get("required_pull_request_reviews") or {}
    if (reviews.get("required_approving_review_count") or 0) > 0 or reviews.get("require_code_owner_reviews") \
            or reviews.get("require_last_push_approval"):
        needs.append("reviews")
    checks = found.get("required_status_checks") or {}
    if checks.get("contexts") or checks.get("checks"):
        needs.append("status checks")
    if (found.get("required_linear_history") or {}).get("enabled"):
        needs.append("linear history")
    if (found.get("required_conversation_resolution") or {}).get("enabled"):
        needs.append("resolved conversations")
    return needs, None


HERE = os.path.dirname(os.path.abspath(__file__))
CHECKER = os.path.join(os.path.dirname(os.path.dirname(HERE)), "setup", "references", "ci-templates", "promotion-checks.py")


def checker():
    """The promotion workflow's own checker, so the doctor applies its rules, never a copy."""
    spec = importlib.util.spec_from_file_location("promotion_checks", CHECKER)
    loaded = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(loaded)
    return loaded


def pull_request_unsafe(rule):
    return checker().pull_request_unsafe(rule)


def file_on(s, path, ref):
    """A file's text on a branch, or None when it is absent or cannot be read."""
    found = gh_json("api", "repos/%s/contents/%s?ref=%s" % (s["repo"], path, ref))
    if not isinstance(found, dict) or found.get("encoding") != "base64":
        return None
    try:
        return base64.b64decode(found.get("content") or "").decode("utf-8")
    except (ValueError, UnicodeDecodeError):
        return None


def tower_bootstrap(s, repo):
    """Where the default branch IS production, the release-tower check runs production's own config
    and checker, so until production holds the single-hop ones it refuses the first promotion pull
    request. A warning, with the way through; never a gap."""
    if not isinstance(repo, dict) or repo.get("default_branch") != s["production"]:
        return
    checker = file_on(s, ".github/scripts/release-tower-check.mjs", s["production"])
    if checker is None:
        return
    try:
        scope = section(section(json.loads(file_on(s, ".claude/ds-config.json", s["production"]) or "{}"), "release"),
                        "clearance").get("scope")
    except ValueError:
        scope = None
    missing = []
    if scope != "single-hop":
        missing.append("its .claude/ds-config.json has release.clearance.scope %s, not single-hop" % json.dumps(scope))
    if not re.search(r"promote\\?/", checker):
        missing.append("its .github/scripts/release-tower-check.mjs has no rule for promote/ branches")
    if missing:
        print("PROMOTION WARNING: %s is the default branch, so the release-tower check reads %s's own copies, and %s: "
              "it refuses the first promotion pull request. The way through, once: the owner adds the release-tower "
              "override label (releaseTower.overrideLabel) to that open pull request, then the promotion is "
              "dispatched again, which reuses it" % (s["production"], s["production"], " and ".join(missing)))


def doctor():
    s, problem = settings()
    if problem:
        print("PROMOTION GAP: %s" % problem)
        return say("PROMOTION DOCTOR: GAPS 1", 1)
    gaps = []

    def check(ok, ready, gap):
        print("PROMOTION %s: %s" % ("READY" if ok else "GAP", ready if ok else gap))
        if not ok:
            gaps.append(gap)

    for path in (".github/workflows/%s" % s["workflow"], ".github/scripts/promotion-checks.py"):
        found = gh_json("api", "repos/%s/contents/%s?ref=%s" % (s["repo"], path, s["source"]))
        check(isinstance(found, dict) and found.get("type") == "file",
              "%s is on %s" % (path, s["source"]),
              "%s is not on %s; run /devstride:setup ci" % (path, s["source"]))
    # GitHub dispatches a workflow only once it is on the default branch, or has run before.
    info = gh_json("api", "repos/%s" % s["repo"])
    default = info.get("default_branch") if isinstance(info, dict) else None
    workflow = ".github/workflows/%s" % s["workflow"]
    found = gh_json("api", "repos/%s/contents/%s?ref=%s" % (s["repo"], workflow, default)) if default else None
    ran = gh_json("api", "repos/%s/actions/workflows/%s/runs?per_page=1" % (s["repo"], s["workflow"]))
    ran = isinstance(ran, dict) and (ran.get("total_count") or 0) > 0
    on_default = isinstance(found, dict) and found.get("type") == "file"
    check(on_default or ran,
          "%s can be dispatched: %s" % (s["workflow"], "it is on the default branch %s" % default if on_default else "it has run before"),
          "%s cannot be dispatched yet: it is not on the default branch %s and has never run, and GitHub dispatches "
          "a workflow only then; land the workflow and .github/scripts/promotion-checks.py on %s first"
          % (s["workflow"], default or "(which cannot be read)", default or "the default branch"))
    secret = gh_json("api", "repos/%s/actions/secrets/%s" % (s["repo"], s["token"]))
    where = None
    if isinstance(secret, dict) and secret.get("name") == s["token"]:
        where = "repository"
    else:
        listed = gh_json("api", "repos/%s/actions/organization-secrets?per_page=100" % s["repo"])
        if isinstance(listed, dict) and s["token"] in [x.get("name") for x in listed.get("secrets") or []]:
            where = "organization"
    env = s["environment"]
    if env:
        # The fence: the merge job runs in this environment and reads the token from it, so only a
        # run on the branches the environment admits (the release source) can read it.
        named = urllib.parse.quote(env, safe="")
        found = gh_json("api", "repos/%s/environments/%s" % (s["repo"], named))
        exists = isinstance(found, dict) and found.get("name") == env
        check(exists, "the environment %s (release.promotion.environment) exists" % env,
              "the environment %s (release.promotion.environment) does not exist, or cannot be read: create it, "
              "admit only %s to it and store the token in it as the secret %s" % (env, s["source"], s["token"]))
        if exists:
            policy = found.get("deployment_branch_policy")
            if not isinstance(policy, dict):
                admits = "every branch"
            elif policy.get("protected_branches"):
                admits = "every protected branch"
            else:
                listed = gh_json("api", "repos/%s/environments/%s/deployment-branch-policies?per_page=100" % (s["repo"], named))
                if isinstance(listed, dict) and isinstance(listed.get("branch_policies"), list):
                    admits = ", ".join("%s %s" % (p.get("type") or "branch", p.get("name"))
                                       for p in listed["branch_policies"]) or "no branch"
                else:
                    admits = "branches that cannot be read"
            check(admits == "branch %s" % s["source"],
                  "the environment %s admits only the branch %s, so no other branch's copy of the workflow reads "
                  "the token" % (env, s["source"]),
                  "the environment %s admits %s, not only the branch %s: set its deployment branches to %s alone, "
                  "so a changed copy of the workflow on another branch cannot read the token" % (env, admits, s["source"], s["source"]))
            held = gh_json("api", "repos/%s/environments/%s/secrets/%s" % (s["repo"], named, s["token"]))
            check(isinstance(held, dict) and held.get("name") == s["token"],
                  "the secret %s (release.promotion.tokenSecret) is held in the environment %s" % (s["token"], env),
                  "the environment %s holds no secret %s (release.promotion.tokenSecret), or it cannot be read: store "
                  "the token of the identity that merges into %s there" % (env, s["token"], s["production"]))
        check(where is None,
              "the secret %s is not also a repository or organization secret, so only the environment's jobs read it" % s["token"],
              "the secret %s is also %s secret, which every branch's workflows read, so the environment fences "
              "nothing: delete that copy" % (s["token"], "a repository" if where == "repository" else "an organization"))
    else:
        check(where is not None,
              "the secret %s (release.promotion.tokenSecret) %s" % (s["token"], "is a repository secret" if where == "repository"
                                                                   else "reaches this repository from the organization"),
              "no secret %s (release.promotion.tokenSecret) reaches this repository, or it cannot be read: store the "
              "token of the identity that merges into %s there (never the workflow's own token, whose merge starts "
              "no deploy)" % (s["token"], s["production"]))
        print("PROMOTION WARNING: release.promotion.environment is not set, so the secret %s reaches every branch's "
              "workflows: anyone who can push a workflow to a branch can merge into %s as the identity it holds. "
              "Fence it: set release.promotion.environment to an environment that admits only %s, store the token "
              "there and delete the %s secret" % (s["token"], s["production"], s["source"], where or "repository"))
    rules = gh_json("api", "repos/%s/rules/branches/%s?per_page=100" % (s["repo"], s["production"]))
    if not isinstance(rules, list):
        check(False, "", "the rules on %s cannot be read" % s["production"])
    else:
        check(any(rule.get("type") == "pull_request" for rule in rules),
              "%s requires a pull request, so nothing pushes it directly" % s["production"],
              "%s requires no pull request (a ruleset's pull_request rule), so a push could move it past every "
              "check; promotion merges only through one" % s["production"])
        named = list(checker().required_checks(rules, tower=True))
        check(bool(named),
              "%s's rules require the checks %s, which the promotion waits for on its pull request"
              % (s["production"], ", ".join(named)),
              "%s's rules require no named status check, so a promotion has nothing to wait for on its pull request "
              "and refuses: name at least one check in a required_status_checks rule on %s" % (s["production"], s["production"]))
        if named and not checker().required_checks(rules):
            # The tested check reads every required check but release-tower on the release's own
            # pull request, so with only that one required it refuses unless a script proves it.
            check(bool(s["tested"]),
                  "%s's rules require only %s, and release.promotion.testedTreeScript proves the release tested"
                  % (s["production"], ", ".join(named)),
                  "%s's rules require only %s, which the tested check does not read on the release's own pull "
                  "request, and release.promotion.testedTreeScript is not set, so every promotion refuses as "
                  "untested: require another check on %s, or set release.promotion.testedTreeScript"
                  % (s["production"], ", ".join(named), s["production"]))
        for rule in rules:
            for need in (pull_request_unsafe(rule) if rule.get("type") == "pull_request" else []):
                check(False, "", "%s's pull request rule requires %s, which the promotion's administrator merge never "
                      "skips, so a promotion that needs that merge (production behind or blocked) refuses: remove it "
                      "from production's pull request rule" % (s["production"], need))
        # The rulesets that stop an ordinary merge: one restricting updates to its bypass list, or
        # one requiring checks on an up-to-date branch (after a promotion, production holds a merge
        # commit the next release commit lacks, so the next promotion's head reads behind).
        stopping = {}
        for rule in rules:
            strict = rule.get("type") == "required_status_checks" and \
                (rule.get("parameters") or {}).get("strict_required_status_checks_policy")
            stopping.setdefault(rule.get("ruleset_id"), set())
            if rule.get("type") == "update" or strict:
                stopping[rule.get("ruleset_id")].add("update" if rule.get("type") == "update" else "up to date")
        for ruleset_id in sorted(r for r in stopping if r):
            ruleset = gh_json("api", "repos/%s/rulesets/%s" % (s["repo"], ruleset_id))
            if not isinstance(ruleset, dict) or not isinstance(ruleset.get("bypass_actors"), list):
                # GitHub returns bypass_actors only to someone who can edit the ruleset.
                check(False, "", "the ruleset id %s cannot be read with its bypass list (it needs admin access)" % ruleset_id)
                continue
            name = "%s (id %s)" % (ruleset.get("name") or "?", ruleset_id)
            admins = [a for a in ruleset["bypass_actors"] if is_admin(a)]
            # An administrator's bypass for pull requests only: "always" would let the identity push
            # or force-push production directly.
            check(not any(a.get("bypass_mode") == "always" for a in admins),
                  "the ruleset %s lets no administrator bypass it outside a pull request" % name,
                  "the ruleset %s lets an administrator bypass it always, not only for a pull request, so the identity "
                  "in %s could push or force-push %s directly: set that bypass to pull requests only"
                  % (name, s["token"], s["production"]))
            if stopping[ruleset_id]:
                check(any(a.get("bypass_mode") == "pull_request" for a in admins),
                      "the ruleset %s lets an administrator merge a pull request past its %s rule"
                      % (name, " and ".join(sorted(stopping[ruleset_id]))),
                      "the ruleset %s lets no administrator merge a pull request past its %s rule, so the identity in %s "
                      "cannot merge the promotion pull request" % (name, " and ".join(sorted(stopping[ruleset_id])), s["token"]))
    tower_bootstrap(s, info)
    # The workflow goes on only when whoever dispatched it holds admin or maintain on the
    # repository, and the release session dispatches it as its own gh identity.
    login = gh_json("api", "user")
    login = login.get("login") if isinstance(login, dict) else None
    held = gh_json("api", "repos/%s/collaborators/%s/permission" % (s["repo"], urllib.parse.quote(login, safe=""))) if login else None
    role = (held.get("role_name") or held.get("permission")) if isinstance(held, dict) else None
    if role is None:
        check(False, "", "the role of %s, the gh identity that dispatches promotions, on %s cannot be read: "
              "whoever dispatches the promotion workflow needs admin or maintain there"
              % (login or "the signed-in user", s["repo"]))
    else:
        check(role in ("admin", "maintain"),
              "%s, the gh identity that dispatches promotions, has %s on %s" % (login, role, s["repo"]),
              "%s, the gh identity that dispatches promotions, has %s on %s, and the promotion workflow goes on "
              "only for someone with admin or maintain: grant it one of those" % (login, role, s["repo"]))
    needs, unreadable = classic_protection(s)
    if unreadable:
        check(False, "", unreadable)
    else:
        check(not needs, "%s has no classic branch protection that requires reviews, checks, linear history or "
              "resolved conversations" % s["production"],
              "%s uses classic branch protection that requires %s; use a ruleset: an administrator's merge passes "
              "classic protection unchecked" % (s["production"], " and ".join(needs)))
    if gaps:
        return say("PROMOTION DOCTOR: GAPS %d" % len(gaps), 1)
    return say("PROMOTION DOCTOR: READY", 0)


def main(argv):
    if argv and argv[0] == "doctor":
        return doctor()
    if argv and argv[0] == "production":
        return production(argv[1:])
    return promote(argv)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
