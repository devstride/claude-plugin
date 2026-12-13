---
load: contract
---
# The step runner — one step at a time, with the proof each step leaves

`${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/workflow.py` walks a workflow definition
(`${CLAUDE_PLUGIN_ROOT}/schemas/workflow.schema.json`) against the step contract catalog
(`${CLAUDE_PLUGIN_ROOT}/schemas/step-contracts.json`). **It decides and records; it never acts**: no
skill run, git only to read, and one bounded send per command (one time limit for every call), which
sends the run's own history to DevStride ("History", below). Whoever drives it runs the steps.
It decides which step is next, checks each step's answer and proof, and remembers where the run is,
also across a restart or a cleared conversation.
**Read `${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/references/workflow-contracts.md` in full before
writing or changing a definition or a contract, or when a stop names a refused proof and you need
why**: what `start` refuses, payloads, proofs and their bindings, the named rules, and what is
reported.

## Commands

`python3 -B workflow.py <command>`: one JSON object on stdin, one on stdout. Exit 0 is an answer.
Exit 2 is a refusal: exactly one `workflow: <code>: <message>` line on stderr, nothing on stdout,
nothing changed. Exit 1 is anything else, also one line: the runner or its install is broken, so
say the line and stop; never retry it. Every request may carry `session` (else the agent's own
session id) and names its run by `item`, by `runId`, or by being the session's only open run. A
run with no item is named only by its `runId`; a session holds one open such run of a workflow.

