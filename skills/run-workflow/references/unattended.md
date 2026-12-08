---
load: contract
---
# Running a workflow with nobody at the terminal

`${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py` starts one headless Claude Code
session for one item (or, for Release, for the repository), opens the workflow's entry command in it, watches it, and ends it. The step
runner still decides every step. What the session may do without asking is fixed when it starts,
from the workflow's `unattended` block and the launcher's own deny floor ("What the lists do and do
not prevent", below); anything else is refused at once, and the step that met it is handed back to a
person rather than left waiting at a prompt nobody can see.

```
python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py" run --workflow <id> --item <item> [--cwd <dir>] [--session-id <uuid>] [--plugin-dir <dir>]
python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py" run --workflow release [--cwd <dir>] [--session-id <uuid>] [--plugin-dir <dir>]
python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py" rules --workflow <id> [--cwd <dir>]
python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py" probe [--only <control>,<control>]
```

`rules` prints, as one JSON object, the `allowedTools` and `deniedTools` a launch of the built-in
workflow in that folder would hand Claude Code; it starts nothing and needs no key.

It reads nothing from its input, so a scheduled job runs it unchanged. It needs Claude Code 2.1.259
or later (the first that refuses every prompt with `--permission-prompts none`).

## The `unattended` block

A definition's optional top-level block. The step runner ignores it; the launcher reads it.

| Key | Required | Meaning |
|---|---|---|
| `allowedTools` | yes | 1 to 200 Claude Code allow rules, passed as written, plus the plugin folder's read rule (`Read(/${CLAUDE_PLUGIN_ROOT}/**)`), which the launcher always adds so a session never stops to ask to read its own step instructions. `${CLAUDE_PLUGIN_ROOT}` stands for the plugin folder: a rule naming it is given twice when the folder is a link, as given and resolved. A rule is 1 to 300 characters, never starts with `-`, and holds no control character. |
| `maxTurns` | yes | The turn limit, a whole number of at least 1. |
| `maxBudgetUsd` | yes | The spend limit in whole dollars, at least 1. |
| `maxMinutes` | yes | The time limit in minutes from the session's start, at least 1. |
| `model` | no | A model alias or id. |
| `effort` | no | `low`, `medium`, `high`, `xhigh` or `max`. |

Unknown keys are kept. The launcher's `check_block` is the rule; `scripts/check-workflows.py`, the
definition schema and DevStride's own validation hold the same one.

Which block governs: when the machine holds a full DevStride key, the launcher asks for the workflow
the organization uses for the item, exactly as a session does
(`${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/references/fetching-the-workflow.md`). A match that is
whole, passes its integrity check and does not need a newer plugin governs, and must carry its own
block: an organization's workflow is never run on the built-in's tools. Otherwise the built-in
definition's block governs, and `started` says why (`not-fetched`, `no-match`, `incomplete`,
`integrity` or `plugin-too-old`). A run with no item (Release) always runs on the built-in block,
`fallback` `no-item`.

