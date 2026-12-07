---
load: contract
---
# Fetching the workflow for an item

Read by `build-item` and `run-workflow` at the point where they call `workflow.py start`. It asks
DevStride which workflow the organization published for this item, so that its own workflow runs
instead of the built-in one. **A failed fetch stops the run only when the organization requires
its workflow** (Required, below); otherwise the built-in workflow runs exactly as it would have.

The fetch is on by default for every install connected to DevStride, with nothing to set up. The
one switch that turns it off is the one that turns the run history off: `workflows` set to `null`
in `.claude/ds-config.json`, or the machine variable `DEVSTRIDE_WORKFLOWS=0`. With it off, skip
steps 1 to 4 and start with the built-in definition alone.

1. **Once per run, at its start.** One attempt; never a retry, never a message per step. Where
   the server's tools load on demand, one tool search for `get_workflow_for_item` is the only
   lookup. A tool that is not in the tool list, or that one search does not find, is `ABSENT`:
   never try another tool or route in its place (no `invoke_api_operation`), and never retry. An
   older server and an unreachable server also count as the one failed attempt.
2. **The repository**: `python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/workflow.py" repository`
   (no input) prints `{"repository": "host/owner/name"}`, or `null` outside a repository or with
   no usable remote. Never send the raw remote address, which can carry a credential.
3. **Call `get_workflow_for_item`** on the agent's own DevStride connection with `itemNumber`,
   `trigger` (`build-item`: always `item-picked-up`; `run-workflow`: the trigger its invocation
   names, `on-demand` when it names none), `repository` (left out when null) and
   `includeDefinition: true`.
4. **Pass the answer to `start`** as `fetched`, beside the built-in definition the entry skill
   always passes, with `trigger` in the `context`. On failure pass instead
   `{"error": "<code>"}`: `ABSENT` (the tool is not offered), `FORBIDDEN` (the key is refused),
   `UNREACHABLE` (the server could not be reached) or `ERROR` (anything else).
5. **Say the runner's `notice` line verbatim** when it is not null, once. It is set only when
   the organization's workflow runs, or when DevStride sent a workflow this plugin could not run;
   never for "no workflow" and never for an unavailable server, which stay silent.

The runner checks what came back and decides; the entry skill never judges the answer itself.
An answer's `runOutcomes`, where the tracker sends one, lists the run endings it accepts; an ending
a step recorded is named to the tracker only when listed (`workflow-runner.md`, History).
It pins the definition it chose for the whole run: `next`, `done`, `status` and `resume` read only
that copy, and a second `start` for a run under way keeps it, so a workflow published or archived
meanwhile changes only the next run. `status` names the workflow (`workflow`) and where it came
from (`source`, for example `built-in (DevStride unavailable)`).

## Required

A person can mark one of the organization's workflows **required** on its page in DevStride. The
answer then names it as `required` when it applies to the item, and lists every required workflow
as `requiredWorkflows`. `start` refuses with `workflow-required`, before anything is written and
before any branch exists, whenever the run would otherwise put the built-in workflow in its place:

- the answer names a required workflow this plugin cannot use (not served, incomplete, failed its
  integrity check, needs a newer plugin, not runnable here);
- the fetch failed (`ABSENT`, `FORBIDDEN`, `UNREACHABLE` or `ERROR`) and the last answer for this
  repository on this machine listed a required workflow. The runner keeps that list per repository
  in its state folder and replaces it with each answer's list; an answer with no list (an older
  DevStride) leaves it as it was.

A fetch switched off (no `fetched` at all) is never stopped. Say the refusal's line as it is: it
names the workflow, the reason and what to fix, and the item is started again once the cause is
fixed. Nothing else in the run changes.

## A workflow that adds steps to a built-in one

An organization's workflow can add steps to a built-in one instead of copying it. DevStride then
serves the built-in as it ships now, with the added steps in their places, as an ordinary
definition. When an added step has lost its place (the built-in step beside it is gone), the
answer carries `layerConflict` and no definition, and `start` refuses with
`workflow-layer-conflict` before anything is written, required or not. Say the line as it is: a
person moves the step in the workflow editor and publishes, then the item is started again.

## A step that runs a skill file from the repository

A step whose `run` answer has `skill: null` carries `instructions` instead: `{source: "repo", ref,
version, hash, text}`, read from the committed file at the commit the checkout is on, never from
an uncommitted edit (a library step's text arrives the same way, `source: "library"`:
`library-skills.md`). Treat `text` as that step's skill: do the one thing it says, then answer
`done` with the verdict line its contract names, exactly as for a built-in skill. The runner still
checks every proof the contract requires. A file that cannot be used (not committed, a link, an
unsafe path, over 64 KB, not text, no repository) stops the run with a plain reason: fix the file
or the workflow, commit, then `resume`.

## A step run by an approved command or agent

A team's own step (`custom@1`) may name, as its `run`, a `command` or an `agent` the repository
approves by name in `workflowRunners` (`start` refuses any other name: `unknown-runner`). Its
`run` answer has `skill: null` and `runner`: `{name, kind, hash, command}`. Run `runner.command`
in the checkout with one JSON object on its input, `{"name", "kind", "hash", "payload"}` (the
answer's own values), and send its whole output as `done`'s `output`. The helper reads the
command from the repository's config, never from the answer, runs it with the payload on its
input, and prints the verdict line first: the command's last `STEP: PASS`, `FAIL` or `HOLD` line,
`FAIL` for an exit other than 0 or a run past its time limit, `PASS` for exit 0 with no such line.
A runner no longer approved, or changed since its step was issued, runs nothing and fails the step.