| Command | Request | What it does |
|---|---|---|
| `start` | `definition` or `definitionFile` (a file of at most 256 KB), `context`, `fetched`?, `replace`?, `rehearsal`?, `beside`? | Validates everything before writing anything, then issues the first step. An open run for the same session and item (no item: the same workflow) is refused (`run-open`) unless `replace` is true, which ends the old run as interrupted; with `fetched`, its current position comes back instead. `beside` true (no item, no `replace`) starts a second one on purpose (two open: `ambiguous-run`). `fetched` is the tracker's answer for the item (`fetching-the-workflow.md`): `start` pins the organization's definition or the built-in one and adds `definitionSource`, `workflow` and `notice`. `rehearsal` true runs what is not switched on yet (`skill-dormant`): only for a rehearsal a person asked for |
| `next` | `facts`? | The next action. Asked again before `done`, it hands back the issued step and attempt as they were: the step may already have acted, so only its `done` moves the run on. `facts` answer a `need-facts` in a run DevStride hands out (below) |
| `done` | `stepId`, `attempt`, `output` (the step's whole final answer, as text); optionally `model` and `effort`, what the step ran on, kept as a record and never checked (a word that does not read as one is left out) | Records the issued step's answer and returns the next action plus `recorded`. Any other step or attempt is refused (`not-current-step`), except the step a stopped run stopped on, repaired by hand |
| `wait` | `stepId`, `attempt`, `reason`? (one line) | For a step that waits inside itself (a queue, a deploy, another release): the issued step is reported `waiting` with the reason, on the same attempt, until its `done`. Nothing else changes: the step still ends with its verdict, and any other step or attempt is refused (`not-current-step`) |
| `hand-back` | `stepId`, `attempt`, `reason` (one line), `question`?, `questionText`? | For something outside the session that ran the issued step (an unattended launcher whose session met what it may not do, or ended with the step open): the step is recorded `waiting` with the reason as its verdict, and the run stops for a person (`needs-person`); `resume` issues it again. With `question` true (the launcher's word that the session ended its turn asking its person something) the step's `question` is `questionText` (the session's whole last message, line breaks kept, cut to 1,000 characters and then not whole; the reason instead when the part shown looks like a credential), else the reason; an error, an exit, a limit, a refusal or a stop is not one. A handed-back merge answers `resume` with the stop until `landed` is `false`. Refused as `wait` refuses (`bad-request`, `not-current-step`), and for a session a person stopped (`stopped-by-director`) |
| `status` | `evidence`?; or `all`, `others`?, `unsent`?, `cwd`? | Read-only (but the conversation switch seen off keeps the session's conversation local): `state` (running, stopped or finished), `position`, one row per step, a ready Markdown `table` and `history` (`events` kept so far, `unsent`: how many DevStride does not hold yet, `stopped`: why no more are kept, or null, `off`: true when history is switched off, `lost`: why part of it is not in DevStride, or null, `dropped`: how many events this machine did not keep) and `conversation` (`status`: how far the run's conversation got, `waiting`: batches still on this machine; `workflow-reports.md`). With `evidence` `true`, each row also carries its step's recorded `evidence`, `result` and `waiting`: a later step reads them there, never from memory. With `all` `true` and no run named: `runs`, this session's unfinished runs, oldest first, each with `runId`, `item`, `workflowId`, `state`, `position`, `stopped`, `waiting` and `cwd` (the checkout it is bound to); `others` `true` adds `others`: other sessions' unfinished runs in this checkout (`cwd`), with `sessionId`, adopted by run id once that session has ended; `unsent` `true` adds `unsent`: every run of this user on this machine whose history DevStride does not hold yet (`runId`, `sessionId`, `item`, `events`, `since`, `ended`), and `lost`: every run that lost part of its history (`runId`, `sessionId`, `item`, `reason`, `dropped`, `since`, `ended`, `told`: whether DevStride was told) |
| `result` | `session`, `runId` or `item` | Read-only: the result an unattended launch left (`run-result.md`) |
| `resume` | `workflow`, `answer`?, `cwd`?, `landed`?, `close`?, `beside`? | Continues after a restart or a stop, only a run of `workflow` (the id of the built-in definition this entry starts, such as `build` or `hotfix`; an organization's workflow standing in for it counts): this session's run of another workflow is refused `other-workflow`, another session's is never adopted. An issued step comes back as it was, otherwise as `next`. `answer`, a person's reply to a question, reaches that step's payload (as `answer`, whatever its contract maps) for that attempt only, never an attempt issued for another cause (a stale proof); at a `confirm` stop it must start with yes or no (the table below). At a `needs-person` stop given no `answer`, resume reads the one the person gave in DevStride (`get_workflow_run_answer`, one bounded call, none when history is off) and hands it on the same way; its `run-resumed` is the person's, with `answer` null and `answeredIn` `devstride`. Not answered yet, closed, not reachable, or not a yes or no at a `confirm`, the step is issued again with no answer. A merge stop comes back as the stop until `landed` is `false`. `close` `true` ends the run as interrupted |

The context: `item` (an item number or null), `goal`, `profile` (`name` and `source`),
`workingBase`, `oneOff`, `route` (`train`, `develop-pr` or `epic-release`), `releaseUnit`,
`reviewMoment`, `branchSlug`, `mode` (the story claim's mode:
`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/story-claims.md`), `cwd` (default: the current
directory), `trigger` (default: the definition's `startsWhen`; a `children-complete` trigger or
definition with any other on the opposite side is refused, `trigger-mismatch`). The runner adds `repository`. A `children-complete` start also needs `rollup`,
`rollup.py ready`'s answer for the item: any verdict but `READY` is refused (`rollup-not-ready`,
`rollup is WAITING: …`), and its claim is the story claim on the rollup item. A start is refused (`context-missing`) unless the context
holds every key a step's payload reads without a `?`: for the shipped contracts, all of them.

An action is one of:

- **`run`**: `step` (`id`, `name`, `phase`, `contract`, `attempt`), `skill` (the built-in skill to
  invoke), `payload`, `argument` (the contract's template rendered from the payload, else the
  payload as one compact JSON string: pass it to the skill unchanged), `heartbeat` and `agent`
  (where the step runs, `routine`, `judgement` or `conversation`: `step-agents.md` beside this file).
- **`finished`**: `outcome` (`completed`, the outcome a step ended the run with, such as `held`, or
  `declined` after a no at a `confirm` stop), `recordedOutcome` (below), `results` (each finished
  step's result by contract), `continuedPastFailures` (`stepId`, `verdict`: failed steps carried on
  past, shown failed: here only the behaviors report, on DevStride any step allowed to fail)
  and, there, `skippedByCondition` (steps their condition skipped) and `openCheckpoints`
  (steps done by hand awaiting a person, with each request). Say each non-empty list.
- **`stopped`**: `kind`, `reason`, `stepId`; a stop that waits for a yes or no adds `confirm`
  (true); a stop of a merge that answered adds `mayHaveLanded` (true), its `attempt` and the
  `commit` it was handed.
- **`waiting-for-person`** and **`need-facts`**: only in a run DevStride hands out ("Runs DevStride
  hands out", below). **Read `${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/references/gates.md` in
  full before acting on `waiting-for-person`.**

Every answer also carries `runId`, and `say` when there is one line for the person ("History",
below); `start` adds the definition's hash. An answer
adds `decided` (`stepId`, `attempt`, `verdict`) when the runner answered steps itself from the
repository's `.claude/ds-config.json`, with no model turn: a built-in step whose contract's
`configSkip` rule matched (the config lacks the hook or block the step would read) is recorded done
with the verdict its skill gives in that case, its evidence line beginning "Decided from the
repository's config". A config that cannot be read decides nothing. A `run` answer for a repository step (its source is `repo`) has `skill: null` and `instructions` (the committed file's text, path, commit and hash). Follow `instructions.text` as that step's skill, then answer `done` with the verdict line its contract names. A step run by an approved command or agent (source `command` or `agent`) has `skill: null` and `runner` instead: `fetching-the-workflow.md` says how to run it.

## A step's answer

The first non-blank line is the verdict: the contract's label, a colon and a space, one listed
value (the longest that matches), then the detail where the value takes one. The catalog names
each detail (`detailName`): `<name>` must follow the value, `[<name>]` may. Write verdict lines
exactly as listed. The lines after it, up to the first fenced block tagged json, are evidence; that
block is the result, one JSON object of at most 16 KB in which `proof` and `links` sit beside the
result keys. Nothing after it is kept. A passing local check, for example:

````text
LOCAL CHECKS: PASS (2 ran)
unit: 12 passed
```json
{"commands": ["unit", "lint"], "results": [], "receipt": "<receipt>", "tree": "<tree>", "head": "<commit>",
 "skippedSuites": [], "proof": {"kind": "receipt", "tree": "<tree>", "head": "<commit>", "receipt": "<receipt>"}}
```
````

`${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/workflow-fixtures.json` (`outputs`) holds one
passing answer per contract. The value's class decides what happens:

| Class | The step | The run |
|---|---|---|
| `continue` | done, if its result and proof are accepted | goes on |
| `skipped` | skipped | goes on |
| `redo:self` | done | issues the same step again, after whatever went stale |
| `stop` | failed | stops, kind `failed` |
| `ask` | waiting | stops, kind `needs-person`; the detail is the question |
| `confirm` | waiting | stops, kind `needs-person`, with `confirm` true; the reason is the verdict line |
| `rewind:<contract>` | done | runs again the nearest earlier step of that contract, the later steps whose proof no longer holds, then this one |
| `park` | never here: only a step a person does by hand gives it, and DevStride runs those | |
| `end:<outcome>` | done | ends with that outcome |

An `ask` or `confirm` answer, and a `hand-back` marked as a question, send what the person is
asked on the step's `step-answered` event (`question`: the text, cut to 1,000 characters and
withheld whole when it looks like a credential; `whole`; `choices`, yes and no for a `confirm`;
`freeText`, false for a `confirm`, which takes only its yes or no; `unattended`, true when the
session runs with nobody at its terminal). DevStride files it as a question of its own, tells the
person and takes their answer; it stores that event without the question, but the run's history
still holds the stop's reason (the same text) and, on an accepted `confirm`, the yes in the step's
result. `resume` reads the answer back. This covers runs whose steps the plugin decides on the
machine; a run whose steps DevStride hands out files no question yet. An unattended session still
never asks in its own conversation: it ends, and its launcher hands the step back.

**A `confirm` stop is answered, never re-run.** Show the step's evidence and ask the person;
`resume` with their own words as `answer`. An answer whose first word is yes records the verdict
as accepted: the step is done as it answered, on the same attempt, its verdict gains `(accepted)`,
its result gains `answer` (the answer's whole text, which later steps read as
`result:<contract>.answer`), and the run goes on. One whose first word is no ends the run with the
outcome `declined`. Any other answer is refused (`confirm-answer`, nothing changed). A `resume`
with no answer issues the step again, for a cause that was fixed meanwhile. Never write a yes for
the person.

A missing, unlisted or malformed verdict is a stop of kind `no-verdict`; a `continue` verdict whose
result lacks a required key is a stop of kind `failed`. Neither is ever read as a pass. Result keys
the contract does not list are dropped. A `count` is a whole number of at least 0.

What is reported, and what is never reported: `workflow-contracts.md`.

**No change.** A `continue` verdict marked `noChange` in the catalog (the build's `NO CHANGE`: investigated, and
nothing needed changing) is accepted only when the branch holds no change since
`origin/<workingBase>`, read by the runner itself; otherwise it is a `proof` stop
(`no-change-with-change`), and the change goes through every step like any other. Once accepted,
the risk check, local checks, behaviors report, review and merge after it are skipped, each a
`step-decided` event with the decision `no-change`, and the steps after them run as usual: the
completion closes the item with the conclusion. It is the only path that skips those five, and a
rewind to the build clears it.

## Waiting

An issued step that waits inside itself (a queue, a deploy) says so with the `wait` command: its
row in `status` says `waiting`, the run's `state` stays `running`, `position` is the issued step,
`status` with `all` gives the reason as `waiting`, and the step's `done` ends it. It reaches the
tracker as `waiting`. It is not a stop. A step that asked a question (`ask`, `confirm`) is a stop:
its row says `waiting` too, the tracker marks it `waitingOn: person`, and the run's `state` is
`stopped`.

## Going back

A `rewind:<contract>` verdict runs again the nearest earlier step of that contract, then the steps
after it that its answer touches, up to the step that answered. The step it goes back to always
runs and stops on failure (`start` refuses any other, `rewind-not-always`). For each step in between:

| The step | After the rewind |
|---|---|
| Switched off | Stays off |
| Passed, its proof bound to the tree, patch or story | Kept while that proof holds and no step it requires answered differently; else runs again |
| Passed, with no proof binding (every release step) | Runs again |
| Failed and carried on past (`onFail` `continue`) | Runs again; the old failure no longer counts and leaves `continuedPastFailures` unless it fails again |
| A step whose verdict recorded the run's outcome | Its record is dropped until it answers again |

A bound step recorded again with its last accepted verdict, on a proof that still holds
(bookkeeping files left out), changes nothing: the steps after it keep their results. A step with
no proof binding never counts as answering the same.

## Counting a step's re-issues

One rule decides when a step that keeps coming back stops the run (`attempts-exhausted`). The limit
is the contract's `maxAutoRedo`, else five.

| Why the step is handed out again | Counted |
|---|---|
| The plain order, a person's `resume`, a person's `answer` | Never |
| Its proof went stale or did not match (the runner's own re-issue) | Yes |
| A rewind went back to it | Yes |
| Its own verdict asked for another go (`redo:self`) | Only where its contract sets `maxAutoRedo` |

The count goes back to zero when the step's proof holds, and when a person
resumes the stop. A step is never handed out more than 50 times, whatever the cause.

## Stops

| Kind | What happened | What a person does |
|---|---|---|
| `failed` | The step answered with a stopping verdict, or its result was incomplete | Fix the cause, then `resume`; or do the step by hand and report it with `done` |
| `needs-person` | The step asked a question, or (`confirm`) waits for a yes or no, or was handed back (`hand-back`) | `resume` with the `answer` |
| `no-verdict` | The answer did not open with a verdict the contract lists | Run the step again (`resume`), or report its real verdict with `done` |
| `proof` | A proof was refused by a value or a named rule, or could not be checked | Fix what the reason names, then `resume` |
| `attempts-exhausted` | The same step came back up to its limit ("Counting a step's re-issues"), or it has run 50 times | Find why its proof never holds, then `resume`, which resets the re-issue count but never the 50 |

**A merge stop** (`mayHaveLanded`, any kind): the merge answered, so it may have landed before it
stopped. Check its `commit` with the landing test
(`${CLAUDE_PLUGIN_ROOT}/skills/merge-story/references/merge-paths.md`, "Already landed"), which has
three answers. Exactly that commit landed → report it with `done` on that attempt; never `resume`,
which reads the moved checkout as new work. It landed, but the check cannot prove how → a person
reads everything the base gained past it, merges included (`git log --oneline
<commit>..origin/<workingBase>`), for any later commit of this story and any merge commit made on
the story's branch. A hint, not decisive: a commit of `git rev-list <commit>..<story-ref>`
(`origin/<branch>` where it exists, else the local `<branch>`) that `git merge-base --is-ancestor
<that> origin/<workingBase>` finds on the base is one to look at; an upstream commit the story
branch merely contains (a rebase, a base merge) is not story work. Neither among it (a release or
other checked landings) → `done` naming that commit; either among it → `done` is not valid: `resume` with `"close": true`, and the person is told that work landed without this run's
checks and review; unsure → the stop stays
(`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/run-stops.md`). Nothing landed → `resume` with
`"landed": false`. Until then `resume` answers with the same stop (`merge-may-have-landed`).

## History

**The runner keeps the run's history and sends it itself; the driver forwards nothing.** One
event per change, numbered from 1 (`${CLAUDE_PLUGIN_ROOT}/schemas/run-events.schema.json`); a
refused command writes none. Each command journals to an owner-only outbox beside the state,
writes the state, then tries once (seconds) to send what DevStride lacks, oldest first, with the
machine's key, then ended runs' leftovers. A failed send keeps the outbox, waits a minute, never
stops a step; `say` is one line, said once a run. If DevStride says so, the conversation
follows (Claude Code's prompts, replies, tool calls; no tool output or credentials).
Last, the runner tells DevStride what did not reach it (lost history, how far the conversation got).
`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/workflow-reports.md` is the authority for the
switches (`workflows`, `DEVSTRIDE_WORKFLOWS`; for the conversation alone `workflows.conversation`,
`DEVSTRIDE_WORKFLOW_CONVERSATION`) and those lines. Once any step in a Claude Code session finds
the conversation switch off, the rest of that session's conversation stays on this machine; new
sessions upload once it is on.

How a run's end is named to the tracker: `completed`, or the `recordsOutcome` (`landed`,
`handed-up` or `shipped`) of its latest finished step whose verdict carries one
(`COMPLETE: LANDED` → `landed`, `DONE` → `shipped`), when the workflow answer's `runOutcomes` lists
it; a dry run (`end:dry-run`) `ended-early`; one held, replaced or declined (a no at a `confirm`
stop) `interrupted`, never `landed` or `shipped`; any other stop `failed`. A `needs-person` stop
ends nothing: the run stays open and `resume` carries it on. A tracker listing no `runOutcomes` is
never told `landed`, `handed-up` or `shipped`. A step repaired by hand (`done` on the step a run
stopped on) shows in the tracker as a later attempt: it never changes a finished one.
The run's last event also carries a summary for people (`headline`, `body`) from the latest
finished step whose contract's result names both (Build's `complete@1`), each one line, at most
120 and 1,200 characters; no headline, or no such step, sends none.
`judge` reads an item and the tracker's answer for its runs and says whether the newest
run did every step its definition requires: `complete`, `incomplete` (with the steps never
reported, failed or never finished), `running`, `unknown` (no stored definition) or
`not-reported`.

## Heartbeat and ship intent

A `run` answer's `heartbeat` holds `phase`, `stage` and `shipIntent`. Send `phase` as the story
claim's heartbeat phase exactly as `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/story-claims.md`
describes; null means no heartbeat. `shipIntent`, when not null, is the ready request for
`"${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/ship-intent.py" record`
(`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/ship-intent.md`).

## Resuming

State is one owner-only file per session and item (for a run with no item, per session and run
id; one an earlier plugin wrote is carried on under its run id) under the user's cache folder
(`$XDG_CACHE_HOME`, else `~/.cache`), refused when that folder is under a `.git` folder or inside
the plugin, pruned after seven days. After a compaction: `status`, then `resume`. A cleared
conversation is a new session: `resume` with the item (or the run id) adopts the newest unfinished
run that another of this user's sessions left on this machine for this repository (the same
remote, or, with none, the same git folder; another repository's is refused,
`run-other-repository`; one of another organization than the session's, when both are known, is
refused `run-other-organization`), keeps its run id, re-binds it to the adopting checkout (`cwd`, default the
current directory) and names the old session and checkout in `adoptedFrom`; its history records the
takeover and carries on, with what the old session left unsent. Both kinds of run are adopted the
same way: one with an item by the item, one with no item only by its run id (listed by `status`
with `all` and `others`). A finished run is never adopted, and an adoption that
would overwrite this session's own open run for that item (no item: of that workflow) is refused (`run-open`), unless a resume by run id says `beside` `true`, as a start may. **An adopted
run goes on only on its story branch** (the branch step's `branch`) until its merge has finished:
while the checkout is on another branch or none, every command that would hand out a step (a
stop's answer too) is refused (`wrong-branch`, naming the branch; nothing changes, the adoption included), so check the
branch out and send the same request again: `git fetch origin
"+refs/heads/<branch>:refs/remotes/origin/<branch>"` (for a branch only here it fails,
harmlessly); then `git checkout <branch>` when it exists here, else `git checkout -b
<branch> origin/<branch> && git config branch.<branch>.remote origin && git config
branch.<branch>.merge refs/heads/<branch>` (so a bare `git push` works where the clone's
fetch rule misses the branch); `git rev-parse --abbrev-ref HEAD` printing it. The branch held by
another worktree (`git worktree list`), or absent here and on the remote → STOP, naming what a
person must do: free it there, or push it from the checkout that has it. Only `close` and a merge handed back
as it was issued are exempt: the merge may have landed and deleted the branch, and its landing is checked first.
**A run is carried on only by a plugin at least as new as the newest that started or carried it**, and as the
workflow it pinned needs (`minPluginVersion`): a `start` that meets it, a `resume`, an adoption, `next`, `done`, `wait` or
`hand-back` from an older plugin is refused (`plugin-older-than-run`) before anything is written,
naming the version to load. Say it as it reads: the person loads that version or a later one
(`/devstride:update`, then `/reload-plugins`) and resumes; `status` still reads the run.
The runner cannot tell a live session's run from a dead one's: the driver checks the story's claim first. Two
sessions driving one run at once are not supported.

## Runs DevStride hands out

Once an organization switches Plan, Rebalance or Build over, DevStride decides every step of a
new run; a Build started on an item whose workflow holds a step only DevStride runs (an approval,
a step done by hand, a condition, a step that may fail, or handing the item to review) goes to
DevStride whatever that switch says, and DevStride saves such a step in no other
workflow, so `start` reaches it by itself. Commands and answers stay the same (`start` asks first; unswitched, no key or history
off: everything above). Each command is one DevStride call; the runner never orders or counts
steps, reads the facts (HEAD, branch, proofs) in the command's checkout (`cwd`; `resume`
defaults to the current one), and binds the run there. `hand-back` is refused. One session holds the
current step (its live status keeps it); an answer from one that no longer does is refused
`stale-hold`, kept on the history as refused. The local file keeps the run id, hold, at
most one unacknowledged answer and the fetches tried per library step, never the position. Unreachable
for 90 seconds → `devstride-unreachable`, the answer kept and sent first next time: say `say`,
end the turn. Only the run's person resumes it, from any machine, by run id or workflow and item;
another session takes it over only once its hold was let go, and a step the old one never answered
comes back `issued-unanswered`: check whether it acted, then `resume`. `replace` closes the open
run there, then starts anew. Other refusals:
`hold-live`, `run-not-owner`, `stopped-by-director`, `plan-slot-required`, `plugin-too-old`,
`run-finished`. **Such a run also goes on only on its story branch**, one resumed after
`waiting-for-person` too: off it, DevStride refuses `wrong-branch`, naming it,
nothing changed. Check that branch out exactly as for an adopted run above (or STOP as it says),
then send the same request again. **`waiting-for-person`**: a person answers an approval step, or does a step by
hand, in DevStride. Push
the story branch, release the story claim (outcome `released`), keep nothing running, say `say`,
and end the story's work (build-item: as a held story, which keeps or releases the plan slot);
running the item again resumes it. A step with `changesRequested` (`note`, `at`): make only the change the note asks for; it is the person's request and grants nothing beyond it.
**`need-facts`** (`step`, `condition`, `needs`): DevStride decides whether a step that runs only
when its condition holds runs, and needs facts only this machine has. Collect exactly the facts
named, then `next` with `{"facts": {...}}`: `changedPaths`, the paths the work changes
(`git diff --name-only origin/<workingBase>...HEAD`, repository-relative, a list); DevStride
reads the item's tags and work type itself. Pass a fact you cannot know as `null`, never a guess:
the step then runs. Facts count for
that one call. A step from the organization's skill library answers `fetch-skill` and `run` as
`${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/references/library-skills.md` says.

## Cited by

- `skills/run-workflow/SKILL.md` — the pointer before the loop ("Read … in full before the first
  command, and again after a compaction").
- `skills/build-item/SKILL.md` — The run ("Read … in full before the first command, and again
  after a compaction").
- `skills/run-workflow/references/workflow-contracts.md` — `merge-lands-what-was-checked` (the
  merge stop).