Then the launcher looks for the run the session's entry command will carry on: the session's own
open run for the item, else the newest unfinished one another session left for it in this
repository on this machine, found exactly as the step runner's `resume` finds it and only read.
Such a run keeps the definition it pinned when it started, and that definition's block governs when
it is no looser than the one just chosen: each of its allow rules is one of that block's, and each
limit no higher (`source` `run`, its `runId`, `pinned` `governs`). So a run that started under a
stricter version keeps it after a looser one is published. A looser pinned block, or none, never
widens what a later session may do, because a run's state holds whatever definition the step runner
was handed: the block just chosen governs, and `workflow` says so (`pinned` `looser` or `no-block`,
with the run's `runId`).

The machine's own Claude Code settings still apply, as to any session a person starts there. A
repository's own commands, which no workflow can name, go in its `unattended.allowedTools` list in
`.claude/ds-config.json` (allow rules of the same shape as a block's, at most 200): every unattended
session gets them beside the workflow's rules and the launcher's own (the plugin's folder, its
scripts run by their own path, `sleep`, a push notification). Unlike `.claude/settings.json` they
need no workspace trust and never allow anything in a session a person runs. The deny floor wins
over all of them; a faulty entry refuses the launch (`bad-unattended-block`, naming
`.claude/ds-config.json unattended.allowedTools[<n>]`). A Markdown file in the checkout's
`.claude/` (the lessons file) or under its `skills/` or `rules/` is written with
`skills/build-item/scripts/claude_store.py`, which writes nothing else there, in any letter case
(settings, the config, `hooks/`, agents, commands and scripts stay a person's), and refuses a
Markdown file whose opening block grants tools, hooks, a permission mode or servers.

The text appended to the session's system prompt says nobody is there, to start nothing beyond the
item, which rules it was given and how to keep to them (a script by its full path, one command at a
time, files through Claude Code's own tools), and that a command the repository's configuration
names runs as written, left to its settings. It gets a folder of its own (`--add-dir`, removed at
the end) for a script's input files: a here-document is refused under every rule, `< <file>` from
that folder is not. Claude Code asks before any write inside `.git`, so a receipt or review ledger
is stored by `skills/build-item/scripts/git_store.py`.

## What it refuses to start

Exit 2, one line on standard error `unattended: <code>: <message>`, and nothing on standard output:

- `bad-request` — a flag missing or malformed, or an `--item` for a release;
- `nested` — the launcher (or its probe) was started inside a session that itself runs with nobody
  at the terminal, which never starts another;
- `no-workflow` — no entry for that workflow id (this version has two: `build`, opened with
  `/devstride:build-item <item>`, and `release`, opened with `/devstride:release backstop` for the
  repository, with no item);
- `no-claude`, `claude-too-old`;
- `cannot-report` — the session would not show its live status, the run's history is switched off,
  or the machine holds no key it could be sent with: a run nobody can see is never started;
- `no-unattended-block`, `bad-unattended-block` (naming the first faulty path, the repository's own
  list's included).

## What it prints

One JSON object a line, each with `event` and `at` (UTC):

- `started` — `sessionId`, `name` (`<item> <workflow name>`; `Release backstop` for a release), `pid`, `claudeCode`, `signIn` (a word,
  never a key), `workflow` (`id`, `name`, `version`, `source`, `fallback`; `runId` and `pinned` when a
  run is carried on), `allowedTools`, `deniedTools`, `limits`, `model`, `effort`, `cwd`;
- `denied` — `tool` and `subagent`; never the call's input;
- `handed-back` — `run`, `step`, `reason`;
- `ended`, always last — `outcome` (`finished`, `waiting`, `stopped` or `failed`), `run`, `step`,
  `reason`, `turns` (the sum of each result's turns), `costUsd` (Claude Code's own estimate of the
  session's spend, which each result already carries as a running total), `minutes`, and
  `takeover`: the folder and `claude --resume <session id>`.

Exit 0 once `ended` is printed, whatever the outcome; 1 when the launcher itself failed. A release
session that leaves no unfinished run (its backstop check started no release, or the release it ran
finished) ends `finished`, with no `run` or `step`, and the first line of its last message as the
`reason`; the run's own history says which.

## How a session starts

Claude Code runs a session's start hooks before its first message, and prints nothing more until
that message arrives. So the launcher sends nothing until the session's live-status record shows a
report DevStride accepted (up to a minute): a session the Fleet could not show never receives the
item, and ends `failed` with `The session wrote no live-status record` or `DevStride did not accept
the session's live status, so it would not show on the Fleet`. Then it sends the entry command and
waits for the session's start line, which must name this copy of the plugin. The run's time limit
counts from before the session starts, so a slow start-up uses it up too.

## How a session ends

- **A refused call** (the session's or a subagent's), **a limit**, or **an error result**: the
  session is ended at once, and each step it left issued is handed back with the reason
  (`Refused with nobody to ask: <tool>: <program>`, naming only the program a refused command ran,
  never its arguments, which can carry a password; `Reached the turn limit (<n> turns) with nobody to
  ask`, and so on).
- **A turn that ends** with the run finished, stopped, parked at an approval gate or never opened:
  the input is closed and the session ends by itself.
- **A turn that ends with a step still issued**: when the session's live status says it left work
  running in the background, the session stays open for that work's result; otherwise the step is
  handed back with the first line of the session's last message.
- **A terminate, interrupt or hang-up signal** to the launcher ends the session and hands the step
  back (a hang-up already ignored with `nohup` stays ignored).
- **A person's stop** from the Agent Fleet: nothing is handed back; the outcome is `stopped`.

`waiting` means a person picks it up: `claude --resume <session id>` in that folder reopens the same
session, or a new session running the workflow's entry command adopts the run. Either way the
runner answers with the stop and its reason, and `resume` issues the step again.

## The probe

`probe` proves each headless control on this machine's Claude Code with tiny real sessions in a
throwaway folder (the cheapest model, low effort, a 25-cent cap, no user settings, live status off):
`stream`, `second-message`, `refused-prompt`, `allowed-tool`, `turn-limit`, `budget-limit`,
`session-name`, `plugin-loaded`, `background-wake`, `end`, `interrupt`, `interrupt-signal`,
`prompt-route`, `prompt-hook`, `answer-schema`, `resume`, `cost-total` (whether a result's cost is
the session's running total) and `deny-rules` (a sample of each kind of rule on the deny floor,
tried for real in a throwaway repository whose allow rules would let it run, refused with the floor
and run without it, beside commands Build needs, which must still run). It prints one JSON document with
`works` (true, false or null) and a one-line `detail` for each; exit 0 when the five `run` needs
work (`stream`, `refused-prompt`, `allowed-tool`, `plugin-loaded`, `end`), 1 when one does not.
`run` never reads a saved probe result.

What the probe found on Claude Code 2.1.332 (macOS, signed in through Claude Code's own sign-in):
every control works. A refused call arrives as a `permission_denied` event as well as in the
result's list; the turn and spend limits end the turn with `error_max_turns` and
`error_max_budget_usd`; a turn that leaves a command running in the background gets a second result
when it ends, with no new message, so the launcher adds no wake line; closing the input exits with
0 and a terminate signal with 143; an interrupt over the input is acknowledged and the session takes
another message, while after an interrupt signal it ends the turn but takes no further message.
The spend cap is checked between model calls, so a cheap turn can finish just past it.

On Claude Code 2.1.337 (macOS): a result's `total_cost_usd` is the session's running total and its
`num_turns` the turn's own (`cost-total`); every command `deny-rules` tries is refused with the floor
and the commands Build needs still run; a write into a checkout's `.claude/` folder is refused by
Claude Code itself even without the floor. A command is matched after the shell's quotes are read
(`'+main'` is refused as `+main`), but a shell wildcard in a path is not expanded first, and a rule
ending `:*` is read as Claude Code's older prefix form, so no rule may end that way.

## What the lists do and do not prevent

Every unattended session also gets the launcher's deny floor, passed to Claude Code as deny rules
(`--disallowedTools`), which win over every allow rule: the workflow's block, an organization's
workflow, and the repository's and the machine's own settings alike. Git takes any unique start of
a long option (`--mir` for `--mirror`; `rebase --ex` for `--exec`), so each rule ends at the
shortest start that is unique for its command. It refuses:

- **git around the rules**: any option before git's command (`git -c`, `git -C`, `git --exec-path`),
  which would step around every rule below;
- **a push that rewrites**: `--force` or `-f` anywhere, a `+` refspec (quoted or not), `--mirror`,
  `--all`, `--prune` and `--repo`;
- **a program git would run or a file it would write**: `--upload-pack`, `--receive-pack`,
  `--exec` and `--output` on any git command, `ls-remote -u` and `rebase -x`; and a skipped hook
  (`--no-verify`, `commit -n`);
- **a branch moved by force** (`branch -f`, `--force`, `-M`, `-C`), a remote added, changed or
  removed, and a branch's git setting given a second value, which git reads as the value to replace;
- **git settings that can hold a credential** (`http.*`, `credential.*`) and every listing of
  settings (`--list`, `-l`, `list`, `get`, `--get-regexp`, `--get-all`, `--get-urlmatch`), the
  settings file opened in an editor (`--edit`, `-e`, `edit`), and `git credential`: Claude Code lets a session read git settings without asking, whatever its list
  says, so only a deny rule keeps these from it;
- **the GitHub sign-in's token printed** (`gh auth token`, `gh auth status` with `--show-token`,
  or `-t` alone or after `-a`), and **a local file sent to GitHub** through `gh api` (`--input`, a field read
  from `=@<file>`);
- **a script outside the plugin's folders**: `python3`, `python`, `bash` or `sh` with a `/../` path,
  or a plugin script run by its own path through `/../` or from above the plugin's folder, a second unattended session (the launcher or its session module by name or by its own
  path, the unattended marker set or cleared, while a command that only names it runs; and the
  launcher refuses to start inside such a session, `nested`), the plugin's machine, update, drill
  token and maintainer `scripts/` tools, by name or by path, and `claude` itself;
- **an edit or write of Claude Code's settings**: the checkout's `.claude/` folder (where
  `.claude/ds-config.json` names the commands the plugin's hooks run) and the person's
  `~/.claude/`, and of the plugin's own files, unless the plugin is the one being built in that
  checkout.

The session's rules also ask it to hand git a commit or merge message as a file (`-F`), never with
`-m`: a message is free text, and words in it (`--no-verify`, `--exec`) would read as a refused
option, which ends the session.

What neither list prevents, so a person still decides where an unattended run may work: what the
allowed commands themselves do (a push to a branch the session may push, deleting a remote branch,
which Build does to its own story branch once it lands and Release to its release branch, a merge,
a commit of whatever the item's text asks for, and the repository's own checks, which run as its
configuration names them); short options run together (`-fu`, or `-qx` for a rebase's `-x`, which
is why Build allows no rebase command: its one rebase, a one-off moved off the train, is
`train_move.py`'s) after an allowed prefix; a script
named through a shell wildcard; a git setting named in capitals (`HTTP.extraheader`); a token
written into the origin's own address, which Build reads;
and anything the repository's or the machine's own settings allow beyond the floor. A protected
branch is the repository host's and the merge guard's to refuse. `probe --only deny-rules` tries a
sample of each kind for real (below); the launcher's own tests check that every rule is passed.

## Build's block

Build (version 5) allows file edits and writes, skills and subagents; reading the plugin's own
folder (`Read(/${CLAUDE_PLUGIN_ROOT}/**)`: two slashes make a rule's path absolute, and a session
may already read its working folder); the git commands the loop
uses, each by name (status, diff, log, show, the ref readers, branch, checkout, switch, add,
commit, merge, the object readers, `worktree list`, the user's name and e-mail, a
bare `pull` or `pull --ff-only`, or `pull --ff-only origin …`); a fetch from `origin` only (or a bare `fetch`, which reads the
branch's own remote); a push only to `origin` (`git push origin …`, with `-u` or `--set-upstream`
before it, a bare `git push` or `git push --force-with-lease`, which push to the branch's own
remote, or `git push --force-with-lease origin …`, a push again after a pre-push hook amended the
commit); the GitHub commands its pull-request path uses (its sign-in, the repository, listing,
reading, creating, editing, commenting on, marking ready, checking out and merging pull requests and
reading their checks, reading and re-running workflow runs, and `gh api`); the remotes and git settings read but
never changed (`git remote -v`, `get-url origin`, `show origin`, `config --get` of the user, the
origin's address and a branch's settings), except a branch's upstream set to `origin`; the plugin's
own scripts run with `python3`, `bash` or `sh` from its `skills/*/scripts/` and `hooks/` folders;
and the DevStride tools the loop calls, under both names the connection
goes by (the plugin's and a project's own), the read-only `whoami`, `resolve_user` (a published-data
owner's notice), `get_agent_skill` (a team library step), `record_as_built_change` and
`resolve_label` (a needs-you notice) among them. Limits: 1000 turns,
$100 and 480 minutes, on `opus` at `high` effort (the loop's own default; a lighter model kept
reaching for commands outside its list). A repository whose own checks or commands go beyond that
list names them in its `unattended.allowedTools`, or in its organization's workflow.

## Release's block

Release (version 4) is what the release backstop's clock starts
(`${CLAUDE_PLUGIN_ROOT}/skills/release/references/backstop.md`, "Who runs it"). Every full release
definition opens through `/devstride:release`, so this one block governs whichever the repository's
`release.clearance.scope` picks. It allows Build version 3's list without `git rebase --onto` (a release
merges and never rebases), plus `git merge-tree` and the GitHub commands a release uses, each by
name: reading the repository and its sign-in; listing, reading, creating, editing, commenting on,
marking ready, merging, checking out, closing and reopening pull requests and reading their checks;
listing, reading, watching and re-running workflow runs, and starting a workflow; and `gh api`;
reading its own clearance record (`~/.cache/devstride/release-clearance/`); and the DevStride
lookups a notice and a deferred container's close need (`resolve_label`, `resolve_user`,
`get_work_type_hierarchy`, `archive_item`). Limits: 1500 turns, $150 and 600
minutes, on `opus` at `high` effort. A repository's own release commands (its release
classification, documentation and post-deploy hooks) go in its `unattended.allowedTools`; its
pre-ship and deploy checks run through the long-command runner, which every list allows. Whatever
none allows hands the release back to a person.
