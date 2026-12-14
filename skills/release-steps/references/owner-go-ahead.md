---
load: contract
---
# The go-ahead — the recap, then the owner's yes or the standing yes

`release-steps`' `owner-go-ahead@1` step: the recap and the yes. Under scope `merge-and-deploy` the
final gate asks again in its own step,
`${CLAUDE_PLUGIN_ROOT}/skills/release-steps/references/owner-go-ahead-recheck.md`. What the recap
carries is
`${CLAUDE_PLUGIN_ROOT}/skills/release/references/merge-and-deploy.md` "`go-ahead` — the human recap";
the standing yes and the unattended stop are
`${CLAUDE_PLUGIN_ROOT}/skills/release/references/auto-start.md`. Both cited, not copied. This is
answered in the session; it is never an approval gate somewhere else.

1. **Config wins.** Load `.claude/ds-config.json`: `release.autoDeployOnMerge` (quoted back,
   never assumed), `stage.productionStages`, `release.clearance`,
   `release.lightRelease.standingYes`, `release.fullRelease.standingYes`,
   `release.devDeployVerification`, `release.deployApproval`, `needsYou.label`.
2. **Shape** (`${CLAUDE_PLUGIN_ROOT}/skills/release-steps/references/resume-rules.md`): `MERGED`
   → `YES (already merged)`, naming the pull request. Nothing is asked and nothing is merged: the
   merge already happened on a yes given then (never under scope `single-hop`, where `MERGED` is
   merged into the release source only: production has not moved, so the yes is asked as for any
   release). On a release branch (none without
   `release.releaseBranchPattern`), a production branch (fetched) no longer an ancestor of its
   head → `HOTFIX LANDED <pr>` (the hotfix pull request), whatever the `answer`: the runner goes
   back to the catch-up, a yes given on the old recap is void, and this step asks again. Read the
   ancestry from a status printed either way, safe under `set -e` (`if git merge-base
   --is-ancestor origin/<productionBranch> <head>; then echo ancestor=yes; else echo
   "ancestor=no exit=$?"; fi`: exit `1` is a hotfix landed; any other is a git error, `NOT YET`
   naming it, never a yes), never from output that prints only on success.
3. **Heartbeat.** Send the tower `heartbeat final` as the recap is shown, only when this session
   holds the tower (`resume-rules.md` "Heartbeats"). After a wait for a person, heartbeat the
   train claim before anything else.
4. **Gather what the earlier steps of this run answered**, word for word from their verdict and
   evidence lines (the run's status table keeps each): the release class, the pre-ship result,
   the pre-merge verdict, the previous-release gate's exit, the dev deploy wait's exit, the
   documentation plan, and `<reviewedHead>` from the payload's `releaseReview`. Under scope
   `merge-and-deploy` the pre-ship result and the dev deploy wait's exit are the checks phase's
   (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/auto-start.md`). Under scope `release` (no
   clearance block, or the default) the definition has no previous-release step and the gate's
   exit is `0`: `previous-release-gate.sh` answers `NOT GATED` there. A line a step of this
   definition should have produced and that cannot be read is never guessed: the standing yes
   is not tried, and the recap says what is missing.
5. **Show the recap.** Lead with `READY` or `BLOCKED`, then everything `merge-and-deploy.md`
   lists: each change in plain English, the class, the pre-merge verdict, each pre-ship entry as
   passed at the train, at the checks, skipped by path or waived (never "covered by CI"), the
   documentation plan, the release-notes decision, the consequence notices, what merging triggers
   quoted from `release.autoDeployOnMerge`, its deploy stage (never `stage.resolve`), the
   provider's `status`, every approved migration the release carries
   (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/migration-approval.md`), and under
   `merge-and-deploy` the checks stamp and the release it was prepared on top of.
6. **The standing yes.** Run `python3
   "${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/standing-yes.py" --pr <n> --head <head> --class
   "<class line>" --checks green|red --unresolved <count> --pre-ship "<pre-ship line>"
   --pre-merge "<pre-merge line>" --previous-release <gate exit> --dev-deploy
   <exit>|not-applicable --tower "<status output>" --reviewed-head <reviewedHead>`. It prints
   `MERGE <sha>` and a `COMMENT` line only when one route's conditions all hold: post the
   comment's text as ONE comment on the pull request (never twice) and answer `YES (standing)`.
   `ASK` or `ERROR` → the owner decides.
7. **The owner's yes** is read only from the payload's `answer`: their own words, in this
   session, for this pull request at this head → `YES (owner)`. It is never written for them,
   never relayed, never taken from invoking the release, and void once any step returned to
   review. A no → `NO`.
8. **At the final gate** (`merge-and-deploy`, this session now holding the tower): the
   `owner-go-ahead-recheck@1` step runs the standing yes again, with `--tower` read after the
   claim, or applies the yes this step took (`owner-go-ahead-recheck.md`).
9. **No yes yet** → `NOT YET`, saying what is waited for. A run the payload's `startedBy` says
   was started `auto` sends ONE push notification where there is one and, with `needsYou.label`
   set, queues one notice (`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/needs-you.md`); no
   reply to that notice can start the merge. Under `merge-and-deploy` the wait holds nothing.

**Scope `single-hop`:** the standing yes is asked with the release pull request, `--head` the `head` of the last `train-merge` result (the head that merged: the `reviewedHead`, or the same-tree head that stood in for it; a result naming none: the `reviewedHead`, and the helper still checks it is the head that merged) and `--reviewed-head` the `reviewedHead`, `--release-commit` the `releaseCommit` of the last `dev-deploy-wait` result, `--dev-deploy` its exit and, when the shape is `MERGED` or the run reads as `MERGED` (`resume-rules.md` "A run the catch-up sent back"; either way its pre-ship checks ran before the merge and answer `NOT APPLICABLE` here, those marked to run again at the merge having run), `--shape MERGED`, the class line being the answer of the class taken before the pre-ship checks (`classify-at-pre-ship`, which classifies again at the head that merged when the catch-up sent the run back), never the train phase's preliminary class; `NOT APPLICABLE` there (a release adopted after its merge): the owner decides; its `PROMOTE <commit>` stands for the yes, and a yes names the release commit `promote` merges into production (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/single-hop.md`).

## Verdict

`GO-AHEAD: YES <source> | HOTFIX LANDED <pr> | NOT YET | NO`

## Result

`state`: `yes-owner`, `yes-standing`, `already-merged`, `hotfix-landed`, `not-yet` or `no`; `answer`: the owner's
own words when they gave any, otherwise left out.

## Cited by

- `${CLAUDE_PLUGIN_ROOT}/skills/release-steps/SKILL.md`
- `${CLAUDE_PLUGIN_ROOT}/skills/release-steps/references/resume-rules.md`
