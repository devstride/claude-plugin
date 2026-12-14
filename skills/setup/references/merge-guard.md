---
load: contract
---
# The merge guard — a speed bump before commands that move shared branches

The plugin ships a Claude Code hook, `hooks/merge-guard.py`, that reads every shell command before
it runs and refuses the ones that would move the base or production branch by hand, or break the
release rules this plugin's skills follow. It is a speed bump for honest mistakes, not a security
boundary: a repository's required checks and branch rulesets are the boundary, and the guard
fails open. Its docstring is the contract in full; this page is the summary a person reads.

## When it runs

- **Only in a repository with a `.claude/ds-config.json`**. Each command is judged by the
  configuration of the repository it runs in: the session's folder (the hook payload's `cwd`),
  followed through `cd`, `pushd` and `git -C` on the same line, then `git rev-parse
  --show-toplevel` (a `git -C` folder it cannot know, after expanding `~` and a variable set on the
  line, is the current one). A command that runs in a repository with no such file, or with `mergeGuard`
  switched off (`enabled: false`, or the whole block `null`), is not judged and nothing is printed.
- **Check** — `PreToolUse` on the `Bash` and `PowerShell` tools, for any command line that mentions `git` or `gh`.
  An allowed command prints nothing. A refused one prints
  `{"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": "deny",
  "permissionDecisionReason": "<why, and what to do instead>"}}`, and Claude Code does not run it.
  A request for help (`-h`, `--help`) passes before anything is looked up. A command Claude runs
  through PowerShell on Windows is judged too, read by Bash's rules (the paragraph below) with a backslash as a path
  separator and a backtick line continuation joined, so a PowerShell-only construct that hides
  `git` or `gh` is not seen: an alias, `Invoke-Expression`, `&` with a built string, a
  `try`/`catch` block, a script block passed to a cmdlet, or an assignment (`$r = git ...`).
- **Banner** — `SessionStart` (`startup`, `resume`): the current branch, what kind of branch it is
  and where it lands, an open release pull request into the production branch, and how far the
  release train is ahead of the base branch. It reads only and never fetches.

The command line is read the way the shell reads it: each command after `&&`, `;`, `|` or a
newline, commands inside `$( )` and backticks, wrappers such as `timeout` or `env`, `cd` and
`pushd` into another folder, and a shell variable set earlier on the same line. A heredoc body
or a quoted commit message is data, never a command. `git push` options are read as git reads
them (`-fu` is `-f -u`, `--del` is `--delete`), and `git.exe` and `gh.exe` are `git` and `gh`.

## What it refuses

