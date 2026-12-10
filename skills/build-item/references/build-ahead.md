---
load: contract
---
# Build ahead — a story built on a sibling's branch while the sibling is still being built

**Goal:** when every free story waits on a sibling another agent is building, an idle agent need
not stop: it builds the waiting story on that sibling's pushed branch, and lands it once, after the
sibling has landed. Still one story per agent, still under the plan's Parallel building limit.

Every decision is `python3 "${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/build-ahead.py"
<pick|mark|status|wait>`, never judged by eye.

## When it applies

Only in plan mode, with `claims.provider: devstride`, on an epic integration branch (route
`epic-release`), and only when `plan-slot.py free` left nothing free and named stories `waiting`
on ones other agents hold. Never for a one-off, a named or resumed story, or on the release train.

## Picking one — step 0

`pick` with `{candidates, rows, heads, me, now, tz}`: `candidates` the waiting stories in rule order,
each with its release unit and EVERY blocker (`{item, releaseUnit, satisfied}`: satisfied is
`next-unblocked.md`'s landed test), `rows` the live story claims step 0 already read, `heads` the
branches on origin (`git ls-remote --heads origin`, names without `refs/heads/`). It picks the first
story whose ONE unsatisfied blocker is under the same release unit, held by another holder's live
claim whose recorded branch is pushed, and not itself built ahead: one level deep, never across
release units. `pick` null → its message joins the "Nothing free" exit.

A pick → `claim-story` (mode `select`); `HELD` → `pick` again without it. Won → before the runner
starts, cut the story branch under the name the branch step would give it, from the blocker's:
`git fetch origin && git checkout --no-track -b <branch> origin/<blocker branch>`, then `build-ahead.py
mark --branch <branch> --on <blocker> --from <blocker branch> --base <working base>` and `git push
-u origin <branch>`. The run's branch step then answers `EXISTS`, and every claim the story takes
records `buildAhead`, so no third agent builds on it. Say "Building <item> ahead on <blocker>'s
branch (<who>)" once. `mark` exit 2, "nothing to build on yet" (the blocker's branch holds nothing
beyond the base, so its tip would read as landed at once) → push nothing: release the story claim
(`release_claim`, outcome `released`), leave and delete the just-cut branch (`git checkout --detach
origin/<working base> && git branch -D <branch>`), and the story is not free: `pick` again without
it, as for `HELD`.

## What changes after

- **Checks and review** read the story against the working base, so the blocker's commits are in
  their diff until it lands; a finding in the blocker's code is the blocker's, dismissed here with
  that reason.
- **Landing** waits for the blocker (`merge-paths.md`, "Built ahead"); once it has landed, "Base
  moved" merges the integration branch in and the local checks run once on that final code.
- **The blocker stops without landing** (its claim gone, not on the working base) → the landing
  holds for a person: the story carries code nobody reviewed or landed.

## Cited by

- `skills/build-item/references/parallel-building.md` — Which story a second agent takes.
- `skills/merge-story/references/merge-paths.md` — Built ahead.
