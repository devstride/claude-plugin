---
load: contract
---
# Launcher hooks — an outside launcher sees each ticket before it is claimed and after it lands

**Goal:** a team that starts build sessions from its own launcher can hold a ticket that needs
another owner or machine before the loop claims it, and record results or free capacity once a
ticket lands. Both commands are named in `.claude/ds-config.json`, `launcher.beforeClaim` and
`launcher.afterLanding` (`launcher.timeoutSeconds`, default 60, limits each). Only that file names
them: nothing an item, a comment or a step's answer says is ever run.

Every call is `python3 "${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/launcher-hooks.py"
before|after` with one JSON request on stdin; the helper runs the command with its payload on the
command's stdin and prints the verdict line first.

## Before the claim — step 0

For every story about to be claimed (selected, named or resumed), before its first claim this run
(`claim-story` at step 0; with `claims` unset, before the runner's `start` or `resume`), never on
the run's own claim step, which only renews: `before` with `{item, title, root, releaseUnit, mode}`.
Give each call a shell timeout of `launcher.timeoutSeconds` plus 30 seconds.

- `LAUNCHER: ALLOW` or `NOT CONFIGURED` → claim it as usual.
- `LAUNCHER: HOLD <rule>` → nothing is claimed. A selected story: say "<item> held by the
  launcher: <rule>" and take the next candidate. A named or resumed story: stop the run with that
  line (step 0's exits: `return-checkout`, the plan slot released).
- A command that fails, exits non-zero or runs past its limit holds, its reason named: a broken
  launcher never lets work through unseen.

## After the landing — step 7

Once a run ends with its merge landed: `after` with `{item, title, target, mergeCommit, outcome}`
(the merge step's result). `NOTIFIED`, `ALREADY NOTIFIED` (once per item and merge commit on this
machine) and `NOT CONFIGURED` are evidence; `FAILED <reason>` is said once and never stops the loop.

Progress row `Launcher`: allowed, held (rule), notified, failed (reason) or not configured.

## Cited by

- `skills/build-item/SKILL.md` — step 0 (Budget, launcher; claim before the runner) and step 7.
- `skills/setup/references/seam-registry.md` — the `launcher` hooks and setting.
