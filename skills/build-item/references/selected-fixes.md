---
load: contract
---
# Shipping selected fixes from an unfinished epic

**Goal:** the owner picks a few stories already landed on a release unit's integration branch and
sends them ahead as a change of their own, while the rest of the epic keeps waiting. Only on the
owner's words: `/devstride:build-item ship-fixes <epic> <item> [<item>...]`. The loop never picks
fixes to ship by itself.

## Steps

1. `git fetch origin`. The epic's integration branch (Working base) and its release target
   (`routing.py release-target`).
2. **What would ship**: `python3 "${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/selected-fixes.py"
   check` with the branch, the target, the items and `mergeFormat`
   (`commitConventions.epicMergeFormat`). Show the owner every landing that ships (item, merge, the
   files it changes) and every one left behind. Not `ok` → stop, saying each refusal: a fix that
   never landed there or is already on the target, or one that changes a file an earlier landing
   left behind also changed (it may depend on that work: select both, or wait for the epic). Nothing
   else is guessed.
3. **The branch**: `branch-feature` with `I<first item>-selected-fixes base: <target>`, then ONE
   `git cherry-pick -m 1 <sha>...` with every `cherryPick` entry in order. A conflict → `git
   cherry-pick --abort` (it undoes the whole sequence), stop naming the landing; never resolve it here.
4. **The checks the change requires**, as for a one-off into that target, every selected item named
   in the risk ledger: `risk-check` (its triggers fire from the diff, so a migration or a sign-in
   change gets its verifier), `local-checks`, then `review-story` (the train's landing review,
   LOCAL-FULL, or the pull request into the base branch: whatever its review on the epic branch
   was, the set that ships is reviewed as itself). **Each proof is for one head**: any commit after
   one (a review fix) → `risk-check` on what changed and `local-checks` again, then the review's
   follow-up, before going on, as the Build workflow's runner would. Then decide the release holds
   (`release-holds.py decide`) over every selected item and its ancestors, the epic included: held →
   stop, its readings said (a held epic holds its fixes too). Then `merge-story`, the first item
   leading its subject as on any train landing.
5. **Close out**: on each shipped item, a comment "shipped ahead of <epic> in <merge sha> onto
   <target>". On the train, the release that takes it to the base branch marks the first item Done,
   as it does any one-off; every other shipped item stays landed on the epic branch, Done when the
   epic releases, which carries the same change again and merges cleanly (its refresh resolves any
   mechanical difference); a later `ship-fixes` on the epic sees them as shipped. Then the usual
   sync and recap, naming what shipped and what was left behind.

## Cited by

- `skills/build-item/SKILL.md` — the `ship-fixes` argument.
- `skills/build-item/scripts/selected-fixes.py` — what ships, and the refusals.
