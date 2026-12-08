#!/usr/bin/env python3
"""Move a one-off's story branch off the release train onto the base branch, and push that one ref.

    python3 train_move.py --branch <branch> --base <baseBranch> --train <train>

A train one-off whose change the train may not carry (deploy configuration, a migration) ships to
the base branch by its own pull request instead (`skills/build-item/references/run-stops.md`). This
is the one call that moves it: fetch origin, read where origin has the branch, rebase the story's
own commits from the train onto the base (`git rebase --onto origin/<base> origin/<train> <branch>`),
then push that one ref with an explicit lease on the tip it read, or plainly when the branch was
never pushed. A branch origin holds commits of that this checkout's does not is refused, never
pushed over. One call, because the lease must name the value read in the same run; and a script,
because a chained shell line is refused in a session nobody watches.

It refuses a protected or merge-only head (`skills/release/references/branch-patterns.md`,
"Protected and merge-only heads"): the base, production and source branches, the train and its
snapshot, a release branch, a `protectedBranches` entry, and an epic or plan integration branch.

The first line printed is the verdict:
  MOVED <branch> <old>..<new>   exit 0  rebased and pushed (<old> is `none` for a first push)
  CONFLICT <branch>             exit 2  the rebase stopped on a conflict and was aborted: a person
  ERROR: <reason>               exit 1  nothing was moved (a refused head, an unreadable config, a rebase
                                        already paused here, a rebase git refused, a failed fetch or push)
A clean move leaves the checkout on the moved branch.
Standard library and git only.
"""
import argparse
import importlib.util
import json
import os
import re
import subprocess
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))


