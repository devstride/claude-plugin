---
load: contract
---
# Release holds — work that must not ship yet

**A hold is data on the item, never memory or a message.** One line of the item's DevStride
description (usually the epic's), starting `Release hold:`:

- `Release hold: not before 2026-11-09` — lifts at 00:00 that day in `release.holdTimeZone` (an IANA
  name; absent: UTC), so every machine reads it alike.
- `Release hold: not before 2026-11-11T08:00-06:00` — an instant, with its offset.
- `Release hold: after I20101 is live` — until I20101 is deployed and checked: a commit naming it on
  `origin/<release.productionBranch>` whose production merge, or a later one, carries
  `release/post-deploy` success (`release.clearance.scope` `cut-to-deploy` or `merge-and-deploy`;
  other scopes count the merge, and say so).
- `Release hold: until check catalog passes` — until the repository's own check `catalog` passes:
  the command configured for `catalog` under `release.holdChecks`, run from the top folder of the
  checkout deciding it (the backstop's own included, whatever branch it holds), exiting 0 with the
  last non-blank line of its standard output, trimmed, exactly that entry's `passLine`. Not
  configured, will not start, past its `timeoutSeconds` (120: then stopped with everything it
  started), non-zero or another last line → holds, saying which. Item text names a check, never a
  command or an address to fetch: whatever a check must ask, its command asks, so a check asks an
  outside system or the remote, never one branch's files.

A line that does not parse holds, naming the item and the line. Remove the line to lift a hold
early; that edit is the owner's record. A held epic release then lifts at the loop's next dry chain
or when a person names it: the backstop reads only the lines it recorded.

**A start hold** holds work from starting, in the same three forms: `Start hold: not before …`,
`… after I20101 is live`, `… until check <name> passes`. Ask with `"scope": "start"`; a release
request never reads a `Start hold:` line, nor a start request a `Release hold:` one.

**The decision is code:** `python3 "${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/release-holds.py"
decide` with `{"items": [{"number", "description"}...]}`: the item and every ancestor up to the
root, each read with `get_item(view: 'full')`. Fetch the production branch first. It answers
`{held, holds, reason}`; exit 2 → treat as held and report its line. Each hold's `reason` is its
reading, one line: post those lines as the evidence when a hold stops or lifts work. Fixtures
beside it are the cases any other tool must pass.

**Where it is checked:**
- `merge-story`, before any merge onto the release train or `baseBranch` (a one-off, or a
  plan story whose working base is one of them): held → no merge (`MERGE: HELD`); the story branch
  waits, the item stays in progress, and the run ends held, reporting "held: <reason>". A story
  the loop selected gives way to the next candidate, and selection passes over it until the hold
  lifts (`next-unblocked.md`); a named or resumed story, or a one-off, has none: the loop pushes
  the story branch and exits (`build-item`, The run, item 6).
- `build-item` step 8, over the unit, its ancestors and every leaf it carries (a leaf's hold
  travels with its epic), right before the merge onto its release target, never before the cut:
  a held epic's release pull request is opened, reviewed and tested while it waits
  (`held-epic-release.md`), and only the merge waits, reported "reviewed, held until …".
- **Start holds**, `scope: start`, over the story and its ancestors: selection treats a start-held
  candidate as blocked (`next-unblocked.md`); a story named by number with no run yet is decided
  before its run starts, and held → it ends held before any branch, its readings said, nothing
  moved. A story already started is never stopped by one: a start hold keeps work from starting.
- `release`, before the train snapshot and on its final head (`release-branch.md` §1), and over the
  delta before the cut:
  the backstop, for work that reached the path without the merge step's check. Held → STOP, naming the
  item and why: wait for the hold to lift, or the owner removes its line. Taking work back off the
  train is the owner's call, never this run's.
- Shipping selected fixes ahead of their epic (`skills/build-item/references/selected-fixes.md`),
  over every selected item and its ancestors, before the merge.

Time spent held is reported apart from build and review time.

## Cited by

- `skills/merge-story/references/merge-paths.md` — release holds first, before any merge.
- `skills/build-item/SKILL.md` — step 0's start hold; step 8, before an epic's merge; The run, item 6, the held exit.
- `skills/build-item/references/held-epic-release.md` — a held epic's review while it waits, and its resume.
- `skills/release/SKILL.md` and `references/release-branch.md`, `references/backstop.md`,
  `references/ship-plan.md` — the release's own checks.
- `skills/build-item/scripts/release-holds.py` — the code the decision runs through.
