#!/usr/bin/env python3
"""hooks/merge-guard.py — a speed bump before the git and gh commands that move shared branches.

Two modes, both registered in hooks/hooks.json through hooks/python.sh:

  banner  SessionStart (startup, resume). A few plain lines the agent reads first: the current
          branch, what kind of branch it is and where it lands, an open release pull request into
          the production branch, and how far the release train is ahead of the base branch. It
          reads only and never fetches.
  check   PreToolUse on the shell tool (`Bash`). The hook payload arrives on stdin
          ({"tool_input": {"command": …}, "cwd": …}; a `cmd` list is read too). It refuses:
            - git push to the base or production branch, in any form (with no refspec, where
              push.default sends it), and a push that can reach every branch: --all, --mirror or
              --branches, the matching refspec `:`, a wildcard refspec, or push.default matching;
            - a forced or deleting push to a protected branch: the base, production and release
              source branches, the release train, a release branch, or a `protectedBranches`
              entry. A release branch both the production and base branches already contain may
              be deleted, and so may an abandoned one (the base has its commits and no pull
              request is open on it);
            - a push to a release branch by a session that does not hold the release clearance
              (only with `release.clearance` set, and never under scope `merge-and-deploy`);
            - git merge while on the base or production branch (a --ff-only one excepted);
            - gh pr merge --delete-branch (or -d) of a pull request whose head is protected;
            - gh pr merge into the base branch while a ready release-train pull request is open
              there (merging would restart its tests);
            - gh pr merge into the base branch or the release train of a head carrying a database
              migration whose content has no recorded approval (skills/release/scripts/
              migration-approval.py decides);
            - gh pr merge into the release train of a pull request whose head is not an epic or
              plan integration branch and that changes a `release.releaseBranchFixExclusions`
              path (never, review proof or not: it goes to the base by its own pull request; no
              path is excluded under `release.clearance.scope` single-hop), and
              of a release unit (an epic or plan integration branch) without a settled review
              proof or not pinned to its reviewed head (skills/review/scripts/reviewed-status.py
              verify decides);
            - gh pr merge into the production branch of anything but a release head or a hotfix,
              and of a release head by a session without the release clearance;
            - gh pr ready on a pull request into the train, the base or production whose head
              already has a failed check (never the release-tower check, nor, on the train, one
              named in mergeGuard.trainAdvisoryChecks);
            - gh pr create (and gh api POST pulls) into the production branch (with no --base, the
              repository's default branch, read once from gh) from a head that is
              not a release or hotfix branch, when `release.clearance` is set; from a release head
              without the clearance, unless the scope is `merge-and-deploy`;
            - gh api writes to rulesets or branch protection (unless DEVSTRIDE_RULESET_EDIT=1),
              to pulls/<n>/merge, and to git/refs/heads/<base or production>.
          A request for help (-h, --help) is allowed before anything is looked up. An allow prints
          NOTHING (Codex rejects allow and ask); a refusal prints
          {"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny",
          "permissionDecisionReason": <one paragraph>}} and the reason on stderr.

Config read (the .claude/ds-config.json of the repository each command runs in: the payload's cwd,
followed through `cd`, `pushd` and `git -C` on the line, then `git rev-parse --show-toplevel`; a
`git -C` folder that cannot be known is the current one):
`mergeGuard.enabled` (false, or the whole block null: silent), `mergeGuard.ignoredRepositories`,
`mergeGuard.trainAdvisoryChecks`, `mergeGuard.command`, `baseBranch` (default develop),
`release.productionBranch` (default master),
`release.releaseSource` (default develop), `release.releaseBranchPattern`, `protectedBranches`,
`releaseTrain.branch` (or its old name `supportTrain.branch`), `epicIntegrationBranches.pattern`,
`epicIntegrationBranches.releaseTarget`, `planIntegrationBranches.pattern`,
`release.releaseBranchFixExclusions`, `release.clearance` (its `scope` and `commands.identity`)
and `releaseTower.hotfixPattern` (default */hotfix/**). A key with no registered default that is
not set switches its rule off; the base and production rules always hold, on their defaults. No
.claude/ds-config.json, or mergeGuard.enabled false: nothing is checked and nothing is printed. A
file that is not a JSON object is logged and read as empty (the defaults still hold).

The repository's own extension, `mergeGuard.command`: a shell command run from the repository root
with the mode (`check` or `banner`) appended and the hook payload on stdin, only for the session's
own repository (the payload's cwd): another repository the line reaches is judged by the rules here
alone, and neither its mergeGuard.command nor its clearance identity command is run. For check it
runs only after every rule here allowed, within 10 seconds of its start, once, and a deny JSON it
prints with exit 0 is passed through; for banner
it starts at once, beside this file's own reads, and the lines it printed by its deadline follow
these. Anything else it does (no output, another exit, a timeout) allows and adds nothing.

Release clearance (only with `release.clearance` set): this session's holder comes from
`release.clearance.commands.identity` when the session's own repository names one, else from the plugin's own
`skills/release/scripts/clearance-github.sh identity` (when that refuses an identity the
environment does carry, such as a token with a space, the session is judged not to hold it); it is
compared with the provider's local
record, ${XDG_CACHE_HOME:-~/.cache}/devstride/release-clearance/<owner>__<repo>.json
(skills/release/references/clearance.md, The local record). No network.

FAILS OPEN: one deadline of 25 seconds for the whole run (the hook's timeout is 30), hard
deadlines on every child, and any error, timeout or unreadable answer prints nothing and exits 0,
after one line in ${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/merge-guard.log. Three refuse
instead when they cannot tell: gh pr merge when gh cannot read the pull request (the guard cannot
say where it merges), a release unit's merge onto the train when its review proof cannot be
checked, and the deletion of a protected release branch it cannot prove released or abandoned. The server-side checks and rulesets are the real boundary; this catches honest mistakes.

Switches: DEVSTRIDE_MERGE_GUARD=0 turns both modes off (never to get past a refusal: ask the
owner); DEVSTRIDE_MERGE_GUARD_BANNER=0 turns off the banner only. The contract:
skills/setup/references/merge-guard.md. python3 and the standard library only.
"""

import importlib.util
import json
import os
import re
import shlex
import subprocess
import sys
import threading
import time
from urllib.parse import unquote

sys.dont_write_bytecode = True  # never leave compiled files in the installed plugin

STARTED = time.monotonic()
DEADLINE = 25.0                  # the whole run; the hook's own timeout is 30 seconds
PLUGIN = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPTS = os.path.join(PLUGIN, "skills/build-item/scripts")
REVIEWED_STATUS = os.path.join(PLUGIN, "skills/review/scripts/reviewed-status.py")
MIGRATION_APPROVAL = os.path.join(PLUGIN, "skills/release/scripts/migration-approval.py")
CLEARANCE_IDENTITY = os.path.join(PLUGIN, "skills/release/scripts/clearance-github.sh")
PAYLOAD_LIMIT = 4 * 1048576
LOG_CAP = 200_000
STOP = "Do not retry with DEVSTRIDE_MERGE_GUARD=0."



def log_path():
    cache = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    return os.path.join(cache, "devstride-plugin", "merge-guard.log")