def routing():
    """routing.py beside this file: the one reading of branch patterns."""
    spec = importlib.util.spec_from_file_location("devstride_routing", os.path.join(HERE, "routing.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class Stop(Exception):
    pass


def git(*args, check=True):
    done = subprocess.run(["git"] + list(args), capture_output=True, text=True)
    if check and done.returncode != 0:
        said = (done.stderr.strip() or done.stdout.strip() or "no output").splitlines()[-1]
        raise Stop("git %s failed: %s" % (args[0], said))
    return done


def config(top):
    """The repository's config. One that cannot be read is refused, never read as empty: an empty
    one would drop the configured production, source and protected names from the check below."""
    try:
        with open(os.path.join(top, ".claude", "ds-config.json"), encoding="utf-8") as handle:
            found = json.load(handle)
    except (OSError, ValueError) as error:
        raise Stop(".claude/ds-config.json cannot be read (%s): nothing was moved" % (getattr(error, "strerror", None) or error))
    if not isinstance(found, dict):
        raise Stop(".claude/ds-config.json is not a JSON object: nothing was moved")
    return found


def text(value):
    return value if isinstance(value, str) and value else None


def why_protected(branch, base, train, raw):
    """Why `branch` may not be moved, or None."""
    rules = routing()
    release = raw.get("release") if isinstance(raw.get("release"), dict) else {}
    # Case-blind: on macOS `Develop` is the same local branch as `develop`.
    exact = {name.casefold() for name in (base, train, text(raw.get("baseBranch")) or "develop",
                                          text(release.get("productionBranch")) or "master",
                                          text(release.get("releaseSource")) or "develop",
                                          text(rules.train_section(raw).get("branch"))) if name}
    if branch.casefold() in exact:
        return "%s is a protected branch" % branch
    blind = lambda regex: re.compile(regex.pattern, regex.flags | re.IGNORECASE)
    patterns = [p for p in (raw.get("protectedBranches") or []) if text(p)] if isinstance(raw.get("protectedBranches"), list) else []
    patterns += [p for p in [text(release.get("releaseBranchPattern"))] if p]
    if any(blind(rules.pattern_regex(p)).match(branch) for p in patterns):
        return "%s matches a protected branch pattern" % branch
    for key in ("epicIntegrationBranches", "planIntegrationBranches"):
        template = text((raw.get(key) or {}).get("pattern")) if isinstance(raw.get(key), dict) else None
        if template and blind(rules.template_regex(template, {})).match(branch):
            return "%s is an integration branch: merge-only" % branch
    leaf = branch.rsplit("/", 1)[-1].casefold()
    if leaf.startswith(("epic-", "plan-")) or re.fullmatch(r"(release|support)-train-.+", leaf):
        return "%s is an integration branch or the train's snapshot: merge-only" % branch
    return None


def check_names(branch, base, train):
    """Each name must be a plain branch name: one that starts with `-` would reach git as an option
    (`--exec=<command>` on the rebase runs a command), so it is refused before git sees it."""
    for flag, name in (("--branch", branch), ("--base", base), ("--train", train)):
        if not name or name.startswith("-") or git("check-ref-format", "--branch", name, check=False).returncode != 0:
            raise Stop("%s must be a branch name: %r" % (flag, name))


def rebasing():
    """Whether a rebase is paused in this checkout (its own folder: a linked checkout has one)."""
    for name in ("rebase-merge", "rebase-apply"):
        path = git("rev-parse", "--git-path", name).stdout.strip()
        if path and os.path.isdir(path):
            return True
    return False


def move(branch, base, train):
    top = git("rev-parse", "--show-toplevel").stdout.strip()
    check_names(branch, base, train)
    why = why_protected(branch, base, train, config(top))
    if why:
        raise Stop(why + "; it is never rebased or force-pushed")
    if git("rev-parse", "--verify", "--quiet", "refs/heads/%s" % branch, check=False).returncode != 0:
        raise Stop("%s is not a branch of this checkout" % branch)
    if rebasing():
        raise Stop("a rebase is already paused in this checkout: a person finishes or aborts it first")
    git("fetch", "-q", "origin")
    pushed = git("rev-parse", "--verify", "--quiet", "refs/remotes/origin/%s" % branch, check=False).stdout.strip()
    if pushed and git("merge-base", "--is-ancestor", pushed, branch, check=False).returncode != 0:
        raise Stop("origin's %s holds commits this checkout's branch does not: take them in first" % branch)
    old = git("rev-parse", "refs/heads/%s" % branch).stdout.strip()
    # never `rebase.updateRefs`: only the story branch moves, whatever this machine's git says
    rebased = git("-c", "rebase.updateRefs=false", "rebase", "--onto", "origin/%s" % base, "origin/%s" % train, branch,
                  check=False)
    if rebased.returncode != 0:
        if not rebasing():
            said = (rebased.stderr.strip() or rebased.stdout.strip() or "no output").splitlines()[-1]
            raise Stop("git rebase failed: %s" % said)
        git("rebase", "--abort", check=False)
        return None
    new = git("rev-parse", "HEAD").stdout.strip()
    ref = "refs/heads/%s:refs/heads/%s" % (branch, branch)
    lease = ["--force-with-lease=refs/heads/%s:%s" % (branch, pushed)] if pushed else []
    sent = git("push", *(lease + ["origin", ref]), check=False)
    if sent.returncode != 0:
        # Put the branch back where it was, so the same call can be made again and "nothing was
        # moved" stays true.
        back = git("reset", "-q", "--keep", old, check=False).returncode == 0
        said = (sent.stderr.strip() or sent.stdout.strip() or "no output").splitlines()[-1]
        raise Stop("git push failed: %s; %s" % (said, "the branch is back where it was" if back else
                                                "the branch could not be put back from %s to %s: a person restores it"
                                                % (new[:12], old[:12])))
    return pushed or "none", new


class Parser(argparse.ArgumentParser):
    def error(self, message):
        raise Stop("usage: train_move.py --branch <branch> --base <baseBranch> --train <train>")


def main(argv):
    parser = Parser(prog="train_move.py", add_help=False)
    for name in ("--branch", "--base", "--train"):
        parser.add_argument(name, required=True)
    try:
        a = parser.parse_args(argv)
    except Stop as error:
        print("ERROR: %s" % error)
        return 1
    try:
        moved = move(a.branch, a.base, a.train)
    except (Stop, SystemExit) as error:
        print("ERROR: %s" % (error if isinstance(error, Stop) else "a configured branch pattern cannot be read"))
        return 1
    if moved is None:
        print("CONFLICT %s — the rebase onto origin/%s stopped on a conflict and was aborted: a person resolves it"
              % (a.branch, a.base))
        return 2
    print("MOVED %s %s..%s" % (a.branch, moved[0][:12], moved[1][:12]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
