---
load: contract
---
# The research loop — a plan's tasks through DevStride alone

`research` walks a plan through the agent's own DevStride connection (the skill's "What it needs"
holds what it needs and never does). Where a fact would come from a repository's configuration in
`build-item`, it takes the built-in value here.

## The pick's request

`research-pick.py decide` reads one JSON object (its header spells the shape):

- **`items`**: every item under the plan root: `search_items` with `hierarchy` the root,
  `itemType` `workitem`, no `isDone` filter, limit 200 (more: page), then `get_item` on each with
  `fields` naming `number`, `title`, `status`, `priority`, `startDate`, `completedAt`, `parentNumber`
  and `relationships` (or `view: "full"`). Per item:
  - `leaf`: false when another item names it as its parent, else true;
  - `done`: its status is of the done type, or `completedAt` is set;
  - `clearsBlockers`: its status's `clearsBlockers` in `get_workspace_context`'s statuses (absent
    is false);
  - `priority`: its priority's place in its priority collection, 1 the highest; none is null;
  - `startDate` as read, else null;
  - `blockedBy`: the numbers of its `blocked_by` relationships. A target that is not under the root
    is read the same way and added with `leaf` false, so the pick can tell whether it is satisfied;
  - `latestRun`, for a leaf that is neither done nor clearing blockers: the newest run from
    `list_item_workflow_runs` as `{"state", "outcome", "waitingOn"}` (its `state`, its `outcome` and
    the `waitingOn` of its `position`), or null with no run.
- **`deferred`**: the plan's deferred-work items, found by
  `${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/deferred-container.py` exactly as
  `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/deferred-container.md` ("Finding it") says,
  with the built-in title `Deferred` and no legacy titles: `match` over the root's direct children,
  then `members` over every item read; the answer's `members` is the list.
- **`held`**: tasks another agent holds: `list_claims` kind `story`, `state` `live`, limit 500, then
  `python3 "${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/plan-slot.py" free` with the open leaves
  as `candidates`, those rows and `me`; its `held` list is passed as it is. Without claims (below),
  an empty list.

A blocker is satisfied by Done or a status that clears blockers and by nothing else, so a task In
Review holds up the next until a person moves it on. A task awaiting review, waiting for a person,
deferred or held is passed over; the rest are ordered by priority, the earlier start date, then
the `[N]` title number.

## Claims

Claims are DevStride's own (`claim_work`, `heartbeat_claim`, `release_claim`), with the rules of
`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/story-claims.md` and
`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/parallel-building.md`, except where this
section says otherwise.

- **The holder** is the output of `"${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/clearance-github.sh"
  identity`, without `--checkout`: there is no checkout. `me` is its digest
  (`python3 "${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/story-claim.py" digest`, the holder on
  stdin). Pass the holder only as that argument; never print it. Every claim call takes `machine`,
  `sessionName`, `session` and `payload` verbatim from
  `python3 "${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/claim_record.py"`, run in the current
  folder.
- **The plan slot**, once per run of the skill, before the first pick: parallel-building.md's "The
  plan slot" items 1 to 3 and its Full rule, with the limit from `get_active_agents_settings`'
  `maxParallelBuilds`, expiry the server's default, and the Room check (`plan-slot.py room`)
  before any slot is claimed, but no machine check (a research loop shares no test database). Full
  → say `full`'s message unchanged and end. A task given by number takes the slot of its plan
  as the build loop does, the root being its parent item, and runs once: the loop stops after it.
- **The story claim**, before the run starts: `claim_work` kind `story`, key the task, purpose
  "researching <task>", expiry the server's default; then `story-claim.py decide` with mode `select`
  (a task given by number: `named`) and follow its action as story-claims.md's "Never decide by
  eye" says. `skip` → back to the pick (the task now reads as held); `stop` → say its message and
  stop. On a win, `python3 "${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/session_item.py" record
  <task>`. Heartbeat it at each step with the step's `heartbeat.phase`; NOT HOLDER → stop, naming
  the holder.
- **Degrade**: `ABSENT`, `FORBIDDEN` (no permission to claim agent work), `UNREACHABLE` or any
  other error → carry on with no claims and no slot, said once: "Working
  without claims: <reason>. Another agent could pick the same task."

## Choosing a workflow

`get_workflow_for_item` with `itemNumber` the task, `trigger` `item-picked-up`,
`includeDefinition` true and `repository` the one the start will send: the output of
`python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/workflow.py" repository` (no input),
left out when it is null, so the workflow resolved here and the one DevStride starts agree. A
`--workflow` value that is no row's `id` in `list_agent_workflows` is a name: take the `id` of the
one row whose `name` matches, ignoring case and surrounding spaces (none or several → say so, stop).
When the `workflowId` of the answer's `match` is not that id, set it as the task's own workflow:
`invoke_api_operation` with `operationId` `setItemAgentWorkflow`, `path` `{"itemNumber": <task>}`
and `body` `{"workflowId": <id>}`. Its answer is the task's workflow afterwards, in the same shape,
and replaces the first. A refusal (not one of the organization's workflows, not published, not
starting when an item is picked up, or no right to edit the task) → say it and stop. `match` null
→ the "No workflow applies" stop of the skill's step 4.

## The run

`python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/workflow.py" start` with:

```json
{"definitionFile": "${CLAUDE_PLUGIN_ROOT}/workflows/build.json",
 "fetched": <the answer above>,
 "context": {"item": "<task>", "goal": "<the task's title>", "trigger": "item-picked-up",
             "mode": "select" | "named", "cwd": "<the current folder>"}}
```

(`${CLAUDE_PLUGIN_ROOT}` expanded). The built-in definition only names the entry: DevStride starts
the workflow the task follows, and hands out every step.

- **The answer must carry `engine` `devstride`.** Any other start (the organization's workflow
  would run on this machine, or the built-in one in its place) → `resume` with
  `{"workflow": "build", "item": "<task>", "close": true}` before any step runs, say "This task's
  workflow does not run on DevStride, so this loop cannot run it", and stop.
- **It must be the workflow "Choosing a workflow" resolved.** Before the first step, find the
  start's `runId` in `list_item_workflow_runs` for the task: its `workflow` `id` must equal the
  `workflowId` of the resolved `match`. Different, or the run not found → close it the same way
  before any step runs, say "DevStride started <the started workflow> for this task, not <the
  resolved one>; nothing ran", and stop.
- **A refusal** (exit 2) → say its line; `run-open` (a run of this task is already open) →
  `resume` with `{"workflow": "build", "item": "<task>"}` instead, which carries it on.
- **Each step** as run-workflow's loop steps 3 to 6 say. At `need-facts`, send only `changedPaths`,
  as null. Never run a command to find a fact.
- **The source check runs in a fresh agent**, never where the document was drafted: for a `run`
  whose `instructions` have `ref` `source-check`, heartbeat, then start a foreground agent (Agent tool,
  `run_in_background: false`) given only the document (the draft step's `done` `output` if it
  holds the draft, else where it was saved) and `instructions.text` framed by
  `instruction`; its whole answer is the step's `done` `output`.
- **`finished`** names the run's `outcome`: `completed` when the workflow ended, whether or not
  it handed the task to review (step 6 re-reads the task: in the review status, DevStride moved it
  there and commented), `held` when a step stopped it (its comment says what is missing), and so on. `waiting-for-person`, from `start` or any step, ends
  the task's work as `gates.md` says: say `say`, release the story claim, then stop. Any other end
  keeps the story claim (story-claims.md: a stop releases nothing).

## Cited by

- `skills/research/SKILL.md` — the pointer before the loop ("Read … in full before the first
  call, and again after a compaction").
