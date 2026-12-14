---
load: contract
---
# Promote to production — merge the release commit through the promotion workflow, never a push

`release-steps`' `promote@1` step, scope `single-hop` only
(`${CLAUDE_PLUGIN_ROOT}/skills/release/references/single-hop.md`). It runs one command, the
promotion script (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/promotion.md`, cited, not
copied), and reads its last line.

1. **Config wins.** Load `.claude/ds-config.json`: `release.productionBranch`,
   `release.releaseSource`, `release.promotion`. No `release.promotion` → `REFUSED not
   configured`.
2. **The release commit**: the `releaseCommit` of this run's last `dev-deploy-wait` result (the
   runner's `status`); none → `REFUSED no release commit`.
3. **Production first.** `"${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/promote.sh"
   production <release commit>` (it fetches production): `HOLDS` (an adopted release promoted
   before) → step 5, which answers without a run, nothing below asked; `AHEAD` (a hotfix landed
   meanwhile: production holds a change the release commit lacks) → `HOTFIX LANDED <commit>`,
   naming production's tip. The runner sends the run back to the catch-up; any yes is void.
   `CLEAR` → step 4; `UNKNOWN` → `UNKNOWN`, its reason.
4. **What must hold.** The payload carries the review (`releaseReview`), the pre-ship result (a
   pass: `PASS` or `NOTHING TO RUN`, or `NOT APPLICABLE` when the shape is `MERGED` or the run
   reads as `MERGED` (`resume-rules.md` "A run the catch-up sent back"), whose checks ran before
   its merge and those marked to run again at the merge ran in this run), the go-ahead
   (a yes, the owner's or the standing yes's `PROMOTE`) and the staging deploy (`devDeploy`,
   `SERVING`), all for this release. One missing or not a pass → `REFUSED`, naming it. No yes is
   ever written for the owner. The yes names a commit (the standing yes's `PROMOTE <commit>`): a
   different one than the release commit → `REFUSED commit moved`.
5. **Promote**: `"${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/promote.sh" <release commit>
   --release <name>`, plus `--override-post-deploy` only when this run's previous-release gate
   passed on the owner's recorded override. Run it directly, in the background with a timeout past
   `release.promotion.devDeployWaitMinutes` plus 90 minutes (it waits for its own run, whose wait
   for production's checks alone may take 75, and answers `RUNNING` when that outlives it), after `heartbeat promote` (`resume-rules.md` "Heartbeats"):
   never through the long-command runner, which runs only commands config names. Its last line decides: `PROMOTED`
   (naming the promotion pull request and its merge commit) → `PROMOTED <commit>`, `<commit>` that merge commit, then the
   tower's `heartbeat deploy`; `RUNNING <url>` → `RUNNING <url>`
   (the runner asks again); `REFUSED` → `REFUSED`, its reason word for word; `UNKNOWN`, or no line
   → `UNKNOWN`. Never push to the production branch, never open, edit or merge the promotion pull
   request by hand, never dispatch the workflow by hand.

## Verdict

`PROMOTION: PROMOTED <commit> | RUNNING <run> | HOTFIX LANDED <commit> | REFUSED <reason> | UNKNOWN <reason>`

## Result

`sha`: production's merge commit of the release commit, the commit production deploys (the deploy
approval, the deploy confirmation and the post-deploy status read it); `pullRequest`: the promotion
pull request's number. Both absent on a stop.

## Cited by

- `${CLAUDE_PLUGIN_ROOT}/skills/release-steps/SKILL.md`
- `${CLAUDE_PLUGIN_ROOT}/skills/release/references/single-hop.md`
