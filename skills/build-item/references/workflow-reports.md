---
load: contract
---
# Run history — the runner sends it, the agent forwards nothing

The loop's steps are written down as data, `${CLAUDE_PLUGIN_ROOT}/workflows/build.json`, and the
step runner (`${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/references/workflow-runner.md`) keeps a
history of every run: one event for each thing that happens (the run starts; a step is handed out,
answered, decided without being run, or waits; the run stops, is resumed, goes back, changes hands
or ends). **The runner sends that history to DevStride itself**, with the machine's own DevStride
key, after each command. The agent forwards nothing: an answer holds no report to send, and no
DevStride tool is called to say where a run is. **History only observes:
it never chooses, reorders, gates or skips a step.**

## The switch

History is ON unless the repository's `.claude/ds-config.json` sets `workflows` to `null`, or the
machine sets `DEVSTRIDE_WORKFLOWS` to `0` (`false`, `off` and `no` also count). An absent key means
on. Off → nothing is kept and nothing is sent for the whole run; switched off part-way, what
already waits is not sent while it is off.

**The conversation has a switch of its own**, for a team that wants steps in DevStride and its
prompts and replies on its own machines: `workflows.conversation` set to `false` in the
repository's config, or `DEVSTRIDE_WORKFLOW_CONVERSATION=0` on one machine (`false`, `off` and `no`
also count). Off → nothing of the
conversation is read, kept or sent, and the run's history goes as before. It only narrows: on, the
conversation is still sent only when DevStride says the organization keeps conversations.

## What the agent does: say one line, once

An answer may carry `say`. Say that line to the person once, in plain words, and carry on:

- *"This run's history is not reaching DevStride yet; the run carries on, and the history is sent
  once DevStride can be reached."* DevStride could not be reached, refused the call, or is a
  version that does not take history yet. The events wait in a file beside the run's state, the
  runner tries again no sooner than a minute later, and a later command sends them in order: one
  of this run, or, once this run is over, one of a later run in the same repository.
- A line saying the rest of this run's history is not kept: DevStride holds as much as it keeps
  for one run, the waiting file outgrew its size, or DevStride is missing a part this machine no
  longer holds. The run carries on, and nothing more is said.
- A line saying this machine could not keep part of the run's history (its waiting file could not
  be written). Those events are lost; the history itself carries on.

**Lost history is recorded, counted and told.** In each of those cases the runner keeps the reason
and how many events it did not keep on the run's state (for a run already over, while its state
is still kept), and tells DevStride itself, so the run's page says what was lost; a report that
fails waits a minute and is tried for up to a week. `status` shows both (`lost` and `dropped` in its `history`), and how far
the run's conversation got (`status` in its `conversation`: `queued`, `complete`, `incomplete`,
`local-off`, `not-kept`, `off` or `unknown`).

**Never retry a send, never wait on one, never stop or slow a step because of one.** The runner
gives each command one bounded try, a few seconds in all, and hands out the step whatever became
of it. There is nothing to send again by hand: `status` with `"all": true` and `"unsent": true`
lists the runs whose history DevStride does not hold yet (`unsent`) and the runs that lost part of
theirs (`lost`), and `/devstride:doctor` reports both.

## What is never sent

No home folder, key or token. If DevStride keeps conversations, the run's
requests, replies and tool inputs (files written too) go, cleaned twice; never tool output,
thinking, helpers or what follows the run.

## Cited by

- `skills/build-item/SKILL.md` — the run's steps ("the runner sends the run's history itself").
- `skills/run-workflow/SKILL.md`, `skills/run-workflow/references/workflow-runner.md` and
  `skills/run-workflow/references/step-agents.md` — what the runner keeps and sends, and what a
  step agent therefore leaves alone.
- `skills/plan/SKILL.md`, `skills/rebalance/SKILL.md`, `skills/release/SKILL.md` and
  `skills/branch-hotfix/SKILL.md` — each loop's History step.
- `skills/build-item/references/progress-table.md` — the `Run history` row.
- `skills/setup/references/config-defaults.md` and `README.md` — the `workflows` switch.
- `skills/doctor/references/workflows-checks.md` — unsent and lost history, and the two switches.
