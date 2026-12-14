---
load: contract
---
# Scope `single-hop` — one pull request per release, then promotion

With `release.clearance.scope` `"single-hop"` (definition `workflows/release-single-hop.json`) a
release has ONE pull request: the release train's, into the release source. It is reviewed, its
pre-ship checks run, it merges, the staging stage deploys that merge, and promotion then merges
the same commit into production (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/promotion.md`):
the promotion workflow opens a pull request from it, waits for production's checks and merges it as
the repository's merging identity, so production gets a merge commit holding exactly the commit's
files. There is no release branch, no reviewed pull request into production, no
production-into-branch merge, no sync step in the release (the repository's sync workflow,
`release.syncWorkflow`, brings each promotion's merge and each hotfix back into the source) and no
branch to delete. It needs `releaseTrain.branch`, `release.mergeTrainBeforeCut: true`, a
`release.promotion` block, `release.devDeployVerification` and `release.syncWorkflow` (`doctor`
reports each missing one as an error, and runs `promote.sh doctor` for the promotion's own
requirements).

## The release pull request

- **It is the train's pull request.** `open-release-pr` (`release-pr@1`) opens the train
  snapshot's pull request into the release source as a draft, titled `Release train: release
  <YY-MM-DD>[-n], <summary>` (the name dated as a release branch would be, `-n` the next unused one
  that day; the `Release train:` prefix is what the searches below match), its body carrying the train's range marker exactly as the train's pull request does
  (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/release-branch.md` "Finding release-train pull
  requests"), so a release is found by the same two searches. It never opens a second pull request.
- **It is reviewed once, whole.** `release-review` (`release-review@1`) reviews it as the release:
  every configured engine over the whole snapshot, then the pre-ship checks, then the ready flip
  that releases CI once. A one-off's landing receipt still covers what it reviewed, as on the
  train's pull request. Its `reviewedHead` merges, or a head with the same files that stands in
  for it where the source requires an up-to-date branch, which `train-merge` records as its
  result's `head`; the go-ahead passes the head that merged to the standing yes as `--head`.
- **It merges under the tower.** `tower-claim` claims the clearance before `train-merge` merges it
  (one open release at a time: the train claim admits one release run, the tower one merge). The
  merge is `train-merge`'s, through the merge gate, never a push.

## The release commit

The **release commit** is the pull request's merge commit on the release source. The staging stage
deploys it (`dev-deploy-wait` waits for exactly that commit and reports it as `releaseCommit`), the
standing yes names it (`standing-yes.py --release-commit`), and `promote` merges it into
production. Production's merge commit is `promote`'s `sha`: production deploys it.
After a hotfix's catch-up it is the first commit on the release source's first-parent line that
holds both the merge and the hotfix's sync (below), and the staging stage serves it before the
go-ahead asks again.

## A hotfix during a release

A hotfix merges into production by its own pull request, and the repository's sync workflow
(`release.syncWorkflow`) syncs production into the release source. `hotfix-catch-up` reads production (`promote.sh production <release commit>`):
holding nothing the release commit lacks (earlier promotions' merges change no file) → `NONE`.
Otherwise it waits for that sync, at most 45 minutes, heartbeating the tower: once
`promote.sh production` on the release source's tip answers `CLEAR` (production holds nothing that
tip lacks) → `MERGED <pr>`, and the runner sends the run back to
the review, which settles on the same `reviewedHead` when the source added only production's
commits, then the staging deploy of the new release commit, then the go-ahead again. No sync →
`NOT SYNCED <reason>`, a stop for a person: promotion never merges a commit that lacks a change
production holds.

## Adopting a release

`release-shape` reads the release pull request found by its marker: open → `ADOPTED` (review it
and carry on); merged and never closed out (`release-shape.md` step 5's rule) → `MERGED`; merged
and closed out → `NEW`, since the newest merged train pull request is usually the previous,
finished release. `MERGED` does not by itself say whether production has the release commit: a
`MERGED` release carries on at the staging deploy wait, the catch-up, the previous-release gate,
the pre-merge check, the pre-ship checks, the go-ahead and `promote`, and production already
holding its release commit only makes `promote` answer `PROMOTED` without a run, naming the
promotion pull request. A release whose pull request closed unmerged is no release.

## What the other steps do

The steps keep their verdicts; under this scope each reads its own reference's one-line pointer
here. `release-delta`, `train-snapshot` and `train-close-out` treat the snapshot as the release;
`release-branch`, `production-in-branch`, `release-tip`, the stamps, `merge-confirmations`,
`production-merge`, `release-sync` and `release-branch-delete` are not in the definition. The
post-deploy status (`release/post-deploy`) is posted on production's merge commit, the
previous-release gate reads production's first-parent history (`post_deploy_gate.py gate`: the
newest promotion's merge or commit carrying the status), and the release recap counts `PROMOTED` as
merged. The repository's `release-tower` check refuses every pull request into production but a
hotfix's, the promotion workflow's own (`promote/<12 characters of its head commit>`) or one
carrying the owner's override label.

## Cited by

- `${CLAUDE_PLUGIN_ROOT}/skills/release/references/clearance.md`
- `${CLAUDE_PLUGIN_ROOT}/skills/release-steps/references/resume-rules.md` and the step references
  it lists
- `${CLAUDE_PLUGIN_ROOT}/skills/release-steps/references/promote.md`