def log(message):
    try:
        path = log_path()
        os.makedirs(os.path.dirname(path), exist_ok=True)
        if os.path.exists(path) and os.path.getsize(path) > LOG_CAP:
            with open(path, "rb") as f:
                tail = f.read()[-LOG_CAP // 2:]
            with open(path, "wb") as f:
                f.write(tail)
        with open(path, "a", encoding="utf-8") as f:
            f.write(time.strftime("%Y-%m-%dT%H:%M:%S ") + message.replace("\n", " ") + "\n")
    except Exception:
        pass


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


try:
    sys.path.insert(0, SCRIPTS)
    import portable  # skills/build-item/scripts/portable.py: process groups, Windows shells, stdin
    routing = _load("merge_guard_routing", os.path.join(SCRIPTS, "routing.py"))  # the branch-patterns rule
except BaseException as error:  # a damaged copy of the plugin: fail open, and say so in the log
    log("load: %s: %s" % (type(error).__name__, error))
    os._exit(0)


def left(deadline):
    return min(deadline, DEADLINE) - (time.monotonic() - STARTED)


def soon(seconds):
    """A deadline `seconds` from now (the others count from the start of the run): for a quick
    local read that may come after a slow one, such as a later command's folder on the same line."""
    return (time.monotonic() - STARTED) + seconds


def run(args, cwd, deadline, stdin=None, env=None):
    """(exit code, stdout) under a hard deadline, counted from the start of this run; the child and
    everything it started are killed on timeout. (None, '') when it is missing, failed to start or
    ran out of time. `env` adds to this process's environment for the child."""
    remaining = left(deadline)
    if remaining <= 0:
        return None, ""
    try:
        p = subprocess.Popen(args, cwd=cwd, stdin=subprocess.DEVNULL if stdin is None else subprocess.PIPE,
                             stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                             env=dict(os.environ, **env) if env else None, **portable.group())
    except (OSError, ValueError):
        return None, ""
    try:
        out, _ = p.communicate(input=stdin, timeout=remaining)
    except subprocess.TimeoutExpired:
        portable.kill_tree(p)
        return None, ""
    return p.returncode, (out or b"").decode("utf-8", "replace")


def start(args, cwd, stdin=None):
    """A child started now and collected later (collect); None when it cannot start."""
    try:
        p = subprocess.Popen(args, cwd=cwd, stdin=subprocess.DEVNULL if stdin is None else subprocess.PIPE,
                             stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, **portable.group())
    except (OSError, ValueError):
        return None
    if stdin is not None:
        # Written from a thread: a child that never reads its input must not hold this run up.
        def feed():
            try:
                p.stdin.write(stdin)
                p.stdin.close()
            except Exception:
                pass
        threading.Thread(target=feed, daemon=True).start()
    return p


def collect(p, deadline, partial=False):
    """(exit code, stdout) of a started child by the deadline. On timeout it is killed; with
    `partial`, what it printed before that still comes back (exit code None)."""
    if p is None:
        return None, ""
    chunks = []

    def drain():
        try:
            for chunk in iter(lambda: p.stdout.read(4096), b""):
                chunks.append(chunk)
        except Exception:
            pass

    reader = threading.Thread(target=drain, daemon=True)
    reader.start()
    try:
        p.wait(timeout=max(0.1, left(deadline)))
    except subprocess.TimeoutExpired:
        portable.kill_tree(p)
        reader.join(1.0)
        return None, b"".join(chunks).decode("utf-8", "replace") if partial else ""
    reader.join(2.0)
    return p.returncode, b"".join(chunks).decode("utf-8", "replace")


# ── where the guard runs, and what the repository configured ──

def repo_root(cwd):
    code, out = run(["git", "rev-parse", "--show-toplevel"], cwd, soon(3.0))
    top = out.strip() if code == 0 else ""
    return top if top and os.path.isdir(top) else None


def section(raw, key):
    value = raw.get(key)
    return value if isinstance(value, dict) else {}


def text(value):
    return value if isinstance(value, str) and value else None


def load_config(root):
    """The configuration the rules read, or None when the guard is off for this repository (no
    .claude/ds-config.json, or mergeGuard false: `enabled: false`, or the block set to null). A
    file that is there but is not a JSON object is logged and read as empty, so the rules whose
    keys have registered defaults (the base and production branches) still hold; a file that
    cannot be opened at all raises, and the run fails open with the reason in the log."""
    path = os.path.join(root, ".claude", "ds-config.json")
    if not os.path.isfile(path):
        return None
    with open(path, "rb") as f:
        data = f.read()
    try:
        raw = json.loads(data.decode("utf-8"))
    except ValueError as error:  # JSONDecodeError and UnicodeDecodeError both
        log("config: %s is not valid JSON (%s); only the registered defaults apply" % (path, error))
        raw = {}
    if not isinstance(raw, dict):
        log("config: %s is not a JSON object; only the registered defaults apply" % path)
        raw = {}
    if "mergeGuard" in raw and raw["mergeGuard"] is None:
        return None
    guard = section(raw, "mergeGuard")
    if guard.get("enabled") is False:
        return None
    release = section(raw, "release")
    clearance = release.get("clearance")
    clearance = clearance if isinstance(clearance, dict) and clearance else None
    try:
        train = text(routing.train_section(raw).get("branch"))
    except SystemExit:  # both releaseTrain and supportTrain: which one wins would be a guess
        log("config: %s names the train under both releaseTrain and supportTrain; the train rules are off" % path)
        train = None
    epic = text(section(raw, "epicIntegrationBranches").get("pattern"))
    plan = text(section(raw, "planIntegrationBranches").get("pattern"))
    epic_target = section(raw, "epicIntegrationBranches").get("releaseTarget")
    base = text(raw.get("baseBranch")) or "develop"
    return {
        "root": root,
        "base": base,
        "production": text(release.get("productionBranch")) or "master",
        "source": text(release.get("releaseSource")) or "develop",
        "release_pattern": text(release.get("releaseBranchPattern")),
        "protected": [p for p in raw.get("protectedBranches") or [] if text(p)]
        if isinstance(raw.get("protectedBranches"), list) else [],
        "train": train,
        "clearance": clearance is not None,
        "tower_merge_only": bool(clearance) and clearance.get("scope") == "merge-and-deploy",
        "identity_command": text(section(clearance or {}, "commands").get("identity")),
        "hotfix_pattern": text(section(raw, "releaseTower").get("hotfixPattern")) or "*/hotfix/**",
        "ignored_repositories": [str(n).lower() for n in guard.get("ignoredRepositories") or []]
        if isinstance(guard.get("ignoredRepositories"), list) else [],
        # none under scope single-hop: the train's pull request is the release, staged before production
        "fix_exclusions": [x for x in release.get("releaseBranchFixExclusions") or [] if text(x)]
        if isinstance(release.get("releaseBranchFixExclusions"), list)
        and not (clearance and clearance.get("scope") == "single-hop") else [],
        "epic_pattern": epic,
        "plan_pattern": plan,
        "units": [p for p in (epic, plan) if p],
        "epic_target": base if epic_target in (None, "baseBranch") else text(epic_target),
        "extension": text(guard.get("command")),
        "train_advisory": [str(n) for n in guard.get("trainAdvisoryChecks") or [] if text(n)]
        if isinstance(guard.get("trainAdvisoryChecks"), list) else [],
    }


# ── matching names (skills/release/references/branch-patterns.md, through routing.py) ──

def matches(name, pattern):
    if not name or not pattern:
        return False
    try:
        return bool(routing.pattern_regex(pattern).match(name))
    except SystemExit:  # routing.py ends the process on a pattern it cannot read
        log("a configured pattern cannot be read: %r" % pattern)
        return False


def matches_any(name, patterns):
    return any(matches(name, p) for p in patterns if p)


def is_unit(name, config):
    """An epic or plan integration branch, by its configured template (every token but a date a
    wildcard), as the release's train check reads it."""
    for template in config["units"]:
        try:
            if name and routing.template_regex(template, {}).match(name):
                return True
        except SystemExit:
            log("a configured integration-branch pattern cannot be read: %r" % template)
    return False


def is_hotfix(name, config):
    return matches(name, config["hotfix_pattern"])


def is_release(name, config):
    """A release head: a release branch by `release.releaseBranchPattern`, or, when no pattern is
    set, the release source itself (the release pull request is then opened from it)."""
    if config["release_pattern"]:
        return matches(name, config["release_pattern"])
    return bool(name) and name == config["source"]


def is_snapshot(name):
    """The release train's snapshot (release-branch.md §1: slug release-train-<date>, or
    support-train-<date> under the train's old name), in the default branchNaming shape
    <prefix>/<date>/<slug>: exactly two folders, so a look-alike name elsewhere is not exempt."""
    return bool(name) and bool(re.fullmatch(r"[^/]+/[^/]+/(release|support)-train-[^/]+", name))


def is_sync(name, config):
    """The sync of production into the release source (release-branch.md §5: slug
    sync-<productionBranch>-into-<releaseSource>, with any suffix a taken name adds), in the same
    <prefix>/<date>/<slug> shape."""
    stem = re.escape("sync-%s-into-%s" % (config["production"], config["source"]))
    return bool(name) and bool(re.fullmatch(r"[^/]+/[^/]+/%s(-[^/]+)?" % stem, name))


def is_protected(name, config):
    """Never force-pushed or deleted: the base, production and source branches, the train, a
    release branch and every protectedBranches entry (branch-patterns.md, Protected)."""
    if name in {config["base"], config["production"], config["source"], config["train"]}:
        return True
    return matches_any(name, config["protected"] + [config["release_pattern"]])


def releases_own(name, config):
    """The release's own pull requests into the base, never held: the train, its snapshot, a release
    branch, the sync from production; and a hotfix."""
    return (bool(name) and name == config["train"]) or is_hotfix(name, config) or is_snapshot(name) \
        or is_sync(name, config) or matches(name, config["release_pattern"])


# ── the release clearance: does THIS session hold it for this repository? ──

def origin_slug(cwd):
    """owner/repo from origin's configured URL, read locally (never rewritten, never the network)."""
    code, out = run(["git", "config", "--get", "remote.origin.url"], cwd, soon(3.0))
    if code != 0:
        return None
    found = re.search(r"[:/]([^/:]+)/([^/]+?)(?:\.git)?/?$", out.strip())
    return "%s/%s" % (found.group(1), found.group(2)) if found else None


NOT_HOLDER = object()   # this session has an identity, but one no clearance record can name
HOLDER_SOURCES = ("CLEARANCE_HOLDER_TOKEN", "DEVSTRIDE_LEASE_TOKEN", "CODEX_THREAD_ID", "CLAUDE_CODE_SESSION_ID")


def session_identity(config):
    """This session's holder: the repository's identity command, else the plugin's built-in one.
    None when the session has no identity (it is not judged); NOT_HOLDER when the built-in
    identity refused one the environment does carry (a token with a space or a `|`, which no claim
    can hold), so the session is judged as not holding the clearance."""
    if config["identity_command"]:
        command = portable.shell(config["identity_command"])
    else:
        command = [portable.bash(), CLEARANCE_IDENTITY, "identity"]
    code, out = run(command, config["root"], soon(8.0))
    lines = out.strip().splitlines()
    if code == 0 and lines and lines[0].strip():
        return lines[0].strip()
    if code is not None and code != 0 and not config["identity_command"] \
            and any(os.environ.get(name) for name in HOLDER_SOURCES):
        return NOT_HOLDER
    return None


def clearance_record(slug):
    cache = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    path = os.environ.get("CLEARANCE_RECORD") or os.path.join(
        cache, "devstride", "release-clearance", slug.replace("/", "__") + ".json")
    try:
        with open(path, encoding="utf-8") as f:
            record = json.load(f)
    except Exception:
        return None
    return record if isinstance(record, dict) else None


def clearance_refusal(cwd, config, what):
    """None when this session holds the clearance, or the guard cannot judge (no identity, no
    origin); else the reason. No network: the provider's record on this machine decides."""
    if not config["clearance"]:
        return None
    slug = os.environ.get("CLEARANCE_REPO") or origin_slug(cwd)
    if not slug:
        log("check: release clearance — origin could not be read; allowed")
        return None
    me = session_identity(config)
    if not me:
        log("check: release clearance — this session has no holder identity; allowed")
        return None
    record = clearance_record(slug)
    if record and record.get("repo") == slug and record.get("holder") == me:
        return None
    if record and record.get("repo") == slug and record.get("holder"):
        where = " ".join(str(x) for x in (record.get("branch"), ("#%s" % record["pr"]) if record.get("pr") else None) if x) \
            or "no branch cut yet"
        who = "held by %s on %s (%s)" % (record.get("user") or "?", record.get("machine") or "?", where)
        return ("Blocked: %s without the release clearance: it is %s, another session. One cleared release at a "
                "time: wait for it to finish, or ask the owner. A hotfix branch is never held. %s" % (what, who, STOP))
    return ("Blocked: %s without the release clearance. Claim it first through /devstride:release, which takes the "
            "clearance (release.clearance) before it touches a release and waits its turn when another session holds it. "
            "A hotfix branch is never held. %s" % (what, STOP))


def production_pr_refusal(head, cwd, config, what):
    """Opening a pull request into production from `head` (None = a shell expression; "" = the
    current branch): a hotfix passes, a release head needs this session's clearance, any other
    head is told to retarget when the repository runs a release tower."""
    if head is None:
        log("check: %s — the head is known only once the line runs (a shell expression, or a branch switched "
            "earlier on the line); allowed" % what)
        return None
    head = (head or current_branch(cwd) or "").split(":")[-1]
    if is_hotfix(head, config):
        return None
    if is_release(head, config):
        return None if config["tower_merge_only"] else clearance_refusal(cwd, config, what)
    if not config["clearance"]:
        return None
    kinds = ("a release branch (%s)" % config["release_pattern"]) if config["release_pattern"] \
        else ("the release source (%s)" % config["source"])
    return ("Blocked: %s from %s. Pull requests into %s come from %s or a hotfix branch (%s); retarget at %s. "
            "Do not claim the release clearance for this." % (what, head or "this branch", config["production"], kinds,
                                                             config["hotfix_pattern"], config["base"]))


# ── reading the command line the way the shell reads it ──

def resolved(word, command):
    """A word as the shell would expand it, read from an assignment in the same command line
    (`B=x; gh pr create --head "$B"`); None when only the shell can know it (unset, or itself
    built by the shell). Words with no expansion come back unchanged."""
    if not word or not re.search(r"[$`]", word):
        return word
    name = re.fullmatch(r"\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?", word)
    found = name and re.findall(r"(?:^|[\s;&|(])(?:export\s+)?%s=([^\s;&|)]+)" % name.group(1), command)
    value = found[-1].strip("'\"") if found else ""
    return None if not value or re.search(r"[$`()]", value) else value


# A wrapper runs the command after it: (its options that take a value, how many plain arguments
# it takes before the command — `timeout 60 git push …`).
WRAPPERS = {
    "sudo": ({"-u", "-g", "-p", "-C", "-D", "-h", "-r", "-t", "-U", "-T"}, 0),
    "env": ({"-u", "-C", "--unset", "--chdir"}, 0),
    "command": (set(), 0),
    "exec": ({"-a"}, 0),
    "nohup": (set(), 0),
    "time": ({"-f", "-o"}, 0),
    "builtin": (set(), 0),
    "timeout": ({"-s", "-k", "--signal", "--kill-after"}, 1),
    "xargs": ({"-a", "-d", "-E", "-e", "-I", "-L", "-l", "-n", "-P", "-R", "-S", "-s", "--arg-file",
               "--delimiter", "--eof", "--replace", "--max-lines", "--max-args", "--max-procs", "--max-chars"}, 0),
    "caffeinate": ({"-t", "-w"}, 0),
}
# Shell keywords that open a command in command position: `if true; then git push …; fi`.
KEYWORDS = {"if", "then", "else", "elif", "do", "while", "until", "!", "{"}
SEPARATORS = {"&&", "||", ";", "|", "&", "(", ")"}
ASSIGNMENT = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*=")
# Marks a subshell's edges in segments(): a `cd` inside `( … )` or `$( … )` ends with it.
OPEN, CLOSE = ["\0("], ["\0)"]


class _Doubt(Exception):
    """The command could not be read with confidence: segments() falls back to the strict reading."""


_WORD_BREAK = " \t\n;&|()<>"
_DELIMITER = re.compile(r"'([A-Za-z0-9_.-]+)'|\"([A-Za-z0-9_.-]+)\"|\\?([A-Za-z0-9_.-]+)")


def _quote_end(text_, i):
    """Index just past the single-quoted string starting at text_[i] == "'"."""
    j = text_.find("'", i + 1)
    if j < 0:
        raise _Doubt
    return j + 1


def _ansi_end(text_, i):
    """Index just past a $'…' string starting at text_[i] == "$" (backslash escapes allowed)."""
    j = i + 2
    while j < len(text_) and text_[j] != "'":
        j += 2 if text_[j] == "\\" else 1
    if j >= len(text_):
        raise _Doubt
    return j + 1


# Deeper nesting than this is read strictly. Each level is read once, so the cost stays linear;
# the cap also keeps Python's recursion limit far away.
MAX_NESTING = 16


def _arith_end(text_, i, subs, depth=0):
    """Index just past the $(( … )) starting at text_[i] == "$". The arithmetic itself runs nothing,
    but a $( ) or backtick inside it does, so those go to subs."""
    parens, j = 2, i + 3
    while j < len(text_) and parens:
        parens += {"(": 1, ")": -1}.get(text_[j], 0)
        j += 1
    if parens:
        raise _Doubt
    subs.extend(_body_substitutions(text_[i + 3: j - 2], depth))
    return j


def _backtick_end(text_, i):
    j = i + 1
    while j < len(text_) and text_[j] != "`":
        j += 2 if text_[j] == "\\" else 1
    if j >= len(text_):
        raise _Doubt
    return j + 1


def _substitution(text_, i, subs, depth=0):
    """Record the $( ) or backtick command at text_[i] — its CODE, heredoc bodies and comments
    removed, so a commit message written as "$(cat <<'EOF' … EOF)" is not read as commands — and
    every substitution nested inside it. Returns the index just past it."""
    if depth >= MAX_NESTING:
        raise _Doubt
    if text_[i] == "`":
        j = _backtick_end(text_, i)
        code, nested, _ = _scan(text_[i + 1: j - 1], depth + 1)
    else:
        # The same reader finds where the $( ) ends, so a heredoc inside it — with its
        # apostrophes, quotes and parentheses — is skipped the way the shell skips it.
        code, nested, j = _scan(text_, depth + 1, start=i + 2, until_paren=True)
    subs.append(code)
    subs.extend(nested)
    return j


def _double_end(text_, i, subs, depth=0):
    """(end, string): the index just past the "…" string at text_[i], and that string with each
    substitution in it replaced by one placeholder — its code goes to subs, and its text (a
    heredoc commit message, with any " in it) must not be read as words."""
    j, out = i + 1, ['"']
    while j < len(text_):
        c = text_[j]
        if c == "\\":
            out.append(text_[j: j + 2])
            j += 2
        elif c == '"':
            out.append('"')
            return j + 1, "".join(out)
        elif text_.startswith("$((", j):
            k = _arith_end(text_, j, subs, depth)
            out.append(text_[j:k])
            j = k
        elif text_.startswith("$(", j) or c == "`":
            j = _substitution(text_, j, subs, depth)
            out.append("$(…)")
        else:
            out.append(c)
            j += 1
    raise _Doubt


def _body_substitutions(body, depth=0):
    """The $( ) and backticks an UNQUOTED heredoc body still runs; its quote marks are just text."""
    subs, j = [], 0
    while j < len(body):
        if body[j] == "\\":
            j += 2
        elif body.startswith("$((", j):
            j = _arith_end(body, j, subs, depth)
        elif body.startswith("$(", j) or body[j] == "`":
            j = _substitution(body, j, subs, depth)
        else:
            j += 1
    return subs


def _scan(text_, depth=0, start=0, until_paren=False):
    """(code, substitutions, end), read the way the shell reads it.

    code is the command with comments and heredoc BODIES removed: a heredoc body is data, not
    commands, and a quoted delimiter (<<'EOF', <<"EOF", <<\\EOF) keeps its body wholly literal.
    substitutions are the $( ) and backtick commands the shell would run — from the code, from
    double-quoted text and from unquoted heredoc bodies, nested ones included — never one inside
    single quotes. With until_paren the reading starts at `start`, inside a $( ), and stops at the
    ) that closes it; end is the index just past that ). Each level is read exactly once.
    Anything that cannot be read with confidence (an unclosed quote, substitution or heredoc)
    raises _Doubt, so a misreading can cost a false deny but never a false allow."""
    code, subs, pending = [], [], []
    parens = 0
    i, n = start, len(text_)
    while i < n:
        c = text_[i]
        if c == "\\":
            code.append(text_[i: i + 2])
            i += 2
        elif c == "'":
            j = _quote_end(text_, i)
            code.append(text_[i:j])
            i = j
        elif text_.startswith("$'", i):
            j = _ansi_end(text_, i)
            code.append(text_[i:j])
            i = j
        elif c == '"':
            j, string = _double_end(text_, i, subs, depth)
            code.append(string)
            i = j
        elif c == "#" and (i == start or (text_[i - 1] in _WORD_BREAK and not (i >= 2 and text_[i - 2] == "\\"))):
            j = text_.find("\n", i)
            i = n if j < 0 else j  # a comment: the shell ignores the rest of the line
        elif text_.startswith("$((", i):
            j = _arith_end(text_, i, subs, depth)
            code.append(text_[i:j])
            i = j
        elif text_.startswith("$(", i) or c == "`":
            j = _substitution(text_, i, subs, depth)
            # The substitution's own code is checked on its own (subs). Here it stands as ONE word,
            # so its text — a heredoc body above all, as in BODY=$(cat <<'EOF' … EOF) — is never
            # read as this command's words.
            code.append('"$(…)"')
            i = j
        elif until_paren and c == "(":
            parens += 1
            code.append(c)
            i += 1
        elif until_paren and c == ")":
            if parens == 0:
                if pending:
                    raise _Doubt  # a heredoc whose body would start after the ) — not read here
                return "".join(code), subs, i + 1
            parens -= 1
            code.append(c)
            i += 1
        elif text_.startswith("<<<", i):
            code.append("<<<")  # a here-string: one word of input, no body
            i += 3
        elif text_.startswith("<<", i):
            j = i + 2
            strip_tabs = j < n and text_[j] == "-"
            j += strip_tabs
            while j < n and text_[j] in " \t":
                j += 1
            k = j
            while k < n and text_[k] not in _WORD_BREAK:
                k += 1
            word = text_[j:k]
            # Only a plain delimiter is read: NAME, 'NAME', "NAME" or \\NAME. Anything else (an escaped
            # space, a substitution, a partly quoted word) is read strictly instead.
            plain = _DELIMITER.fullmatch(word)
            if not plain:
                raise _Doubt
            quoted = word[0] in "'\"\\"
            pending.append((plain.group(1) or plain.group(2) or plain.group(3), quoted, strip_tabs))
            code.append(text_[i:k])
            i = k
        elif c == "\n" and pending:
            code.append("\n")
            i += 1
            for delimiter, quoted, strip_tabs in pending:
                body = []
                while True:
                    if i >= n:
                        raise _Doubt  # the heredoc never closes
                    e = text_.find("\n", i)
                    e = n if e < 0 else e
                    line = text_[i:e]
                    i = min(e + 1, n)
                    if (line.lstrip("\t") if strip_tabs else line) == delimiter:
                        break
                    if not quoted and line.endswith("\\"):
                        raise _Doubt  # the shell joins it to the next line before matching the delimiter
                    body.append(line)
                if not quoted:
                    subs.extend(_body_substitutions("\n".join(body), depth))
            pending = []
        else:
            code.append(c)
            i += 1
    if pending or until_paren:
        raise _Doubt  # an unclosed heredoc, or a $( ) that never closes
    return "".join(code), subs, n


PUNCTUATION = "();<>|&"


def _tokens(text_):
    """Shell words and operator runs. A # comment is already gone from the scanned code; in the
    strict fallback a # must never hide the joined lines after it, so shlex reads no comments.
    An unbalanced quote (only possible in the fallback) must not end the reading either: the
    text is then split on whitespace and operators with EVERY quote mark removed, so a word
    such as HEAD:"main" reads as the shell would pass it. That can only see more commands,
    never fewer."""
    lexer = shlex.shlex(text_, posix=True, punctuation_chars=PUNCTUATION)
    lexer.whitespace_split = True
    lexer.commenters = ""
    try:
        return list(lexer)
    except ValueError:
        unquoted = text_.replace("'", "").replace('"', "")
        return re.findall(r"[^\s();<>|&]+|[();<>|&]+", unquoted)


def segments(command):
    """Each simple command's words, best effort: split on && || ; | & and newlines (quoting
    honoured), with the contents of $( ) and backticks checked as commands of their own. Subshell
    edges come through as OPEN / CLOSE, so check() can scope a `cd` to its subshell."""
    try:
        code, subs, _ = _scan(command)
        texts = [code] + subs
    except Exception:  # _Doubt, or anything unexpected (a RecursionError): never fail open here
        # Read strictly: every line is a command and every $( ) and backtick is one.
        texts = [command] + re.findall(r"\$\(([^()]*)\)", command) + re.findall(r"`([^`]*)`", command)
    out = []
    for n, text_ in enumerate(texts):
        if n:
            out.append(OPEN)
        current = []
        for token in _tokens(text_.replace("\n", " ; ")):
            # shlex groups touching punctuation into one token (`)>`, `);`, `)|`), so every
            # punctuation run ends the command and each ( or ) in it is a subshell edge.
            if token in SEPARATORS or (token and all(c in PUNCTUATION for c in token)):
                if current:
                    out.append(current)
                current = []
                for c in token:
                    if c == "(":
                        out.append(OPEN)
                    elif c == ")":
                        out.append(CLOSE)
            else:
                current.append(token)
        if current:
            out.append(current)
        if n:
            out.append(CLOSE)
    return out


# What moves the folder, by the shell being read. PowerShell's own names move nothing in Bash, and
# Bash's are case-sensitive there (`CD` is /usr/bin/cd, a child process that moves nothing).
BASH_CHANGES_DIR, BASH_POPS_DIR = ("cd", "pushd"), ("popd",)
POWERSHELL_CHANGES_DIR = BASH_CHANGES_DIR + ("chdir", "sl", "set-location", "push-location")
POWERSHELL_POPS_DIR = BASH_POPS_DIR + ("pop-location",)


def changed_dir(words, cwd, previous, powershell=False):
    """The folder after `cd`/`pushd` <words>, or None when the shell's answer cannot be known
    here (a variable, `~user`, a folder that does not exist) — the caller then keeps its folder."""
    if powershell:
        args = [w for w in words[1:] if w.lower() not in ("-path", "-literalpath", "-l", "--")]
        if not args:
            return None   # Windows PowerShell stays put; PowerShell 7 goes home: not known here
    else:
        args = [w for w in words[1:] if w not in ("-L", "-P", "-e", "-@", "--")]
    if not args:
        return os.path.expanduser("~")
    target = args[0]
    if target == "-":
        return previous
    if re.search(r"[$`*?]", target) or (target.startswith("~") and not re.match(r"~(/|$)", target)):
        return None
    path = os.path.normpath(os.path.join(cwd, os.path.expanduser(target)))
    return path if os.path.isdir(path) else None


def strip_prefix(words):
    """The words from the real program on: leading assignments, shell keywords and wrappers (with
    their options and arguments) skipped. Only in command position — `git commit -m then` keeps
    its `then`."""
    i = 0
    while i < len(words):
        word = words[i]
        if ASSIGNMENT.match(word) or word in KEYWORDS:
            i += 1
        elif word in WRAPPERS:
            value_flags, positional = WRAPPERS[word]
            i += 1
            while i < len(words) and words[i].startswith("-") and words[i] != "-":
                if words[i] == "--":
                    i += 1
                    break
                i += 2 if words[i] in value_flags else 1
            i += positional
        else:
            break
    return words[i:]


def program_name(word):
    """The program a command word runs: its last path part in lower case (macOS, Windows and
    PowerShell find `Git` as `git`), with a Windows `.exe` removed."""
    name = re.split(r"[\\/]", word)[-1].lower()
    return name[:-4] if name.endswith(".exe") else name


def asks_help(args):
    """`-h` or `--help` as the line's only option (`git push -h`, `gh pr merge 77 --help`): the
    command only prints its help. Beside another option it may be that option's value
    (`git push -o -h …`, `gh pr merge -t --help …`), and the command is judged as usual."""
    options = [a for a in args if a.startswith("-")]
    return len(options) == 1 and options[0] in ("-h", "--help")


def git_parts(words, cwd, command=""):
    """(cwd for this git, subcommand, its args): -C dir, -c k=v and other global options skipped.
    A -C folder is read as the shell would pass it (a leading ~, a variable set earlier on the line);
    one that still cannot be known, or does not exist, leaves the current folder in place."""
    i, here = 1, cwd
    while i < len(words) and words[i].startswith("-"):
        if words[i] in ("-C", "-c", "--git-dir", "--work-tree", "--namespace") and i + 1 < len(words):
            if words[i] == "-C":
                target = resolved(words[i + 1], command)
                if target and re.match(r"~(/|$)", target):
                    target = os.path.expanduser(target)
                path = os.path.normpath(os.path.join(here, target)) if target and not target.startswith("~") else None
                if path and os.path.isdir(path):
                    here = path
                else:
                    log("check: git -C %r — the folder cannot be known here; judged in the current folder" % words[i + 1])
            i += 2
        else:
            i += 1
    return here, (words[i] if i < len(words) else ""), words[i + 1:]


def current_branch(cwd):
    code, out = run(["git", "symbolic-ref", "--quiet", "--short", "HEAD"], cwd, soon(4.0))
    return out.strip() if code == 0 else None


# git push's long options (git push -h), each also as --no-<name>: git takes any prefix that only one
# of them starts with (--del is --delete), and these take their value as the next word.
PUSH_LONG = ("verbose", "quiet", "repo", "all", "branches", "mirror", "delete", "tags", "dry-run", "porcelain", "force",
             "force-with-lease", "force-if-includes", "recurse-submodules", "thin", "receive-pack", "exec",
             "set-upstream", "progress", "prune", "verify", "follow-tags", "signed", "atomic", "push-option", "ipv4", "ipv6")
PUSH_NAMES = PUSH_LONG + tuple("no-" + n for n in PUSH_LONG)
PUSH_VALUES = {"repo", "receive-pack", "exec", "push-option", "recurse-submodules"}
PUSH_SHORT = {"f": "force", "d": "delete", "u": "set-upstream", "n": "dry-run", "q": "quiet", "v": "verbose"}


def push_options(args):
    """(long option names, positional words) of a git push, read as git reads them: bundled short
    flags (-fu is -f -u; in -oVALUE the rest of the word is -o's value) and unique prefixes of long
    options. A value is never read as the remote or a branch."""
    names, positional, i = [], [], 0
    while i < len(args):
        a = args[i]
        i += 1
        if a == "--":
            positional += args[i:]
            break
        if a.startswith("--"):
            name, eq, _ = a[2:].partition("=")
            found = [n for n in PUSH_NAMES if n.startswith(name)] if name not in PUSH_NAMES else [name]
            name = found[0] if len(found) == 1 else name
            names.append(name)
            if name in PUSH_VALUES and not eq:
                i += 1
        elif a.startswith("-") and a != "-":
            for k, c in enumerate(a[1:]):
                if c == "o":
                    names.append("push-option")
                    i += k == len(a) - 2   # -o at the end of the word: its value is the next word
                    break
                names.append(PUSH_SHORT.get(c, c))
        else:
            positional.append(a)
    return names, positional


def push_destinations(args, cwd):
    """[(destination branch, forced, deleted)] for a git push, plus a reason when it cannot tell."""
    names, positional = push_options(args)
    force = any(n in ("force", "force-with-lease", "force-if-includes") for n in names)
    delete = "delete" in names
    if any(n in ("all", "mirror", "branches") for n in names):
        return None, "with --all, --mirror or --branches pushes every branch at once"
    refspecs = positional[1:]
    if not refspecs and "tags" in names:
        return [], None  # --tags with no refspec pushes the tags alone, never a branch
    if not refspecs:
        # Where a push with no refspec goes is push.default's answer (unset is simple: the current
        # branch, and git refuses when its upstream has another name).
        code, out = run(["git", "config", "--get-regexp", r"^(push\.default|remote\..*\.push)$"], cwd, soon(4.0))
        mode, mapped = "", []
        for line in out.splitlines() if code == 0 else []:
            key, _, value = line.partition(" ")
            if key == "push.default":
                mode = value.strip().lower()   # the last one wins, as in git
            else:
                mapped.append(key)
        if mapped:
            log("check: git push with no refspec — %s set; judged by push.default alone" % ", ".join(mapped))
        if mode == "nothing":
            return [], None
        if mode == "matching":
            return None, "with push.default set to matching pushes every branch that also exists on the remote"
        dst = None
        if mode in ("upstream", "tracking"):
            code, out = run(["git", "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"], cwd, soon(4.0))
            upstream = out.strip() if code == 0 else ""
            dst = upstream.split("/", 1)[1] if "/" in upstream else None
        dst = dst or current_branch(cwd)
        return ([(dst, force, delete)] if dst else []), None
    found = []
    for spec in refspecs:
        plus = spec.startswith("+")
        spec = spec[1:] if plus else spec
        if spec == ":":
            return None, "with the matching refspec ':' pushes every branch that also exists on the remote"
        src, colon, dst = spec.partition(":")
        where = dst if colon else src
        # Only a wildcard under refs/tags/ is known to touch no branch: refs/*, refs/he* and a bare
        # pattern can all reach refs/heads/.
        if "*" in where and not where.startswith("refs/tags/"):
            return None, "with the wildcard refspec %s pushes every branch it matches" % spec
        if not colon:
            dst = src
        if dst in ("HEAD", "@"):
            dst = current_branch(cwd) or dst
        dst = re.sub(r"^refs/heads/", "", dst)
        found.append((dst, force or plus, delete or (bool(colon) and not src)))
    return found, None


def released(cwd, branch, config):
    """A release branch both the production branch and the base already contain (local refs)."""
    if not matches(branch, config["release_pattern"]):
        return False
    for into in (config["production"], config["base"]):
        code, _ = run(["git", "merge-base", "--is-ancestor", "refs/remotes/origin/%s" % branch,
                       "refs/remotes/origin/%s" % into], cwd, soon(4.0))
        if code != 0:
            return False
    return True


# origin on github.com itself, in the three forms git writes; nothing else names a repository gh may ask.
GITHUB_ORIGIN = re.compile(r"(?:https://github\.com/|ssh://git@github\.com/|git@github\.com:)([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+?)(?:\.git)?/?")


def abandoned(cwd, branch, config, remote):
    """A release branch no release is running on, whose commits the base already has.

    A cut that was abandoned (made by mistake, or replaced by a later cut) never reaches the
    production branch, so released() never lets it go. Deleting it loses nothing once the base
    contains the branch's CURRENT tip on origin (read live), and nothing is in flight when no open
    pull request is headed by it or targets it, asked of origin's own GitHub repository by name.
    Only origin. Anything this cannot prove keeps the deletion blocked."""
    if remote != "origin" or not matches(branch, config["release_pattern"]):
        return False
    code, url = run(["git", "config", "--get", "remote.origin.url"], cwd, 4.0)
    found = GITHUB_ORIGIN.fullmatch(url.strip()) if code == 0 else None
    if not found:
        return False
    repo = "github.com/%s" % found.group(1)
    code, out = run(["git", "ls-remote", "--heads", "origin", "refs/heads/%s" % branch], cwd, 5.0)
    tip = out.split()[0] if code == 0 and out.split() else ""
    if not re.fullmatch(r"[0-9a-f]{40}", tip):
        return False
    code, _ = run(["git", "merge-base", "--is-ancestor", tip, "refs/remotes/origin/%s" % config["base"]], cwd, 6.0)
    if code != 0:
        return False
    for side in ("--head", "--base"):
        code, out = run(["gh", "pr", "list", "--repo", repo, side, branch, "--state", "open", "--json", "number"], cwd, 7.0)
        if code != 0:
            return False
        try:
            if json.loads(out) != []:
                return False
        except ValueError:
            return False
    return True


# ── gh pr merge, ready and create; gh api ──

# Where gh says a pull request lives: its own answer holds for a number, a URL, -R, GH_REPO or the folder.
# The host is github.com or a GitHub Enterprise Server host, which the gh calls about it are given (GH_HOST).
PULL_REQUEST_URL = re.compile(r"https://([A-Za-z0-9.-]+(?::[0-9]+)?)/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)/pull/[0-9]+")
TRAIN_TITLES = ("Release train:", "Support train:")   # release-branch.md §1, and the train's old name
FULL_SHA = re.compile(r"[0-9a-f]{40}")


def ignored(pr, config):
    found = PULL_REQUEST_URL.fullmatch(str(pr.get("url") or ""))
    return bool(found) and found.group(2).lower() in config["ignored_repositories"]


def host_env(host):
    """GH_HOST for a pull request on a GitHub Enterprise Server host; None (nothing added) on github.com."""
    return {"GH_HOST": host} if host and host.lower() != "github.com" else None


def train_tests_refusal(pr, head, which, repository, cwd, config):
    """None to allow, else the reason: a merge into the base while a release-train pull request is
    open and ready there restarts that pull request's tests. The release's own merges are never
    held, nor is a hotfix. When gh cannot answer, the merge is allowed and logged."""
    if not config["train"] or releases_own(head, config):
        return None
    code, out = run(["gh", "pr", "list"] + repository + ["--base", config["base"], "--state", "open", "--search",
                    'in:title "%s"' % TRAIN_TITLES[0], "--json", "number,title,isDraft", "--limit", "20"], cwd, 11.0)
    try:
        listed = json.loads(out) if code == 0 else None
    except ValueError:
        listed = None
    if not isinstance(listed, list):
        log("check: gh pr merge — gh could not list the open release-train pull requests; allowed")
        return None
    # The search is GitHub's best match; the title's START is the rule, never a substring.
    running = [p["number"] for p in listed
               if isinstance(p, dict) and isinstance(p.get("number"), int)
               and str(p.get("title") or "").startswith(TRAIN_TITLES)
               and p.get("isDraft") is False and p["number"] != pr.get("number")]
    if not running:
        return None
    return ("Blocked: gh pr merge %s into %s. Release-train pull request #%d is open and ready there, and merging "
            "into %s now would restart its tests; wait until #%d merges, then merge this. Ask the owner if it "
            "cannot wait. %s" % (which, config["base"], running[0], config["base"], running[0], STOP))


def reviewed(sha, number, base, slug, root, deadline, host=None):
    """(exit code, last line) of the plugin's own `reviewed-status.py verify`, run against `slug`."""
    code, out = run([sys.executable, "-I", "-B", REVIEWED_STATUS, "verify", sha, "--pr", str(number), "--base", base],
                    root, deadline, env=dict({"GH_REPO": slug}, **(host_env(host) or {})))
    return code, (out.strip().splitlines() or [""])[-1]


def train_proof_refusal(pr, head, which, cwd, config, slug, host=None):
    """None to allow, else the reason: a pull request that is not an epic or plan integration branch
    and carries a release.releaseBranchFixExclusions path (a migration, deploy configuration) never
    merges onto the train, review proof or not: the release refuses it there, so it goes to the
    release source by its own pull request. The plugin's merge gate applies the same rule. A speed
    bump: when gh cannot list the files, the merge is allowed and logged."""
    exclusions, number = config["fix_exclusions"], pr.get("number")
    if not exclusions:
        return None
    if not slug or not isinstance(number, int):
        log("check: gh pr merge into the train — the pull request's repository or number is unknown; allowed")
        return None
    # Both names of a renamed file: moving a migration out of its directory still changes it.
    code, out = run(["gh", "api", "--paginate", "repos/%s/pulls/%d/files?per_page=100" % (slug, number),
                     "--jq", ".[] | .filename, (.previous_filename // empty)"], cwd, 11.0, env=host_env(host))
    if code != 0:
        log("check: gh pr merge into the train — gh could not list #%d's files; allowed" % number)
        return None
    touched = next((path for path in out.split("\n") if path and matches_any(path, exclusions)), None)
    if touched is None:
        return None
    return ("Blocked: gh pr merge %s into %s. It changes %s (release.releaseBranchFixExclusions), and its head %s "
            "is not an epic or plan integration branch, so the release would refuse it on the train even with a "
            "review proof. Merge it to %s through its own pull request instead. %s"
            % (which, config["train"], touched, head or "(unknown)", config["base"], STOP))


def release_unit_refusal(pr, head, which, config, slug, pinned, host=None):
    """None to allow, else the reason: a pull request into the train headed by a release unit (an
    epic or plan integration branch, by its configured name) merges only when the plugin's
    `reviewed-status.py verify <head> --pr <n> --base <train>` prints REVIEWED, and only pinned to
    that head (`--match-head-commit <sha>`, a literal SHA: the guard runs before the command line
    does, so an unpinned merge after a push in the same line would land a head nobody verified).

    Unlike the other train rules this one does NOT fail open: a proof that cannot be checked (an
    unreadable pull request, GitHub not answering, an answer that is neither REVIEWED nor
    UNREVIEWED) is refused as "cannot verify". Every other merge is untouched by it."""
    number, sha = pr.get("number"), str(pr.get("headRefOid") or "")
    why = None
    if not isinstance(number, int) or not FULL_SHA.fullmatch(sha) or not slug:
        why = "gh did not give the pull request's number, head commit and repository"
    elif not os.path.isfile(REVIEWED_STATUS):
        why = "this copy of the plugin has no reviewed-status.py"
    else:
        code, line = reviewed(sha, number, config["train"], slug, config["root"], 20.0, host)
        if code == 0 and line.startswith("REVIEWED %s " % sha):
            if pinned == sha:
                return None
            return ("Blocked: gh pr merge %s into %s. Its head %s is a release unit and its reviewed head is %s, but the "
                    "merge is %s, so GitHub could merge a later commit nobody reviewed. Pin it to the reviewed head, "
                    "written out in full: gh pr merge %d --repo %s --merge --match-head-commit %s. %s"
                    % (which, config["train"], head, sha[:12],
                       ("pinned to " + str(pinned)[:12]) if pinned else "not pinned to it", number,
                       slug if not host_env(host) else "%s/%s" % (host, slug), sha, STOP))
        if code == 2 and line.startswith("UNREVIEWED "):
            return ("Blocked: gh pr merge %s into %s. Its head %s is a release unit (an epic or plan integration branch) "
                    "and its head commit %s has no settled review proof for #%d into %s (%s). Without it the release "
                    "that carries it reviews the whole unit again. Run /devstride:review %d instead: its last step "
                    "records the proof once every finding is settled and the checks are green, then it merges through "
                    "the plugin's merge gate. Never record the proof by hand for a review that has not settled. Ask "
                    "the owner if it cannot wait. %s"
                    % (which, config["train"], head, sha[:12], number, config["train"], line[len("UNREVIEWED "):][:160],
                       number, STOP))
        why = "reviewed-status.py gave no verdict (exit %s)" % code
        # Its raw output goes to the log only: the refusal never repeats text it did not write.
        log("check: gh pr merge into the train — release unit %s: reviewed-status.py printed %r" % (head, line[:200]))
    log("check: gh pr merge into the train — release unit %s: %s; denied" % (head, why))
    return ("Blocked: gh pr merge %s into %s. Its head %s is a release unit (an epic or plan integration branch), and "
            "the guard could not verify its settled review proof: %s. A release unit never merges onto %s unchecked. "
            "Run /devstride:review %s instead (its merge gate checks the proof itself), or retry once GitHub answers; "
            "ask the owner if it cannot wait. %s"
            % (which, config["train"], head, why, config["train"], number if isinstance(number, int) else "<n>", STOP))


def migration_refusal(pr, base, head, which, config):
    """None to allow, else the reason: the head carries a new or changed migration whose content
    has no recorded approval, and merging it would put it on the train or the base branch, where
    the next release would stop for that answer. The plugin's migration-approval.py decides; this
    only runs it. The release's own pull requests and hotfixes are never held, content already on
    the train or in production is never asked about again, and anything that cannot be read fails
    open: the merge gate and the release's own check are the controls."""
    if releases_own(head, config):
        return None
    root, sha = config["root"], str(pr.get("headRefOid") or "")
    if not FULL_SHA.fullmatch(sha) or not os.path.isfile(MIGRATION_APPROVAL):
        return None

    def here(ref, deadline=10.0):
        return run(["git", "-C", root, "cat-file", "-e", "%s^{commit}" % ref], root, deadline)[0] == 0

    if not here(sha):
        run(["git", "-C", root, "fetch", "-q", "--no-tags", "--no-write-fetch-head", "origin", sha], root, 16.0)
        if not here(sha, 18.0):
            log("check: gh pr merge — the head %s is not in this checkout and could not be fetched; migrations not checked, allowed" % sha[:12])
            return None
    if not here("origin/%s" % base, 18.0):
        log("check: gh pr merge — origin/%s is not in this checkout; migrations not checked, allowed" % base)
        return None
    already = [b for b in ((config["train"] if base == config["base"] else None), config["production"])
               if b and b != base and here("origin/%s" % b, 18.0)]
    code, out = run([sys.executable, "-I", "-B", MIGRATION_APPROVAL, "check", "--base", "origin/%s" % base, "--head", sha]
                    + [w for b in already for w in ("--already", "origin/%s" % b)], root, 20.0)
    # Refused only on the check's own readable answer. Exit 2 alone proves nothing: a script that
    # does not know an option, or a file python cannot open, exits 2 too.
    try:
        answer = json.loads(out) if code == 2 else None
    except ValueError:
        answer = None
    unapproved = answer.get("unapproved") if isinstance(answer, dict) and answer.get("approved") is False else None
    unapproved = [u for u in unapproved if isinstance(u, dict)] if isinstance(unapproved, list) else []
    if not unapproved:
        if code != 0:
            log("check: gh pr merge — migration-approval.py gave no readable answer (exit %s); allowed" % code)
        return None
    named = ", ".join("%s (%s)" % (u.get("path"), u.get("status")) for u in unapproved[:6])
    more = ", and %d more" % (len(unapproved) - 6) if len(unapproved) > 6 else ""
    by_hand = [str(u.get("path")) for u in unapproved if u.get("status") in ("deleted", "not-a-file")]
    both = [str(u.get("path")) for u in unapproved if u.get("status") == "changed-on-both"]
    hand = (" %s cannot be approved by content (deleted, or not a plain file): the owner merges that pull request "
            "themselves." % ", ".join(by_hand[:3])) if by_hand else ""
    refresh = (" %s would land with content %s itself does not hold, because %s changed it too: merge %s into %s "
               "first, then the approval is recorded for the result." % (", ".join(both[:3]), head, base, base, head)) if both else ""
    # Like the review proof, the refusal never names the command or the setting that records an
    # approval: a blocked agent handed them could record a yes nobody gave.
    return ("Blocked: gh pr merge %s into %s. Its head carries a database migration with no recorded approval for its "
            "content: %s%s. A new or changed migration is approved by content before it joins %s, so no release ever "
            "waits for that answer: the owner approves this content (or a standing yes the repository records covers "
            "it), the approval is recorded on the branch under the devstride plugin's migration approval rule, and "
            "then the merge goes ahead. A relayed yes never counts.%s%s Ask the owner if this is a deliberate "
            "exception. %s" % (which, base, named, more, base, refresh, hand, STOP))


def gh_pr_merge(args, cwd, config, command=""):
    """None to allow, else the reason to deny."""
    view = ["gh", "pr", "view"]
    target, pinned = None, None   # pinned: --match-head-commit, the head GitHub must still have
    delete = False                # --delete-branch: the head branch goes once the merge lands
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--disable-auto":
            return None   # turning auto-merge off never merges anything
        if a == "--delete-branch" or re.fullmatch(r"-[mrs]*d[dmrs]*", a) \
                or re.fullmatch(r"--delete-branch=(1|t|T|true|TRUE|True)", a):
            delete = True
        if a in ("-R", "--repo") and i + 1 < len(args):
            view += [a, args[i + 1]]
            i += 2
            continue
        if a == "--match-head-commit" and i + 1 < len(args):
            pinned = args[i + 1]
        elif a.startswith("--match-head-commit="):
            pinned = a.split("=", 1)[1]
        if a in ("--match-head-commit", "-b", "--body", "-F", "--body-file", "-t", "--subject", "-A", "--author-email") \
                and i + 1 < len(args):
            i += 2
            continue
        if a.startswith("--repo="):
            view.append(a)
        elif not a.startswith("-") and target is None:
            target = a
        i += 1
    repository = view[3:]  # the -R/--repo words, for the one other question asked of the same repository
    if target:
        # A shell variable (`PR=31; gh pr merge "$PR"`) is read from an assignment on the same line;
        # when there is none only the shell knows it, and the guard allows.
        target = resolved(target, command)
        if target is None:
            log("check: gh pr merge with an unresolved shell expression — allowed")
            return None
        view.append(target)
    # This answer decides where the merge goes and is the one read that refuses when it fails, so it
    # gets the longest wait of the reads here (GitHub can be slow) and the rules after it the rest.
    code, out = run(view + ["--json", "baseRefName,headRefName,headRefOid,labels,url,number"], cwd, 8.0)
    try:
        pr = json.loads(out) if code == 0 else None
    except ValueError:
        pr = None
    if not isinstance(pr, dict) or not pr:
        return ("Blocked: gh pr merge. The guard cannot tell where this pull request merges (gh could not read it). "
                "Run the merge from a terminal, or ask the owner.")
    if ignored(pr, config):
        return None
    found = PULL_REQUEST_URL.fullmatch(str(pr.get("url") or ""))
    host, slug = (found.group(1), found.group(2)) if found else (None, None)
    base, head = str(pr.get("baseRefName") or ""), str(pr.get("headRefName") or "")
    which = "#" + target if target and target.isdigit() else "this pull request"
    if delete and is_protected(head, config):
        return ("Blocked: gh pr merge %s --delete-branch. Its head %s is a protected branch, which is never deleted "
                "by hand; merge without --delete-branch. %s" % (which, head, STOP))
    if base == config["base"]:
        return (train_tests_refusal(pr, head, which, repository, cwd, config)
                or migration_refusal(pr, base, head, which, config))
    if config["train"] and base == config["train"]:
        if is_unit(head, config):
            # The migration check first: it fails open when time runs out, the proof check fails
            # closed, so a slow GitHub can only ever cost the proof check its time.
            return (migration_refusal(pr, base, head, which, config)
                    or release_unit_refusal(pr, head, which, config, slug, pinned, host))
        return (train_proof_refusal(pr, head, which, cwd, config, slug, host)
                or migration_refusal(pr, base, head, which, config))
    if base == config["production"]:
        if is_hotfix(head, config):
            return None
        if is_release(head, config):
            return clearance_refusal(cwd, config, "gh pr merge %s into %s (a release)" % (which, base))
        kinds = ("a release branch (%s)" % config["release_pattern"]) if config["release_pattern"] \
            else ("the release source (%s)" % config["source"])
        return ("Blocked: gh pr merge %s into %s. Only %s or a hotfix branch (%s) merges into %s, through "
                "/devstride:release with the owner's go-ahead." % (which, base, kinds, config["hotfix_pattern"], base))
    return None


# A check that has finished badly. Pending, skipped, neutral and success never hold a pull request,
# and nor does a cancelled one: a newer run cancels runs on the same head, and a cancelled run says
# nothing about the code.
FAILED_CONCLUSIONS = {"FAILURE", "TIMED_OUT", "ACTION_REQUIRED", "STARTUP_FAILURE"}
FAILED_STATES = {"FAILURE", "ERROR"}


def failed_checks(rollup):
    """The names of the checks whose LATEST report on the head failed. GitHub lists every run of a
    check, so a failed run that was re-run (or a run a newer one cancelled) is not the verdict:
    the newest per check is."""
    latest = {}
    for entry in rollup:
        if not isinstance(entry, dict):
            continue
        if entry.get("__typename") == "StatusContext":
            name, failed = str(entry.get("context") or ""), str(entry.get("state") or "").upper() in FAILED_STATES
        else:
            name, failed = str(entry.get("name") or ""), str(entry.get("conclusion") or "").upper() in FAILED_CONCLUSIONS
        key = (str(entry.get("workflowName") or ""), name)
        started = str(entry.get("startedAt") or "")
        if name and (key not in latest or started >= latest[key][0]):
            latest[key] = (started, failed)
    return sorted({name for (_, name), (_, failed) in latest.items() if failed})


def gh_pr_ready(args, cwd, config, command=""):
    """None to allow, else the reason: marking a pull request ready is what starts its full cloud
    tests, so one into the train, the base or production is not marked ready while a check already
    reported on its head has failed. Fails open: when gh cannot answer, the command runs (logged)."""
    view = ["gh", "pr", "view"]
    target = None
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--undo":
            return None
        if a in ("-R", "--repo") and i + 1 < len(args):
            view += [a, args[i + 1]]
            i += 2
            continue
        if a.startswith("--repo="):
            view.append(a)
        elif not a.startswith("-") and target is None:
            target = a
        i += 1
    if target:
        target = resolved(target, command)
        if target is None:
            log("check: gh pr ready with an unresolved shell expression — allowed")
            return None
        view.append(target)
    code, out = run(view + ["--json", "baseRefName,statusCheckRollup,url"], cwd, 3.5)
    try:
        pr = json.loads(out) if code == 0 else None
    except ValueError:
        pr = None
    if not isinstance(pr, dict) or not isinstance(pr.get("statusCheckRollup"), list):
        log("check: gh pr ready — gh could not read the pull request's checks; allowed")
        return None
    if ignored(pr, config):
        return None
    base = pr.get("baseRefName")
    if not base or base not in (config["train"], config["base"], config["production"]):
        return None
    # The release tower's own check judges where a pull request stands in the queue, not its code
    # (red by design while another release is ahead), so it never holds the flip; nor, on the
    # train, does a check the repository names as advice there (mergeGuard.trainAdvisoryChecks).
    standing = {"release-tower"} | (set(config["train_advisory"]) if base == config["train"] else set())
    failed = [name for name in failed_checks(pr["statusCheckRollup"]) if name not in standing]
    if not failed:
        return None
    which = "#" + target if target and target.isdigit() else "this pull request"
    names = ", ".join(failed[:5]) + (" and %d more" % (len(failed) - 5) if len(failed) > 5 else "")
    return ("Blocked: gh pr ready %s into %s. %d check(s) already failed on it (%s), and marking it ready would start "
            "the full cloud tests on a pull request that cannot merge; fix the failure or re-run the check first. %s"
            % (which, base, len(failed), names, STOP))


def default_branch(repository, cwd):
    """The repository's default branch, which gh pr create targets when no base is given (the -R
    repository, else the folder's); None when gh cannot say."""
    code, out = run(["gh", "repo", "view"] + repository + ["--json", "defaultBranchRef", "--jq",
                                                           ".defaultBranchRef.name"], cwd, soon(6.0))
    name = out.strip() if code == 0 else ""
    return name if name and not re.search(r"\s", name) else None


# gh pr create's options that take a value: where the pull request goes, and the rest, whose values
# (a title or body starting with -B, say) are never read as options.
PR_CREATE_VALUES = {"-B": "base", "--base": "base", "-H": "head", "--head": "head", "-R": "repo", "--repo": "repo"}
PR_CREATE_VALUES.update((flag, "other") for flag in (
    "-t", "--title", "-b", "--body", "-F", "--body-file", "-a", "--assignee", "-l", "--label", "-m", "--milestone",
    "-p", "--project", "-r", "--reviewer", "-T", "--template", "--recover"))


def gh_pr_create(args, cwd, config, command="", branch_moved=False):
    """None to allow, else the reason: a pull request opened into production. The base is --base/-B,
    else the repository's default branch. The head is --head/-H, else the current branch — unless an
    earlier command on the same line switched branches (`git switch release/… && gh pr create`), when
    only the shell knows it: allowed and logged."""
    values = {}
    i = 0
    while i < len(args):
        a = args[i]
        i += 1
        # --base=x and -Bx carry their value in the word; --base and -B take the next word.
        flag, attached, value = a.partition("=") if a.startswith("--") else (a[:2], a[2:], a[2:])
        key = PR_CREATE_VALUES.get(flag)
        if key and not attached and i < len(args):
            value = args[i]
            i += 1
        if key in ("base", "head", "repo"):
            values[key] = value
    base, head = values.get("base"), values.get("head")
    repository = [values["repo"]] if values.get("repo") else []
    if base is None:
        # Only a rule that can refuse needs the answer: with no release.clearance nothing here does.
        if not config["clearance"]:
            return None
        base = default_branch(repository, cwd)
        if base is None:
            log("check: gh pr create with no --base — gh could not read the default branch; allowed")
            return None
    if resolved(base, command) != config["production"]:
        return None
    implicit = None if branch_moved else ""
    return production_pr_refusal(resolved(head, command) if head else implicit, cwd, config,
                                 "gh pr create into %s" % base)


GH_API_VALUE_FLAGS = {"-X", "--method", "-H", "--header", "-q", "--jq", "-t", "--template", "-p", "--preview",
                      "--hostname", "--cache", "-f", "-F", "--field", "--raw-field", "--input"}


def fields_named(args, name):
    """The values of -f/-F/--field/--raw-field NAME=VALUE arguments of a gh api call."""
    values = []
    for i, a in enumerate(args):
        if a in ("-f", "-F", "--field", "--raw-field") and i + 1 < len(args) and args[i + 1].startswith(name + "="):
            values.append(args[i + 1].split("=", 1)[1])
        elif a.startswith(("--field=", "--raw-field=")) and a.split("=", 1)[1].startswith(name + "="):
            values.append(a.split("=", 2)[2])
    return values


def gh_api(args, cwd, config, inline=None, command=""):
    """None to allow, else the reason to deny. Value-taking flags are skipped, so a header value is
    never mistaken for the path."""
    method, has_fields, path = None, False, None
    i = 0
    while i < len(args):
        a = args[i]
        if a in GH_API_VALUE_FLAGS and i + 1 < len(args):
            if a in ("-X", "--method"):
                method = args[i + 1].upper()
            if a in ("-f", "-F", "--field", "--raw-field", "--input"):
                has_fields = True
            i += 2
            continue
        if a.startswith("--method="):
            method = a.split("=", 1)[1].upper()
        elif a.startswith(("--field=", "--raw-field=", "--input=")):
            has_fields = True
        elif not a.startswith("-") and path is None:
            path = a
        i += 1
    method = method or ("POST" if has_fields else "GET")
    if method == "GET" or not path:
        return None
    path = path.split("?", 1)[0]
    protection = re.search(r"(?:^|/)branches/(.+)/protection(?:/|$)", path)
    if re.search(r"(^|/)rulesets(/|$)", path) or (protection and is_protected(unquote(protection.group(1)), config)):
        if os.environ.get("DEVSTRIDE_RULESET_EDIT") == "1" or (inline or {}).get("DEVSTRIDE_RULESET_EDIT") == "1":
            return None
        return ("Blocked: gh api %s to a branch ruleset or protection setting. These change who can push or merge for "
                "everyone; make the change only with the owner's go-ahead, then rerun with DEVSTRIDE_RULESET_EDIT=1." % method)
    if method == "POST" and re.search(r"(^|/)pulls$", path) and config["production"] in fields_named(args, "base"):
        head = (fields_named(args, "head") or [""])[0]
        reason = production_pr_refusal(resolved(head, command) if head else "", cwd, config,
                                       "opening a pull request into %s through gh api" % config["production"])
        if reason:
            return reason
    if re.search(r"(^|/)pulls/[0-9]+/merge$", path):
        return ("Blocked: merging a pull request through gh api skips the merge guard's rules. Use gh pr merge <n>, "
                "which the guard checks.")
    if re.search(r"(^|/)git/refs/heads/(%s|%s)$" % (re.escape(config["base"]), re.escape(config["production"])), path):
        return ("Blocked: gh api %s to %s or %s moves the branch directly. Work reaches them by pull request."
                % (method, config["base"], config["production"]))
    return None


def landing_hint(config):
    return (" One-off work lands on %s through the build loop (/devstride:build-item)." % config["train"]) \
        if config["train"] else ""


def own_root(cwd):
    """The session's own repository: the git root of the project the session started in
    (CLAUDE_PROJECT_DIR), else of the payload's folder. A session started in a folder that is no
    repository owns none: no repository's own commands run, the safe side. A later `cd` in the
    session's shell moves the payload's folder, never this."""
    project = os.environ.get("CLAUDE_PROJECT_DIR") or ""
    if project and os.path.isdir(project):
        return repo_root(project)
    return repo_root(cwd) if cwd and os.path.isdir(cwd) else None


def common_dir(root):
    """The git directory every worktree of a repository shares; None when git cannot say. Git older
    than 2.31 echoes --path-format back, so only a one-line answer counts, a relative one joined to
    the root."""
    if not root:
        return None
    for args in (["--path-format=absolute", "--git-common-dir"], ["--git-common-dir"]):
        code, out = run(["git", "rev-parse"] + args, root, soon(4.0))
        lines = out.strip().splitlines() if code == 0 else []
        if len(lines) == 1 and not lines[0].startswith("-"):
            return os.path.realpath(os.path.join(root, lines[0]))
    return None


def same_repository(root, own):
    """root is the session's own repository: the same folder, or a linked worktree of it."""
    if not root or not own:
        return False
    if root == own:
        return True
    a, b = common_dir(root), common_dir(own)
    return a is not None and a == b


class Repositories:
    """The repository each command acts in, and the configuration it is judged by, looked up once
    per folder and once per repository. A command is judged by the .claude/ds-config.json of the
    repository it runs in, never the session's: `cd other-repo && git push origin develop` follows
    other-repo's rules, and is not judged at all when other-repo has none (or switched it off).

    Only the session's own repository (the project the session started in, CLAUDE_PROJECT_DIR, else
    the payload's folder; never a folder its shell later moved to) runs commands it names: another
    repository's mergeGuard.command and release.clearance.commands.identity are never run, so a
    line that only reaches into a repository the session did not start in cannot run that
    repository's code. Its commands are judged by the plugin's own rules and identity alone."""

    def __init__(self, cwd):
        self.roots, self.configs, self.used = {}, {}, []
        self.own = own_root(cwd)

    def root(self, folder):
        if folder not in self.roots:
            self.roots[folder] = repo_root(folder) if folder and os.path.isdir(folder) else None
        return self.roots[folder]

    def config(self, folder):
        root = self.root(folder)
        if not root:
            return None
        if root not in self.configs:
            config = load_config(root)
            if config is not None and (config["extension"] or config["identity_command"]) \
                    and not same_repository(root, self.own):
                log("check: %s is not the session's own repository; its mergeGuard.command and clearance identity "
                    "command are not run" % root)
                config = dict(config, extension=None, identity_command=None)
            self.configs[root] = config
        config = self.configs[root]
        if config is not None and all(c["root"] != root for c in self.used):
            self.used.append(config)
        return config


def check_command(command, cwd, repositories, powershell=False):
    """The reason to refuse the whole command line, or None."""
    # The folder each command runs in: `cd other-repo && gh pr merge 31` asks about other-repo's
    # #31, under other-repo's configuration. A subshell's `cd` ends with it, `pushd`/`popd` and
    # `cd -` are followed, and a `cd` whose target cannot be known here leaves the folder as it was.
    previous, scopes, stack = None, [], []
    # A `git switch`/`git checkout` earlier on the line moves the branch a later command sees,
    # which the guard, judging before anything runs, cannot read.
    branch_moved = False
    for words in segments(command):
        if words is OPEN:
            scopes.append((cwd, previous, list(stack)))
            continue
        if words is CLOSE:
            if scopes:
                cwd, previous, stack = scopes.pop()
            continue
        command_words = strip_prefix(words)
        # Only the assignments before the command apply to it (`X=1 gh api …`), never an argument.
        inline = {w.split("=", 1)[0]: w.split("=", 1)[1] for w in words[: len(words) - len(command_words)] if ASSIGNMENT.match(w)}
        words = command_words
        if not words:
            continue
        program = program_name(words[0])
        # The folder commands keep their case in Bash; PowerShell finds a name in any case.
        mover = program if powershell else re.sub(r"(?i)\.exe$", "", re.split(r"[\\/]", words[0])[-1])
        if mover in (POWERSHELL_CHANGES_DIR if powershell else BASH_CHANGES_DIR):
            target = changed_dir(words, cwd, previous, powershell)
            if target:
                if mover in ("pushd", "push-location"):
                    stack.append(cwd)
                previous, cwd = cwd, target
            elif powershell and mover in ("pushd", "push-location") and len(words) == 1:
                stack.append(cwd)   # a pathless Push-Location saves the folder and stays in it
            continue
        if mover in (POWERSHELL_POPS_DIR if powershell else BASH_POPS_DIR):
            if stack:
                previous, cwd = cwd, stack.pop()
            continue
        if program == "git":
            here, sub, args = git_parts(words, cwd, command)
            if sub in ("switch", "checkout"):
                branch_moved = True
            # A request for help only prints it: no repository is looked up for it.
            config = repositories.config(here) if sub in ("push", "merge") and not asks_help(args) else None
            if config is None:
                continue
            if sub == "push":
                destinations, why = push_destinations(args, here)
                remote = (push_options(args)[1] or [""])[0]
                if why:
                    return ("Blocked: git push %s, which can include %s and %s, and the guard cannot tell which branches "
                            "it touches. Push the one branch you mean." % (why, config["base"], config["production"]))
                for dst, forced, deleted in destinations:
                    if dst in (config["base"], config["production"]):
                        return ("Blocked: git push to %s. Nothing pushes to %s directly: work reaches it by pull request "
                                "(an epic's release pull request, the release train's, a release or sync pull request).%s %s"
                                % (dst, dst, landing_hint(config), STOP))
                    # The release close-out deletes its release branch once both production and the
                    # base contain it (release-branch.md §5). An abandoned cut may go too, once the
                    # base has its commits and no pull request is open on it.
                    if deleted and not forced and (released(here, dst, config) or abandoned(here, dst, config, remote)):
                        continue
                    if (forced or deleted) and is_protected(dst, config):
                        # The usual cause of a refused release-branch deletion is a stale checkout: the
                        # check above reads this checkout's last fetch, and runs before any `git fetch`
                        # earlier on the same command line. Say so, so the close-out never asks the
                        # owner for a deletion that needs no approval.
                        if deleted and not forced and matches(dst, config["release_pattern"]):
                            return ("Blocked: git push --delete to %s, a protected branch, because this checkout does "
                                    "not show it inside both origin/%s and origin/%s. Run `git fetch origin %s %s` as its "
                                    "own command, then retry: a release branch both already contain is deleted with no "
                                    "owner approval. If it is still refused, the branch holds commits neither contains; "
                                    "do not delete it." % (dst, config["production"], config["base"], config["production"],
                                                           config["base"]))
                        return ("Blocked: git push %s to %s, a protected branch. Protected branches take only new "
                                "commits; ask the owner if this is really needed." % ("--delete" if deleted else "--force", dst))
                    # A release branch is pushed only by the session that holds the clearance (the cut,
                    # a fix during review, the close-out's deletion); a hotfix never needs it. Under
                    # scope merge-and-deploy the release is cut, opened and fixed outside the tower:
                    # only its merge needs it.
                    if matches(dst, config["release_pattern"]) and not is_hotfix(dst, config) and not config["tower_merge_only"]:
                        reason = clearance_refusal(here, config, "git push to %s (a release branch)" % dst)
                        if reason:
                            return reason
            elif sub == "merge":
                branch = current_branch(here)
                # --ff-only can only move the local branch forward, never write a merge; a push of it
                # is judged on its own.
                if branch in (config["base"], config["production"]) and not any(
                        a in ("--abort", "--quit", "--ff-only") for a in args):
                    return ("Blocked: git merge while on %s. Nothing merges into %s by hand: open a pull request.%s"
                            % (branch, branch, landing_hint(config)))
        elif program == "gh" and len(words) > 1:
            if asks_help(words[1:]):
                continue
            config = repositories.config(cwd)
            if config is None:
                continue
            rest = words[1:]
            chosen = []  # `gh -R x pr merge 3`: the merge happens in x, so that is where to look it up
            while rest and rest[0] in ("-R", "--repo") and len(rest) > 1:
                chosen = rest[:2]
                rest = rest[2:]
            reason = None
            if rest[:2] == ["pr", "merge"]:
                reason = gh_pr_merge(chosen + rest[2:], cwd, config, command)
            elif rest[:2] == ["pr", "ready"]:
                reason = gh_pr_ready(chosen + rest[2:], cwd, config, command)
            elif rest[:2] == ["pr", "create"]:
                reason = gh_pr_create(chosen + rest[2:], cwd, config, command, branch_moved)
            elif rest[:1] == ["api"]:
                reason = gh_api(rest[1:], cwd, config, inline, command)
            if reason:
                return reason
    return None


# ── the repository's own extension (mergeGuard.command) ──

EXTENSION_CHECK_SECONDS = 10.0   # its own cap: a slow extension must not hold every git or gh command for long


def extension_deny(config, raw):
    """The extension's deny JSON for a command every rule here allowed, or None."""
    code, out = run(portable.shell("%s check" % config["extension"]), config["root"],
                    min(soon(EXTENSION_CHECK_SECONDS), DEADLINE - 0.5), stdin=raw.encode("utf-8"))
    if code is None:
        log("check: mergeGuard.command did not answer in time; allowed")
        return None
    if code != 0 or not out.strip():
        if code != 0:
            log("check: mergeGuard.command exited %s; allowed" % code)
        return None
    try:
        answer = json.loads(out)
        reason = answer["hookSpecificOutput"]["permissionDecisionReason"]
        decision = answer["hookSpecificOutput"]["permissionDecision"]
    except Exception:
        log("check: mergeGuard.command printed something that is not a deny; allowed")
        return None
    return reason if decision == "deny" and isinstance(reason, str) and reason.strip() else None


def payload_of(raw):
    try:
        payload = json.loads(raw) if raw.strip() else {}
    except ValueError:
        payload = {}
    return payload if isinstance(payload, dict) else {}


def join_continued(command):
    """A PowerShell command with each line a trailing backtick continues joined to the next. A
    line that ends inside a `#` comment continues nothing: the next line runs by itself. A quoted
    string may run over several lines (a pull request's body), so a `#` inside one is text."""
    out, quote = [], None
    for line in command.split("\n"):
        bare = line[:-1] if line.endswith("\r") else line
        comment = False
        for i, char in enumerate(bare):
            if quote:
                quote = None if char == quote else quote
            elif char in "'\"":
                quote = char
            elif char == "#" and (i == 0 or bare[i - 1].isspace()):
                comment = True
                break
        if bare.endswith("`") and not comment:
            out.append(bare[:-1] + " ")
        else:
            out.append(line + "\n")
    return "".join(out)[:-1] if out and out[-1].endswith("\n") else "".join(out)


def check(raw):
    payload = payload_of(raw)
    tool_input = payload.get("tool_input") or {}
    if not isinstance(tool_input, dict):
        return None
    command = tool_input.get("command")
    if command is None and isinstance(tool_input.get("cmd"), list):
        command = " ".join(str(part) for part in tool_input["cmd"])
    if not isinstance(command, str) or not re.search(r"\b(git|gh)\b", command, re.IGNORECASE):  # GIT.EXE too
        return None
    if payload.get("tool_name") == "PowerShell":
        # PowerShell's escape is the backtick, and a backslash is only a path separator: read as the
        # shell escape it is not, one at the end of a path, just before a `;`, would
        # swallow the separator and hide the command after it.
        # A backtick at the end of a line continues it, as a backslash does in Bash.
        command = join_continued(command).replace("\\", "/")
    cwd = payload.get("cwd") if isinstance(payload.get("cwd"), str) and os.path.isdir(payload["cwd"]) else os.getcwd()
    repositories = Repositories(cwd)
    repositories.config(cwd)   # the session's own repository first: its extension runs for every git or gh line
    reason = check_command(command, cwd, repositories, payload.get("tool_name") == "PowerShell")
    # Only the session's own repository runs its extension (Repositories blanks any other's), once,
    # and only when every plugin rule allowed.
    for config in repositories.used:
        if reason is not None:
            break
        if config["extension"]:
            reason = extension_deny(config, raw)
    return reason


# ── banner: SessionStart ──

def branch_kind(branch, config):
    """(what the branch is, where it lands), in plain words."""
    train_or_base = config["train"] or config["base"]
    if branch == config["production"]:
        return "the production branch", "only a release or hotfix pull request merges into it"
    if branch == config["base"]:
        return "the base branch", "work reaches it by pull request"
    if branch == config["source"]:
        return "the release source", "a release carries it to %s" % config["production"]
    if config["train"] and branch == config["train"]:
        return "the release train", "the next release carries it to %s" % config["base"]
    if is_hotfix(branch, config):
        return "a hotfix branch", "it merges into %s" % config["production"]
    if matches(branch, config["release_pattern"]):
        return "a release branch", "it merges into %s through /devstride:release; fixes only" % config["production"]
    if is_snapshot(branch):
        return "the release train's snapshot", "it merges into %s" % config["source"]
    if is_sync(branch, config):
        return "the sync of %s into %s" % (config["production"], config["source"]), "it merges into %s" % config["source"]
    for pattern, label, where in ((config["epic_pattern"], "an epic", config["epic_target"]),
                                  (config["plan_pattern"], "a plan", train_or_base)):
        try:
            hit = bool(pattern) and routing.template_regex(pattern, {}).match(branch)
        except SystemExit:
            hit = False
        if hit:
            return "%s integration branch" % label, "it lands on %s by its reviewed pull request" % where
    if config["units"]:
        return "a feature branch", "it lands on its epic's integration branch, or on %s as a one-off" % train_or_base
    return "a feature branch", "it lands on %s" % train_or_base


def banner_lines(config, release_prs):
    root = config["root"]
    lines = []
    branch = current_branch(root)
    if branch:
        kind, where = branch_kind(branch, config)
        lines.append("Branch: %s (%s: %s)" % (branch, kind, where))
    else:
        lines.append("Branch: HEAD is detached")
    code, out = collect(release_prs, 4.5)
    try:
        listed = json.loads(out) if code == 0 else None
    except ValueError:
        listed = None
    if isinstance(listed, list):
        releases = [p for p in listed if isinstance(p, dict) and is_release(str(p.get("headRefName") or ""), config)]
        if releases:
            p = releases[0]
            lines.append("Release in progress: %s (PR #%s into %s, %s)" % (
                p.get("headRefName"), p.get("number"), config["production"], "draft" if p.get("isDraft") else "ready"))
        else:
            lines.append("No release in progress")
    if config["train"]:
        code, count = run(["git", "rev-list", "--count", "refs/remotes/origin/%s..refs/remotes/origin/%s"
                           % (config["base"], config["train"])], root, 3.0)
        if code == 0 and count.strip().isdigit():
            stale = ""
            code, common = run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], root, 3.0)
            fetch_head = os.path.join(common.strip(), "FETCH_HEAD") if code == 0 else ""
            if not fetch_head or not os.path.exists(fetch_head) or time.time() - os.path.getmtime(fetch_head) > 6 * 3600:
                stale = " (local copy, last fetched over 6 hours ago; it may be stale)"
            lines.append("Release train: %s commit(s) on %s not yet on %s%s" % (count.strip(), config["train"], config["base"], stale))
    lines.append("Pushes and merges to %s and %s are guarded by the devstride merge guard." % (config["base"], config["production"]))
    return lines