| Command | Refused when |
| --- | --- |
| `git push` | to the base or production branch (with no refspec, wherever `push.default` sends it); one that can reach every branch (`--all`, `--mirror`, `--branches`, the matching refspec `:`, a wildcard refspec, or `push.default` `matching`); a force-push or a deletion of a protected branch (below); to a release branch by a session without the release clearance, unless the scope is `merge-and-deploy` |
| `git merge` | while on the base or production branch (`--abort`, `--quit` and `--ff-only` pass) |
| `gh pr merge --delete-branch` (`-d`) | the head is protected (below): merge without `--delete-branch` |
| `gh pr merge` into the base | a ready `Release train:` pull request is open there (the merge would restart its tests); the head carries a migration whose content has no recorded approval |
| `gh pr merge` into the train | the head is not an epic or plan integration branch and changes a `release.releaseBranchFixExclusions` path (the release refuses it there, proof or not: it goes to the release source by its own pull request; under scope `single-hop` no path is excluded); the head is a release unit (an epic or plan integration branch) without a settled review proof, or the merge is not pinned to the reviewed head with `--match-head-commit <sha>`; the migration rule above |
| `gh pr merge` into production | the head is neither a release head nor a hotfix; a release head merged by a session without the release clearance (scope `single-hop`: the production merge is the promotion workflow's, on GitHub, so a session merges only a hotfix there) |
| `gh pr ready` | the pull request is into the train, the base or production and a check on its head already failed (the `release-tower` check never holds it, and on the train neither does a check named in `mergeGuard.trainAdvisoryChecks`) |
| `gh pr create` (no `--base`: the repository's default branch), `gh api POST pulls` into production | with `release.clearance` set: a head that is neither a release head nor a hotfix; a release head without the clearance, unless the scope is `merge-and-deploy` |
| `gh api` writes | to rulesets or to a protected branch's protection (unless `DEVSTRIDE_RULESET_EDIT=1` is set for that one command, with the owner's go-ahead); to `pulls/<n>/merge`; to `git/refs/heads/<base or production>` |

**Protected** is the plugin's one definition
(`${CLAUDE_PLUGIN_ROOT}/skills/release/references/branch-patterns.md`, Protected and merge-only
heads): the base, production and release source branches, the release train, any name matching
`release.releaseBranchPattern` and any `protectedBranches` entry. A release branch that both the
production and base branches already contain may be deleted, and so may an abandoned cut whose
commits the base already has and that no open pull request uses.

The release's own pull requests into the base are never held by the train or migration rules:
the train itself, its snapshot (`<prefix>/<date>/release-train-<date>`), a release branch, the sync
of production into the release source (`<prefix>/<date>/sync-<productionBranch>-into-<releaseSource>`,
with any suffix) and any hotfix
(`releaseTower.hotfixPattern`). A **release head** is a branch matching
`release.releaseBranchPattern`, or, when that key is not set, the release source itself.

## The keys it reads

`mergeGuard.enabled` (default `true`), `mergeGuard.ignoredRepositories` (owner/repo names whose
`gh pr merge` and `gh pr ready` it does not judge), `mergeGuard.trainAdvisoryChecks` (check names
that never hold `gh pr ready` on a pull request into the train), `mergeGuard.command` (below), `baseBranch`
(default `develop`), `release.productionBranch` (default `master`), `release.releaseSource`
(default `develop`), `releaseTower.hotfixPattern` (default `*/hotfix/**`),
`release.releaseBranchPattern`, `protectedBranches`, `releaseTrain.branch`,
`epicIntegrationBranches.pattern`, `epicIntegrationBranches.releaseTarget`,
`planIntegrationBranches.pattern`, `release.releaseBranchFixExclusions` and `release.clearance`
(its `scope` and `commands.identity`). **The base and production rules always hold, on the
registered defaults when their keys are unset; a key with no default that is not set switches its
rule off**: with no `releaseTrain.branch` there is no train rule, with no `release.clearance` no
clearance rule, and so on. Patterns follow the branch-patterns rule. A `.claude/ds-config.json`
that is not a JSON object is logged and read as empty, so only the defaulted rules hold.

**Release clearance.** The session's holder comes from `release.clearance.commands.identity` when
the session's own repository names one, else from the plugin's built-in identity
(`skills/release/scripts/clearance-github.sh identity`), and is compared with the provider's
local record (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/clearance.md`, The local record).
No network. A session with no identity, or a checkout whose origin cannot be read, is not judged.
A session whose environment carries an identity the built-in script refuses (a token with a space
or a `|`, which no claim can hold) is judged not to hold the clearance.

**Review proofs and migrations** are never read by the guard itself: it runs the plugin's own
`skills/review/scripts/reviewed-status.py verify` and `skills/release/scripts/migration-approval.py
check`, so the guard and the merge gate always agree. A review proof counts only when a repository
admin posted it, as at the release's own check. A pull request on a GitHub Enterprise Server host
is checked on that host.

## Failing open

One deadline of 25 seconds covers the whole run (the hook's timeout is 30), and every child has a
hard deadline inside it. Any error, timeout or unreadable answer allows the command and adds one
line to `${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/merge-guard.log`. Three refuse instead
when they cannot tell, because a wrong allow there cannot be undone: `gh pr merge` when `gh`
cannot read the pull request within 8 seconds (the guard cannot say where it merges), a release
unit's merge onto the train when its review proof cannot be checked, and the deletion of a
protected release branch the guard cannot prove released or abandoned.

## Switches

- `DEVSTRIDE_MERGE_GUARD=0` in the environment turns both modes off on that machine. Never use it
  to get past a refusal: ask the owner.
- `DEVSTRIDE_MERGE_GUARD_BANNER=0` turns off only the banner.
- `mergeGuard.enabled: false` turns the guard off for one repository, for instance one that runs a
  guard of its own.

## The repository's own extension: `mergeGuard.command`

A repository with rules of its own names one shell command. It runs from the repository root with
the mode appended (`check` or `banner`) and the hook payload on stdin.

- **Only the session's own repository** (the one the session started in, or its linked worktrees;
  none when it started outside a repository) runs its `mergeGuard.command` or its
  `release.clearance.commands.identity`. Another repository a line reaches through `cd` or
  `git -C` is judged by the plugin's built-in rules and identity alone, never running its commands.
- **check** runs only after every plugin rule allowed the command line, so a repository can add
  refusals but never remove one. It runs once and has 10 seconds. A PreToolUse deny JSON (the shape above) printed
  with exit 0 refuses the command with the repository's own reason; anything else allows.
- **banner** starts at once, beside the plugin's own reads; each line it prints by the deadline
  follows the plugin's lines (at most ten, control characters removed).
- A command that fails, prints something else or runs out of time adds nothing.

## Codex

The plugin's hooks run in Claude Code only. Codex runs the hooks a repository wires in its own
Codex hook configuration, so a repository that wants the guard under Codex wires it there itself,
pointing at a copy of `hooks/merge-guard.py` from an installed plugin (Codex asks a person to
approve a repository hook before it runs). Under Codex the shell tool's payload carries the command
as a `cmd` list, which the guard reads as well.

## Cited by

- `schemas/seam-registry.json` — `mergeGuard.command`, its contract.
- `hooks/merge-guard.py` — its docstring.
- `${CLAUDE_PLUGIN_ROOT}/skills/hotfix-steps/references/hotfix-merge.md` — Merging (the guard lets a hotfix through).
