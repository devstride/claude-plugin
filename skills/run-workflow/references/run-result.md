---
load: contract
---

# The result an unattended run leaves

The launcher's contract is `unattended.md`; this is the one thing a program that starts runs reads.

Every launch leaves one JSON file, written by the launcher and by nothing else:
`${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/run-results/<session id>.json` (the person's own file;
`started` and `ended` name it as `result`; removed after 14 days). It is the one record of how a run
ended, and the machine's supervisor settles its start command from it, never from the lines the
launcher prints. The launcher writes it once its arguments are read, as `running`, and again at
every ending, a refusal to start included (exit 2 still, `outcome` `failed`, the refusal as the
`reason`); only a command line it could not read, or one from a session that is itself unattended,
leaves none.

| Field | What it holds |
|---|---|
| `version` | `1` |
| `state` | `running`, then `ended` |
| `sessionId`, `workflow`, `item`, `cwd` | what was launched, and where |
| `pid`, `pidStarted` | the launcher's process, and when it started (seconds), so a reused process id is not mistaken for it |
| `launched`, `sessionPid` | whether the session started, and its own process |
| `startedAt`, `endedAt`, `firstStartedAt`, `launches` | this launch's times; the session's first launch; how many launches it has had |
| `outcome`, `reason` | `finished`, `waiting`, `stopped` or `failed`, and one plain line saying why (null when a run simply finished) |
| `run` | the run's id, or null when none was opened |
| `lastCompletedStep` | `{id, verdict}` of the last step the run finished, or null |
| `openStep` | `{id, attempt, handedBack}`: the step the run is at, and whether it was handed back to a person; null when nothing is open |
| `holds.claims` | each claim the session took, as DevStride holds it now: `{kind, key, state, expiresAt}`, `state` being `held`, `released` or `expired`. `null` when the machine holds no key that may read claims or DevStride did not answer: unknown, never "none" |
| `holds.checkout` | `{path, lease}`: `held` when the starting program passed `--leased` (it leased the folder for this run), the session started and the run did not finish; otherwise `unknown`, which is the repository's own pool to say |
| `next` | `{action, step, reason}`, below |
| `turns`, `costUsd`, `minutes`, `takeover`, `resumeFailed`, `organizationUnconfirmed` | as on the `ended` line |

`next.action` says what is safe to do, and `next.reason` why, in one line:

- `none` — the run finished.
- `resume` — start the item again: the run carries on where it stopped, in the same session when it
  can. After a limit, an error, a process that ended, or a launch that never opened a run.
- `rerun-step` — `step` was issued and never answered (the launcher was killed): issuing it again is
  safe, and starting the item again does so.
- `needs-person` — a person acts first: a refused call (the same call would be refused again), a
  turn that ended with the step open, an approval, a question, a stop a person placed, a run that
  stopped on a failure, or a launch the launcher refused.

**Reading it.** `python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/workflow.py" result`
with `{"session": …}`, `{"runId": …}` or `{"item": …}` (the newest launch that matches) on standard
input prints the result; `no-result` when there is none. A result still `running` whose launcher is
gone is printed with `state` `interrupted`: `run`, `lastCompletedStep`, `openStep` and `next` are
worked out from the run's saved state, and the file is left as it is. `settle` then writes the
ending such a launch could not (`waiting`, the step handed back).

## Cited by

- `skills/run-workflow/references/unattended.md` — "The result a run leaves".
- `skills/run-workflow/references/workflow-runner.md` — the `result` command.
