---
load: contract
---
# The machine's budget — heavy checks, agent sessions and free memory

Several agent sessions on one computer compete for its processor and memory. Two full test runs at
once starve each other and fail with timeouts that read exactly like regressions, and a machine
with too many sessions or too little memory left makes every one of them slower. The machine's
budget is one limit per computer that every session on it obeys, whatever repository it works in.

## The settings

`machineBudget` in the repository's `.claude/ds-config.json`, every key optional:

| Key | Value | What it limits |
| --- | --- | --- |
| `heavyChecks` | integer, 1 or more | heavy checks running at once on this machine, across every repository and session |
| `maxSessions` | integer, 1 or more | live agent sessions that may start work: the oldest are admitted, a newer one waits until one ends |
| `minFreeMemoryMB` | integer, 0 or more | below this much free memory, new work waits |

A machine sets its own limits in `machine-budget.json` in the plugin's configuration folder
(`$XDG_CONFIG_HOME/devstride-plugin/`, else `~/.config/devstride-plugin/`, or
`%APPDATA%\devstride-plugin\` on Windows), with the same keys. The machine's file wins key by key,
and either alone is a budget. With neither, nothing waits and nothing is reported. A value that is
not a whole number in range is ignored and named in `status`'s `ignored`. The limit belongs to the
machine and is changed by editing a file; nothing is deployed to change it.

## The commands

All three are `python3 "${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/machine_budget.py" <command>`.

- **`run --label <check> -- "<command>"`**: runs only a check the config names (a `verify.*` value
  or `preShipChecks[].command`, exactly as written; else exit 2, not run). It waits for a heavy-check slot, in the order checks asked,
  and for free memory, then runs the command and exits with its exit code. While it waits it prints
  `WAITING for a heavy-check slot: held by <session> (<checkout>, <item>) since <local time and
  zone>` once, and again only when the holder changes, or `WAITING: free memory <n> MB is below
  this machine's floor of <m> MB`. A memory wait longer than 30 minutes (`--max-memory-wait`) runs
  the command anyway and says so. With no budget it runs the command directly. Give the shell call
  a timeout long enough for the wait as well as the command.
- **`admit [--wait]`**: prints `ok` (exit 0), or `wait <reason>` (exit 2) while more live sessions
  than `maxSessions` are older than this one, or free memory is below the floor. With `--wait` it
  checks again every minute, saying the reason once and again when it changes, until admitted or
  60 minutes pass (`--max-minutes`), then prints its last answer.
- **`status`**: one JSON object: `budget` and its `source` (`repository`, `machine` or both), the
  `running` and `waiting` heavy checks (who, where, since), `liveSessions`, `freeMemoryMB`, this
  session's own waiting reason (`thisSession`) and `expectedWaitSeconds`: how long a heavy check
  asking now would wait (0 with a slot free and nobody waiting; else its place in the queue times
  the median of the last 20 durations; null until a duration is known). A dispatcher choosing
  between machines ranks them by it.

## Heavy checks (local-checks)

With a budget, every configured command the local gate runs goes through `run --label <the check's
name> -- "<the configured command>"`; a single spec runs directly, and the long-command runner, given the
command unwrapped, applies the budget itself. The receipt names the configured command, never the wrapper, so an unchanged command on an unchanged tree
is still reused. A wait is not a failure: the verdict is
the command's own exit code.

## Starting work (build-item, step 0)

Before the plan slot and any selection or resume, a build loop on a machine with a budget runs
`admit --wait --max-minutes 9`, with a 10-minute timeout on the shell call. On `ok` it selects as usual. On `wait <reason>` after the wait's bound it selects nothing, starts nothing,
claims nothing, and ends the run with that reason as its one-line report, so the person or the
dispatcher can start it again later or on another machine. With no budget `admit` says `ok` at
once.

## On the Agent Fleet

The built-in session reporter sends, on each start and beat, the session's waiting reason while
`run` or `admit --wait` waits (`waiting`, cut to 100 characters) and the budget's snapshot
(`machineBudget`: the three limits, the running and waiting counts and `expectedWaitSeconds`).
The Fleet shows the first as the session's waiting line and the second in plain words on the
session's detail. Both are read from this machine's own files, with no network call, and any
error sends neither.

## Live sessions and free memory

A live session is one the session reporter keeps a record for that has not ended and whose keeper
still holds its lock; with session reporting off sessions cannot be counted and `maxSessions` holds
nothing back. Free memory is free, inactive and speculative pages on macOS (`vm_stat`) and
`MemAvailable` on Linux; anywhere else it is unknown and the floor holds nothing back.

## Cited by

- `skills/build-item/references/verification-receipts.md` — the local gate's commands through `run` when a budget is set.
- `skills/build-item/SKILL.md` — step 0, `admit --wait` before the plan slot.
- `skills/setup/references/seam-registry.md` — the `machineBudget` setting.