CONTROL = re.compile(r"[\x00-\x08\x0b-\x1f\x7f]")


def banner(raw):
    if os.environ.get("DEVSTRIDE_MERGE_GUARD_BANNER", "1") == "0":
        return
    payload = payload_of(raw)
    cwd = payload.get("cwd") if isinstance(payload.get("cwd"), str) and os.path.isdir(payload["cwd"]) else os.getcwd()
    root = repo_root(cwd)
    config = load_config(root) if root else None
    if config is None:
        return
    # The repository's extension and the one network read start first and run while git is read.
    # Only the session's own repository runs its extension (own_root).
    extension = start(portable.shell("%s banner" % config["extension"]), root, raw.encode("utf-8")) \
        if config["extension"] and same_repository(root, own_root(cwd)) else None
    release_prs = start(["gh", "pr", "list", "--base", config["production"], "--state", "open",
                         "--json", "number,headRefName,isDraft"], root) if portable.which("gh") else None
    lines = banner_lines(config, release_prs)
    _, out = collect(extension, 20.0, partial=True)
    extra = [CONTROL.sub("", line).rstrip()[:300] for line in out.splitlines() if line.strip()][:10]
    print("\n".join(lines + extra))


def main(argv):
    if os.environ.get("DEVSTRIDE_MERGE_GUARD", "1") == "0":
        return
    mode = argv[0] if argv else ""
    if mode not in ("check", "banner"):
        return
    # The one deadline: whatever is still running then, the run ends silently (allows).
    watchdog = threading.Timer(DEADLINE + 0.5, lambda: (log("%s: the run passed its deadline; allowed" % mode), os._exit(0)))
    watchdog.daemon = True
    watchdog.start()
    raw = portable.stdin_text(PAYLOAD_LIMIT) or ""
    if mode == "check":
        reason = check(raw)
        if reason:
            sys.stdout.write(json.dumps({"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny",
                                                                "permissionDecisionReason": reason}}) + "\n")
            sys.stdout.flush()
            try:
                sys.stderr.write(reason + "\n")
            except Exception:
                pass
    else:
        banner(raw)
    sys.stdout.flush()


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except BaseException as error:  # fail open, and say so in the log (SystemExit from a helper included)
        log("%s: %s: %s" % (" ".join(sys.argv[1:2]), type(error).__name__, error))
    sys.stdout.flush()
    os._exit(0)
