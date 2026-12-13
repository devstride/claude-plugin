---
name: research
description: "Work through a plan's tasks one by one with no code repository: research, write, hand to review."
---

**Human output.** Read `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/plain-language-output.md` once per top-level run; composed skills reuse it. Apply it to every message.

Arguments: $ARGUMENTS — `<plan root> [--workflow <workflow id or name>] [--limit N]`.

Walks a plan's tasks in order through DevStride alone: takes the next free task, runs the
workflow DevStride gives it (such as the "Research and report" starter: research, write with a
source for every claim, a fresh agent checks the sources, then the task goes to review), and moves
on, stopping when the next task waits on something a person still has to approve. It is never
chosen by `build-item` and never chooses it.

**Read `${CLAUDE_PLUGIN_ROOT}/skills/research/references/research-loop.md` in full before the first
call, and again after a compaction**: where each input of the pick comes from, the claim and slot
calls, and the run.

## What it needs, and what it never does

It needs no repository and no configuration file, and works in any folder. Inside a git repository
the workflow's own steps may commit there (the "Research and report" starter commits its document
on the current branch, never pushed), and the step runner and claim helpers read that repository's
settings as they always do. **When the current folder is inside a git repository** (the `checkout`
in `claim_record.py`'s `payload` is set), say so once before the first task, and carry on: never
refuse. This skill's own steps run no git command, lease no checkout, and make no branch, pull
request, CI run, review engine call or merge. It never marks an item Done and never moves one by
itself: a workflow's own review ending moves a task to review, and a person approves it by moving it
to a status that clears blockers, or to Done.

## The loop

1. **Read the plan** with the DevStride tools, every item under the root with its relationships
   requested by name (`get_item` with `view: "full"`, or `fields` naming `relationships`): the
   default summary and `search_items` leave relationships out, and a pick made without them runs
   blocked work out of order. Read each open task's newest run (`list_item_workflow_runs`) and the
   statuses' `clearsBlockers` flags (`get_workspace_context`). An argument that is a single task
   (no children) is that task alone: skip the pick, take it as named, and run it once.
2. **Pick**: `python3 "${CLAUDE_PLUGIN_ROOT}/skills/research/scripts/research-pick.py" decide` with
   the request the reference spells (JSON on stdin, one JSON answer on stdout; exit 2 is one
   refusal line: say it and stop). It applies
   `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/next-unblocked.md` as its paragraph "Callers
   with no repository" says. Never pick by eye. `stop` → say its `reason` as it reads, release what
   you hold (step 6) and end. `pick` → its `item` is the task.
3. **Claim it** before its run starts: the plan slot (taken once, kept across tasks) and the story
   claim, exactly as the reference's "Claims" says. Over the plan's limit → say the message, which
   names the organization's Parallel building setting, and end. Another live holder → back to step
   1. A key without the claims permission, or a server without claims → carry on unclaimed and say
   so once.
4. **Choose its workflow**: `get_workflow_for_item` with the task, `trigger` `item-picked-up`,
   `includeDefinition` true, and the same repository the start will send (the reference's
   "Choosing a workflow"; none outside a repository). With `--workflow` naming another workflow, set it on the
   item first (the reference's "Choosing a workflow"). No match → say "No
   workflow applies to this item. Add DevStride starters, then pick Research and report on the
   item's Agent workflow field, or pass --workflow "Research and report"" and stop (step 6).
5. **Run it on DevStride**: `start` with the step runner, then drive it exactly as
   `/devstride:run-workflow`'s loop does for a run DevStride hands out. Read
   `${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/SKILL.md` and the references it names before the first
   step, and follow its steps 3 to 6 to `finished`. A start that does not answer from DevStride's
   engine, a start of any workflow but the one step 4 chose, or a refusal, closes the run before
   any step and stops the loop (the reference's "The run").
6. **After the run**, by its outcome:
   - `completed`: read the task again and say where it now waits ("I101 now waits for your review
     in In Review"). Release its story claim (outcome `released`). Count it; at `--limit` tasks, or
     after a task given by number, stop; else back to step 1.
   - `held`, `failed`, `stopped`, or any other: say what happened and what the person can do, keep
     the story claim (a stop releases nothing: it lapses, or the session's live status releases it
     when the session ends, so no other agent runs the task again at once), then stop. Never skip
     ahead to another task: the skipped task would be picked again at once.
   - `waiting-for-person`: say `say`, release the story claim (outcome `released`), then stop.
   - **Every stop** releases the plan slot too (`release_claim`, outcome `released`), and says what
     it still holds, or that it holds nothing.

A person approves a task by moving it to a status that clears blockers (or to Done); the next run
then picks the next task. A task moved back for rework needs a new run of that task by number
(`/devstride:research <task>`).
