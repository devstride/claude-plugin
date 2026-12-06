---
load: contract
---
# Running a workflow with nobody at the terminal

`${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py` starts one headless Claude Code
session for one item (or, for Release, for the repository), opens the workflow's entry command in it, watches it, and ends it. The step
runner still decides every step. What the session may do without asking is fixed when it starts,
from the workflow's `unattended` block; anything else is refused at once, and the step that met it
is handed back to a person rather than left waiting at a prompt nobody can see.

```
python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py" run --workflow <id> --item <item> [--cwd <dir>] [--session-id <uuid>] [--plugin-dir <dir>]
python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py" run --workflow release [--cwd <dir>] [--session-id <uuid>] [--plugin-dir <dir>]
python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py" probe [--only <control>,<control>]
```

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

The machine's own Claude Code settings still apply to the session, as they do to any session a
person starts there: an allow rule in them allows that tool too. A repository's own allow rules
(its `.claude/settings.json`) apply only once that folder has been trusted in Claude Code; until a
person has opened Claude Code there once and accepted, a headless session ignores them.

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
- `no-workflow` — no entry for that workflow id (this version has two: `build`, opened with
  `/devstride:build-item <item>`, and `release`, opened with `/devstride:release backstop` for the
  repository, with no item);
- `no-claude`, `claude-too-old`;
- `cannot-report` — the session would not show its live status, the run's history is switched off,
  or the machine holds no key it could be sent with: a run nobody can see is never started;
- `no-unattended-block`, `bad-unattended-block` (naming the first faulty path).

## What it prints

One JSON object a line, each with `event` and `at` (UTC):

- `started` — `sessionId`, `name` (`<item> <workflow name>`; `Release backstop` for a release), `pid`, `claudeCode`, `signIn` (a word,
  never a key), `workflow` (`id`, `name`, `version`, `source`, `fallback`), `allowedTools`, `limits`,
  `model`, `effort`, `cwd`;
- `denied` — `tool` and `subagent`; never the call's input;
- `handed-back` — `run`, `step`, `reason`;
- `ended`, always last — `outcome` (`finished`, `waiting`, `stopped` or `failed`), `run`, `step`,
  `reason`, `turns`, `costUsd` (Claude Code's own estimate), `minutes`, and `takeover`: the folder
  and `claude --resume <session id>`.

Exit 0 once `ended` is printed, whatever the outcome; 1 when the launcher itself failed. A release
session that leaves no unfinished run (its backstop check started no release, or the release it ran
finished) ends `finished`, with no `run` or `step`, and the first line of its last message as the
`reason`; the run's own history says which.

## How a session ends

- **A refused call** (the session's or a subagent's), **a limit**, or **an error result**: the
  session is ended at once, and each step it left issued is handed back with the reason
  (`Refused with nobody to ask: <tool>: <command or file>`, `Reached the turn limit (<n> turns) with
  nobody to ask`, and so on).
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
`prompt-route`, `prompt-hook`, `answer-schema`, `resume`. It prints one JSON document with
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

## Build's block

Build (version 3) allows file edits and writes, skills and subagents; reading the plugin's own
folder (`Read(/${CLAUDE_PLUGIN_ROOT}/**)`: two slashes make a rule's path absolute, and a session
may already read its working folder); the git commands the loop
uses, each by name (status, diff, log, show, the ref readers, fetch, pull, branch, checkout,
switch, add, commit, push, merge, `rebase --onto`, the object readers, `worktree list`, the user's
name and e-mail, and a branch's own `branch.*` settings); the plugin's own scripts run with `python3`, `bash` or
`sh` from the plugin folder; and the DevStride tools the loop calls, under both names the connection
goes by (the plugin's and a project's own), the read-only `whoami` among them. Limits: 1000 turns,
$100 and 480 minutes, on `opus` at `high` effort (the loop's own default; a lighter model kept
reaching for commands outside its list). A repository whose own checks or commands go beyond that list allows them in
its own Claude Code settings or in its organization's workflow.

## Release's block

Release (version 2) is what the release backstop's clock starts
(`${CLAUDE_PLUGIN_ROOT}/skills/release/references/backstop.md`, "Who runs it"). Every full release
definition opens through `/devstride:release`, so this one block governs whichever the repository's
`release.clearance.scope` picks. It allows Build's list without `git rebase --onto` (a release
merges and never rebases), plus `git merge-tree` and the GitHub commands a release uses, each by
name: reading the repository and its sign-in; listing, reading, creating, editing, commenting on,
marking ready and merging pull requests and reading their checks; listing, reading, watching and
re-running workflow runs, and starting a workflow; and `gh api`. Limits: 1500 turns, $150 and 600
minutes, on `opus` at `high` effort. A repository's own release commands (its release
classification, pre-ship checks, documentation and post-deploy hooks) are allowed in its own
Claude Code settings; whatever neither allows hands the release back to a person.
