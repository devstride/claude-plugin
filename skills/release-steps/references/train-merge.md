---
load: contract
---
# Merge the train — through the merge gate, never a push

`release-steps`' `train-merge@1` step. The procedure is
`${CLAUDE_PLUGIN_ROOT}/skills/release/references/release-branch.md` §1 step 5, with its "The
exclusion check" and "Release holds"; all cited, not copied.

1. **The train gate**
   (`${CLAUDE_PLUGIN_ROOT}/skills/release-steps/references/train-finish.md` "The train phase").
   Not applicable, or nothing in flight → `NOT APPLICABLE`. On a re-run after the merge (none
   open, and the latest merged train pull request is the one this run settled) → `MERGED` for
   it, merging nothing.
2. **`<reviewedHead>`** is the head the review step settled: the pull request is ready, its CI is
   settled at that head and nothing was pushed since. The train's pre-ship checks ran at that
   head before this step; a red one already stopped the run, and a fix returns to review, never
   here. A head that moved → `REFUSED`, saying so.
3. **Release holds again, on the final head** (late arrivals, an adopted snapshot), by the helper
   of `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/release-holds.md`. Held → `REFUSED`,
   naming each item and reason.
4. **The exclusion check again**: `git fetch origin <releaseSource>`, then `python3
   "${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/train_exclusions.py" --config .claude/ds-config.json
   --source-before <sourceBefore> --head <reviewedHead>` (source merges are not train work, and a
   reviewed release unit is allowed). Exit 1 → `REFUSED`, naming the files; exit 2 → `ERROR`.
5. **Merge** by running the `MERGE` line of `python3
   "${CLAUDE_PLUGIN_ROOT}/skills/pr/scripts/merge-gate.py" <n> <reviewedHead> --delete-branch` (the
   snapshot is disposable). `REFUSE` → `REFUSED`; `ERROR` → `ERROR`; each with its reason.
   **Never a direct push to the release source**: its own required checks run on the pull request.
6. **Answer** `MERGED`, with the pull request and the merge commit. One-offs that landed on the
   live train after the snapshot ship in the next release.

**Scope `single-hop`:** the train's pull request is the release, and it merges only once `tower-claim` holds the clearance, at the review's `reviewedHead` (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/single-hop.md` "The release pull request"); its merge commit is the release commit. Before step 5, `git fetch origin +refs/heads/<releaseSource>:refs/remotes/origin/<releaseSource>`, then compare `git merge-tree --write-tree origin/<releaseSource> <reviewedHead>` with `git rev-parse <reviewedHead>^{tree}`. They differ (the source holds a change the snapshot lacks: a hotfix's sync reached it during the review) → `REFUSED source moved`, a stop: the source is merged into the snapshot as `${CLAUDE_PLUGIN_ROOT}/skills/release/references/branch-patterns.md` "Protected and merge-only heads" says, and the release run again settles the review and CI on that NEW head, which is the `reviewedHead` that merges. The same tree (the source did not move, or moved only by merges that change no file, such as the sync of production after each promotion) → merge as it stands: the merge commit holds exactly the tested files. Where the source requires a pull request to be up to date (the gate's `REFUSE` says the head is behind), bring the source in as a same-tree merge exactly as `${CLAUDE_PLUGIN_ROOT}/skills/release-steps/references/hotfix-catch-up.md` steps 4 and 5 do (`gh pr ready --undo` before the push, `git merge --no-ff origin/<releaseSource>`, the new head's tree checked equal to `<reviewedHead>`'s, then `review` in PRE-SHIP RESUME mode to settle CI there with no review cycle); that new head stands in for `<reviewedHead>` and step 5 runs again. A merge whose files differ from its tested head never happens: promotion refuses it. A run the catch-up sent back once this pull request merged answers `MERGED` for that merge, with no source-moved check (`${CLAUDE_PLUGIN_ROOT}/skills/release-steps/references/resume-rules.md` "A run the catch-up sent back").

## Verdict

`TRAIN MERGE: MERGED <pr> | REFUSED <reason> | ERROR <reason> | NOT APPLICABLE`

## Result

`state`: `merged`, `refused`, `error` or `not-applicable`; `head`: on every `merged` (a merge made
now or one already made), the head that merged (the `reviewedHead`, or under scope `single-hop`
the same-tree head that stood in for it).

## Cited by

- `${CLAUDE_PLUGIN_ROOT}/skills/release-steps/SKILL.md`
- `${CLAUDE_PLUGIN_ROOT}/skills/release-steps/references/resume-rules.md`
