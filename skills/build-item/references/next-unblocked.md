---
load: contract
---
# Next-unblocked selection — CANONICAL DEFINITION

The single authoritative rule for which item `/devstride:build-item` picks up next. Every skill that
selects, splices around, or reports "what runs next" applies THIS rule by citation — none
restates it.

## The rule

The next-unblocked item is: the highest-priority leaf item (a `hierarchyRoles.leaf` type — this
org's Story/Defect) that is neither Done nor LANDED (below), nor in a status that clears blockers
(below: it counts as finished, so it is never picked again, yet stays remaining until Done), with every `blocked_by` target
satisfied, in the earliest-dated open container (this org: Capability/Epic) on the critical
path. Priority breaks ties; earlier `startDate` breaks remaining ties. Exclude anything the gating
check catches (`build-item` step 0's GATING CHECK — items that depend on a human/infra decision
that is the user's). With `claims` configured it also skips a candidate another live agent holds
(`story-claims.md`; several agents on one plan: `parallel-building.md`). **It also skips a candidate held for release**: one the merge answered `HELD`
for a release hold (its built branch waits, the item still in progress) is passed over while
`release-holds.py decide` still answers held for it and its ancestors (`release-holds.md`), and
selected again only once the hold lifts — never rebuilt while it waits. **A start-held candidate is
blocked**: the same decision with `"scope": "start"` over it and its ancestors answering held
(each of its readings said once in the ready-set report). **A candidate whose open run waits for a
person** (an approval step, or a step done by hand, in DevStride: its run answered `waiting-for-person` earlier in this loop)
is not selectable: report it "waiting for <who>". Only resuming its run shows the wait, so a new
loop may select it once more and pass over it then; running it after they answer resumes the run.
**A candidate awaiting review** is not selectable either: its latest run (`list_item_workflow_runs`,
its `outcome`) ended `in-review`, it is not Done and its status clears nothing; it still counts as
remaining and is reported as "N awaiting your review" (a dry chain's exit names it; a task in a
status that clears blockers but not Done: "N approved, not yet Done").

**A `blocked_by` target is satisfied** when it is Done, OR when its status clears blockers
(`clearsBlockers` true in `get_workspace_context`'s statuses; a status whose `clearsBlockers` is
absent clears nothing): an administrator's explicit choice, off by default, that counts like Done
everywhere this rule applies, across release units too. OR when it is in the git-confirmed landed
set (below) AND has the SAME nearest release-unit ancestor as the dependent leaf, so the same
integration branch. The merged status alone never satisfies one unless it clears blockers — a column of that name often
holds an open code review; only a git-less reader of a repository's plan ("Landed leaves", below) stands in with it. A target landed
under a different release unit is satisfied only when Done or its status clears blockers, so the next release unit waits until
the previous one reaches its release target — except in plan scope, where a target in the plan's
landed set satisfies a dependent under the same plan root
(`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/plan-scope.md`). A target awaiting review
(above) satisfies nothing until it is Done or reaches a status that clears blockers.

**A release-unit cycle is never plain "blocked"**: a leaf of unit A waits on a leaf of unit B
while a leaf of B waits on a not-yet-Done leaf of A, so neither unit can release. Report it as a
release-unit cycle, naming the edge to repoint — the one making the unit in flight (it holds landed
leaves; else the earlier-dated) wait on the other.

**Exclude everything under the deferred container** — the plan root's container of postponed
work, every match of it (duplicates included) and its `members`, found by
`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/deferred-container.md` ("Finding it": the
title `defects.deferredContainerTitle` or a `defects.deferredContainerLegacyTitles` entry,
membership by its script, never by eye). Those items are tracked, not queued: they are never auto-selected, they never count
toward a remaining-leaf total, and the container is never a release unit. An item there that the
USER names explicitly by number is still built, as a one-off.

## Callers with no repository

A caller with no repository (`research`) lands nothing, unlike the git-less readers below: a
`blocked_by` target is satisfied only by Done or a status that clears blockers, never by the merged
status or a landed comment, so a task In Review holds up the next. Awaiting review (a run ended
`completed` too: it never marks Done) and waiting for a person are passed over and counted;
deferred items and those another agent's live story claim holds are skipped; priority, the earlier
`startDate`, then the `[N]` title number order the rest (`research-pick.py`). It applies no start
hold, gating check or earliest-dated container tier: a person reviews every task before the next.

## Landed leaves — merged onto an integration branch, not yet Done

A leaf merged onto its release unit's integration branch (`merge-story`'s fast merge, or a
pull-request merge into that branch) has not reached its release target: it is **landed**, not Done. It is never a
candidate and never counts as remaining (`build-item` steps 0 and 7); the same holds for a leaf
carrying the release-train comment (below), which ships with the next release on its own. A caller that reads
DevStride but never git (`comprehend-plan`, `splice-mechanics.md`, `rationalize-gantt`,
`rebalance`) has no landed set: it counts a leaf as landed when it sits in the merged status or
carries the landed comment.

- **At the merge (`story-lifecycle`'s complete step)** — not Done. `item-status.py decide` (`item-status.md`)
  gives the **merged status** — `epicIntegrationBranches.mergedStatusName` (absent → `"Review"`;
  `null` → none), by name in the leaf's status collection, never a hard-coded id; none, or a move
  that fails → leave its status and say so — and the **landed comment**, ALWAYS posted: "merged
  onto <integration branch> at <merge SHA> (<pull request link, if any>); Done when the <release
  unit> release pull request reaches <release target>". Write the complete step's dates: `startDate`/`dueDate`
  = branch creation → this merge.
- **The git history is the record.** `git fetch origin`, then once per integration branch:
  `git log --first-parent --merges --format=%s origin/<release target>..origin/<integration
  branch>` (release target = `routing.py release-target`'s branch — the plan branch in plan scope; branch resolved as
  `build-item`'s working base does; none on origin → the set is empty). Take ONLY each merge's
  identifying number — at `<itemNumber>` in `commitConventions.epicMergeFormat` (fallback
  `^merge: (I[0-9]+)\b`) for a fast merge, `from [^ ]+/(I[0-9]+)-` for a pull-request merge — as
  `release` reads the train (`release-branch.md` §1 step 6); merges of the base branch carry no
  number. **A leaf is landed when its number is in that landed set** (plan scope: or the plan's,
  and `plan-scope.md` overrides recovery and close-out). The merged status is only
  the visible signal and never stands in for the set. A pull-request merge subject names the
  branch only because `merge-story`'s pull-request merge passes GitHub's default subject with `--subject` (into an
  integration branch or the train): a repository set to use the pull-request title as the merge
  subject would leave no number for this read, or for `release`'s read of the train.
- **Recovery — keyed on the landed comment, never the status** (it may be `null`, missing, or a
  failed move). Before selecting a candidate, read its comments: a not-Done leaf carrying the
  landed comment but absent from the landed set is never auto-selected, never rebuilt, and still
  counts as remaining, so step 8 cannot fire over it. Its merge SHA reachable from
  `origin/<release target>` (`git merge-base --is-ancestor`) → the release merged without a
  close-out: run the close-out below now and compute the ready-set again after it — never select
  from one computed before. Otherwise report the mismatch and ask.
- **A story named by number** (`build-item` step 0, a one-off too) skips selection, never this
  guard: it is never rebuilt and stops before its run starts. Done → report it; in the landed set → report
  "landed, awaiting its release"; the landed comment outside the set → the recovery above; the
  release-train comment ("merged to the release train …") → report it ships with the next release.
  A start hold on it or an ancestor (`release-holds.md`, `"scope": "start"`) → report its readings:
  it ends held before any branch, nothing moved.
- **Close-out (`build-item` step 8, first thing after the release pull request merges; or
  recovery).** Capture the landed set BEFORE the merge — when step 7 reports the unit at zero, and
  again right before step 8 merges (the range is empty after it). A release already merged, by
  anyone, gives that unit's set from its merge commit `<merge>` — the release pull request's
  `mergeCommit`, from
  `gh pr list --head <integration branch> --base <release target> --state merged --json number,mergeCommit`:
  `git log --first-parent --merges --format=%s <merge>^1..<merge>^2`. **The release unit first**
  (step 8's close-out: read
  `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/epic-release-steps.md` in full before acting
  on it — the unit's comment names the release PR, leaves and date; Done only if its status is
  tracked), **then its leaves**, last, so an open leaf keeps recovery armed
  until the whole close-out is done. For each number: `get_item`; keep only a not-Done
  `hierarchyRoles.leaf` under this release unit; `update_item` → Done (it works off-board;
  `mark_done` does not), writing NO dates — they stay the complete step's, so no auto-scheduler check — then
  `add_comment` "reached <release target> with the <release unit> release pull request #<n>". Every
  part skips what is done already (a unit comment naming this pull request, a Done unit, a leaf
  Done or carrying its comment), so a re-run after any partial run finishes only what is missing;
  report every leaf of the unit left open as "not marked Done: <item>" — never guess.

## A ready rollup is work to do

At the dry-chain exit with leaves landed (`build-item` step 0), ask
`${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/rollup.py` (JSON in and out; exit 2 is one
`rollup:` refusal line) whether their nearest rollup, a parent whose own workflow starts once its
children are complete, is ready. Once per release unit, for one landed leaf: `rollup.py chain` with
`get_item_rollup_chain`'s answer for it (the nearest entry above it with a `rollup` is the rollup),
then `rollup.py ready` with the config, that entry as `item`, `get_item_rollup`'s `descendants`,
`truncated` and `countsReadableChildrenOnly`, the landed set above, `deferred-container.py members`
as `excluded` and `release-holds.py decide` over it, its ancestors and its leaves as `holds`.
`READY` with its story claim free (`get_claim`) → "rollup ready: <item>"; else its `reason`, and
for `WAITING` each `remaining` child and why.

Report it beside "N landed, awaiting their release". It starts nothing: whatever it says, the exit
is `build-item` step 0's (gate on → step 8 for it, then step 0), except a unit whose open release
pull request is labelled `release-held`: its holds decided again from the tracker
(`release-holds.py`, over it, its ancestors and its leaves); still held → "reviewed, held until …",
never step 8; met, or the run named it → step 8, its resume (`held-epic-release.md`). No rollup tools → silent;
a refusal (an undetermined chain names who must publish which workflow) → said once.

## Projection warning — fetch relationships EXPLICITLY

**Fetch each candidate's relationships EXPLICITLY** — `search_items` and the default `get_item`
summary both OMIT `relationships`, so a selection computed from them sees no edges at all and
will happily run blocked work out of dependency order. The edge graph + priority + dates then
suffice — reach for `/devstride:comprehend-plan` only when the plan's state is genuinely unclear.

## Worked consequence — priority alone cannot beat an earlier-dated open container

The rule sorts by earliest-dated open container FIRST; priority only breaks ties within that
tier. If a splice creates a brand-new container dated today while some OTHER open container
elsewhere in the plan started earlier and still has its own unblocked story, that story remains
ahead of the insert no matter how high the insert's priority is set. After any splice, re-derive
the pick with this rule against the current plan state rather than assuming the splice worked.

## Several agents on one plan

The ready-set says which items COULD run next; with claims, several agents take from it at once, each
its own candidate, up to the plan's stored limit
(`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/parallel-building.md`). **Free**: selectable
by every rule above AND not held by another holder's live story claim; In Progress with no live
claim is free, because claims are the only arbiter. **Unblocked** is unchanged, so a blocker another
agent is still building satisfies nothing until its merge is on the integration branch on origin (or it reaches Done or a status that clears blockers),
read from `git fetch` at every pickup, never from another session's report. Each agent works in its
own leased checkout: where the repository's tooling gives each checkout its own test containers,
their suites run at once; where checkouts share one test database or container pair, two runs
corrupt each other's state, so never two test runs on one pair. Without claims nothing stops two
agents choosing the same item, and a person fans the waves out by hand.

## Cited by

- `build-item` SKILL.md step 0 (canonical owner — selection, recovery, a story named by number;
  the dry-chain exit's ready rollup)
  and the "Parallel by claim" rule (several agents on one plan); steps 7 and 8 (landed
  leaves, the close-out)
- `skills/story-lifecycle/references/complete.md` (Landed leaves: an epic-branch landing)
- `plan/references/splice-mechanics.md` (where a splice lands, and which release unit houses it),
  and through it `insert-story` and `insert-defect`
- `comprehend-plan` SKILL.md (the next-unblocked read and the landed count)
- `rationalize-gantt` SKILL.md and `rebalance` SKILL.md (landed leaves without git; the re-derived
  next pick)
- `setup/references/config-defaults.md` (`releaseTarget` — when a story is Done)
- `plan` SKILL.md (the execution-order walk)
- `build-item/references/plan-scope.md` (the landed-subject parsing, for the plan's landed set)
- `build-item/references/parallel-building.md` (which story a second agent takes)
- `research` SKILL.md and `research/references/research-loop.md` (Callers with no repository)
