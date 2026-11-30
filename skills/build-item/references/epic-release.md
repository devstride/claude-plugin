---
load: rationale
---
# The epic release, and the one-off bypass — why they are shaped this way

The rules live in the body (step 8's gate, the one-off mode section), in the Build step skills
(`merge-story`'s fast merge, `capture-findings`) and in
`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/epic-release-steps.md` (step 8 once its gate
fires); this file holds the reasoning, read before cutting a release PR or changing the one-off
classification.

## Why the epic release PR reviews the FULL diff under fast mode

Fast-mode stories were settled entirely locally — local engines, local suites, no PR — so the
epic release PR is the FIRST pass by the cloud roster or CI over ANY of that code. The stories
were locally reviewed, so expect fewer findings than a cold diff would draw, but the cloud gate
has genuinely not run yet, and treating the release as a re-review would let an entire epic
reach develop having never been cloud-reviewed. That is the one way fast mode could actually
cost quality, and the full-diff scope at step 8 is where it is prevented — nowhere else. A cloud
reviewer whose `baseBranches` exclude the epic's release target is not part of this pass; the
full-diff scope still binds every engine that is, and that reviewer first sees the code at the
first pull request whose base it admits — typically the production release, where cloud
reviewers cover the whole PR. When
the stories took the full pull-request ritual instead, each was already cloud-reviewed at its own PR, so
the release review points at what per-story review could not see: the cross-story integration
surface and the develop-merge conflict resolutions.

A command the pull-request workflows run exactly is not repeated locally: the draft-held CI run
is its one run. The same holds for a command the release train's pull request into the base
branch runs exactly, when the train is the release target: the train carries every unit and
one-off of the release, so its one cloud run tests the combined tree, and a full local run on one
unit's tree first would test most of the same code twice. The cost is that a red cloud run then
surfaces on a pull request already marked ready; `review` step 7 lets its repair be pushed
without another review cycle (`ci-settle.md`).

## Why the epic release pull request is merge-only

Its first-parent story merges are the landed record the close-out reads, and its story commits are
shared — later stories were built on them. A rebase would rewrite both, so the cut declares
`merge-only: true`, and `review` refreshes the head by merging the base in (`branch-patterns.md`,
"Protected and merge-only heads"), as step 8's own refresh does.

## Why stories merge into the integration branch, and why `--no-ff`

A story that merged straight to the base branch would put half a release unit on the shared dev
stage; batching onto the release unit's integration branch leaves that stage untouched until the
unit is complete and reviewed as one PR. Each story goes in with `--no-ff` because the merge
commit is the legible first-parent unit the release PR body and the close-out counts are read
off — a fast-forward would dissolve the batch into indistinguishable commits.

## Why an epic story is not Done until its epic reaches the release target

Done is read by people as "this is in the product", and by the loop as "nothing more to do here".
A story merged onto its integration branch is neither: it has not been through the release
pull request's full review or CI, and it is not on the base branch. Marking it Done at that merge
shows whole epics as finished while their release pull request is still a draft. So the story is *landed* until the release merges, and step 8 closes every landed story
at once — the same shape as a one-off on the release train, which `release` closes when the
train arrives.

Blocking must follow, or every epic would stall after its first story: a later story in the
same epic is blocked by an earlier one that will not be Done until the whole epic ships. A
landed blocker therefore satisfies a dependent in the SAME release unit, which builds on the very
branch that already holds it. Across release units it does not: the next epic still waits for the
previous one to reach its release target, which is exactly what a cross-epic edge means.

The count step 7 uses to trigger step 8 is the release unit, never the direct parent: an
intermediate grouping item can read zero while sibling stories elsewhere in the unit are still
open, and would publish a partially complete unit.

## Why the plan is the safety unit in plan scope

When a plan's epics depend on each other, waiting for each to reach production stalls the plan
behind one deploy. `Release scope: plan` moves the safety unit up a level: each epic still gets its
one full review, on its pull request onto the plan branch, and a blocker in a sibling epic counts once
landed there; nothing reaches the train until the whole plan is complete. The cost: one held epic
holds the plan — hence opt-in, the owner asked once when the plan branch ages or carries a
migration, and never a way to hide unfinished features (a stored setting does that).

## Why one release claim

With several agents on one plan, two can land the last two stories of a unit within the same
minute, and each then sees the unit at zero; a third may meet the same zero at its dry-chain exit.
Without a claim each would cut, review and merge its own release pull request of the same branch.
The `epic-release` claim has one winner in the database, so exactly one session releases the unit
and the others carry on with their own loop
(`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/parallel-building.md`). It is released NOT
final, because a later splice may reopen the unit and need another release; it expires rather than
blocks when its session dies, and the next run's claim takes over the open pull request.

## Why the story branch is deleted only after the epic push succeeds

A rejected push of the integration branch means the story's merge exists only locally. Deleting
the remote story branch at that moment destroys the sole remote copy of the work, so the deletion
waits on a push that actually succeeded — local and remote together, never the remote first.

## Why deferred work lives beside the plan, not inside its chain

An out-of-scope or postponed finding worth filing — a P1, a security finding, or one both likely
and material — that lives only in a PR body is invisible to every later selection, so it has to
become a tracked item; any other is dismissed with its reason, since filing it parks work nobody
builds. WHERE filed work is tracked decides whether it is also execution order. A deferred item
spliced into the dependency chain with `blocked_by` edges is work the loop must build before the
plan can reach zero: the plan never finishes, and the work that was explicitly deferred is not
deferred at all.

So deferred work — a bug or a follow-up — goes into ONE container of its own directly under the
plan root (`deferred-container.md`), related to the item whose review produced it and blocked by
nothing. The container is deliberately NOT a release unit: a parking lot that later reached zero
remaining leaves would trip the auto-release decision and cut a release PR for work that was
parked, not planned. Items in it are tracked, visible and re-schedulable by a human — which is
what deferring is supposed to mean — and an explicitly named one can still be built as a one-off.

## Why docs stage rather than publish

An epic that merges has reached the base branch, not production, and public documentation must
never describe functionality ahead of the product — so the epic-release docs payload carries
`live: false` and the docs skill stages the edits; the production release (`live: true`) is
what publishes them. Release notes never happen here under any setting: they are the production
release's business, and only on the owner's explicit `--release-notes`.

## Why the release PR is linked back onto every leaf

A fast-mode story has no PR, so its landed comment cites its merge SHA and integration
branch and promises that the release PR link follows at step 8, where the close-out comment
names it. Step 8's link-back is where
that promise is kept; skipping it leaves every fast-mode story in the batch pointing at a link
that never arrives, and an item with no pointer to its shipped code fails the ritual's whole
purpose.

## Why auto-release honours a present config key over the profile

`epicIntegrationBranches.autoRelease` in the file is the operator's decision; the profile
supplies a value only when the key is absent. A config flag the loop ignores is worse than no
flag — the operator believes they disabled auto-release while the loop merges to develop anyway
— so a present key wins whatever the profile says, and the contradiction is reported aloud.

## Why a one-off under an Epic parent still bypasses the epic branch

A bare plan root looks exactly like an item number, so the detector tests the work type first: a
container is the plan's scope, never a one-off.

`create-story` and `create-defect` both offer a release-unit item as a parent, so a one-off CAN have
a release-unit ancestor — and without the explicit bypass, the general derivation rule would route
it onto that epic's integration branch and strand it there until an unrelated epic releases. A
one-off ships straight to develop, and because nothing comes after it, its own PR is the only place
the cloud roster and CI will ever see the code — which is why it takes the full pull-request ritual under
every profile, and why fast mode is never available to it. The one exception is a configured release
train (`release-train.md`): there something DOES come after it — the train's own pull request into
develop, a full-diff review with CI — so with `releaseTrain.fastMerges` a one-off on the train may
take fast mode, exactly as an epic story does.

## Cited by

- `skills/build-item/references/epic-release-steps.md` — its opening paragraph, for the reasoning.
- `skills/build-item/references/plan-scope.md` — its opening paragraph ("Why the plan is the safety
  unit in plan scope").
- `skills/build-item/SKILL.md` — the step-8 pointer ("Read … when step 7 reports the release
  unit at zero") and the one-off section's pointer ("Read … before changing the one-off
  classification or its step-0 delta").
- `skills/build-item/SKILL.md` — the working-base note on why stories merge into the integration
  branch, citing this file, as does step 7's release-unit count with "(why: …)"; step 8's auto-release gate
  is covered by the step-8 pointer above, and its `live: false` and no-release-notes rules by its
  pointer to `epic-release-steps.md`.
