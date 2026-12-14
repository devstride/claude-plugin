# Changelog

All notable changes to this plugin are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html). See [RELEASING.md](RELEASING.md)
for what each version component means here and how a release is cut.

## [Unreleased]

## [7.18.1] — 2026-12-14

### Fixed

- **A Windows supervisor the plugin starts itself runs as a sign-in would start it.** When Windows
  refuses the supervisor's scheduled task, or the task does not start in time, the plugin starts the
  supervisor itself. It now hands it the values a sign-in gives the person (Windows' own folders and
  every value the person saved for their account or the computer) instead of the session's whole
  environment, so the plugin's test address and other override values set in a session no longer
  reach it. And from a terminal run as administrator the plugin no longer starts the supervisor
  directly, which gave it, and every run it started, administrator rights: the scheduled task still
  restarts it with the person's ordinary rights, else the next sign-in starts it, and one line says so
  and how to start it now.

### Cost

<!-- scripts/measure-cost.sh --table --since 8882f2a089 @ cc73734d0a, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@8882f2a089 | tokens@8882f2a089 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/doctor/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/review/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,986 | 7,996 | 23,986 | 7,996 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,955 | 3,985 | 11,955 | 3,985 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 11,281 | 3,761 | 11,281 | 3,761 | +0 | 3,770 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/research/SKILL.md | 5,638 | 1,880 | 5,638 | 1,880 | +0 | 1,882 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 5,198 | 1,733 | 5,198 | 1,733 | +0 | 1,733 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,325 | 1,109 | 3,325 | 1,109 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/behaviors-covered/SKILL.md | 2,576 | 859 | 2,576 | 859 | +0 | 860 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,780 | 2,260 | 6,780 | 2,260 | +0 | 2,300 |
| **total (bodies)** | 295,108 | 98,387 | 295,108 | 98,387 | +0 | |

## [7.18.0] — 2026-12-13

### Added

- **A release can put the commit it already reviewed and tested into production, with no second
  reviewed pull request.** A new promotion workflow (`/devstride:setup ci` writes
  `.github/workflows/promote-production.yaml` and its checker from the templates) merges a commit
  already on the release source into the production branch, after checking that someone with the
  admin or maintain role started it, that the commit is one the release source itself moved to, that production has nothing the commit lacks, that its files
  are exactly the ones the required checks passed on, that the development environment serves it,
  and that the previous release's post-deploy check passed. It then opens a pull request from the
  commit into production, waits for every check production requires to pass on it (its own run,
  never the release source's run of the same commit, nor an older run of a workflow whose newest
  run has not reported the check yet, and a commit status of the same name passing
  too, as GitHub requires; a job skipped in a run still going is waited for), merges it with
  the token of the repository's merging identity (never the workflow's own, whose merge would start
  no deploy), proves production's merge commit holds exactly the checked files, and tidies its
  branch away. Nothing is ever pushed to production. When the merge needs an administrator
  (production holds earlier promotions' merges, so an up-to-date rule reads the pull request as
  behind), it happens only if every rule on production is one the workflow checks; an approval, a
  merge queue, classic protection requiring linear history or resolved conversations, or any other
  rule it would skip is a refusal that names it. Every refusal names its
  reason.
  `skills/release/scripts/promote.sh <commit>` starts it and waits for the answer, which names the
  pull request and the merge commit, safe to call twice; `promote.sh production <commit>` says
  whether production holds anything the commit lacks; and `promote.sh doctor` names what the
  repository still needs: the token's secret, a pull request required on production, an
  administrator's merge let through for pull requests only (never at all times, which would let it
  push production directly), no classic branch protection requiring reviews, checks, linear
  history or resolved conversations, at least one check production requires (beside the
  release-tower check, unless `testedTreeScript` proves the release tested), the workflow on
  the default branch (or run before), since GitHub starts it only then, and the admin or maintain
  role for whoever dispatches it. A retry that finds the
  release already in production reads its merge commit's files too, and refuses if they differ. An
  optional fence keeps the token from every other branch: with `release.promotion.environment`
  set, the merging job runs in that environment and reads the token from it, and doctor checks the
  environment admits only the release source and holds the token; without it, doctor warns that
  anyone who can push a workflow to a branch could merge into production with that token. New
  settings under `release.promotion` (`workflow`, `tokenSecret`, `environment`,
  `devDeployWaitMinutes`, `testedTreeScript`); absent, nothing changes.
- **A release can be one pull request.** With `release.clearance.scope` set to `"single-hop"`, the
  release train's pull request into the release source is the release: it is reviewed once, its
  pre-ship checks run, it merges under the release tower, the staging environment deploys that
  merge, and once the go-ahead is given (the owner's, or the standing yes, which now answers
  `PROMOTE <commit>`) a new `promote` step merges exactly that commit into production through the
  promotion workflow. There is no release branch, no reviewed pull request into production, no
  sync step in the release (the repository's sync workflow brings production back into the
  source) and no branch to delete. A hotfix that lands meanwhile is waited for until its sync reaches the
  release source; the release is then reviewed and deployed to staging again before production
  moves. A release taken up again after its pull request merged goes on to promotion without the
  pre-ship checks it already passed (those marked to run again at the merge run again, and the
  standing yes accepts that), and one taken up after its promotion never waits on its own
  post-deploy check. A release a hotfix sent back after its merge goes on to promotion the same
  way, its class taken again at the head that merged (never the preliminary class from the start
  of the run), so the standing yes and the checks marked to run again at the merge are given the
  reviewed class; one adopted after its merge has none, so the owner decides and those checks run
  as for a full release. A head with the same files that merged in place of the reviewed one,
  because the source required an up-to-date branch, keeps the standing yes. The train claim is handed on once the release has merged, so the next
  release's train phase runs during the deploy. Deploy configuration and migrations ride the train under this scope, since staging
  deploys them first. The scope needs the release train, `release.mergeTrainBeforeCut`, a
  `release.promotion` block, `release.devDeployVerification` and `release.syncWorkflow`, and
  `doctor` says when one is missing and runs `promote.sh doctor` for what the promotion needs. The `release-tower` check
  refuses every pull request into production under it but a hotfix's, the promotion workflow's
  own, or one the owner labelled.

### Cost

<!-- scripts/measure-cost.sh --table --since 8252558333 @ 43d0f96613, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@8252558333 | tokens@8252558333 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,986 | 7,996 | 23,986 | 7,996 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,972 | 3,991 | 11,955 | 3,985 | -6 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 11,281 | 3,761 | 11,281 | 3,761 | +0 | 3,770 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/research/SKILL.md | 5,638 | 1,880 | 5,638 | 1,880 | +0 | 1,882 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 5,198 | 1,733 | 5,198 | 1,733 | +0 | 1,733 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,325 | 1,109 | +13 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/behaviors-covered/SKILL.md | 2,576 | 859 | 2,576 | 859 | +0 | 860 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,780 | 2,260 | 6,780 | 2,260 | +0 | 2,300 |
| **total (bodies)** | 295,076 | 98,375 | 295,095 | 98,382 | +7 | |

## [7.17.0] — 2026-12-13

### Added

- **`/devstride:research` works through a plan with no code repository.** Given a plan root, it
  takes the next free task, runs the workflow DevStride gives that task (such as the "Research and
  report" starter) on DevStride's own engine, says which task now waits for review and in which
  status, and moves on. A blocker counts as satisfied only when it is Done or in a status that
  clears blockers, so a task In Review holds up the next until a person approves it; the loop
  stops, saying why in plain words ("3 tasks wait for your review: …", "plan complete", "blocked
  by …"), and stops at the first run that is held, failed, stopped or waiting for a person,
  keeping the story claim of a held or failed task so no other agent runs it again at once. It
  takes the story claim and a plan slot as the build loop does, needs no repository and no
  configuration file, and its own steps never make a branch, pull request or merge, or mark
  anything Done. Inside a git repository it says so once and carries on: the workflow's own steps
  may commit there (the "Research and report" starter commits its document on the current branch,
  never pushed), and the step runner reads that repository's settings as usual. It closes a run
  before any step when DevStride started a different workflow from the one it resolved.
  `--workflow <id or name>` sets the task's workflow first (a name such as "Research and report" is
  matched ignoring case and surrounding spaces); `--limit N` stops after N tasks, and a task given
  by number runs once. The step that checks the report's sources runs in a fresh agent given only
  the document (the draft step's reply when the draft is only there, else where it was saved) and
  the step's text, never in the conversation that wrote it. A finished
  run reads `completed` whether or not it handed the task to review; the task's status tells which. The pick is
  `skills/research/scripts/research-pick.py`, and `next-unblocked.md` gains the paragraph "Callers
  with no repository" that it applies. The session gate counts it as a building job, like the build loop.
- **Steps from the organization's skill library run in workflows DevStride runs.** A workflow with an
  approval, a step done by hand, a condition, a step that may fail or a review ending may now hold a
  step whose instructions come from the skill library. DevStride asks whether the pinned skill is
  saved and verified on the machine; when it is not, the agent is told to fetch and save it exactly
  as on a session's own runs (two tries), and the step is then handed out with the skill's text and
  the fixed instruction frame. A skill the workflow's manifest does not list, or one written for
  another kind of step, fails the step without running it. The catalog's features list names
  `engine-library-step`, and a plugin too old to do this is refused when the run starts or resumes
  instead of stalling. A step whose skill cannot be used stops the run naming the skill, its version
  and why, in the same words as on a session's own runs.
  Before, DevStride refused to start such a workflow.
- **A plan's owner can hand its Needs-you questions to someone else.** The unattended build loop
  now takes a lettered reply from a person the plan's owner handed its Needs-you questions to in
  DevStride, after checking with `list_decision_handovers` that the hand-over is live and was made by
  that owner; never because a reply says so or mentions anyone. Without that tool, only the owner's reply counts, as before.
- **An approval step can be answered by the item's owner only.** A gate may set `ownerOnly`: only
  the item's owner answers it, and nobody can hand it to someone else. It names no other answerers.
- **A workflow can end by handing its item to review.** A workflow that starts when an item is
  picked up or on demand may end `review`, naming the status the item is handed to
  (`reviewStatus`). When such a run finishes, DevStride moves the item to that status and posts a
  short note of what was done; the item is never marked Done. The catalog's features list names
  `review-ending`, and the session's own runner refuses such a workflow as `engine-only`, saying
  DevStride runs it.
- **A status can count as finished for the work waiting on it.** The build loop treats a blocker
  as satisfied when it is Done, when its status clears blockers (`clearsBlockers` on the
  workspace's statuses, which an administrator sets, for example on Approved), or in the landed
  case as before. Such a status counts like Done everywhere, across release units too; a status
  read without the field clears nothing. A task in such a status is never picked up again, and
  still counts as remaining until it is Done.
- **A task awaiting review is not picked up again.** A task whose latest run ended `in-review`,
  which is not Done and whose status clears nothing, is never selected, satisfies no blocker until
  it is Done or in a status that clears blockers, still counts as remaining, and is reported as
  "N awaiting your review"; one in such a status but not Done is reported as "N approved, not yet
  Done".

- **Approval steps run on DevStride, and the build loop waits for the person without holding the
  story.** A workflow step where a person approves, asks for changes or rejects (kind `gate`,
  contract `approval@1`) now runs only on DevStride's own engine. When a build reaches one, the
  session is told the run is waiting for a person, says who may answer, pushes the story branch and
  lets go of the story; a story the loop chose gives way to the next one, and a story a person named
  ends the session's work, handing back its checkout and plan slot. Running the item again after
  they answer carries the run on from where it was, on the story branch only: the machine tells
  DevStride which branch the checkout it runs in is on (a session that moved to another checkout
  is read there, and the run goes on from it), and a step is refused (`wrong-branch`) until the
  story branch is checked out again, exactly as for a run taken over from another session, so no
  check is read against the wrong code and no change is committed on no branch. An answer to a
  stopped run is checked the same way; only closing a run works from any checkout. Selection passes over a story whose run was
  found waiting this way and reports it as "waiting for" whoever may answer. When the person asks
  for changes, the step the run goes back to is handed out again with their note, and only the
  change they asked for is made. Before,
  approval steps were never switched on: they could be tried only in a rehearsal, run by the
  session's own runner.
- **Who answers an approval, and where changes go back to, can be named in a workflow.** An
  approval step may list who may answer it (anyone who can edit the item, the item's owner, a role,
  or a named person; at most 20), and may name the earlier step a request for changes sends the run
  back to, one that runs every time (absent: the nearest such step). The catalog's features list names the approval step, so a plugin too old to know it
  refuses such a workflow instead of ignoring it.
- **A Windows computer stays connected to DevStride with no session open.** `/devstride:machine
  supervisor install` (which enrollment runs for you) now works on Windows, with no administrator
  rights and no password: it registers a hidden scheduled task of your own that starts at your
  sign-in, which Windows checks every five minutes and starts again if it stopped. Where Windows
  refuses the task, it adds a start-at-sign-in entry and starts the supervisor now; where both are
  refused, it says so in one line and the computer keeps reporting while sessions run.
  `supervisor status` says which way it was started, and `supervisor remove` takes all of it away.
  Nothing it starts ever opens a window. A computer that is signed out, shut down or asleep shows
  Offline.
- **The supervisor's live connection works through a proxy.** It reads `HTTPS_PROXY` (or the Windows
  proxy setting), honours `NO_PROXY` and the Windows bypass list, and signs in with a user name and
  password in the proxy address. A proxy that wants a Windows sign-in, or a proxy chosen by an
  automatic configuration script, gets one line saying why. A password the proxy
  refuses is not sent again before the next check-in, and a proxy address you wrote with another
  kind than `http://` is refused before anything is sent to it.

### Changed

- **The session's own runner refuses a workflow that holds an approval step.** Starting one here,
  from any source and in a rehearsal too, is refused with `engine-only`, saying DevStride runs that
  step; an organization's workflow with one is refused the same way rather than replaced by the
  built-in one. An approval step done by hand is refused as `unsupported-when`.
  Who may answer is refused on any step but an approval step or a step a person does by hand, and
  where changes go back to on any step but an approval step (`unsupported-answerers`); before, the
  first was kept and never read.
- **Steps that run only when something is true, steps a person does by hand, and steps the run
  carries on past when they fail now run on DevStride.** The session's own runner no longer runs
  any of them: it refuses a workflow that holds one with `engine-only`, saying DevStride runs that
  step, whoever handed the workflow over and in a rehearsal too, and an organization's workflow
  with one is refused the same way rather than replaced by the built-in one. The one exception is
  the behaviors report, which still carries on past its own failure in the built-in Build workflow.
  A step every workflow must run that is made conditional, done by hand or allowed to fail is still
  refused as before (`required-not-always`, `required-not-stop`). The session's own runner's finished
  answer no longer lists open steps done by hand or steps skipped by their condition (a run
  DevStride hands out still lists the steps it skipped by their condition, any step it carried on
  past when it failed, and each step done by hand still waiting for a person, with its request;
  the session says each list that is not empty), `status` no longer reports a
  run parked for a person, and `next` takes `facts` only in a run DevStride hands out, when it asks
  for them (`need-facts`). A built-in workflow may hold none of these steps.
- On Windows, the plugin runs Windows' own `schtasks`, `reg` and `taskkill` from the system folder,
  never a file of that name in the project, and a supervisor it starts itself starts in your home
  folder without a DevStride key set for one project, so it uses the computer's own enrollment.
- On Windows, a stop placed on a run from the Fleet now reaches it: the run's input is closed, which
  it takes as the same signal as on macOS and Linux, and anything left is ended 20 seconds later.
- On Windows, an unattended run needs Claude Code from its own installer (`claude.exe`; an npm copy's
  command line is too short for a run) and Git for Windows; a start without either is refused at
  once, and `/devstride:machine runs check` names what is missing.
- The machine health check, the status line and the session's reminder now treat a Windows computer
  like any other: it needs its supervisor, and the lines saying Windows has none are gone.

### Removed

- **The runner's own handling of conditions and of steps done by hand.** The condition grammar
  and its reference page, the `bad-condition` refusal, the checkpoint request and the parked run,
  the `gateAnswer` on `next`, and the rehearsal-only switch for steps done by hand are gone from the
  session's runner. The shared list of condition strings stays in `schemas/`, where DevStride
  reads it.

### Fixed

- **Runs DevStride hands out keep their place and their answers.** Reading a run's `status` from
  another checkout no longer moves the run there. A step agent's `next`, `done` or `wait` naming
  only the run id now reaches a run kept under its item, where before it answered `no-run`. An
  answer kept while DevStride could not be reached is no longer dropped when DevStride refuses it
  off the story branch (`wrong-branch`): it is sent once the branch is checked out.
- A supervisor whose plugin copy was removed (Claude Code removes an old copy after an update) now
  leaves within a minute (or once the runs it started end), so the copy your sessions load starts in its place. Before, it kept
  running from the removed copy, unable to start a run, until the computer next signed in.
- On Windows, installing the supervisor again (as enrollment and a typed setup do) now replaces the
  one already running. Before, the old one kept running with its old settings, and the new one left
  at once because the old one still held its place, until the computer next signed in.

### Cost

<!-- scripts/measure-cost.sh --table --since 46c4c73154 @ 47d29912dc, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@46c4c73154 | tokens@46c4c73154 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,981 | 7,994 | 23,986 | 7,996 | +2 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,972 | 3,991 | 11,972 | 3,991 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 11,281 | 3,761 | 11,281 | 3,761 | +0 | 3,770 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/research/SKILL.md (added) | — | — | 5,638 | 1,880 | +1880 | 1,882 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,957 | 1,653 | 5,198 | 1,733 | +80 | 1,733 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/behaviors-covered/SKILL.md | 2,576 | 859 | 2,576 | 859 | +0 | 860 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,661 | 2,221 | 6,780 | 2,260 | +39 | 2,300 |
| **total (bodies)** | 289,193 | 96,413 | 295,076 | 98,375 | +1962 | |

## [7.16.0] — 2026-12-12

### Added

- **A session is named after the item it is working on, with nothing to set up.** A session with
  no name of its own now takes its item's number as its name, with the item's title after it once
  the session has picked the item up (the number, then a title such as `Attachment storage`,
  40 characters at most), so the terminal's title, the status line and the Agent Fleet all say what it is building.
  The item is the one the session leased a checkout or claimed a story for; failing that, the one
  its branch names; failing that, the one item a prompt names (for those two, the number alone).
  A branch does not name a session when another session on the computer has picked that item up,
  so a second session started in a checkout where one is building is not named after its work. A
  name you gave a session (at launch or with `/rename`) is never
  replaced, and a rename asked for on the Fleet still applies. Before, this happened only in a
  repository that supplied its own `session.titleCommand`; such a command still decides the name
  where one is set. It works only inside a repository that has a `.claude/ds-config.json`, and
  reads this machine's own records and git, never the network.
- **`session.autoTitle`** (default `true`) switches that off: with `false`, and no
  `session.titleCommand`, the plugin names no session on its own.

### Cost

<!-- scripts/measure-cost.sh --table --since 81efb34d48 @ ca78de0d0c, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@81efb34d48 | tokens@81efb34d48 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,981 | 7,994 | 23,981 | 7,994 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,972 | 3,991 | 11,972 | 3,991 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 11,281 | 3,761 | 11,281 | 3,761 | +0 | 3,770 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,957 | 1,653 | 4,957 | 1,653 | +0 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/behaviors-covered/SKILL.md | 2,576 | 859 | 2,576 | 859 | +0 | 860 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,661 | 2,221 | 6,661 | 2,221 | +0 | 2,300 |
| **total (bodies)** | 289,193 | 96,413 | 289,193 | 96,413 | +0 | |

## [7.15.3] — 2026-12-12

### Fixed

- **The machine health check says when this computer is enrolled for someone else.** When the
  computer is enrolled in the session's organization under a different member than the one the
  session is signed in as, the machine health check setup and doctor run and the reminder at each prompt now say whose
  enrollment it is, the status line shows "other owner", and each names the fix: `/devstride:machine unenroll --organization
  <slug>`, then `/devstride:machine enroll`. Before, they said the computer was not enrolled
  there, which pointed the person at the wrong command. The line shown when such a session starts
  names the same fix, and so does setup's connection check; both used to say only
  `/devstride:machine enroll`, which DevStride refuses while the other member's enrollment stands. With more than one enrollment, the health check also lists each
  organization and its owner, so a check that judged the wrong organization is plain to see.
- **Setup's connect check judges this session's own enrollment.** It now asks DevStride who the
  session is before it checks the connection and the machine, so an enrollment that belongs to
  another member, or a check that would otherwise read another organization's enrollment, is
  reported instead of passing.
- **The README names everything a session's live status sends.** Its list of what is sent to
  DevStride now also names the catalog the plugin is registered from, whether the session runs with
  nobody at it, the time of a Fleet rename the session has already taken, and this computer's check
  budget, with the expected wait and what the session is waiting for (which can name the session
  holding a check slot). It also says which fields an end report leaves out. The reporter sent all
  of these before; the list just left them out.

### Cost

<!-- scripts/measure-cost.sh --table --since 9244ef2b60 @ af2fd3c631, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@9244ef2b60 | tokens@9244ef2b60 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,981 | 7,994 | 23,981 | 7,994 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,972 | 3,991 | 11,972 | 3,991 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 11,281 | 3,761 | 11,281 | 3,761 | +0 | 3,770 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,957 | 1,653 | 4,957 | 1,653 | +0 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/behaviors-covered/SKILL.md | 2,576 | 859 | 2,576 | 859 | +0 | 860 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,661 | 2,221 | 6,661 | 2,221 | +0 | 2,300 |
| **total (bodies)** | 289,193 | 96,413 | 289,193 | 96,413 | +0 | |

## [7.15.2] — 2026-12-12

### Fixed

- **After `/devstride:machine enroll`, Claude repeats the approval link and check code.** Claude's
  answer now always gives the link and the six-character check code in full, and says the browser
  may open the approval page by itself, never that it has. Before, it sometimes left both out and
  told the person a page "should have opened" when none had, so they had to scroll back to the
  plugin's own line, which wraps over several lines.
- **The "not enrolled" line reads the same everywhere.** When a session's start says the computer
  is not enrolled, it now uses the same line the reminder at each prompt shows: "this machine is
  not enrolled, so it is not on the Fleet as one of your machines". Before, the two were worded
  differently, so a guide could quote only one of them.

### Cost

<!-- scripts/measure-cost.sh --table --since ec68555849 @ 3d4abae325, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@ec68555849 | tokens@ec68555849 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,981 | 7,994 | 23,981 | 7,994 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,972 | 3,991 | 11,972 | 3,991 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 11,281 | 3,761 | 11,281 | 3,761 | +0 | 3,770 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,959 | 1,653 | 4,957 | 1,653 | +0 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/behaviors-covered/SKILL.md | 2,576 | 859 | 2,576 | 859 | +0 | 860 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,661 | 2,221 | 6,661 | 2,221 | +0 | 2,300 |
| **total (bodies)** | 289,195 | 96,413 | 289,193 | 96,413 | +0 | |

## [7.15.1] — 2026-12-12

### Fixed

- **The plugin check no longer ends by asking about a status line nobody set up.** On a repository
  with no status line at all, `/devstride:doctor` now reports the status line as not applicable and
  ends without a question about it. Before, the same report could mark it not applicable and then
  offer to add the DevStride status line anyway, asking a new person a question nothing in their
  setup had mentioned, and it did so on some runs and not others. The offer now appears only when a
  status line is half set up or set only in personal settings.

### Cost

<!-- scripts/measure-cost.sh --table --since e22f9c110c @ 675d158424, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@e22f9c110c | tokens@e22f9c110c | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,981 | 7,994 | 23,981 | 7,994 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,972 | 3,991 | 11,972 | 3,991 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 11,281 | 3,761 | 11,281 | 3,761 | +0 | 3,770 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,959 | 1,653 | 4,959 | 1,653 | +0 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/behaviors-covered/SKILL.md | 2,576 | 859 | 2,576 | 859 | +0 | 860 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,661 | 2,221 | 6,661 | 2,221 | +0 | 2,300 |
| **total (bodies)** | 289,195 | 96,413 | 289,195 | 96,413 | +0 | |

## [7.15.0] — 2026-12-11

### Added

- **"Skip this version" when Claude asks about a plugin update.** When a newer release is published,
  Claude now offers three answers: update now, not now, or skip this version. Skip this version
  records the choice on that computer, so no later session in any repository asks about that
  release again, and the session-start line telling you to run `/devstride:update` stays quiet for
  it too. When a newer release than the skipped one is published, you are asked as usual. Before,
  saying no lasted only for that session, so with several releases a week anyone who opens many
  sessions was asked almost every time, and the only way out was turning the update check off
  entirely. The status line still shows that a newer version exists, a session still running an
  older copy than the one installed is still told to reload, and a pinned version that is ending is
  still announced every time. A repository that turns on `plugin.autoUpdate` is not offered the
  skip, and a skip made elsewhere never stops it updating itself.

### Cost

<!-- scripts/measure-cost.sh --table --since 08018e40b0 @ b6284035c9, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@08018e40b0 | tokens@08018e40b0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,981 | 7,994 | 23,981 | 7,994 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,972 | 3,991 | 11,972 | 3,991 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 11,281 | 3,761 | 11,281 | 3,761 | +0 | 3,770 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,959 | 1,653 | 4,959 | 1,653 | +0 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/behaviors-covered/SKILL.md | 2,576 | 859 | 2,576 | 859 | +0 | 860 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,661 | 2,221 | 6,661 | 2,221 | +0 | 2,300 |
| **total (bodies)** | 289,195 | 96,413 | 289,195 | 96,413 | +0 | |

## [7.14.1] — 2026-12-11

### Fixed

- **Claude no longer says a computer is still waiting for approval once it is enrolled.** When a
  computer's enrollment ends (approved, refused or expired), the line that tells the person is now
  given to Claude too, in the session where it is shown, marked as being about the attempt that has
  already ended, so a new enrollment started at the same prompt is not mistaken for it. Before,
  only the person saw it, so Claude's next reply, and the doctor report, still described the
  enrollment as waiting and asked the person to approve it again.

### Cost

<!-- scripts/measure-cost.sh --table --since a3785284e7 @ 71d0ad5b31, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@a3785284e7 | tokens@a3785284e7 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,981 | 7,994 | 23,981 | 7,994 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,972 | 3,991 | 11,972 | 3,991 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 11,281 | 3,761 | 11,281 | 3,761 | +0 | 3,770 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,959 | 1,653 | 4,959 | 1,653 | +0 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/behaviors-covered/SKILL.md | 2,576 | 859 | 2,576 | 859 | +0 | 860 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,661 | 2,221 | 6,661 | 2,221 | +0 | 2,300 |
| **total (bodies)** | 289,195 | 96,413 | 289,195 | 96,413 | +0 | |

## [7.14.0] — 2026-12-11

### Fixed

- **A session opened right after a computer starts appears on the Fleet straight away.** On a
  computer that had only just been switched on, Python was slow to start and Claude Code could stop
  the session-start report before it had written anything, so a session opened and left waiting
  stayed off Agents → Fleet until its person typed a message. The session-start report and the record of the plugin version
  a session loaded now have 30 seconds instead of 5. A quick start is no slower, because the report
  hands its network send to a background process.

### Cost

<!-- scripts/measure-cost.sh --table --since 8203b860a9 @ 7344d75b9f, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@8203b860a9 | tokens@8203b860a9 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,981 | 7,994 | 23,981 | 7,994 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,972 | 3,991 | 11,972 | 3,991 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 11,281 | 3,761 | 11,281 | 3,761 | +0 | 3,770 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,959 | 1,653 | 4,959 | 1,653 | +0 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/behaviors-covered/SKILL.md | 2,576 | 859 | 2,576 | 859 | +0 | 860 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,661 | 2,221 | 6,661 | 2,221 | +0 | 2,300 |
| **total (bodies)** | 289,195 | 96,413 | 289,195 | 96,413 | +0 | |

## [7.13.0] — 2026-12-11

### Added

- **The build agent builds to the item's behaviors, and a new step reports any it missed.** Before
  it writes code, the build agent now reads the item's behaviors (its Given, When, Then
  statements) and plans at least one automated test for each, ending each test's name with the
  behavior's key in square brackets (the item number, a dot and the behavior's number), so DevStride
  can later show each behavior passing or failing from the repository's CI runs. An item with no
  behaviors and more than a trivial change gets them written from its description, one for each
  key outcome, as many as the work needs; the agent only ever adds behaviors and never changes or
  removes one a person wrote. After the local checks, the Build workflow (now version 6) runs a
  new step, "Report uncovered behaviors", which searches the repository and lists every behavior
  no test names. It only reports: whatever it finds, and even if it fails, the build carries on to
  review and merge. A DevStride that does not offer behaviors yet is said once, and the build runs
  as before. An unattended session may now read an item's behaviors in every workflow, and write
  them in the Build workflow.

### Cost

<!-- scripts/measure-cost.sh --table --since 7aba7bf5d0 @ d8dc598ad0, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@7aba7bf5d0 | tokens@7aba7bf5d0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,981 | 7,994 | 23,981 | 7,994 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,972 | 3,991 | 11,972 | 3,991 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,997 | 3,666 | 11,281 | 3,761 | +95 | 3,770 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,959 | 1,653 | 4,959 | 1,653 | +0 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/behaviors-covered/SKILL.md (added) | — | — | 2,576 | 859 | +859 | 860 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,560 | 2,187 | 6,661 | 2,221 | +34 | 2,300 |
| **total (bodies)** | 286,335 | 95,459 | 289,195 | 96,413 | +954 | |

## [7.12.0] — 2026-12-11

### Fixed

- **Windows without Git for Windows says what to install.** Every hook now declares that it runs in
  bash. On a Windows computer without Git for Windows, Claude Code used to run each hook in
  PowerShell instead, which could not read it, and printed several lines of PowerShell errors after
  every start, prompt and reply. Now Claude Code prints its own short message for each hook instead,
  that the hook needs Git Bash and to install Git for Windows from git-scm.com. Nothing changes on
  macOS, Linux, or Windows with Git.
- **`/devstride:update` works on Windows while a session is open.** Claude Code on Windows records
  each running session's start time in the plugin's folder under a different name than it uses on
  macOS and Linux, and the update's safety check refused that record, so every update on Windows
  stopped with `installed-payload-unsafe` and asked for a reinstall. The check now accepts either
  form, and still refuses a record that holds both or anything else.

### Cost

<!-- scripts/measure-cost.sh --table --since 67870a650e @ eb8e344975, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@67870a650e | tokens@67870a650e | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,981 | 7,994 | 23,981 | 7,994 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,972 | 3,991 | 11,972 | 3,991 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,997 | 3,666 | 10,997 | 3,666 | +0 | 3,668 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,959 | 1,653 | 4,959 | 1,653 | +0 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,560 | 2,187 | 6,560 | 2,187 | +0 | 2,200 |
| **total (bodies)** | 286,335 | 95,459 | 286,335 | 95,459 | +0 | |

## [7.11.0] — 2026-12-10

### Added

- **A story whose only clash with its base is the lessons store lands by itself.** When a story's
  refresh merge of its moved base conflicts only in the review's lessons store, because both sides
  recorded lessons, the merge step now resolves it by the store's own merge rule and carries on:
  both sides' lessons are kept, a number both sides used is given a fresh one, and a lesson both
  sides recorded becomes one entry with its recurrences added up. The new
  `skills/review/scripts/lessons-merge.py` does it. Two edits to one lesson's wording, two edits to
  the store's header, or a merge that would take the store past its cap still stop for a person,
  as every such conflict did before. A store saved with Windows line endings is read like any other.

### Cost

<!-- scripts/measure-cost.sh --table --since 76a40e25af @ c225685f9f, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@76a40e25af | tokens@76a40e25af | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,981 | 7,994 | 23,981 | 7,994 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,972 | 3,991 | 11,972 | 3,991 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,997 | 3,666 | 10,997 | 3,666 | +0 | 3,668 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,959 | 1,653 | 4,959 | 1,653 | +0 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,560 | 2,187 | 6,560 | 2,187 | +0 | 2,200 |
| **total (bodies)** | 286,335 | 95,459 | 286,335 | 95,459 | +0 | |

## [7.10.0] — 2026-12-10

### Added

- **Lost run history is a warning, not a silence.** When part of a run's history cannot reach
  DevStride for good (DevStride holds all it keeps for one run, this machine's waiting file filled
  up, DevStride is missing a part this machine no longer holds, or the waiting file could not be
  written), the runner now keeps the reason and a count of the events it did not keep, tells
  DevStride so the run's page shows a notice, and lists the run under `lost` in `status` with
  `all` and `unsent`. `/devstride:doctor` reports each such run as a warning with what was lost
  and what to do. Events dropped because the waiting file could not be written used to vanish
  without a word; they are now counted and said once. The run itself is never stopped or slowed.
- **Keep a run's conversation on your own machines while its steps still report.**
  `"workflows": { "conversation": false }` in a repository's `.claude/ds-config.json`, or
  `DEVSTRIDE_WORKFLOW_CONVERSATION=0` on a machine, switches off only the conversation upload;
  step history and fetching your team's workflow carry on. The switch can only narrow what your
  organization keeps, never widen it.
- **A run's conversation has a visible delivery status.** `status` now says how far the
  conversation got (`queued`, `complete`, `incomplete`, `local-off`, `not-kept`, `off` or
  `unknown`) and how many batches still wait on the machine, and the runner tells DevStride, so
  the run's page shows it too.

### Fixed

- **What a run lost reaches DevStride, and nothing it should not.** Once any step in a Claude Code
  session finds the machine keeping the conversation to itself (`status` included, also when it
  lists the session's runs, names a run DevStride hands out or history is off, a finished run's own command, a start that replaces a
  run, a hand-back with no session record, or the check made before each batch of an upload),
  nothing more of that session's conversation is sent, by any of its runs, even after the switch is
  turned back on or a run is resumed a week later; a new session sends its conversation again once
  the switch is on. A switch found off in one session never holds back another session's
  conversation or marks it incomplete: a run taken up by a new session still sends all the new
  session says, even when its old session stopped with part of the run waiting. Any part of a
  conversation that an earlier plugin version queued and had not yet sent stays on the machine and
  is never sent, and its run shows as incomplete. A finished run's
  waiting conversation also stays on the machine while the switch, or history, is off in the
  checkout it ran in, whichever checkout sends it. Once DevStride says it keeps no conversation for a run,
  nothing more of that run is sent, whichever command hears it; that applies again from the next
  run. A run whose conversation stopped being kept, stayed on the machine after part of it was
  sent, or whose session record was out of reach, replaced or lost track of for a while, shows as
  incomplete rather than complete, still arriving or none sent, as does a run taken up by a new
  session after its old one said more, and a run whose record was replaced by a shorter one reads
  on in the new one. A finished run's waiting conversation is tried for up to a week, not only a few
  times, so a short outage no longer strands it. What a finished run lost is reported for up to a week however long DevStride
  is out of reach, and no run (one DevStride does not hold or cannot take, or one whose own
  conversation is not kept) keeps the other runs' reports or conversations waiting.

### Cost

<!-- scripts/measure-cost.sh --table --since 617d50e648 @ 38bda02f0c, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@617d50e648 | tokens@617d50e648 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,981 | 7,994 | 23,981 | 7,994 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,972 | 3,991 | 11,972 | 3,991 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,997 | 3,666 | 10,997 | 3,666 | +0 | 3,668 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,959 | 1,653 | 4,959 | 1,653 | +0 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,560 | 2,187 | 6,560 | 2,187 | +0 | 2,200 |
| **total (bodies)** | 286,335 | 95,459 | 286,335 | 95,459 | +0 | |

## [7.9.0] — 2026-12-10

### Changed

- **A small fix after a review cycle gets a check sized to the fix, never a whole new round.** The
  follow-up still reads only the fix's own lines. A fix that changes no code that runs (Markdown
  only, or by the main agent's reading only comments or a test's wording) is now checked by the main
  agent alone, with no engine launched and no cycle spent; a fix to running code gets one engine
  (the local CLI engine for sign-in, migration, irreversible-state, deployed-contract or mandatory-lens
  code, else Claude's own pass). The fix of a verified P1 or serious P2 still gets every engine, cycle
  after cycle, until one finds none. The re-review scope script now reports `runsCode`.

### Cost

<!-- scripts/measure-cost.sh --table --since 55bd30d5f7 @ 52a1ee2da7, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@55bd30d5f7 | tokens@55bd30d5f7 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,992 | 7,998 | 23,998 | 8,000 | +2 | 8,000 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,981 | 7,994 | 23,981 | 7,994 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,336 | 4,112 | 12,336 | 4,112 | +0 | 4,200 |
| skills/release/SKILL.md | 11,972 | 3,991 | 11,972 | 3,991 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,997 | 3,666 | 10,997 | 3,666 | +0 | 3,668 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,959 | 1,653 | 4,959 | 1,653 | +0 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,163 | 1,055 | 3,163 | 1,055 | +0 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,427 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,210 | 737 | 2,210 | 737 | +0 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,839 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,560 | 2,187 | 6,560 | 2,187 | +0 | 2,200 |
| **total (bodies)** | 286,329 | 95,457 | 286,335 | 95,459 | +2 | |

## [7.8.0] — 2026-12-09

### Fixed

- **On Windows without Git for Windows, Claude Code keeps working with the plugin installed.** The
  plugin's hooks are bash lines. On a Windows computer with no Git for Windows, Claude Code runs
  them in PowerShell, where they fail, and since Claude Code 2.1.299 a failed hook of that kind
  refused every tool call. Every hook now says the action goes ahead when the hook itself cannot
  run. The plugin's live status, a stop placed on the Fleet and the merge guard still need Git for
  Windows: install it and start Claude Code again.
- **A computer with no Python 3 is told so.** Without Python every hook ended quietly, so nothing
  appeared on the Fleet and nothing said why. Each session start now says what to install (on
  Windows from python.org, not the Microsoft Store).
- **The merge guard judges commands Claude runs through PowerShell.** On Windows Claude often runs
  commands with its PowerShell tool, which the guard never saw. It now reads them by the rules it
  reads Bash ones, with a backslash as a path separator and a backtick line continuation joined. A
  PowerShell-only construct that hides `git` or `gh` (an alias, `Invoke-Expression`, a `try` block,
  a script block, an assignment) is not seen.
- **`/devstride:update` works on Windows.** It always stopped with `running-manifest-unsafe`,
  because Python 3.12 and later report a different change time for one file read by its path and
  by an open handle on Windows. The file checks compare the creation time there instead; the
  status-line and session-start checks had the same fault.
- **Skill commands work when the plugin's folder path contains a space**, as a Windows user folder
  often does: every command a skill gives now quotes the path.
- **On Windows the model is told to run the plugin's commands with the Bash tool**, where the
  plugin's Python is found, rather than PowerShell.
- **The build loop stops at once in a repository it cannot deliver from.** With the repository not
  on GitHub, or the GitHub CLI not signed in, a story used to be built in full and fail at its
  pull request. The loop now checks first and stops before anything is claimed or branched.
- **Setup says what to commit, and no longer calls a one-branch repository ready.** Setup changes
  no git state, and the first build refuses a tree with changes, so setup now ends by listing the
  files it and the install wrote and the steps to merge them before the first build. A repository
  with only a production branch is told to create a development branch, because the loop never
  merges into production. Setup also offers to turn work claims on, so two people's agents never
  build the same story.
- **Doctor checks a Windows computer properly.** It accepts the Python the hooks find (`py -3` or
  `python`), checks for Git for Windows, warns about a checkout under OneDrive, fails when the
  plugin's hooks never ran in the session, and compares the Claude Code version with the minimum.
- **The auto-scheduler instructions name the right page**: Enable Link Mode is under Settings →
  Admin → Global Automations, and changing it needs the permission to manage the organization's
  configuration.

### Changed

- **The README states what a computer needs**: Claude Code 2.1.251 or newer (2.1.309 on Windows),
  Python 3, and on Windows Git for Windows, Python from python.org and the GitHub CLI; every
  network host a firewall must allow; and a connect command that works in PowerShell.

### Cost

<!-- scripts/measure-cost.sh --table --since 4b2ebcdd34 @ 01bddc3f4c, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@4b2ebcdd34 | tokens@4b2ebcdd34 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,098 | 10,700 | 32,096 | 10,699 | -1 | 10,700 |
| skills/review/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,947 | 7,983 | 23,989 | 7,997 | +14 | 8,000 |
| skills/build-item/SKILL.md | 23,979 | 7,993 | 23,981 | 7,994 | +1 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,336 | 4,112 | +1 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,972 | 3,991 | +1 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,997 | 3,666 | 10,997 | 3,666 | +0 | 3,668 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,959 | 1,653 | 4,959 | 1,653 | +0 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,157 | 1,053 | 3,163 | 1,055 | +2 | 1,055 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,427 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,210 | 737 | +1 | 737 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,839 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,560 | 2,187 | 6,560 | 2,187 | +0 | 2,200 |
| **total (bodies)** | 286,269 | 95,438 | 286,329 | 95,457 | +19 | |

## [7.7.0] — 2026-12-09

### Fixed

- **A helper agent's activity no longer hides an open permission prompt.** While a session waited
  on a permission or elicitation prompt, each tool call a helper agent made (a subagent or a
  background task) reported the session as working again, so the Fleet stopped saying it was
  waiting for you although the prompt was still open. The prompt now keeps the session `waiting`,
  as a question already did, until the prompted call ends, is refused or is interrupted, or the
  person answers the elicitation; the helper's calls still count as activity. As before, a long
  command you allowed reads as `waiting` until it ends, now also while a helper works beside it.

### Cost

<!-- scripts/measure-cost.sh --table --since f49f414cbc @ a87d2f9767, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@f49f414cbc | tokens@f49f414cbc | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,098 | 10,700 | 32,098 | 10,700 | +0 | 10,700 |
| skills/review/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,979 | 7,993 | 23,979 | 7,993 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,947 | 7,983 | 23,947 | 7,983 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,997 | 3,666 | 10,997 | 3,666 | +0 | 3,668 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,959 | 1,653 | 4,959 | 1,653 | +0 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,157 | 1,053 | 3,157 | 1,053 | +0 | 1,053 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,560 | 2,187 | 6,560 | 2,187 | +0 | 2,200 |
| **total (bodies)** | 286,269 | 95,438 | 286,269 | 95,438 | +0 | |

## [7.6.0] — 2026-12-09

### Added

- **A run that waits on its person can be answered from DevStride.** When a step stops to ask its
  person something (a question, a yes or no, or an unattended session that ended its turn asking
  something), the runner now sends the question with the step's answer, so DevStride tells the
  person and lets them answer there; a yes or no takes only a yes or no. Resuming the run with no
  answer reads the one they gave and hands it to the step; the resume in the run's history says
  they answered in DevStride rather than repeating their words, though the stop's reason (the
  question itself) and an accepted yes stay in the history as before. A question that looks like a
  credential is withheld. A session that ended on an error, a limit or a stop is shown as waiting,
  as before, without asking anything. This covers runs whose steps the plugin decides on the
  machine; runs whose steps DevStride hands out do not file questions yet. An unattended session
  still never asks in its own conversation.
- **Every unattended run that ends leaves a readable result.** However a launch ends (finished,
  waiting on a person, stopped, failed, refused before it started, or killed outright), the launcher
  leaves one result file on the machine, and `workflow.py result` prints it for a session, a run or
  an item: the outcome and a plain reason, the last step finished with its verdict, the step still
  open and whether it was handed back, each claim the session took and whether it is still held,
  released or expired, the folder's lease, and what is safe next (`none`, `resume`, `rerun-step` or
  `needs-person`, with the reason). A launch that was killed reads `interrupted` and names the step
  to run again. `unattended.py run` takes `--leased` from a program that leased the folder for it.

- **A run started from DevStride runs on your machine.** With machine commands switched on and the
  machine's supervisor running, a person can start an item's workflow on one of their own enrolled
  machines from DevStride, with nobody at the terminal. The supervisor starts the plugin's launcher in
  a checkout its owner set aside, leases it through the repository's own checkout pool when there is
  one, confirms the run would work only in the organization it came from, and ends the run on Stop
  within seconds. A run that dies, or whose supervisor restarts, has its step handed back to a person;
  starting the item again carries a run that stopped to wait on a person on in the same session and
  checkout. A plugin update waits for the last run to end.
- **`/devstride:machine runs allow <directory>`, `runs remove <directory>` and `runs list`.** A person
  types the first two in a session they are at, and the plugin's own hook makes the change; an agent
  never can. `runs remove` also forgets a run that ended unfinished in that directory, and the supervisor
  hands its checkout back to the repository's pool, so another item can use it. Only repository names leave the machine, and each organization is sent only those its
  runs could use, never another organization's. An optional `unattended-api-key` file in the
  plugin's folder bills runs to that Anthropic key instead of the machine's own sign-in.
- **The launcher can be driven by a supervisor.** `unattended.py run --resume-session <uuid>` carries a
  session on, `--control-stdin` reads the launcher's own input (closing it ends the session as a
  terminate signal does), and `unattended.py settle` hands back the step of a session whose launcher
  is gone. A run's history says when it was started or carried on from DevStride.
- **Doctor checks the run places.** Each directory set aside for runs must still be the top of a git
  checkout, and the API key file, when there is one, must be yours and closed to others.
- **Interrupt a run started from DevStride, or send it a message.** The machine's supervisor takes
  two more commands for a run it started: `interrupt-session` stops the turn in progress and keeps
  the session waiting for its person's message (it ends, handing its step back, when none comes
  within 10 minutes), and `send-message` hands the session a message from that person, which it reads
  at once or when its current turn ends. The launcher takes both as controls on its input
  (`--control-stdin`) and answers each; the message's text is never written to a log. Only an
  interrupt Claude Code confirms holds the session, and only the interrupted turn's own result is
  set aside: a turn or spend limit still ends the step, as does any later result. A permission
  request the interrupted turn was waiting on is closed in DevStride, so it never ends the session
  later.
- **An agent's permission request waits in DevStride for its person.** A run started from DevStride
  that meets a tool call its list does not allow no longer ends its step: the request waits on Agents →
  Fleet, where the machine's owner can Approve it, Approve it for the rest of the run, or Deny it, and a
  Deny leaves the agent working without that action. Nobody answering in 30 minutes hands the step back
  as before. What leaves the machine: the tool's name, a one-line summary of the call (for a shell
  command, the command itself as written, so text written by a here-document goes too, and "outside
  the sandbox:" before it when the call asks to leave the sandbox; for Write, Edit and NotebookEdit,
  the file's path and what changes, never the content; for WebFetch the address, for WebSearch the
  query; for any other tool its arguments and their values), up to 4,000 characters, whether that
  summary is the whole of the call, and the rule Claude Code itself suggested. Anything shaped like a
  credential (the usual token shapes, and passwords given inline to mysql, sshpass, docker login,
  redis-cli, ldapsearch, sqlcmd, zip, 7z, smbclient, openssl or `aws configure set`, a variable
  ending in PASSWORD, PWD, SECRET or TOKEN, cookie and authorization headers, chat webhook and bot
  addresses, links signed or carrying a token) withholds the whole summary. A request cut, withheld,
  with an argument it does not show, or holding a character not drawn as what it is (a no-break
  space, a blank filler, a control character) is not whole, and DevStride offers only Deny for it.
  Who reads it: the person whose agent asked sees every summary; anyone else allowed to stop agents
  sees a command, a path, an address or a query, and for any other tool only its name. `unattended.py run --route-prompts` is the launcher's new flag for it; a launcher started
  without it refuses every prompt, as before.
- **A permission prompt left at a terminal also waits in DevStride.** A new hook,
  `hooks/permission-request.py`, runs when Claude Code is about to ask for permission. On a machine
  whose supervisor runs, with machine commands on in the session's organization, a prompt nobody has
  answered for a few seconds is sent to DevStride the same way, and the person's answer there closes
  the prompt; the prompt stays open at the terminal meanwhile, and an answer there always stands (a
  request DevStride can only deny can still be approved there). On any other machine it reads a few
  local files and exits, with no output. One side effect is Claude Code's own, on every machine: Claude
  Code keeps its prompt before removing a critical path (such as `rm -rf ~`) on while any
  permission-request hook is registered, so a person who runs with permissions bypassed and had turned
  that prompt off with `CLAUDE_CODE_EVEN_MORE_DANGEROUSLY_SKIP_PERMISSIONS=1` sees it again. Nothing
  else changes for a machine without the supervisor.

### Changed

- **The machine's supervisor settles a run from the launch's result.** It reads the same result file
  a person or another program reads, instead of the lines the launcher printed, so a run started
  from DevStride and a run read by hand never disagree about how it ended.

### Fixed

- **An agent started from DevStride now starts in a repository that names no work types.** In a
  repository whose `.claude/ds-config.json` names no work types (no `hierarchyRoles`, as it is
  straight after setup), the build loop asks DevStride for the work-type hierarchy to pick its story
  and branch, and a run with nobody at the terminal was refused that lookup and ended before it
  began. The launcher now allows that read-only lookup in every unattended session. The session is
  also told to search code with Claude Code's own search tools, since `grep`, `rg` and `find` stay
  refused: no command rule could keep them from reading outside the working folders, writing
  through a redirect or running another program.
- **A run started from DevStride reaches only the organization it came from, in more set-ups.**
  A run whose key bound it to its organization now gets that key's DevStride connection and no
  other (`unattended.py run --key-connection-only`): Claude Code is given that one server, so the
  plugin's own signed-in connection, or a server a repository file names, whose person may belong
  to another organization, is never loaded. A run the sign-in bound gets the plugin's own
  connection alone (`--sign-in-connection-only`). And a folder with no key is confirmed by the browser
  sign-in only on a machine account that holds exactly one enrollment: with two, nothing says
  whose sign-in the run would use, so the run is refused and neither organization is told of that
  repository. A run the sign-in bound now also confirms whose sign-in it is before the item is
  named: its first turn is one identity call, made afresh even in a resumed session, and the run is
  refused "organization unconfirmed" (no item text sent) unless that call named the run's
  organization as the person who enrolled the machine there. The step runner too adopts another
  session's unfinished run only when it is of the session's own organization. An
  unfinished run is carried on only for its own organization (another organization's run of an
  item numbered the same is a new run, in another checkout), a checkout is leased only once its
  connection can serve the run's organization, and a stop, a message or a permission answer for a
  run's session is refused unless it comes from that run's organization.
- **A run signed in through the browser keeps its organization's limits.** Such a run holds no key
  to read its organization's workflow with, so it ran on the built-in limits, which could be looser
  than the organization set (a higher spend cap, more tools). DevStride now sends the matched
  workflow's limits with the start, and the launcher uses them, after the same check it gives a
  workflow it fetched, whenever it cannot fetch one or cannot use the one it fetched
  (`DEVSTRIDE_RUN_UNATTENDED`). A resumed run whose pinned block is not wholly the stricter runs on
  the stricter of each limit and only the allow rules both list. A start whose organization workflow
  cannot be served is refused rather than started without limits.
- **The person is asked what the session actually asked.** When an unattended session ends its turn
  with its step open, its person was asked only the first line of its last message, so a question
  at the end of a summary never reached them. They are now asked the whole message, every text
  block of it, line breaks kept, cut to 1,000 characters and marked as cut when it is longer, and
  DevStride no longer marks a question asked in several lines as partly hidden. When the part shown
  looks like a credential, they are asked the step's one-line reason instead. The reason itself is
  unchanged. `workflow.py hand-back` takes it as `questionText`.
- **A step resumed with an answer always receives it.** A person's answer reached only the steps
  whose contract maps one, so a step handed back as a question and resumed with the reply was issued
  again without it. Every resumed step but an approval gate now gets the answer in its payload; a
  step issued again for another cause (its proof gone stale) does not.
- **A message sent during a turn is not lost when that turn ends.** When a turn ended with its step
  still open, the launcher ended the session at once, before it could take a person's message sent
  during that turn as its next one. It now waits up to 10 seconds for that turn to start (a notice
  printed between turns does not count) and watches it as any other before handing the step back.
- **A permission request shows only this account's home folder as `~`.** Another account's home was
  written `~` too, so a person could approve a command that reads or writes a different folder than
  the one they pictured. It now stays as written, on the machine and in DevStride. A request is filed
  only when the session's own DevStride connection resolves to this machine's credential for that
  organization; a session connected with a key for another organization, or as another person, files
  nothing.
- **A finished launch hands back its checkout, and a lapsed enrollment stops being retried.** A new
  run that never started hands the checkout leased for it back to the repository's pool, and so
  does a run being carried on when its session could not be resumed (the run is then forgotten) or
  its sign-in could not be confirmed (the run is kept, to be carried on later); one the pool will
  not take is kept for `runs remove`. A result owed to an organization this machine is no longer
  enrolled in is dropped, logged once, instead of being retried forever; when the machine's
  enrollments cannot be read, nothing is dropped.

### Cost

<!-- scripts/measure-cost.sh --table --since 116511e1f7 @ 69967254cf, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@116511e1f7 | tokens@116511e1f7 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,098 | 10,700 | 32,098 | 10,700 | +0 | 10,700 |
| skills/review/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,979 | 7,993 | 23,979 | 7,993 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,947 | 7,983 | 23,947 | 7,983 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,997 | 3,666 | 10,997 | 3,666 | +0 | 3,668 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/machine/SKILL.md | 4,208 | 1,403 | 4,959 | 1,653 | +250 | 1,653 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,157 | 1,053 | 3,157 | 1,053 | +0 | 1,053 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,560 | 2,187 | 6,560 | 2,187 | +0 | 2,200 |
| **total (bodies)** | 285,518 | 95,188 | 286,269 | 95,438 | +250 | |

## [7.5.0] — 2026-12-09

### Changed

- **A session that has simply finished no longer reads as waiting for you.** The session reporter
  now tells DevStride two different things apart: `waiting`, when the session asked its person
  something through a prompt (a question, a plan approval, a permission or elicitation prompt), and
  the new `idle`,
  when its turn ended or was interrupted and nothing was asked. Before, both were reported as
  `waiting`, so a session left open after its work was done looked as if it needed an answer. A
  repository's own presence command receives `idle` in `PRESENCE_STATE` for those turns.
- **A rename shows on the Fleet within about ten seconds.** Renaming a session in Claude Code fires
  no hook, so the new name used to reach DevStride only with the next report, up to a minute later
  (five with a repository's own command). The reporter now reads the session's name at each check
  and reports a change at once.

### Fixed

- **A session resumed in a new process reports its current name.** When Claude Code's record for
  the session's own process had no name yet, the reporter could pick up a record an earlier process
  of the same session left behind, and with it an old name. It now takes the most recently written
  record.

### Cost

<!-- scripts/measure-cost.sh --table --since cb24fcb0b3 @ 8daa194923, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@cb24fcb0b3 | tokens@cb24fcb0b3 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,098 | 10,700 | 32,098 | 10,700 | +0 | 10,700 |
| skills/review/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,979 | 7,993 | 23,979 | 7,993 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,947 | 7,983 | 23,947 | 7,983 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,997 | 3,666 | 10,997 | 3,666 | +0 | 3,668 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/machine/SKILL.md | 4,208 | 1,403 | 4,208 | 1,403 | +0 | 1,405 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,157 | 1,053 | 3,157 | 1,053 | +0 | 1,053 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,560 | 2,187 | 6,560 | 2,187 | +0 | 2,200 |
| **total (bodies)** | 285,518 | 95,188 | 285,518 | 95,188 | +0 | |

## [7.4.0] — 2026-12-08

### Added

- **Every agent on the Fleet shows what it is doing.** While your organization keeps agent
  conversations (the Agent conversations setting under Settings → AI & Agents → Agents, on by
  default), each status
  report a session sends now carries what the session did since the last one: each tool call that
  finished, each message its person sent and each turn that ended, with its time. Before, only a
  session inside a workflow run showed any activity, so most agents opened to empty tabs. A tool
  call is sent as its tool's name and at most 160 characters built by fixed rules: for a shell
  command the description the agent gave it, never the command; for a file read or edited its path
  inside the checkout, or its name alone outside it; a skill's name; a helper agent's description; a
  fetched address's host; and for every other tool the name alone. A prompt, a reply, a command
  line, a tool's output and a file's content are never sent, and credentials and e-mail addresses
  are withheld on the machine and again by DevStride (a description too long to send whole has
  them withheld before it is cut), and a path a description names outside the checkout is noted
  as the file's name alone. Nothing is noted or sent until DevStride answers that the
  organization keeps it, so an organization whose setting is off, and a DevStride from before this,
  receive nothing. Switching the setting off later takes effect at each running session's next
  status report: DevStride discards what that report carries, stores nothing more and shows none of
  what it stored before (which goes when the days it was kept for run out), and the plugin deletes
  the session's notes file and notes nothing more. The notes wait in an owner-only file on the
  machine, add no network call to any hook, go only to the organization that said it keeps them (a
  session that moves to another organization's checkout has them deleted unsent) and are deleted
  when the session ends. Nothing is noted while a session works in a place where reporting is
  switched off, though the session still shows under the place it came from, and a session that
  moves to another repository (or, outside one, to another directory) leaves its notes behind:
  noting starts again when DevStride next answers that it keeps them. A tool call that finishes
  in a process the session was resumed away from is not noted, and nothing is noted in a place
  that reports to another organization than the one that keeps the notes. A repository that
  reports sessions with its own command is unchanged: its sessions note nothing.

### Changed

- **Messages name where the controls now are in DevStride.** A computer is removed on
  **Agents → Fleet**, where each computer is now listed with its agents, and the Parallel building
  limit is under Settings → AI & Agents → Agents. The enrollment messages, the machine skill, the
  doctor's hint and the message a build shows when a plan is at its limit said Agents → Machines
  and Agents → Fleet for these before. The message shown when a computer is enrolled and the doctor's
  hint for a computer that reports as someone else name `/devstride:machine unenroll`, for a
  member who cannot open the Agents pages.

### Cost

<!-- scripts/measure-cost.sh --table --since f577c524f4 @ 1da510cdba, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@f577c524f4 | tokens@f577c524f4 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,098 | 10,700 | 32,098 | 10,700 | +0 | 10,700 |
| skills/review/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,979 | 7,993 | 23,979 | 7,993 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,947 | 7,983 | 23,947 | 7,983 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,997 | 3,666 | 10,997 | 3,666 | +0 | 3,668 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/machine/SKILL.md | 4,214 | 1,405 | 4,208 | 1,403 | -2 | 1,405 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,157 | 1,053 | 3,157 | 1,053 | +0 | 1,053 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,560 | 2,187 | 6,560 | 2,187 | +0 | 2,200 |
| **total (bodies)** | 285,524 | 95,190 | 285,518 | 95,188 | -2 | |

## [7.3.0] — 2026-12-08

### Changed

- **One typed setup or doctor enrolls the computer and keeps it connected.** When a person types
  `/devstride:setup` or `/devstride:doctor` on a computer that is not enrolled, the enrollment
  starts, and as soon as they approve it in the browser the supervisor (the background service that
  keeps the computer connected to DevStride) installs by itself on macOS and Linux, with one line
  saying how both went. The same happens after a typed `/devstride:machine enroll`. A supervisor the
  plugin installed that has stopped running is installed again at the next typed setup or doctor. A
  service file of the person's own is still never touched. Before, each typed command did only one
  of the two steps, nothing installed the supervisor after the approval, and a stopped one was never
  repaired.
- **Every prompt says what this computer still needs.** While a computer is not enrolled in the
  session's organization (even when a personal key lets its sessions report), or on macOS and Linux
  its supervisor is missing, not running or not connected, every prompt a person types shows one
  line naming the one command that fixes it, and the status line shows a yellow Machine segment.
  The person's own unenroll or supervisor remove does not silence it; only switching reporting off
  does. It stays quiet in sessions nobody is at and on prompts nobody typed, and reads only the
  computer's own files. A Linux system that systemd does not run (a container, WSL without systemd),
  or an account with no systemd user manager running, has nowhere to run a supervisor, so only the enrollment is asked for there, as on Windows. Before, only a session start mentioned an unenrolled computer, only when it
  had no key, and nothing mentioned the supervisor.
- **Doctor and setup report the computer honestly.** Doctor rates a computer that is not enrolled
  (even with a key), an enrollment waiting for approval, and a supervisor that is missing, not
  running or not connected as a warning with the command that fixes it, using the same rule as the
  reminder (`machine.py health`), and setup (its full run and `/devstride:setup connect`) reports
  the same warning after a ready connection. Before, a key made an unenrolled computer pass, a
  missing supervisor was only noted, and setup never mentioned either.

### Cost

<!-- scripts/measure-cost.sh --table --since c24e832ceb @ 2515b49979, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@c24e832ceb | tokens@c24e832ceb | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,098 | 10,700 | 32,098 | 10,700 | +0 | 10,700 |
| skills/review/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,979 | 7,993 | 23,979 | 7,993 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,973 | 7,991 | 23,947 | 7,983 | -8 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,997 | 3,666 | 10,997 | 3,666 | +0 | 3,668 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/machine/SKILL.md | 3,719 | 1,240 | 4,214 | 1,405 | +165 | 1,405 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,594 | 1,198 | 3,594 | 1,198 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,157 | 1,053 | 3,157 | 1,053 | +0 | 1,053 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,560 | 2,187 | 6,560 | 2,187 | +0 | 2,200 |
| **total (bodies)** | 285,055 | 95,033 | 285,524 | 95,190 | +157 | |

## [7.2.0] — 2026-12-08

### Added

- **A repository can name its own commands for sessions with nobody at the terminal.** List them
  under `unattended.allowedTools` in `.claude/ds-config.json`, and every Build or Release the
  plugin starts on its own may run them without asking. Before, the only place for them was the
  repository's Claude Code settings, which such a session ignores until someone has opened Claude
  Code in that folder, and which also stop a person's own session from asking first. The rules
  that refuse a forced or mirror push, a changed remote, a read of git's stored credentials and a
  change to the plugin or the settings still win. `unattended.py rules` prints exactly what a
  launch would allow and refuse, without starting anything.

### Changed

- **An unattended release runs its checks and deploy steps to the end.** A release's class and
  commit now reach its pre-ship checks and its deploy checks through the plugin's long-command
  runner. Before, the release typed them in front of the command, which no allow rule can match, so
  a release with nobody watching stopped at its first check. It may now also check out, close and
  reopen its pull request, look up the label and person for a notice, close a finished deferred
  container, read its own clearance record, wait between retries and send a notification.
- **An unattended build finishes the whole story.** It may now open, review, ready and merge its
  pull request, rerun a failed check, record an as-built change, move a one-off off the release
  train (one script now does the rebase and the guarded push), check whether a story already
  landed (a script now does what a pipe into a text filter did), and push again after a pre-push
  hook amends the commit.
- **Mentioning the unattended marker no longer ends a session.** Only a command that sets or clears
  it is refused; a pull-request title or commit message that names it runs.
- **Files under `.claude/` are written by a script.** The review's lessons file and a story's skill
  or rule changes go through `claude_store.py`, because Claude Code refuses those writes in a
  session nobody watches. It writes only Markdown in `.claude/` itself or under its `skills/` and
  `rules/`, in any letter case, and never a skill whose opening block grants tools, hooks, a
  permission mode or servers; settings, the config, hooks, agents, commands and scripts stay a
  person's.
- **The floor also refuses what the new rules could otherwise reach.** A session nobody watches may
  not print its GitHub token, send a local file to GitHub through `gh api`, run the plugin's update,
  machine or drill-token tools, its launcher or its maintainer scripts by their own path, or run
  anything one level above the plugin's folder; and the one-off move refuses a branch name that
  would reach git as an option, a rebase already paused in the checkout, or a configuration it
  cannot read. Build and Release definitions this new need this plugin version, so a machine on an
  older plugin keeps its own lists rather than taking the wider ones without the new refusals.
- **A migration approval can be the repository's first.** `entry --write` adds the
  `approvedMigrations` list when the configuration has none yet.
- **A migration approval writes its own entry.** `migration-approval.py entry --write` adds the
  entry to the config, leaving every other line as it was.

### Cost

<!-- scripts/measure-cost.sh --table --since cb7ed70fcb @ bc1cb8733d, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@cb7ed70fcb | tokens@cb7ed70fcb | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,098 | 10,700 | 32,098 | 10,700 | +0 | 10,700 |
| skills/review/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,979 | 7,993 | 23,979 | 7,993 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,973 | 7,991 | 23,973 | 7,991 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,997 | 3,666 | 10,997 | 3,666 | +0 | 3,668 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 4,011 | 1,337 | 4,011 | 1,337 | +0 | 1,400 |
| skills/machine/SKILL.md | 3,719 | 1,240 | 3,719 | 1,240 | +0 | 1,300 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,594 | 1,198 | -1 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,157 | 1,053 | 3,157 | 1,053 | +0 | 1,053 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,560 | 2,187 | 6,560 | 2,187 | +0 | 2,200 |
| **total (bodies)** | 285,056 | 95,034 | 285,055 | 95,033 | -1 | |

## [7.1.0] — 2026-12-07

### Fixed

- **Enrolling a computer asks no permission question in the default permission mode (macOS and
  Linux).** `/devstride:machine`, `/devstride:setup`, `/devstride:doctor` and `/devstride:update`
  may now read the plugin's own installed files without asking, and nothing else: before, Claude
  Code asked once whether the agent could read a file outside the project (the plugin's writing
  guide), so enrolling a computer in the default mode was never question-free. Reads anywhere else,
  and the commands setup, doctor and update run, still ask as before.

### Cost

<!-- scripts/measure-cost.sh --table --since a720a07de9 @ 49010cf80b, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@a720a07de9 | tokens@a720a07de9 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,099 | 10,700 | 32,098 | 10,700 | +0 | 10,700 |
| skills/review/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,979 | 7,993 | 23,979 | 7,993 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,997 | 7,999 | 23,973 | 7,991 | -8 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,547 | 3,849 | 11,547 | 3,849 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,997 | 3,666 | 10,997 | 3,666 | +0 | 3,668 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,612 | 2,204 | 6,612 | 2,204 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,283 | 2,095 | 6,283 | 2,095 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,565 | 1,855 | 5,565 | 1,855 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,891 | 1,631 | 4,891 | 1,631 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 3,964 | 1,322 | 4,011 | 1,337 | +15 | 1,400 |
| skills/machine/SKILL.md | 3,672 | 1,224 | 3,719 | 1,240 | +16 | 1,300 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,590 | 1,197 | 3,590 | 1,197 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,585 | 1,195 | 3,585 | 1,195 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 3,236 | 1,079 | 3,236 | 1,079 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 3,157 | 1,053 | 3,157 | 1,053 | +0 | 1,053 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,560 | 2,187 | 6,560 | 2,187 | +0 | 2,200 |
| **total (bodies)** | 284,987 | 95,011 | 285,056 | 95,034 | +23 | |

## [7.0.0] — 2026-12-07

### Changed

- **A finding is fixed or dismissed, never parked for later.** Every finding a build, a risk check,
  a story review or an epic release review raises now ends one of five ways: it is fixed now; it is
  noted on an already-planned item whose own work fixes it; it is spliced into the plan as
  discovered scope; it becomes a one-off that the loop builds straight after the current item, when
  it is worth fixing but outside the change's area; or it is dismissed with a one-line reason.
  Before, a finding judged worth tracking but not fixed was filed into the plan's Deferred
  container, where nothing built it and it was rarely read again. The Deferred container stays for
  what a person deliberately postpones: an idea, a proposal, or a story they park while planning or
  with `create-story deferred` / `create-defect deferred`, which nothing in the loop calls any more.
  A one-off is created and placed without asking, so an unattended release or build never stalls
  on it, and once it has merged to the release train it no longer holds its epic's release or gets
  picked as one of the epic's stories again.
- **A build, risk check and review hand on `newWork`, not `untrackedDeferrals`.** The result of the
  build, risk-check, review and hotfix-fix steps names the findings worth fixing that nothing planned
  covers as `newWork`; the capture step turns each into spliced scope or a one-off and lists the
  one-offs it filed as `oneOffs`, which the build loop builds next. A team's own step that stands in
  for one of these steps now returns `newWork` in place of `untrackedDeferrals`.
- **No more follow-up item per epic.** Findings no longer collect in a `Follow-ups: <epic>` item,
  and the epic's release pull request no longer lists open follow-ups. `defects.rollingFollowUp`
  and `defects.followUpPlacement` are ignored with a warning from doctor; remove them. A follow-up
  item already marked as not blocking its epic's release counts as ordinary work again.

### Fixed

- **A release's go-ahead names production as where the merge deploys.** The summary shown before
  a release merges into the production branch now says "this merge deploys to" the production
  stage the repository lists as production, and names no stage when it lists none (or several and
  the deploy sentence does not name exactly one of them), or when the repository says a merge does
  not deploy by itself. Before, it named the stage the current checkout deploys
  to, which in a repository where each machine has its own development stage was that machine's
  stage, a place the merge never touches.

### Cost

<!-- scripts/measure-cost.sh --table --since 859123fd60 @ 5d57083223, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@859123fd60 | tokens@859123fd60 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,099 | 10,700 | 32,099 | 10,700 | +0 | 10,700 |
| skills/doctor/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/review/SKILL.md | 23,997 | 7,999 | 23,992 | 7,998 | -1 | 7,999 |
| skills/build-item/SKILL.md | 23,987 | 7,996 | 23,979 | 7,993 | -3 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,547 | 3,849 | -4 | 3,853 |
| skills/ultracode-build/SKILL.md | 11,004 | 3,668 | 10,997 | 3,666 | -2 | 3,668 |
| skills/rebalance/SKILL.md | 8,617 | 2,873 | 8,617 | 2,873 | +0 | 2,873 |
| skills/plan/SKILL.md | 8,464 | 2,822 | 8,464 | 2,822 | +0 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,612 | 2,204 | -40 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,283 | 2,095 | -12 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,565 | 1,855 | -14 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,891 | 1,631 | -12 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 3,964 | 1,322 | 3,964 | 1,322 | +0 | 1,400 |
| skills/machine/SKILL.md | 3,672 | 1,224 | 3,672 | 1,224 | +0 | 1,300 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,597 | 1,199 | 3,590 | 1,197 | -2 | 1,200 |
| skills/run-workflow/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,585 | 1,195 | -4 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/capture-findings/SKILL.md | 2,961 | 987 | 3,236 | 1,079 | +92 | 1,100 |
| skills/claim-story/SKILL.md | 3,157 | 1,053 | 3,157 | 1,053 | +0 | 1,053 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,006 | 1,002 | -5 | 1,007 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,560 | 2,187 | -4 | 2,200 |
| **total (bodies)** | 285,007 | 95,018 | 284,987 | 95,011 | -7 | |

## [6.13.0] — 2026-12-07

### Changed

- **A session with nobody at the terminal can only do what its Build needs.** Every unattended
  session now gets a deny floor that wins over any allow rule, the workflow's, an organization's or
  the machine's: no forced or mirroring push, no program or file git would run or write, no
  skipped hook, no branch moved by force, no remote changed, no git option before the command, no
  credential-bearing git setting read, no script reached through `..`, no second unattended session
  or `claude` run (the launcher also refuses to start inside one), and no edit of Claude Code's
  settings or the installed plugin's files. The Build workflow (version 4) fetches from and pushes
  to `origin` only, runs only the plugin's script and hook folders, reads but never changes
  remotes and git settings, and leaves a rebase to a person. A run carried on keeps the limits of the workflow it started under when
  they are no looser than today's. Nothing is sent to the session until DevStride has accepted its live status, the time limit
  covers the start-up, the spend reported is the session's own total rather than a sum of running
  totals, and a refused command is recorded by its program's name only, never its arguments.
  `probe` gains `cost-total` and `deny-rules`.

### Fixed

- **The receipt writer stores only receipts and review ledgers.** It refuses every other name under
  the repository's shared folder in `.git`, the settled review records included, and any symbolic
  link on the way.
- **A handed-back re-claim leaves no re-claim mark.** When an adopted run's re-asked story claim was
  handed back from outside the session, the step runner kept a mark DevStride's replay dropped; both
  now drop it, and DevStride asks the claim again only on the resume that took the run over.
- **A shortened listing of git settings is refused too.** An unattended session can no longer list
  git settings, or read every setting matching a pattern, by shortening the option (`--li` for
  `--list`, `--get-r` for `--get-regexp`, and the same for `--get-all` and `--get-urlmatch`), or by
  opening the settings file in an editor (`git config --edit`, `-e` or `edit`). A setting's name
  written in capitals is still not refused, and `unattended.md` now says so.
- **An unattended Build can notify a published file's owner and load a team's library step.** The
  Build workflow's list now allows the two DevStride lookups those steps make (finding the owner to
  mention, and fetching the library step's published text), so neither step is handed back to a
  person on a machine with nobody at it. A fast-forward pull that names a remote must name
  `origin`.

### Added

- **DevStride can hand out the steps of planning, rebalancing and building runs.** Once an
  organization switches Plan, Rebalance or Build over on the workflow's page in DevStride,
  DevStride decides every step of a new run of it and hands it to one agent session at a time.
  The same person can carry the run on from any machine with resume, at exactly the step it
  reached: a run is no longer stuck on the laptop that started it. While one session holds the
  run's current step no other can answer it, and a stopped agent or an organization-wide stop is
  honoured before any step goes out. When DevStride cannot be reached the run waits and says so
  (`devstride-unreachable`), keeps the answer it could not send, and sends it first when
  DevStride answers again. A step handed to a session that went away and never answered comes back
  as `issued-unanswered`, so the person checks what it did before the run goes on. Until a
  workflow is switched, nothing changes: each machine decides its own steps as before. Hotfix is
  never handed out by DevStride.

### Cost

<!-- scripts/measure-cost.sh --table --since 5171d37384 @ 75c1c494f6, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@5171d37384 | tokens@5171d37384 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,099 | 10,700 | 32,099 | 10,700 | +0 | 10,700 |
| skills/doctor/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/review/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,991 | 7,997 | 23,987 | 7,996 | -1 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 11,004 | 3,668 | 11,004 | 3,668 | +0 | 3,668 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,617 | 2,873 | +50 | 2,873 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,464 | 2,822 | +50 | 2,822 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 3,964 | 1,322 | 3,964 | 1,322 | +0 | 1,400 |
| skills/machine/SKILL.md | 3,672 | 1,224 | 3,672 | 1,224 | +0 | 1,300 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,591 | 1,197 | +30 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,376 | 1,126 | 3,376 | 1,126 | +0 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/claim-story/SKILL.md | 3,157 | 1,053 | 3,157 | 1,053 | +0 | 1,053 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/capture-findings/SKILL.md | 2,961 | 987 | 2,961 | 987 | +0 | 987 |
| skills/story-lifecycle/SKILL.md | 2,867 | 956 | 2,867 | 956 | +0 | 956 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 284,625 | 94,889 | 285,007 | 95,018 | +129 | |

## [6.12.0] — 2026-12-07

### Added

- **A story can end as "investigated, no change needed".** When the work on an item shows that
  nothing should change, the build now says so with its conclusion, and the item is closed as
  Done with a comment giving the conclusion, what showed it and the checks that were run; the run
  page shows the same, with the risk check, local checks, review and merge marked as skipped
  because there was nothing to check or land. It is accepted only when the branch really holds no
  change, so an item that called for a change still has to prove one. Before, a run that
  correctly found nothing to change could not finish, and the item had to be closed by hand.
- **A team's workflow can add steps to a built-in one and keep its new versions.** When a
  team's workflow adds steps to a built-in workflow instead of copying it, every run follows the
  built-in as it ships now, with the team's steps in the places the team put them, so a new
  version of the built-in comes through without anyone re-applying it. When the built-in drops
  the step one of the team's steps sat beside, the run stops before it changes anything, names
  the workflow and the step, and says to move the step in the workflow editor and publish.
  Before, the only way to add a step was a full copy, which every improvement to the built-in
  then had to be re-applied to by hand.
- **A change to data a team publishes cannot land unchecked.** A repository lists the files its
  consumers read in `publishedData`, each with the test that proves what consumers see and the
  person who owns it. A change touching one of them now lands only once that test has passed on
  the exact commit that lands and the owner has been told on the item; the test's pass and the
  notice are recorded in the merge. Before, the agent could only post a judged heads-up, and
  nothing required a test.
- **A team can require its own workflow.** A workflow marked required on its page in DevStride is
  never replaced by the built-in one: when a run cannot load it (DevStride sent it incomplete or
  damaged, it needs a newer plugin, or DevStride could not be reached in a repository where it was
  required before), the run stops before it changes anything, names the workflow and the reason,
  and the item is started again once that is fixed. Before, every such run fell back to the
  built-in workflow with at most a one-line notice, so a team's own checks were skipped without
  anyone deciding to skip them.
- **An idle build agent can build ahead on a sibling's branch.** When every story left in a plan
  waits on one that another agent is building right now, an idle agent no longer stops: it takes a
  story whose only unfinished prerequisite is that sibling, under the same epic, and builds it on
  the sibling's pushed branch. It lands only after the sibling has, merging the epic's branch in and
  running its landing checks once on the final code; if the sibling stops without landing, it waits
  for a person. Only one level deep, never across epics, and still within the plan's limit on
  agents building at once.
- **Outside launchers can hold a ticket before it is claimed and hear when it lands.** A
  repository can name two commands, `launcher.beforeClaim` and `launcher.afterLanding`. The first
  sees each ticket the build loop is about to claim and can hold it, the run saying which rule held
  it; one that fails or runs too long holds the ticket too. The second is told once when a ticket
  lands, so the launcher can record results or free capacity; a failure there never stops the loop.
- **A machine can set its own capacity budget.** With a `machineBudget` block in
  `.claude/ds-config.json`, or a `machine-budget.json` file on the machine itself, every session on
  that computer follows the same limits. Heavy local checks run a set number at a time, and the next
  one waits its turn while saying which session holds the slot and since when. A build loop waits
  before starting new work while the machine already runs its maximum number of agent sessions, or
  while free memory is below the floor. The Agent Fleet shows what a session is waiting for and the
  machine's budget in plain words, and its expected wait lets a dispatcher choose the least busy
  machine. With no budget nothing changes.
- **One review bar for every reviewer and every round.** Whichever reviewer raised a finding, and
  in whichever round, only a serious problem or one at the team's fix floor can start another fix
  round or hold a release; everything else is dismissed with its reason or followed up. Every
  reviewer's findings go through the same check, and the owner reads one plain list per story and
  per release of what was fixed, dismissed and followed up, and why: as a comment on the story on
  the fast path, and on the pull request otherwise.
- **A team can set a review budget.** `review.budget` (a number of cycles, a number of minutes,
  or both) caps one review. Once it is spent with a serious problem still open, the loop stops
  and asks the owner, with the latest evidence and the exact problem, and holds the release. It
  never marks the problem resolved, and no safety floor is lowered.
- **A mandatory lens can run at the story, at the release, or both.** `stage` on a
  `review.mandatoryLenses` entry says where a lens is most useful. A lens is never skipped where
  the other stage is not sure to run it, and a skipped lens is reported as skipped. The checks for
  sign-in, migrations, irreversible changes and deployed contracts are unchanged.
- **One follow-up item per epic.** Filed findings that block nothing collect, with their evidence
  and where they came from, in one `Follow-ups: <epic>` item instead of an item each
  (`defects.rollingFollowUp`, on by default). A serious problem keeps its own item.
- **Follow-ups can sit under their epic without holding its release.** With
  `defects.followUpPlacement: "epic"` the follow-up item lives under the epic, marked as not
  blocking its release, so the epic still counts as finished and the epic's release pull request
  lists it under "Open follow-ups". The plan's Deferred container stays the default.

### Fixed

- **Build agents side by side in one session keep their own claims.** A build loop now holds its
  claims (its story, its place among the agents building a plan, its plan's Active Agents claim and
  what it says it is about to ship) as the session plus the checkout it leased, so when several
  loops run in one session, the first to finish releases only its own. Before, every loop in a
  session held its claims as the session alone, so the first to finish freed a place another loop
  was still building in. The session recorded on each claim is unchanged, so the session's live
  status still renews them all and releases them all when it ends.

### Cost

<!-- scripts/measure-cost.sh --table --since e77742ae6d @ a0c1815f84, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@e77742ae6d | tokens@e77742ae6d | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,099 | 10,700 | 32,099 | 10,700 | +0 | 10,700 |
| skills/doctor/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/review/SKILL.md | 23,995 | 7,999 | 23,997 | 7,999 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,997 | 7,999 | 23,991 | 7,997 | -2 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,934 | 3,645 | +202 | 3,645 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 3,964 | 1,322 | 3,964 | 1,322 | +0 | 1,400 |
| skills/machine/SKILL.md | 3,672 | 1,224 | 3,672 | 1,224 | +0 | 1,300 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,591 | 1,197 | 3,597 | 1,199 | +2 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,376 | 1,126 | +37 | 1,126 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/claim-story/SKILL.md | 3,119 | 1,040 | 3,157 | 1,053 | +13 | 1,053 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,961 | 987 | +88 | 987 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,777 | 926 | +11 | 926 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 283,409 | 94,485 | 284,465 | 94,836 | +351 | |

## [6.11.0] — 2026-12-07

### Changed

- **A failing licence, secret or security check on a draft pull request is acted on during
  review, not after it.** Some checks run while a pull request is still a draft, such as a
  dependency licence check, a secret scan or a static security scan. Review now reads them once in
  its first cycle and treats each failure as a finding then: a licence question goes to the owner
  straight away, and a leaked secret or a security finding is fixed in that cycle. Before, these
  failures were first noticed when review had finished and the pull request was marked ready,
  which could be hours later and at a release's last step.

### Cost

<!-- scripts/measure-cost.sh --table --since c93b9bc606 @ 25fbe16d64, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@c93b9bc606 | tokens@c93b9bc606 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,099 | 10,700 | 32,099 | 10,700 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,995 | 7,999 | +2 | 7,999 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 3,964 | 1,322 | 3,964 | 1,322 | +0 | 1,400 |
| skills/machine/SKILL.md | 3,672 | 1,224 | 3,672 | 1,224 | +0 | 1,300 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,199 |
| skills/risk-check/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/claim-story/SKILL.md | 3,119 | 1,040 | 3,119 | 1,040 | +0 | 1,040 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 283,403 | 94,483 | 283,409 | 94,485 | +2 | |

## [6.10.0] — 2026-12-06

### Added

- **A team can take plugin releases a week later.** A repository can set `plugin.channel` to
  `stable` (or a machine can set `DEVSTRIDE_PLUGIN_CHANNEL=stable`) to take the newest release that
  has been out for at least a week, instead of every release as it is published. A machine moving
  to DevStride's catalog from such a repository registers the stable catalog. When a repository
  asks for another channel than the machine follows, the machine keeps following its own (Claude
  Code's own updates included), the plugin's update holds, and the person is told the one command
  that switches the machine; nothing switches it by itself,
  because another repository on the same machine may want the channel it has. A machine that
  switches to the stable channel keeps the newer release it already has until stable catches up.
- **Setting up or checking DevStride enrolls your computer for you.** When you type
  `/devstride:setup` or `/devstride:doctor` on a computer not yet enrolled in your organization, the
  plugin starts the enrollment and shows the approval page with its check code, and you approve it
  in your browser. Once enrolled, the same commands set up the background connection on macOS and
  Linux if it is not there. Before, you had to know to type `/devstride:machine enroll` and
  `/devstride:machine supervisor install` yourself. Only a command a person types starts either,
  never an agent or a session with nobody at it; an approval left past its 10 minutes starts again
  only at the next one typed. Neither starts after you unenrolled the computer or removed its
  supervisor yourself, over a service file of your own, or with session reporting switched off.
- **One command updates every project install on the machine.** `/devstride:update all` brings
  each checkout's install to its current version, one after another, between sessions. It skips a
  checkout with a workflow run under way, reports a pinned checkout or one on another channel, and
  never moves the machine's registration of the catalog.

### Fixed

- **A pinned release's own catalog address is trusted.** A machine registered from one release's
  catalog on DevStride's host (`/v1/claude-plugin/releases/<version>/marketplace.json`) is now
  recognised as DevStride's, so the updater and the session-start check read it. Before, it was
  treated as an unknown source. A version DevStride's catalog does not hold (released before the
  catalog, or one whose publish to it failed) is never served from it: a pinned repository moves
  to a version it holds.

- **A run resumed on an older plugin stops and says which version to load.** When a session
  resumes, starts again or takes over a workflow run that a newer plugin started or carried on (or
  whose workflow needs a newer plugin), the step runner now refuses before it changes anything, and
  names the version to load and how to resume. Before, an older plugin carried the run on and could
  quietly stop reporting its steps. A plugin released before this one refuses such a run for an
  item as not its own ("state unreadable"): load this version or later to carry it on. Looking at the run's
  status is still allowed.

### Cost

<!-- scripts/measure-cost.sh --table --since d849b47bfc @ 973ca8332a, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@d849b47bfc | tokens@d849b47bfc | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,099 | 10,700 | 32,099 | 10,700 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 7,999 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/update/SKILL.md | 3,507 | 1,169 | 3,964 | 1,322 | +153 | 1,400 |
| skills/machine/SKILL.md | 3,185 | 1,062 | 3,672 | 1,224 | +162 | 1,300 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/claim-story/SKILL.md | 3,119 | 1,040 | 3,119 | 1,040 | +0 | 1,040 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 282,459 | 94,168 | 283,403 | 94,483 | +315 | |

## [6.9.1] — 2026-12-06

### Fixed

- **The Agent Fleet shows a release as the work of the session running it.** With the DevStride
  release lock (`release.clearance.provider: "devstride"`), the lock is now taken and adopted with the
  session's identity (its id, name and machine), as a story claim is. Before, the Fleet could count
  the releasing session twice, or hide the release when the session had no name.

### Cost

<!-- scripts/measure-cost.sh --table --since 7a754be7f8 @ 1d66aa4927, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@7a754be7f8 | tokens@7a754be7f8 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,099 | 10,700 | 32,099 | 10,700 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 7,999 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,597 | 1,199 | 3,597 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/update/SKILL.md | 3,507 | 1,169 | 3,507 | 1,169 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/machine/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,070 |
| skills/claim-story/SKILL.md | 3,119 | 1,040 | 3,119 | 1,040 | +0 | 1,040 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 282,459 | 94,168 | 282,459 | 94,168 | +0 | |

## [6.9.0] — 2026-12-06

### Added

- **A workflow can set how a step behaves, never below what your repository requires.** A step
  of a workflow may carry `settings`: the local checks' width (`storyVerify`: `touched` or `full`)
  and the risk check's fix floor (`fixFloor`). A run refuses a setting the step does not have, or
  a value it does not take, and no value goes below your repository's own: the local checks only
  ever widen, and the risk check fixes what either its fix floor or yours requires.
- **Your repository chooses the model and effort its step agents run on.** `agentModels` names a
  `model` and an `effort` for the routine steps and for the late steps that weigh evidence; each
  step agent is started on them, and every step now records the model and effort it ran on, shown
  on the run's page in DevStride.
- **A team's own step can be run by a command or another agent your repository approves.**
  `workflowRunners` lists each by name, with what it runs and its time limit; a workflow names one
  for a step it owns, and the run refuses any name the list does not hold. The command gets the
  step's details on its input and its last `STEP: PASS`, `FAIL` or `HOLD` line decides. The run
  records which runner ran the step and a fingerprint of what it ran.

### Changed

- **A step's instructions never need a permission prompt.** A library step's text is handed to
  the agent with the step, checked against its fingerprint, instead of a path to a saved copy, and
  every session started with nobody at it may read the plugin's own folder, so a run nobody watches
  never stops to ask to read its own instructions.

### Cost

<!-- scripts/measure-cost.sh --table --since dd646ccd28 @ e374e2d7ca, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@dd646ccd28 | tokens@dd646ccd28 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,099 | 10,700 | 32,099 | 10,700 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 7,999 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,597 | 1,199 | +24 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,591 | 1,197 | -3 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/update/SKILL.md | 3,507 | 1,169 | 3,507 | 1,169 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/machine/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,070 |
| skills/claim-story/SKILL.md | 3,119 | 1,040 | 3,119 | 1,040 | +0 | 1,040 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 282,392 | 94,147 | 282,459 | 94,168 | +21 | |

## [6.8.1] — 2026-12-06

### Fixed

- **The check for lost rules watches the release's current wording for a failed health check.** The
  plugin check that warns when a key rule goes missing from a skill still looked for the old wording of
  the release's "a failed health check stops everything after it" rule, so every check printed one
  warning that was not a real loss. It now matches the current wording, so a real loss would show.

### Cost

<!-- scripts/measure-cost.sh --table --since 6ddf298166 @ 42c964eb45, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@6ddf298166 | tokens@6ddf298166 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,099 | 10,700 | 32,099 | 10,700 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 7,999 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/update/SKILL.md | 3,507 | 1,169 | 3,507 | 1,169 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/machine/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,070 |
| skills/claim-story/SKILL.md | 3,119 | 1,040 | 3,119 | 1,040 | +0 | 1,040 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 282,392 | 94,147 | 282,392 | 94,147 | +0 | |

## [6.8.0] — 2026-12-06

### Added

- **A hold can wait on a check your repository runs, and a story can be held from starting.** A
  line `Release hold: until check <name> passes` runs the command you configure under
  `release.holdChecks.<name>` (with the line it must end on, `passLine`) and holds until it
  passes; a check that is not configured, will not start, runs past its time, fails or ends on any
  other line holds, and says which. `Start hold:` lines take the same forms (a date, an item being
  live, a check): the build loop treats a start-held story as blocked, and a story named by number
  ends held before any branch is made. Each hold now reads as one line of evidence. Item text only
  ever names a check, never a command or an address to fetch.
- **An epic's draft pull request can open at its first landing.** With
  `epicIntegrationBranches.earlyDraftPullRequest` on, the first story to land on an epic's
  integration branch opens its release pull request as a draft, and each later landing brings it
  up to date: the stories landed so far, how many remain, and the release preparation that is safe
  to repeat (the release class so far, documentation drafted, migration approvals prepared). The
  release takes that draft over instead of opening a second. It opens only where a draft starts no
  CI, so the one full review and the one CI run still happen at the end.
- **You can ship a few fixes from an unfinished epic on their own.** `/devstride:build-item
  ship-fixes <epic> <item>...` shows exactly which landed changes would ship and which stay behind,
  refuses a fix that changes a file an earlier, unselected landing also changed (it may depend on
  that work), then carries the selection to the release target with the checks and the review a
  one-off gets. The epic's own release carries the same changes again later.

### Changed

- **A held epic is reviewed and tested while it waits.** A release hold no longer stops an epic's
  release before its pull request exists: the pull request is opened, reviewed and tested, and the
  hold is checked again right before the merge. Held there, the pull request is labelled
  `release-held` and the holds are recorded on it; the release backstop re-reads them on every
  check without the tracker, and once they read met it wakes a session that reads the epic
  afresh, claims it (one winner) and merges it. Nothing reaches the release target while held.

### Cost

<!-- scripts/measure-cost.sh --table --since 3d74b32096 @ c7335fd75e, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@3d74b32096 | tokens@3d74b32096 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,099 | 10,700 | 32,099 | 10,700 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,997 | 7,999 | +24 | 8,000 |
| skills/doctor/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 7,999 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,970 | 3,990 | 11,970 | 3,990 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/update/SKILL.md | 3,507 | 1,169 | 3,507 | 1,169 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/machine/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,070 |
| skills/claim-story/SKILL.md | 3,119 | 1,040 | 3,119 | 1,040 | +0 | 1,040 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 282,318 | 94,123 | 282,392 | 94,147 | +24 | |

## [6.7.0] — 2026-12-05

### Changed

- **A release publishes its documentation as soon as the deploy is confirmed, before the health
  check.** In every clearance scope (the `release`, `release-cut-to-deploy` and
  `release-merge-and-deploy` workflows, each now at version 3), the documentation update and the
  knowledge-base sync run right after the deploy is confirmed (under `cut-to-deploy`, right after
  the hand-back that follows it) and before the post-deploy health check, which they never wait
  on. A failed health check no longer withholds the documentation: it still stops the release for
  your rollback decision, and the fix goes forward, so the docs describe the code that stays live.
  Before, the docs waited for the check (and, under `release`, for the hand-back), and a failed
  check meant no docs at all. Under the default `release` scope the docs now publish while the
  release still holds its clearance. Release notes keep their own rule: only when asked, after
  the check.

### Cost

<!-- scripts/measure-cost.sh --table --since 6807d04f6b @ c038c2700c, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@6807d04f6b | tokens@6807d04f6b | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,099 | 10,700 | 32,099 | 10,700 | +0 | 10,700 |
| skills/doctor/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,923 | 7,975 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,970 | 3,990 | +7 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/update/SKILL.md | 3,507 | 1,169 | 3,507 | 1,169 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/machine/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,070 |
| skills/claim-story/SKILL.md | 3,119 | 1,040 | 3,119 | 1,040 | +0 | 1,040 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 2,208 | 736 | 2,208 | 736 | +0 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,837 | 613 | 1,837 | 613 | +0 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 282,297 | 94,116 | 282,318 | 94,123 | +7 | |

## [6.6.0] — 2026-12-05

### Added

- **A session shows the item it is on before it cuts a branch.** When the build loop leases a
  checkout for an item, or claims a story, the session's live status on the Agent Fleet now names
  that item at once; before, it said "Not on a work item" until a branch carried the number. The
  item is kept on the machine (`skills/build-item/scripts/session_item.py`), forgotten when the
  checkout is returned, the story completes or the session ends, and the branch's own item still
  wins.
- **A repository can name a session after its item's title.** The built-in reporter reads the
  kept item's title once, and the title hook hands both to the repository's `session.titleCommand`
  as `SESSION_ITEM` and `SESSION_ITEM_TITLE`. A key that may not read items (an enrolled
  machine's) leaves the bare number.

### Changed

- **Every claim the build loop writes says which session wrote it.** `claim_record.py` now prints
  a `session` object (the session's id, name and machine) that every `claim_work` and
  `heartbeat_claim` call passes. The Agent Fleet shows who holds the claim, and the session's live
  status keeps the claim alive while it runs even when it was taken under a token
  (`CLEARANCE_HOLDER_TOKEN`) rather than the session's own id; before, such a claim lapsed while
  its session was still working.
- **The status line shows a new plugin release within minutes, even in an idle session.** Each
  redraw of the status line, in a session running the plugin, now starts the background check for
  a newer published release once the last check is five minutes old, and the prompt hook uses the
  same five minutes. Before, between session starts, the check ran only when someone sent a prompt
  on that machine and the last check was at least 30 minutes old, so the "newer release is
  published" warning could lag a release by up to half an hour, and by hours on a machine where
  nobody was typing. One check runs per machine at a
  time, never holds up a redraw, and none runs where the repository pins the plugin or the update
  check is switched off.

### Cost

<!-- scripts/measure-cost.sh --table --since 3092c0f284 @ 9d35ab6d1e, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@3092c0f284 | tokens@3092c0f284 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,099 | 10,700 | 32,099 | 10,700 | +0 | 10,700 |
| skills/doctor/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,923 | 7,975 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/update/SKILL.md | 3,507 | 1,169 | 3,507 | 1,169 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/machine/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,070 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 3,119 | 1,040 | +81 | 1,040 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 2,208 | 736 | +105 | 736 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,837 | 613 | +41 | 613 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 281,616 | 93,889 | 282,297 | 94,116 | +227 | |

## [6.5.0] — 2026-12-05

### Added

- **A release starts by itself when landed work waits too long.** A machine's supervisor now runs
  the release backstop every five minutes for each repository a person added on that machine with
  `/devstride:machine backstop add`. When work on the release train has waited past the backstop
  window and no release holds it, the supervisor starts one unattended session that runs
  `/devstride:release backstop`, and that session's claims still decide which single machine
  releases. Before, the backstop check existed but only ran if someone kept a session open on a
  timer, so in practice landed work waited until a person started a release. The three full
  release workflows gain one shared `unattended` block (every release definition moves to version
  2): the commands such a session may run without asking, and its turn, spend and time limits;
  anything outside them hands the release back to a person. The
  unattended launcher runs it with no item (`run --workflow release`). For the same waiting work the
  clock waits the backstop window after a session ends before starting another, doubling up to
  four hours, and stops after six until more work lands; in shadow mode it starts none. The
  session works in the folder that was added, so add a checkout nobody else works in.
  `/devstride:machine backstop list` shows each repository's last check and how its last session
  ended. The supervisor's service now carries the installer's search path, so the sessions it
  starts find `git`, `gh` and Claude Code, and on Linux it restarts without stopping a release
  session it started; run `/devstride:machine supervisor install` again to pick up both.

### Cost

<!-- scripts/measure-cost.sh --table --since 9574b49d35 @ 00aca7f866, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@9574b49d35 | tokens@9574b49d35 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,099 | 10,700 | 32,099 | 10,700 | +0 | 10,700 |
| skills/doctor/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,923 | 7,975 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/update/SKILL.md | 3,507 | 1,169 | 3,507 | 1,169 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/machine/SKILL.md | 2,831 | 944 | 3,185 | 1,062 | +118 | 1,070 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 281,262 | 93,771 | 281,616 | 93,889 | +118 | |

## [6.4.0] — 2026-12-05

### Added

- **Doctor tells a team when its shared settings still send new clones to GitHub.** When the
  repository's committed `.claude/settings.json` names the public GitHub repository as the place to
  get the plugin, doctor now warns and prints the exact entry to put there instead: DevStride's
  catalog, with Claude Code's automatic updates on (a pinned entry gets that release's own
  catalog). It says why it matters: fresh clones, CI runs and Claude Code on the web read that
  file, and would keep installing GitHub's copy once it stops receiving updates. Doctor never edits
  the file; the team makes the change and commits it.

### Changed

- **A repository pinned to a version older than 6.0.0 is told at every prompt that it is ending.**
  While a repository's `.claude/ds-config.json` pins the plugin below 6.0.0, every prompt now
  asks Claude to tell the person that this version is deprecated and will be discontinued fully
  very soon, followed by the exact steps: the command that removes the pin, for Mac or Linux
  (Terminal) and for Windows (PowerShell), or the same edit in any editor; then
  `/devstride:update`, which moves the plugin to DevStride's catalog and updates it. It stops as
  soon as the pin is removed or raised. The session-start move notice, `/devstride:update`'s stop
  at the pin and doctor's advice for a committed entry pinned to an old GitHub tag say the same
  instead of naming a DevStride address for that version, which does not exist (DevStride's
  catalog holds 6.0.0 and later). Before, the only advice was to add that address, which failed. A
  pin at 6.0.0 or later behaves as before.
- **New installs come from DevStride's catalog.** The README's install, team rollout and pinning
  instructions now add `https://api.devstride.com/v1/claude-plugin/marketplace.json` (or one
  release's catalog, to pin) instead of the GitHub repository, need Claude Code 2.1.224 or newer,
  say how to turn on automatic updates, and say that a filtering network must allow
  `api.devstride.com` and its download host. Before, they told everyone to add the GitHub
  repository, which is being retired.
- **Setup points a team's shared settings at DevStride.** When setup writes the repository's
  `.claude/settings.json` and finds no `devstride` catalog declared there, it now declares
  DevStride's catalog with automatic updates on, so every clone gets the plugin from there. An
  entry already there is left as it is.
- **The plugin moves itself from GitHub to DevStride wherever it can.** While DevStride serves the
  plugin, the first session start on a machine still getting it from GitHub now moves it, whether
  the install is shared by the whole machine or belongs to one repository, and whether or not that
  repository turned on automatic plugin updates. The person is then told once what changed and how
  to go back. Before, only a repository install in a repository with automatic updates on moved by
  itself; every other machine was told once, to Claude, and then never again.
- **A move that cannot happen keeps asking, or keeps naming its fix.** When a move does not finish
  (Claude Code did not answer, or could not add DevStride's catalog), the person is asked at every
  session start whether to move and update now, and a yes runs `/devstride:update`, which does
  both. When only the person or their administrator can unblock it (an administrator-managed
  install or settings, a repository that pins a version, a Claude Code too old for DevStride's
  catalog, no `claude` command on the path, a settings file that is a link or is tracked by git, an
  older copy of the plugin elsewhere on the machine), the exact fix is said, and said again each
  week until it is done. Before, each reason was said once and the machine stayed on GitHub for
  good.
- **Moved machines keep themselves up to date.** A move turns on Claude Code's own background
  updates for DevStride's catalog, and keeps any other setting the person had on that catalog's
  entry. Before, a move replaced the whole entry, dropping a person's automatic updates, so a moved
  machine was only updated when someone asked.
- **A machine still on GitHub hears of newer versions.** While DevStride serves the plugin, a
  machine still getting it from GitHub reads the newest version from DevStride's catalog (GitHub's
  tags only if the catalog cannot be read), so it keeps hearing that a newer version exists after
  GitHub's last one. Doctor, the status line and the session-start check give that one answer, and
  while the move waits on the person no update offer competes with its notice.

### Fixed

- **A move can no longer leave the plugin unloaded, or say it worked when it did not.** A move now
  takes the catalog's entry out of the person's settings first, then has Claude Code add DevStride's
  catalog (which writes its own entry and switches the machine at once), then merges the person's
  other settings back; stopped at any point, the plugin keeps loading. A move is reported as done
  only when Claude Code lists DevStride as the source afterwards: settings an administrator
  manages that name GitHub are now reported as the reason, with what to ask for. Before, a move in
  a repository wrote a file Claude Code read at the next start and reported success at once, even
  when an administrator's settings kept the machine on GitHub.
- **Every failed move says why.** A missing `claude` command, or one that does not answer, is no
  longer reported as a catalog "from neither GitHub nor DevStride", and a move that fails now
  always says so. Before, these were misreported, and a failed move said nothing.
- **Fewer machines are held back from moving.** A repository's personal settings file that git
  does not ignore is now ignored through the clone's own exclude file (never a committed file)
  instead of stopping the move; an older copy of the plugin elsewhere holds the move only when it
  is older than the first version that carries the move (6.0.0), and the hold names the command to
  update it in each repository; and `/devstride:update` run in a linked worktree of the repository
  the plugin is installed for moves the machine. Before, each of these stopped the move, and doctor
  could send the person back to `/devstride:update`, which stopped again.

### Cost

<!-- scripts/measure-cost.sh --table --since f1970a8a51 @ a755668606, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@f1970a8a51 | tokens@f1970a8a51 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,099 | 10,700 | +1 | 10,700 |
| skills/doctor/SKILL.md | 23,894 | 7,965 | 23,997 | 7,999 | +34 | 8,000 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,923 | 7,975 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/update/SKILL.md | 3,496 | 1,166 | 3,507 | 1,169 | +3 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/machine/SKILL.md | 2,831 | 944 | 2,831 | 944 | +0 | 950 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 281,146 | 93,733 | 281,262 | 93,771 | +38 | |

## [6.3.0] — 2026-12-04

### Added

- **Review pitfalls reference.** The review skill now carries a short reference of rules learned
  from real review runs: when rounds are not converging and re-scoping should be raised with a
  person instead of spending another round, how to tell that a test really proves what it claims (run a negative control
  with stop-at-first-failure off; a scripted stub must refuse inputs it was not told about), how to
  read a cloud reviewer's "previously missed" and suppressed findings, and how to stop or check a
  local review engine without touching another session's. Each review step that needs one of these
  points to it.

### Cost

<!-- scripts/measure-cost.sh --table --since dda11d492c @ b73d439a14, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@dda11d492c | tokens@dda11d492c | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,923 | 7,975 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,894 | 7,965 | 23,894 | 7,965 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,595 | 1,199 | 3,595 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/update/SKILL.md | 3,496 | 1,166 | 3,496 | 1,166 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/machine/SKILL.md | 2,831 | 944 | 2,831 | 944 | +0 | 950 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 281,146 | 93,733 | 281,146 | 93,733 | +0 | |

## [6.2.0] — 2026-12-04

### Fixed

- **A long check is waited for properly, and nothing is left running afterwards.** A step that runs
  a check lasting minutes or hours (a test suite, a landing gate that queues) now runs it through
  one helper: the check is started once, each call waits a short while and says plainly whether it
  is still running or how it ended, and the same call repeated attaches to the same check. Before,
  an agent had to invent its own way to wait, and some of those waits never ended: they kept
  running long after the check had passed, and showed in the session as an agent waiting on a
  shell. The helper runs only a command your configuration names as a check.

### Cost

<!-- scripts/measure-cost.sh --table --since 1715c4f09c @ 9edcaff2f2, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@1715c4f09c | tokens@1715c4f09c | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,923 | 7,975 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,894 | 7,965 | 23,894 | 7,965 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,595 | 1,199 | -1 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/update/SKILL.md | 3,496 | 1,166 | 3,496 | 1,166 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/machine/SKILL.md | 2,831 | 944 | 2,831 | 944 | +0 | 950 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 281,150 | 93,734 | 281,146 | 93,733 | -1 | |

## [6.1.0] — 2026-12-04

### Added

- **A stuck release can raise its own alarm.** With `release.clearance.stuckAlert.label` set, the
  machine holding the release clearance opens a GitHub issue under that label (or comments on the
  open one) once for each phase that runs past its time budget, naming the phase, who holds it and
  where, and how the owner can take it over once that session has stopped. Nothing is taken over
  by itself, and a hotfix is never held. Off unless set.
- **A repository can refuse releases from an old plugin.** With `plugin.minVersion` set, claiming or
  adopting the release clearance from a running plugin older than it stops with an error that says
  to update the plugin and reload it, before anything is written. A plugin from before this setting existed ignores it.

### Changed

- **The DevStride release clearance reads any held claim, records its plugin, and rides out a
  short outage.** A clearance claimed by another tool now reads as held (who, where, which phase),
  never as unreadable; a claim now records the plugin version that took it, so the older-holder
  notice works; and a read or claim write that could not reach DevStride is tried again after 5,
  15 and 45 seconds instead of failing the release step.

### Cost

<!-- scripts/measure-cost.sh --table --since 31e37f5748 @ 5d74497755, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@31e37f5748 | tokens@31e37f5748 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,923 | 7,975 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,894 | 7,965 | 23,894 | 7,965 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/update/SKILL.md | 3,496 | 1,166 | 3,496 | 1,166 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/machine/SKILL.md | 2,831 | 944 | 2,831 | 944 | +0 | 950 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 281,150 | 93,734 | 281,150 | 93,734 | +0 | |

## [6.0.0] — 2026-12-03

### Added

- **The plugin can be installed and updated from DevStride as well as from GitHub.** Either source is
  trusted: the public GitHub repository, or DevStride's own catalog at
  `https://api.devstride.com/v1/claude-plugin/marketplace.json`. A release from DevStride's catalog is
  checked by the checksum the catalog gives for its zip, as a GitHub release is checked by its tag,
  and `/devstride:update` and the session-start check read the newest release from whichever source
  this machine registered.
- **Each machine can move to DevStride by itself.** When DevStride switches the move on, the
  session-start check moves this machine's registration of the `devstride` catalog to DevStride's
  address, where the repository already lets the plugin update itself: it writes one declaration
  into the checkout's untracked `.claude/settings.local.json` and lets Claude Code fetch the catalog
  again. It never removes a catalog, never uninstalls, never edits a committed file, and never
  touches a session that is already running. While DevStride's switch is off nothing changes, and the
  check makes no extra call to Claude Code.
- **Where a machine cannot move by itself, the person is told once, with what to run**: a user or
  managed install, a pinned repository, a Claude Code too old to install from a zip, a settings file
  that is not safe to write, or another repository on the machine still on an older version of the
  plugin. `/devstride:update` moves a user install on the person's own say-so.
- **Each status report says where the plugin comes from** (`github`, `devstride` or `other`), and
  doctor reports it too.
- **`boardPlacement.homeSweep`: unplaced work can go to its home board by itself.** With it set to
  `true`, once per build-loop run every item of a work type that a placement rule puts on one
  long-lived board, and that sits on no board at all, is moved to that board. An item already on a
  board is never moved, and an item you cannot edit is skipped. It is off by default.

### Changed

- **The Active Agents board works without commands of your own.** While a session builds under a
  plan, the build loop now holds a claim on that plan through the session's own DevStride
  connection, and DevStride puts the **agent active** tag on it; the tag comes off when the last
  session working under it stops, or its claim lapses. `/devstride:setup agents` now also records
  the board and tag with your organization (an admin's permission), and doctor reports when they
  are missing or differ. A member whose role cannot take agent claims still has the plan placed on
  the board, but not tagged, and the loop says so once. `activeAgents.commands` is no longer used:
  it is ignored with a warning, and setup removes it.
- **A finished plan that came from no board goes to its work type's home board.** When nothing under
  a plan is left to build and it came onto the Active Agents board from no board, it now goes to the
  one board your placement rules give its work type, instead of onto no board at all.

- **Two hooks stay quiet when their file is missing.** The session-start check and the session gate
  no longer show an error if their own file has gone from the plugin folder; the gate still refuses
  a prompt when its file is there.

### Cost

<!-- scripts/measure-cost.sh --table --since 085129c3dd @ 1119a60c6d, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@085129c3dd | tokens@085129c3dd | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,923 | 7,975 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,894 | 7,965 | -21 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/update/SKILL.md | 2,799 | 933 | 3,496 | 1,166 | +233 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/machine/SKILL.md | 2,831 | 944 | 2,831 | 944 | +0 | 950 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 280,517 | 93,522 | 281,150 | 93,734 | +212 | |

## [5.8.0] — 2026-12-03

### Added

- **A merge guard catches the commands that move shared branches by mistake.** In a repository with
  a `.claude/ds-config.json`, the plugin now reads every shell command before Claude Code runs it
  and refuses the ones that break the release rules the skills follow: a push straight to the base
  or production branch, a force-push or deletion of a protected branch, a merge by hand while on
  the base or production branch, merging a pull request into production that is not a release or
  a hotfix, merging an epic or plan onto the release train without the settled review proof the
  release will ask for, merging a migration or deploy change onto the train from an ordinary
  branch, merging a migration whose content nobody approved, marking a pull request ready over a
  failed check, and writing branch rulesets or protection. Each refusal says why and what to do
  instead; an allowed command prints nothing. At session start it also says which kind of branch
  the session is on and where that branch lands, and whether a release is open. Each command is
  judged by the settings of the repository it actually runs in, including one reached with `cd` or
  `git -C`, and a repository with no settings file is left alone. The rules for the base and
  production branches always apply, on the usual defaults (`develop` and `master`) when those
  branches are not named; every other rule applies only once the repository sets what it needs. It
  uses the plugin's own review proof and migration checks, so a review proof counts only when a
  repository admin posted it, as at release time. It fails open: one 25-second deadline, and any
  error lets the command run and is logged. `mergeGuard.enabled: false` (or `mergeGuard: null`)
  switches it off for a repository, `DEVSTRIDE_MERGE_GUARD=0` for a machine,
  `mergeGuard.trainAdvisoryChecks` names checks that are only advice on the release train, and
  `mergeGuard.command` lets a repository add refusals and banner lines of its own (it runs only
  after the plugin's rules allow, for at most 10 seconds, and only for the repository the session
  started in: another repository a command reaches is judged by the plugin's rules alone, and none
  of its own commands run). Under Codex, which
  runs only a repository's own hooks, a repository wires the guard itself. The reference is
  `skills/setup/references/merge-guard.md`.

### Cost

<!-- scripts/measure-cost.sh --table --since b60038b6dc @ 7b22ed9a88, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@b60038b6dc | tokens@b60038b6dc | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,989 | 7,997 | 23,989 | 7,997 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,958 | 7,986 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,923 | 7,975 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/machine/SKILL.md | 2,831 | 944 | 2,831 | 944 | +0 | 950 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 280,517 | 93,522 | 280,517 | 93,522 | +0 | |

## [5.7.0] — 2026-12-03

### Fixed

- **The default Codex reviewer starts on a machine whose Codex has no DevStride connection.** The
  default review command switches Codex's DevStride server off with `-c
  mcp_servers.devstride.enabled=false`, and Codex refuses to start on that setting when its config
  file does not define the server (`invalid transport`), so the first review failed to launch.
  Before every launch, each such setting is now tested against the same Codex, with a command that
  only reads its configuration and with its output discarded, and dropped only when Codex refuses
  it; the review engine check that setup and doctor run names each setting the launch would drop.

### Cost

<!-- scripts/measure-cost.sh --table --since ccd84701d1 @ 1710b22a24, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@ccd84701d1 | tokens@ccd84701d1 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,983 | 7,995 | 23,989 | 7,997 | +2 | 7,999 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,958 | 7,986 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,923 | 7,975 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/machine/SKILL.md | 2,831 | 944 | 2,831 | 944 | +0 | 950 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 280,511 | 93,520 | 280,517 | 93,522 | +2 | |

## [5.6.1] — 2026-12-02

### Fixed

- **On Windows, no console window flashes on screen while sessions are open.** The background
  process that reports a session's status started with no console at all, so Windows gave each
  program it ran (git, about once a minute per session and again on most tool calls) a new,
  visible window that opened and closed at once. Background processes now start with a hidden
  console of their own, which everything they start shares, so nothing they run opens a window.

### Cost

<!-- scripts/measure-cost.sh --table --since dc68966e56 @ 82e54b4c94, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@dc68966e56 | tokens@dc68966e56 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,983 | 7,995 | 23,983 | 7,995 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,958 | 7,986 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,923 | 7,975 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,501 | 1,167 | 3,501 | 1,167 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/machine/SKILL.md | 2,831 | 944 | 2,831 | 944 | +0 | 950 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 280,511 | 93,520 | 280,511 | 93,520 | +0 | |

## [5.6.0] — 2026-12-01

### Added

- **A workflow can run with nobody at the terminal.** `unattended.py run --workflow build --item
  <item>` starts one headless Claude Code session for the item and opens its workflow there. What
  the session may do without asking, and its turn, spend and time limits, come from the workflow's
  new `unattended` block; anything else is refused at once, and the step that met it is handed back
  to a person with the reason instead of waiting at a prompt nobody can see. The launcher prints one
  line a job can read, ending with the command that reopens the session, and refuses to start a run
  that would not show on the Fleet or in the run's history. `unattended.py probe` checks each
  headless control on this machine's Claude Code.
- **A workflow definition may carry an `unattended` block**: the tools a session with nobody at the
  terminal may use without asking, and its limits. The step runner ignores it. The Build workflow is
  now version 3 and has one.
- **The step runner can hand a step back to a person** (`hand-back`): something outside the session
  records that the issued step now waits on a person, exactly as a step that asked a question, and
  `resume` issues it again.
- **A session with nobody at it is tagged Unattended on the Agent Fleet**, and a later report from
  the same session clears the tag when a person takes it over.
- **Verification receipts and review ledgers are stored and deleted by a script** (`git_store.py
  write` and `delete`), not the Write tool or the shell: Claude Code asks before any write inside
  `.git`, which a session with nobody at the terminal cannot answer. In a linked checkout the
  session may also read the repository's shared git folder, where they live.

### Changed

- **The workflow step agents, and a library step's fetch, give a script its input in a file, never
  a here-document**,
  and read, search and change files with Claude Code's own tools rather than shell commands, so a
  step stays inside the allowed list of a session with nobody at the terminal.

### Cost

<!-- scripts/measure-cost.sh --table --since 453da17ab2 @ 61f7510b82, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@453da17ab2 | tokens@453da17ab2 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,983 | 7,995 | 23,983 | 7,995 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,958 | 7,986 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,923 | 7,975 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,390 | 1,130 | 3,501 | 1,167 | +37 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/machine/SKILL.md | 2,831 | 944 | 2,831 | 944 | +0 | 950 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 280,400 | 93,483 | 280,511 | 93,520 | +37 | |

## [5.5.0] — 2026-11-30

### Fixed

- **A password given to curl's user option is no longer kept in a run's saved conversation.** When
  an agent runs `curl --user alice:<password> …` (or `-u`, `--user=`, or the proxy's `-U` and
  `--proxy-user`), the conversation DevStride keeps for the run now shows `alice:[withheld]`; the
  name and the rest of the command stay as written. The same command in a step's evidence is
  dropped as any other credential is, and a workflow definition holding one is refused. Before, the
  whole argument was kept, so anyone who could read the run's conversation could read the password.
  Other commands' `-u` (`git push -u`, `sort -u`, `docker run -u 1000:1000`) and a variable given to
  curl (`alice:$TOKEN`) are left as they are.

### Cost

<!-- scripts/measure-cost.sh --table --since 5e3abb3a65 @ ec18c58231, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@5e3abb3a65 | tokens@5e3abb3a65 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,983 | 7,995 | 23,983 | 7,995 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,958 | 7,986 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,923 | 7,975 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,390 | 1,130 | 3,390 | 1,130 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/machine/SKILL.md | 2,831 | 944 | 2,831 | 944 | +0 | 950 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 280,400 | 93,483 | 280,400 | 93,483 | +0 | |

## [5.4.0] — 2026-11-30

### Changed

- **A step that answers the same again throws away nothing after it.** When a workflow step whose
  answer is tied to the code (the risk check, the local checks, the review) is recorded again with
  the same verdict, on code its earlier answer still holds for, the steps after it keep their
  results. Going back to an earlier step now runs again only that step and the ones whose own proof
  no longer holds. Before, any repeat answer and any rewind ran every later step again, even when
  nothing they had checked had changed. A step with no proof tied to the code, which includes every
  release step, still runs again as before.
- **A rebase that changes nothing is not new review work.** When the reviewed change was rebased
  but its patch is the same, a follow-up review cycle finds nothing to read. Generated files, and
  files that arrived through a merge of the base, no longer count as new files or lines, so they no
  longer force a full re-review; a follow-up that touches only generated files is still read, as a
  short delta, and a rebase that changed one is read in full. The size limit counts written lines
  only. If git cannot compare the two patches, the review starts again in full rather than calling
  them the same. Before, any rebase sent the review back to the start.
- **A release cannot publish entries still waiting under Unreleased.** The release's own version
  check now fails when CHANGELOG entries still sit under `## [Unreleased]`, even when the version is
  already above the published one, and says the release must prepare its version to move them
  under it. Before, a release whose version had already been raised passed with those entries left
  under no version heading. Checks run with `--allow-unreleased` are unchanged.
- **The plugin version can be left to the release.** The version rule takes `--allow-unreleased`
  (through `scripts/check-source.sh` too): a change that alters shipped files passes at the version
  it has while its CHANGELOG entries wait under `## [Unreleased]`, and fails if it wrote none, so a
  source that batches many changes per release prepares the version once, at the release, which is
  checked without the flag.
- **The full test suite runs once per release, in CI, not first on the build machine as well.**
  When an epic's release pull request goes to the release train, the agent no longer runs the
  whole test suite locally before it: the train's own pull request into the base branch runs it in
  CI over the combined tree of everything in the release, and that is the suite's one run. Before,
  the agent ran it locally at every epic release (often half an hour, holding the machine's test
  databases), and CI then ran it again on the train's pull request. A suite no pull request on the
  way to the base branch runs in CI still runs once locally.
- **A fix for a failed CI run can be pushed without another review cycle.** When CI fails for a
  real reason after a pull request is marked ready, a repair that only makes the failing check
  pass, and touches no sign-in, permission, migration, irreversible-state, deployed-contract,
  mandatory-lens or release-excluded file, is pushed straight away, and the review's report names
  it. Before, every such repair went back through a full review cycle first. A repair that changes
  behaviour beyond the failure, or touches one of those areas, is still reviewed, and so is every
  fix on a release pull request into the production branch.
- **A failed health check the owner accepts no longer holds the next release.** When a release's
  after-deploy health check fails and the owner keeps the release without a rollback, replying
  `accept: <reason>`, the release now records their words and reason on its pull request and posts
  its after-deploy status as success, naming the acceptance, so the next release merges on its
  standing yes (under the clearance scopes that gate the next release on that status). Before,
  the status stayed failed, and the next release needed a written override
  and an explicit yes. A failure nobody has accepted, and a check that did not run, still hold the
  next release, and rolling back stays the owner's decision.
- **A failed side step after a healthy deploy no longer holds the next release.** A post-deploy
  check that also does work production's health does not depend on can now report that work's
  failure on its own line under a passing verdict; the release retries or files it, names it in a
  success status and lists it in the recap as left to do. Before, the only way to report it was a
  failed health check, which held the next release until someone repaired it.
- **A release whose code is exactly what was already reviewed can go to production with no second
  review.** With `release.productionReview` set, a production pull request whose files match the
  reviewed tree now runs no review at all unless the repository also names a
  `release.productionReview.highRiskEngine`; only then does that engine make its one pass over the
  high-risk files. Before, the release instructions always called for that pass. A release whose
  files differ from the reviewed tree (a fix or a hotfix catch-up on the release branch) still gets
  a review of just the difference.

### Cost

<!-- scripts/measure-cost.sh --table --since 992eed32a9 @ 992eed32a9, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@992eed32a9 | tokens@992eed32a9 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,983 | 7,995 | 23,983 | 7,995 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,958 | 7,986 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,923 | 7,975 | 23,923 | 7,975 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,557 | 3,853 | 11,557 | 3,853 | +0 | 3,853 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,390 | 1,130 | 3,390 | 1,130 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/machine/SKILL.md | 2,831 | 944 | 2,831 | 944 | +0 | 950 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,203 | 735 | 2,203 | 735 | +0 | 735 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 280,400 | 93,483 | 280,400 | 93,483 | +0 | |

## [5.3.0] — 2026-11-29

### Added

- **A computer can stay connected to DevStride with no session open.** Type
  `/devstride:machine supervisor install` once on an enrolled Mac or Linux computer: a small
  background program starts with the computer and keeps it connected, so Agents → Machines and the
  Fleet show Connected, Checking in or Offline beside it, and the word changes within seconds when
  the computer sleeps, loses its network or is switched off. It holds a live connection only where
  the organization has switched machine commands on (on the Machines page); elsewhere it checks in
  once a minute. It picks up installed plugin updates by itself (never a copy loaded with
  `--plugin-dir`, unless it was installed from one), and it keeps going through a long outage or a
  refused key, asking again every half hour. `/devstride:machine supervisor status` says
  how it is doing, `supervisor remove` takes it away, and doctor reports it. It sends no session
  content and keeps no ticket or key in its status file or log. Not available on Windows yet.
- **A stop or rename asked for on the Fleet reaches a connected computer in about a second.** On a
  computer running the background program, in an organization with machine commands on, DevStride
  now sends the stop or the new name straight to the computer. The computer acts only on a command
  signed for it alone, not yet expired, newer than the last one it acted on and of a kind it knows,
  acts on each at most once, and tells DevStride what it did; the Fleet and the Agent log show it.
  The session's own stop check still hears a stop when the computer is not connected.
- **A computer is enrolled once and shows as one machine, under the right person and
  organization.** Type `/devstride:machine enroll`: the plugin shows a link and a six-character
  check code at once, you approve it in your browser within 10 minutes, and the next thing the
  session shows is that the machine is now enrolled, in which organization, under which name and
  for whom. From then on every session on that computer reports as that one machine, and you can
  remove it any time on Agents → Machines or with `/devstride:machine unenroll`. A machine removed
  on Agents → Machines stops reporting at once, and its sessions say it is not enrolled within 15
  minutes (at the next report after that, where a repository reports less often): DevStride's front
  door refuses an unknown key and its own passing failures alike, so a short outage never makes a
  computer enroll again.
  `/devstride:machine status` says where the computer is enrolled and whether an enrollment is
  still waiting; `status --check` also asks DevStride whether it still knows the machine. The
  agent never calls a tool or sees a secret for any of this: the plugin's own hook starts it the
  moment the line is typed, so no permission mode can stop a step. In a session nobody is at
  (`claude -p`), nothing starts and the session says so.
- **A computer enrolled in several organizations reports each session to the one the session works
  in.** A key names its organization. A computer enrolled in one organization, by a person who
  belongs to no other, reports every session there. Otherwise the first DevStride skill asks once
  for the session's own organization, and once a session has said who it is signed in as, a
  session signed in as another person than the machine's owner is not reported under the owner's
  name.
- **Every report names the computer it came from** (an id the computer makes for itself once, and
  its machine record when it is enrolled), so DevStride refuses a machine key sent from another
  computer and the plugin then sets that credential aside.

### Changed

- **A machine that is not enrolled is told how to fix it at every session start**: "this machine
  is not enrolled. Type /devstride:machine enroll to add it." Doctor's and setup's checks say the
  same.

### Removed

- **The plugin no longer has the model register a reporting key at the first DevStride skill.** An
  older plugin's reporting key keeps working: it is taken over as this machine's enrollment in its
  organization the first time the new plugin runs, and replaced at the next enroll or unenroll.

### Cost

<!-- scripts/measure-cost.sh --table --since 964c117430 @ a772bb3420, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@964c117430 | tokens@964c117430 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,958 | 7,986 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,887 | 7,963 | 23,887 | 7,963 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,390 | 1,130 | 3,390 | 1,130 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/machine/SKILL.md (added) | — | — | 2,831 | 944 | +944 | 950 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,095 | 699 | 2,095 | 699 | +0 | 700 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 277,417 | 92,487 | 280,248 | 93,431 | +944 | |

## [5.2.0] — 2026-11-29

### Changed

- **Recording a review lesson no longer re-runs checks that already passed.** When the review
  writes to the lessons file after the local checks have passed, the step runner now keeps the risk
  check, the local checks and the review, so nothing runs again for that one commit. Before, that
  commit made every earlier result stale and the whole gate ran a second time. It applies only when
  the commit touches the lessons file (`lessonsDoc`, or `.claude/ds-lessons.md`) and nothing else;
  any other file in it still sends the story back through the checks, and a repository whose config
  cannot be read keeps the old rule.

### Cost

<!-- scripts/measure-cost.sh --table --since ea4c1d263a @ 978e70ad4d, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@ea4c1d263a | tokens@ea4c1d263a | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,958 | 7,986 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,851 | 7,951 | 23,887 | 7,963 | +12 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,390 | 1,130 | 3,390 | 1,130 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,743 | 915 | 2,743 | 915 | +0 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,095 | 699 | 2,095 | 699 | +0 | 700 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 277,381 | 92,475 | 277,417 | 92,487 | +12 | |

## [5.1.0] — 2026-11-28

### Added

- **A finished run tells people what it changed for them.** The completion step of a story now
  writes a one-line headline naming the outcome and a few sentences on what happens now and what
  used to happen, and the step runner sends both with the run's last event, so DevStride can open
  the run on that summary. A workflow whose steps write no such summary sends none.
- **DevStride can keep the agent's conversation for each run.** When the organization keeps agent
  conversations, the step runner sends what was said during a run in Claude Code's main
  conversation: what the person or the workflow asked, the model's replies, and each tool it called
  with that tool's input. A tool's output is never kept, nor the model's thinking or a helper
  agent's conversation. Credentials and e-mail addresses are removed, and home folders shortened,
  on this machine before anything is saved or sent. It goes in the background after the run's
  history, waits on this machine while DevStride cannot be reached, and never slows or stops a
  step. Nothing is read or sent when the organization has turned this off, when run history is
  switched off, or for an agent other than Claude Code.

### Changed

- **The shared runs of the step runner cover everything it decides.** The scenario set the runner
  is checked against now holds a run for each thing the runner decides by itself (skipped and off
  steps, conditions, verdicts that ask, redo or stop, refused proofs, out-of-date proofs, merge
  rules, gates and checkpoints, stops and resumes, takeovers, rewinds, config-decided steps and
  confirmations), plus one run end to end for each built-in workflow. DevStride replays every one
  and expects the same decision at every step, so a change to how the runner decides shows up
  before it ships. No runner behaviour changed.

### Fixed

- **A run's kept conversation holds only that run's part of the session.** A run's conversation
  now ends where the session's record stood when the run ended, even when it ended offline or
  with history switched off, and when one session works on several items in turn, what is said
  after one run's command and before another's is never sent as the other's. Before, asking the
  runner about a finished run after the session had moved on sent that later work as the
  finished run's conversation.

### Cost

<!-- scripts/measure-cost.sh --table --since e43782a2df @ 01b8c83985, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@e43782a2df | tokens@e43782a2df | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,958 | 7,986 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,851 | 7,951 | 23,851 | 7,951 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,390 | 1,130 | 3,390 | 1,130 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,743 | 915 | +15 | 915 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,095 | 699 | 2,095 | 699 | +0 | 700 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 277,338 | 92,460 | 277,381 | 92,475 | +15 | |

## [5.0.1] — 2026-11-27

### Fixed

- **A workflow run can no longer sit still because a background helper was driving it.** What a
  helper agent started in the background, and any question it asked, reported to that helper and
  not to the conversation driving the run, so the run waited at a step with nothing to say so. The skills that
  drive a run (release, plan, run-workflow, branch-hotfix and rebalance) are now refused inside a
  helper agent, and a step agent is refused in the background, so each runs where its answer and
  any question it asks can be heard.
- **A turn that ends while one of the session's runs has a step nothing is running is held once.**
  The session is asked to carry the run on there; it may end the turn again only for a pause the
  person asked for or their answer to a question already shown, never because it told them of some
  other wait. A run stopped for the person's answer is held once too, so its question is shown. The
  hold is never a yes, and it stays silent while a helper agent, workflow or script of the session
  still runs. A run that belongs to another checkout is named with that checkout, and is never
  carried on from the wrong one, nor is a run whose checkout has since been removed; a session that
  has moved into a subfolder of its own checkout still counts as that checkout.

### Cost

<!-- scripts/measure-cost.sh --table --since 7589a2b16a @ 7589a2b16a, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@7589a2b16a | tokens@7589a2b16a | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,958 | 7,986 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,851 | 7,951 | 23,851 | 7,951 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,949 | 3,983 | 11,949 | 3,983 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,469 | 2,823 | 8,469 | 2,823 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,316 | 2,772 | 8,316 | 2,772 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,882 | 1,628 | 4,882 | 1,628 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,390 | 1,130 | 3,390 | 1,130 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,095 | 699 | 2,095 | 699 | +0 | 700 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 277,338 | 92,460 | 277,338 | 92,460 | +0 | |

## [5.0.0] — 2026-11-27

### Added

- **DevStride keeps an add-only history of every run, sent by the step runner itself.** Every
  change in a run is one numbered event: a step handed out, answered, decided with no model turn or
  waiting; the run stopped, resumed, sent back, taken over by another session, finished, each with
  who or what did it, on which machine and when. The runner keeps the events in an owner-only file
  beside the run's state and, once each command's state is written, sends what DevStride does not
  hold yet with the machine's own DevStride key, in one bounded try of a few seconds. A run shows in
  DevStride as it goes, even when the model forgets to report, and anyone who can open the run's
  item reads the history beside the run's picture and can export it. `schemas/run-events.schema.json`
  is the events' shape, and `skills/run-workflow/scripts/run-scenarios.json` three worked runs.
- **Doctor lists the runs whose history has not reached DevStride yet**, from the runner's `status`
  with `"all": true` and `"unsent": true`, as information, never a failure.

### Changed

- **A history send that fails never stops or slows a run.** The events wait in the file beside the
  run's state, the runner tries again no sooner than a minute later, and a later command sends them
  in order, also for a run that has ended. The person is told once per run, in one line. A history
  DevStride holds as much of as it keeps for one run, or a waiting file that outgrew its size, is
  sent no more, said once. `"workflows": null` or `DEVSTRIDE_WORKFLOWS=0` still keeps and sends
  nothing, including what was already waiting when it was switched off. A run's history belongs to
  the organization its workflow was fetched from (else the one the machine's key signs in to) and
  is never sent to another. A path under a home folder is kept and sent from `~` on.

### Removed

- **The agent no longer forwards step reports.** An answer carries no `reports`, and the runner's
  `reported` and `unsent` commands are gone with the report helper's `payload` and `outcome`
  commands, its per-run state and the step-report arguments it built: the runner sends the history
  itself, so nothing is left to forward or replay by hand.
- **`workflows.provider` and `workflows.commands` are retired.** Who sent the reports and a
  repository's own report command no longer mean anything; doctor names either key as retired.
  `workflows` is now only the switch: absent or an object is on, `null` is off.

### Cost

<!-- scripts/measure-cost.sh --table --since 2a96ed2b7d @ ba9067d2ab, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@2a96ed2b7d | tokens@2a96ed2b7d | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,958 | 7,986 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,972 | 7,991 | 23,851 | 7,951 | -40 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,950 | 3,984 | 11,949 | 3,983 | -1 | 4,000 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,482 | 2,828 | 8,469 | 2,823 | -5 | 2,828 |
| skills/plan/SKILL.md | 8,329 | 2,777 | 8,316 | 2,772 | -5 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,906 | 1,636 | 4,882 | 1,628 | -8 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,354 | 1,118 | 3,390 | 1,130 | +12 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,095 | 699 | 2,095 | 699 | +0 | 700 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 277,474 | 92,507 | 277,338 | 92,460 | -47 | |

## [4.16.0] — 2026-11-27

### Added

- **A repository's own clearance commands can name how to ask who this session is.** A provider
  the repository supplies may now set an optional `identity` command beside its other clearance
  commands. When it names none, the plugin's built-in identity answers, by the same rule, so a
  release step that needs to recognise its own pull request always gets an answer, at once and
  without the network. Its answer is for the program that asked and is never shown.

### Fixed

- **A release no longer sits stuck behind a helper nobody can see.** A release step run by a
  background helper could stop at a permission prompt that nobody saw, and the release waited an
  hour while the session driving it showed nothing wrong. The driving session now checks on each
  background helper every fifteen minutes: when the run has not moved, the step is not waiting on
  purpose and the helper has done nothing since the last check, it stops the helper and runs the
  step itself, where the person can see it. A helper still working through a long step is left
  alone, and so is a step that takes a while (a test suite, a review, a deploy) and says so once it
  is under way; a command held at a prompt never gets under way, so its step is still caught. A
  helper that pauses while its own long command runs is waited for, never mistaken for one that
  has finished or one that is stuck, and after the session compacts its conversation it waits for
  a helper still running instead of starting a second one beside it.
- **A helper that cannot run a command hands the step back instead of improvising.** When a
  command a step needs is missing, fails to start or would wait for someone's approval, the step
  helper now returns at once with what it had finished and that one line, so the step runs where
  the person can see it and nothing it finished is lost. It never reads environment variables,
  credentials or tokens to work around the missing command.
- **The release queue finds the release's own pull request from the run.** At the final gate, the
  queue now takes the pull request this run opened from the run's own record before looking for
  it by its holder marker, so it no longer needs to work out the session's identity there. The
  tower claim takes it from the record too, and still claims only while that pull request is open
  and carries this session's mark, so a release another session opened is never taken over
  silently.

### Cost

<!-- scripts/measure-cost.sh --table --since ebc9dfadab @ 28fde33e75, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@ebc9dfadab | tokens@ebc9dfadab | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,972 | 7,991 | 23,972 | 7,991 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,958 | 7,986 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,950 | 3,984 | 11,950 | 3,984 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,482 | 2,828 | 8,482 | 2,828 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,329 | 2,777 | 8,329 | 2,777 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,906 | 1,636 | 4,906 | 1,636 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,354 | 1,118 | 3,354 | 1,118 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,095 | 699 | 2,095 | 699 | +0 | 700 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 277,474 | 92,507 | 277,474 | 92,507 | +0 | |

## [4.15.1] — 2026-11-27

### Fixed

- **A session a person allowed to continue goes on with the next request.** After a person
  allowed a stopped session to continue on Agents → Fleet, its next prompt was let through, but
  the last thing the session had been told was that it was stopped, so it declined the request and
  asked for the stop to be lifted. The first prompt after a stop is over now carries one line
  saying the stop is over, when the machine heard it, and that tools and workflow steps run again,
  and the session carries the request out. The line is given once and holds no name or reason; a
  prompt sent while a stop is still in force is refused as before.

### Cost

<!-- scripts/measure-cost.sh --table --since acc96cb61c @ acc96cb61c, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@acc96cb61c | tokens@acc96cb61c | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,972 | 7,991 | 23,972 | 7,991 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,958 | 7,986 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,950 | 3,984 | 11,950 | 3,984 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,482 | 2,828 | 8,482 | 2,828 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,329 | 2,777 | 8,329 | 2,777 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,906 | 1,636 | 4,906 | 1,636 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,354 | 1,118 | 3,354 | 1,118 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,095 | 699 | 2,095 | 699 | +0 | 700 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 277,474 | 92,507 | 277,474 | 92,507 | +0 | |

## [4.15.0] — 2026-11-26

### Added

- **A session stopped on the Agent Fleet stops on its machine.** When a person stops one session,
  or every session of the organization, on Agents → Fleet, the session hears of it within 15
  seconds while it works (60 while it waits on its person) and from then on runs no tool, a helper
  agent's included, takes no prompt and is handed no workflow step. Each refusal says who stopped
  it, when on that machine's clock and why: "Stopped from DevStride by <name> at <time>: <the
  reason, or no reason given>. This session runs no more tools or workflow steps until a person
  allows it to continue on Agents → Fleet." A command the session had already started runs to its
  end. Once a person allows it to continue there, the session works again within 15 seconds
  (a stopped session is asked about every 15 seconds, waiting or not), and a workflow run carries
  on from the step it stopped at (`resume`).
- **A stopped session with nobody at it is ended.** A session started with `-p` or `--print`, by
  an SDK, or with `DEVSTRIDE_UNATTENDED=1` has no person to read a refusal, so once DevStride
  knows the machine heard the stop, the session's process is asked to end (SIGTERM; on Windows
  `taskkill /T /F`) and its row ends with the reason `stopped`. The request only ever goes to the
  process the session started as (a process id since reused is never signalled), and a session
  with a person at it is never ended this way. Started again once a person allows it to continue,
  it asks DevStride as it starts, waiting up to 3 seconds, so its first prompt goes through; a
  slower answer still arrives in time for the next start.
- **How it works, and what it does not do.** The session's keeper now wakes every 5 seconds (its
  own check still runs every 10) and asks DevStride for a stop through the built-in reporter's
  new `stop-sync` mode (the tool `sync_session_stop`, 10 seconds at most a call), with either
  reporter, on any machine whose DevStride connection carries a key, and on a machine signed in
  through the browser, with its session reporter credential. What it hears is kept in an
  owner-only file, `${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/stop/<session>.json`, which the
  new `hooks/stop-gate.py` (first on every tool call and every prompt; no network) and the step
  runner (`stopped-by-director`, exit 2, the run left as it was; `status` still answers) read.
  Only a definite answer changes that file: while DevStride cannot be reached, nothing is stopped
  and nothing that was stopped is let go. A file that is there but cannot be read counts as a
  stop, and one removed by hand comes back at the next check while the stop is open. A machine
  with neither a key on its DevStride connection nor a session reporter credential, or with
  presence switched off, cannot hear a stop.
  The contract is in `skills/setup/references/session-presence.md`.

### Cost

<!-- scripts/measure-cost.sh --table --since 2f8a749b33 @ 941f1eb09b, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@2f8a749b33 | tokens@2f8a749b33 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,972 | 7,991 | 23,972 | 7,991 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,958 | 7,986 | 23,958 | 7,986 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,950 | 3,984 | 11,950 | 3,984 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,482 | 2,828 | 8,482 | 2,828 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,329 | 2,777 | 8,329 | 2,777 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,906 | 1,636 | 4,906 | 1,636 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 4,413 | 1,471 | 4,413 | 1,471 | +0 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,354 | 1,118 | 3,354 | 1,118 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,266 | 1,089 | 3,266 | 1,089 | +0 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,095 | 699 | 2,095 | 699 | +0 | 700 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,652 | 551 | 1,652 | 551 | +0 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 277,474 | 92,507 | 277,474 | 92,507 | +0 | |

## [4.14.0] — 2026-11-26

### Added

- **Several agents can build one plan at the same time, up to a limit your organization stores in
  DevStride.** Start the build command on a plan in a second terminal and a second checkout, and
  that agent takes the next story nobody is building whose prerequisites have already landed,
  instead of stopping. How many agents may build one plan at once is the Parallel building setting
  on DevStride's Agents page (3 unless changed; 1 gives one agent at a time). An agent that would
  be one too many says so plainly: it names the agents already building and since when, says which
  setting to raise and where, and starts nothing. When nothing is free it says how many stories
  other agents hold and how many wait on them, and stops rather than waiting. Each agent holds a
  plan slot while it builds, kept through a stop so it can resume and given back when it finishes.
  Without DevStride claims there is no limit, and the agent says so once. Where a repository's
  checkouts share one local environment (no instance per checkout), only one agent per machine
  builds a plan, so two never run their tests against the same database. Lowering the limit
  while agents build holds back new agents until the number building falls under it, even when a
  low slot frees first.
- **A session signed in through the browser now shows on the Fleet.** Such a connection carries no
  API key, so the built-in reporter had nothing to send with. Now the first prompt that runs a
  DevStride skill asks the model to set up a session reporter for the machine through the
  signed-in connection (the new `register_session_reporter` tool): a narrow key DevStride accepts
  only for that member's own session reports. The machine keeps the secret
  (`skills/build-item/scripts/reporter_credential.py`, an owner-only file in the plugin's
  configuration folder, which on macOS and Linux it keeps closed to other users); the model and
  DevStride see only its fingerprint. The person is told in one line what was set up and that it
  is revoked under Profile Settings, API Keys. A full key
  always takes its place, and the release clearance provider never reads it.
- **`presence-report.py identity`** prints which member the machine's reporting key belongs to,
  and doctor fails a machine that reports its sessions under someone else's key.

### Changed

- **Exactly one agent releases a finished epic.** When two agents land the last two stories of an
  epic within the same minute, or a later run finds the epic waiting for its release, only one of
  them cuts the epic's release; the others say who is releasing it and carry on with their own work.
  With the auto-release setting on "ask", only that one agent asks.
- **A story that loses a landing race is merged again instead of stopping.** When another agent's
  story lands on the epic branch first and this story's push is refused, the merge step now takes
  the moved branch into the story and runs the local checks again before landing, where it used to
  stop. Two agents creating the same new epic branch end up on one branch.
- **Two sessions on one machine keep their own place.** The build loop's handoff notes keep one
  in-progress line per session, so a session resumes only its own story.
- **Two agents on one machine no longer trip over a shared branch.** The steps that build a story
  never switch a checkout onto a branch other agents share (an epic branch, the release train, the
  base branch): a story lands, returns afterwards and starts from the copy on the server. A second
  agent working in another checkout of the same repository on the same machine now carries on,
  and retries a lost landing race, where git used to stop it with "already checked out". Only an
  epic's release works on the epic branch itself, in the checkout of the one session releasing it;
  if another checkout holds that branch, the release stops and names it.
- **A resumed story whose branch was deleted from the server is pushed back.** Picking a story up
  again always asks the server for its exact branch and pushes it when it is missing, where the
  first pull used to fail; a branch archived under a longer name no longer counts as it.
- **A story the loop picks is claimed before anything else.** When the loop selects the next story
  it claims it before looking for an unfinished run of it, so it never takes over a run another
  session on the same machine is still driving; a story another agent holds is passed over for the
  next one.
- **Every session start on a machine with no key says, to the person, that the session is not on
  the Fleet yet.** It replaces the line shown once per machine to the model; the old marker file is
  removed when found.
- **A Mac keeps one name on the Fleet on every network.** The machine name now comes from the Mac's
  own local name (`scutil --get LocalHostName`, asked once, with a 2-second limit) before the
  hostname, which follows the network a Mac joins. `DEVSTRIDE_MACHINE_NAME` still wins; Linux and
  Windows are unchanged.
- **Doctor warns, rather than fails, about a machine with no key**, since its next skill run sets up
  a session reporter; `/devstride:setup connect` and `/devstride:doctor` never set one up
  themselves, and setup still gives a full key to a machine that reports through one.

### Fixed

- **The session that sets up a session reporter shows on the Fleet straight away.** Its start and
  first prompt came before the machine had any key, so it used to stay off the Fleet until the
  person typed another prompt, and a one-prompt run never showed. Its next tool call now opens its
  Fleet row.
- **A revoked or replaced session reporter no longer leaves the machine off the Fleet silently.**
  When DevStride stops accepting the machine's session reporter (revoked under Profile Settings, or
  replaced by another registration), the plugin sets it aside at its next report, so the
  session-start line returns and the next DevStride skill sets up a new one. A refusal that sets the
  credential aside makes running sessions wait 2 minutes, as an unreachable server or a refusal of
  one request (an error that names its reason) does, so they show again within about two minutes of
  that; only a refusal over HTTP, or a server without the report tool, still means 30 minutes.

### Cost

<!-- scripts/measure-cost.sh --table --since 89775389e7 @ 27bf3827d1, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@89775389e7 | tokens@89775389e7 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/review/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,992 | 7,998 | 23,972 | 7,991 | -7 | 8,000 |
| skills/doctor/SKILL.md | 23,847 | 7,949 | 23,958 | 7,986 | +37 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,950 | 3,984 | 11,950 | 3,984 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,482 | 2,828 | 8,482 | 2,828 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,329 | 2,777 | 8,329 | 2,777 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,906 | 1,636 | 4,906 | 1,636 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 3,707 | 1,236 | 4,413 | 1,471 | +235 | 1,471 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,354 | 1,118 | 3,354 | 1,118 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,240 | 1,080 | 3,266 | 1,089 | +9 | 1,090 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,095 | 699 | 2,095 | 699 | +0 | 700 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,471 | 491 | 1,652 | 551 | +60 | 551 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 276,470 | 92,173 | 277,474 | 92,507 | +334 | |

## [4.13.0] — 2026-11-25

### Changed

- **A run that stops to ask a person something stays open.** When a step asks a question or waits
  for a yes or no, the run reports its waiting step and is no longer reported as ended, so it stays
  on the tracker's list of running work, reading as waiting for that person, and carries on as the
  same run once the answer is given. A run held, replaced or declined still ends as interrupted.
- **A rebalance dry run ends as "ended early".** A run that stops before its last step by design
  (a dry-run verdict) is reported with the new outcome `ended-early`, so the tracker shows it as
  ended by design rather than as an interrupted run with steps never reported.
- **The tracker names a person only when the run asked one.** A waiting step that asked a question,
  a confirmation or an approval is reported as waiting for a person; a step waiting on something
  else, such as a queue or a deploy, is reported with what it waits for instead.

### Cost

<!-- scripts/measure-cost.sh --table --since b63b125f54 @ 4ddffc1f73, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@b63b125f54 | tokens@b63b125f54 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,847 | 7,949 | 23,847 | 7,949 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 11,950 | 3,984 | 11,950 | 3,984 | +0 | 4,000 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,482 | 2,828 | 8,482 | 2,828 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,329 | 2,777 | 8,329 | 2,777 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,906 | 1,636 | 4,906 | 1,636 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 3,707 | 1,236 | 3,707 | 1,236 | +0 | 1,236 |
| skills/pre-ship/SKILL.md | 3,599 | 1,200 | 3,599 | 1,200 | +0 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,596 | 1,199 | 3,596 | 1,199 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,354 | 1,118 | 3,354 | 1,118 | +0 | 1,200 |
| skills/release-steps/SKILL.md | 3,288 | 1,096 | 3,288 | 1,096 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,240 | 1,080 | 3,240 | 1,080 | +0 | 1,081 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 2,095 | 699 | 2,095 | 699 | +0 | 700 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,589 | 530 | 1,589 | 530 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,471 | 491 | 1,471 | 491 | +0 | 500 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 276,470 | 92,173 | 276,470 | 92,173 | +0 | |

## [4.12.0] — 2026-11-24

### Changed

- **`/devstride:release` now runs the Release workflow one step at a time.** A release walks the
  definition its clearance scope picks (`workflows/release.json`, `release-cut-to-deploy.json` or
  `release-merge-and-deploy.json`, or a partial entry for `docs only`, `release-notes only` or
  `post-deploy only`) through the step runner, so each step can be watched, stopped and resumed on
  its own, and a restart or a cleared conversation picks the release up where it was. Every pull
  request marker, claim, clearance record and owed item a step writes is the same as before, so a
  release followed by hand and one on the runner can adopt each other. The six release definitions
  are recorded as runnable from this version. Approval gates and checkpoints are still not switched
  on.
- **A release or a plan on the step runner spends less of the session's own model.** The routine
  steps, most of a run, now run several in a row in the new `workflow-steps` agent, a small fresh
  context on a smaller model, and the conversation that drives the run keeps only their verdicts. The steps
  that weigh evidence or write for a person (reviews, a merge that may need its conflicts
  resolved, the owner's go-ahead, the recap, documentation and the post-deploy check) stay in the
  conversation on the session's own model, as do the steps that talk with the person. Each `run`
  answer says where its step runs (`agent`: `routine` or `conversation`), from a new `judgement`
  flag in the step-contract catalog. Which steps run, their order, their proofs, the go-ahead and
  every record a release leaves are unchanged, and a tool with no agents runs every step in the
  conversation as before.
- **Steps the repository has nothing configured for take no model turn.** When the config lacks
  the hook or block a release step would read (no classifier, no pre-merge check, no claims, no
  knowledge-base sync, no staging-deploy check, release notes not asked for, auto start off), the
  step runner records that step itself with exactly the verdict its skill gives in that case, and
  the answer lists it under `decided`. The rules are a new `configSkip` field in the step-contract
  catalog; a configured hook, a release that already merged, a person's answer to the step, or a
  config that cannot be read still hands the step out, and the pre-ship checks always run.
- **The late steps of a release run in a fresh context of their own.** After the deploy, the
  sync, documentation, close-out, release notes and recap run in the new
  `workflow-judgement` agent on the session's own model (`agent: judgement`, from a new
  `ownContext` flag), instead of in the long conversation that drove the release; the routine
  steps between them still run on the smaller model. The post-deploy health check stays in the
  conversation: it may stop and wait there for the person's reply, and the conversation is what
  knows whether the release was classified light. The merge confirmation, which may have to
  review a late comment, stays there too. The driver now
  reads only `step-agents.md` before its first runner command.

### Fixed

- **A waiver given when a check fails again at the merge reaches that check.** The merge-time
  rerun of the release's pre-ship checks now carries the person's answer, as the other pre-ship
  steps do, so `skip <name>` is honoured instead of the check running again.
- **The close-out still sees what the health check owes after a restart.** The runner's `status`
  can now carry each step's recorded evidence (`evidence` `true`), and the release reads earlier
  answers there; the post-deploy step keeps its `CLOSE-OUT OWED` line as the first evidence line,
  so a long health report cut short when recorded never loses it.
- **A new session can take over two overlapping releases an ended one left.** `status` with `all`
  and `others` lists the unfinished runs other sessions left in this checkout (never another
  checkout's, which is a live session's work), and `resume` by run id with `beside` `true` adopts
  the second beside the first.
- **A replay of unsent step reports never says an approval gate or checkpoint was done**: DevStride
  writes those itself.
- **The release steps carry the fixes made to the old release page since the split**: an adopted
  tower wins over the release's shape, a merged release's range reads the merge's two parents, a
  queue notice is never a stop, the merge confirms the tower is held, and under `merge-and-deploy`
  the newest stamp is the one checked.
- **A definition switched on without changing is re-recorded as runnable** by
  `workflow-registry.py record`, and its check fails until it is.
- **A release's yes approves its production deploy too**, as it always did: the deploy approval
  step reads the release's go-ahead from the run instead of stopping to ask again after the merge.
- **A release whose head moves checks the release holds again** on the work it newly carries
  before its review restarts, and a release adopted late at the tower passes the fix-exclusion
  check on its branch before it is accepted.
- **Under the `merge-and-deploy` scope the finished release's documentation, close-out and notes
  run before the next release starts**, as the release-branch rules say.
- **The release checks stamp is kept whole**: it is also the stamp step's first evidence line,
  where the final verify reads it, and the retry after a `CHANGED` recognises it from the step's
  recorded result.
- **Every pointer to a release step names the step.** The release's references, and the other
  skills that cite them, name each step by its id in the Release definitions (`go-ahead`,
  `confirm-deploy`, `tower-hand-back` and the rest), no longer by a section number of the release
  page those definitions replaced. A step that reads earlier answers from the runner's `status`
  names the run that issued it, since two release runs may be open at once.
- **A hotfix that lands while a release waits for the owner's yes, or between the yes and the
  merge, sends the release back through its review in the same run.** The go-ahead and the
  production merge answer `HOTFIX LANDED`, and under `merge-and-deploy` the final stamp check's
  `CHANGED` or `BEHIND` does the same: the run goes back to the hotfix catch-up, which brings
  production into the release branch, and the review, the checks and the go-ahead run again, so the
  owner is asked again on the new head. Before, the run only stopped, and a session had to start
  a new release run to adopt its own pull request. Found in the scratch-repository rehearsal. A
  release with no release branch (no `release.releaseBranchPattern`) has nothing to catch up, so
  its go-ahead never answers `HOTFIX LANDED` and never sends it round that loop.
- **A release with no pre-ship checks configured is recorded as it was before**: the release's
  pre-ship step accepts the pre-ship skill's own `NOTHING TO RUN`, as the train and checks steps
  already did, instead of refusing it as no verdict.
- **Under `merge-and-deploy` a release that took a hotfix in reaches its merge.** After the catch-up
  merges production into the release branch and the review and pre-ship checks run again, the
  release's checks stamp now names the new head even when no pre-ship hold was declared; before,
  the stamp still named the tree from before the hotfix, so the check just before the merge always
  read it as changed. That new stamp is taken against the production commit the hotfix catch-up
  brought in, not the one the first checks started from, which the stamp tool would refuse.
- **A release whose pull request moved after the yes goes back through its review in the same
  run.** When the merge confirmations find the head is no longer the reviewed one, they answer
  `HEAD MOVED` and the run returns to the review, the checks and a fresh go-ahead. Before, the run
  stopped there and every resume stopped again on the same stale head.
- **The owner can waive a failing pre-ship check on the runner.** Their "skip <name>" reaches the
  pre-ship step as its answer, and the step records the waiver as before. Before, the resumed step
  ran the same failing check again.
- **A release with no pre-ship checks configured is marked ready on the identical-tree path.** The
  discharge step accepts `NOTHING TO RUN`, so the pull request no longer stays a draft forever.
- **The checks before the tower reuse a train check that already passed on the same tree**, as the
  release's own pre-ship step does, instead of running it again.
- **An empty release train runs no train checks**: with no snapshot head the train's pre-ship
  step answers `NOT APPLICABLE` instead of running every train check on whatever is checked out.
- **A failed health check in a `post-deploy only` run under the default scope stops for the
  owner's rollback decision** (`NOT POSTED`), instead of ending the run as complete.
- **After a restart, `/devstride:release` resumes only release runs**, never a build, plan or
  hotfix run the same session left open.
- **The final go-ahead under `merge-and-deploy` never answers `HOTFIX LANDED`**, which its step
  cannot take; the stamp check right after it catches a hotfix. And a hotfix the production merge
  finds steps the tower aside first, so the rebuild never holds it.
- **A fix pushed after a failed pre-ship check goes back through the review.** Resumed with
  `answer: moved <head>`, the pre-ship step answers `HEAD MOVED` and the run reviews and checks the
  new head. Before, every retry tested the old head again.
- **A hotfix landing while a release's checks run no longer strands it as a draft.** The
  discharge step answers `PRODUCTION MOVED`, and the catch-up right after it brings production in
  and sends the run back through the review. Before, every retry stopped on the same stale stamp.
- **A moved head at the merge under `merge-and-deploy` steps the tower aside** before the run goes
  back to its review, so the rebuild never holds production clearance.
- **A release stopped by a failed health check checks production again when resumed with an
  answer.** The health status step answers `RECHECK`, the health check runs again and its new
  result is posted, in a full release and in `post-deploy only` alike. Before, every resume read
  the recorded failure again without looking at production.
- **The owner can accept an unrun health check in a `post-deploy only` run** under the default
  scope; only a failure, or a declined unrun check, stops there, and any other reply is asked
  again.
- **A release with nothing to release hands the tower back** before the run ends.
- **A session holding two releases settles each one's owed work on that release**, by naming its
  pull request, never the newest release's.
- **The owner's waiver also reaches the pre-ship checks before the tower** under
  `merge-and-deploy`, and a fix pushed after a failed check before the tower goes back to
  the checks on the new head.

### Cost

<!-- scripts/measure-cost.sh --table --since dfd9e65b6a @ cef5cbf5a4, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@dfd9e65b6a | tokens@dfd9e65b6a | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,986 | 7,996 | 23,994 | 7,998 | +2 | 7,999 |
| skills/doctor/SKILL.md | 23,847 | 7,949 | 23,847 | 7,949 | +0 | 8,000 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/release/SKILL.md | 18,793 | 6,265 | 11,950 | 3,984 | -2281 | 4,000 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,482 | 2,828 | 8,482 | 2,828 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,385 | 2,795 | 8,329 | 2,777 | -18 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,906 | 1,636 | 4,906 | 1,636 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 3,707 | 1,236 | 3,707 | 1,236 | +0 | 1,236 |
| skills/pre-ship/SKILL.md | 3,589 | 1,197 | 3,599 | 1,200 | +3 | 1,200 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,591 | 1,197 | 3,596 | 1,199 | +2 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,547 | 1,183 | 3,354 | 1,118 | -65 | 1,200 |
| skills/release-steps/SKILL.md | 3,071 | 1,024 | 3,288 | 1,096 | +72 | 1,200 |
| skills/merge-story/SKILL.md | 3,240 | 1,080 | 3,240 | 1,080 | +0 | 1,081 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 2,095 | 699 | +41 | 700 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,562 | 521 | 1,589 | 530 | +9 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,471 | 491 | 1,471 | 491 | +0 | 500 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 283,174 | 94,408 | 276,470 | 92,173 | -2235 | |

## [4.11.0] — 2026-11-24

### Fixed

- **Renaming a session on the Agent Fleet now works for every session the plugin reports.** When
  someone renames a session on the Fleet, a session reported by the plugin's built-in reporter (one
  in a repository with no reporter of its own, or outside any repository) now takes the new name as
  its own title at the person's next prompt, exactly as `/rename` would, and the Fleet shows it once
  the session carries it. Before, the request stayed waiting and the row kept its old name. The
  reporter keeps the request on the machine only until the session has the name (an owner-only
  file beside the title hook's records, holding just the name and when it was asked for), tells
  DevStride it was taken, and drops it then or when the session ends. A name asked for this way is
  a person's: it replaces any title once, and after that a later `/rename` or a repository's
  `session.titleCommand` works as before.

### Cost

<!-- scripts/measure-cost.sh --table --since 52fb1f4b61 @ 31dddc6ed5, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@52fb1f4b61 | tokens@52fb1f4b61 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,986 | 7,996 | 23,986 | 7,996 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,847 | 7,949 | 23,847 | 7,949 | +0 | 8,000 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,300 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,482 | 2,828 | 8,482 | 2,828 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,385 | 2,795 | 8,385 | 2,795 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,906 | 1,636 | 4,906 | 1,636 | +0 | 1,636 |
| skills/branch-feature/SKILL.md | 3,707 | 1,236 | 3,707 | 1,236 | +0 | 1,236 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,589 | 1,197 | 3,589 | 1,197 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,547 | 1,183 | 3,547 | 1,183 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,240 | 1,080 | 3,240 | 1,080 | +0 | 1,081 |
| skills/release-steps/SKILL.md | 3,071 | 1,024 | 3,071 | 1,024 | +0 | 1,200 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,562 | 521 | 1,562 | 521 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,471 | 491 | 1,471 | 491 | +0 | 500 |
| skills/classify-release/SKILL.md | 1,423 | 475 | 1,423 | 475 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,573 | 2,191 | 6,573 | 2,191 | +0 | 2,200 |
| **total (bodies)** | 283,174 | 94,408 | 283,174 | 94,408 | +0 | |

## [4.10.0] — 2026-11-23

### Added

- **A workflow step can run only when something is true, carry on past its own failure, or be done
  by a person (dormant until DevStride offers it).** An organization's workflow may now give a step a
  condition, from a short fixed list: the review path taken, a tag or work type on the item, whether
  the change touches certain files, whether there is a repository, or what an earlier step answered,
  each optionally negated. A step whose condition is false is skipped and the reason is shown; when
  the agent cannot know a fact (no repository, no item), the step runs and says so, never skipped on
  a guess. A step that is not one of the four checks the catalog now marks `neverOptional`
  (`risk-check@1`, `local-checks@1`, `review@1` and `merge@1`) may carry on after a failure: the
  failure is recorded and shown, never counted as a pass, and the run goes on. A step may also be
  handed to a person (the new `checkpoint@1`): DevStride asks them, an agent can never mark it
  done, and either the run is parked for the person or, if the step does not block, goes on while it
  stays open. A step handed to a person is not switched on yet: `start` refuses a workflow that
  holds one (`skill-dormant`) unless it says `rehearsal`, wherever the workflow came from. When a
  run finishes, the agent lists any failures it went past, checkpoints still
  open and steps skipped by their condition. `start` checks every condition with the same grammar
  DevStride uses (`schemas/when-condition-fixtures.json` is the one shared list of accepted and
  refused conditions), file matching uses the plugin's one branch matcher, and a step whose proof
  another step needs is never skipped, carried past or done by hand. Switching a step off follows
  the rule it always has, and a condition written on a step that always runs is kept and never
  read, as before. The step catalog also gains a `features` map whose release version tells
  DevStride which plugin a definition needs. No built-in workflow uses any of it.
- **A workflow can stop for a person's approval (dormant until DevStride offers it).** An
  organization's workflow may now hold a gate: a step of kind `gate` with the new `approval@1`
  contract, run by the reserved built-in reference `gate`, and optionally naming who may answer it
  (`answerers`). At a gate the agent writes a short summary and asks DevStride
  (`request_workflow_gate`); the run is then parked, without polling. When the person has answered
  in DevStride and asks the agent to continue, it reads the answer once (`get_workflow_gate`): a
  yes moves the run on, a request for changes sends the agent back to make them (earlier checks
  run again where the change made them stale) and then asks again, a rejection stops the run, and a
  gate DevStride withdrew because the run ended there ends the run too. An answer that does not
  name this gate, or names none, leaves the run parked. An agent can never answer a
  gate, and a gate that cannot be asked stops the run rather than going on unapproved. Changes asked
  on the fifth attempt stop for a person. A cleared conversation picks a parked run up with `resume`
  and the item, taking the story claim again first. A run with no item cannot hold a gate. The
  schema, `check-workflows.py` and the runner all enforce the gate's shape; doctor lists the two
  tools. **Gates are not switched on yet**: the step catalog lists `gate` and `checkpoint` under
  `dormantSkills`, so `start` refuses a workflow that holds one (`skill-dormant`) unless it says
  `rehearsal`, whether the workflow was handed over in the request, as a file or by DevStride (an
  organization's workflow with one falls back to the built-in workflow, with a notice). No built-in
  workflow has a gate, and DevStride does not yet publish a workflow with one, so nothing changes
  until both are switched on.
- **A finished build can tell the tracker whether its work landed or shipped (dormant until the
  tracker accepts it).** A step contract's verdict may now record the run's outcome
  (`recordsOutcome`), and `complete@1` does: `COMPLETE: LANDED` records `landed`, `DONE` records
  `shipped`. A run that finishes reports the outcome its latest recording step named, but only to a
  tracker whose workflow answer lists that outcome (`runOutcomes`); every other tracker still hears
  `completed`, so nothing changes until DevStride says it understands the new values. A run that is
  held, declined, stops or fails is reported exactly as before.
- **Every step of a release can be run, watched and re-run one at a time (shipped, not switched on
  yet).** The release is written as a list of named steps, from claiming the release train to
  starting the next release, and each one answers with a fixed first line that says what happened.
  The new step skill `release-steps` answers each of them, one reference per step read only when
  that step runs, and `resume-rules.md` says once what every step is told about an adopted or
  merged release. The step catalog says more about each release step: its verdict line and what
  each answer means, what it hands on, and which earlier steps it needs (`train-snapshot@1`,
  `train-pre-ship@1`, `train-level@1`, `release-delta@1`, `classify-release@1`, `release-pr@1`,
  `release-tip@1`, `classify-at-checks@1`, `pre-ship-at-checks@1`, `pre-merge-at-checks@1`,
  `release-review@1`, `classify-at-pre-ship@1`, `pre-ship-release@1`, `release-docs-plan@1`,
  `hotfix-catch-up@1`, `pre-merge-check@1`, `pre-merge-recheck@1`, `owner-go-ahead@1`,
  `rerun-at-merge@1`, `merge-confirmations@1`, `production-merge@1`, `post-deploy-check@1`,
  `post-deploy-result@1` and `release-notes@1` changed; `owner-go-ahead-recheck@1` and
  `post-deploy-check-owed@1` are new). The second go-ahead under the `merge-and-deploy` scope is
  its own contract that needs the first, and under the `cut-to-deploy` and `merge-and-deploy`
  scopes the health check never stops the run, so the next step always posts its outcome
  (`workflows/release-cut-to-deploy.json`, `workflows/release-merge-and-deploy.json` and
  `workflows/release-post-deploy.json` changed). **`/devstride:release` still follows its own page,
  exactly as before**: the step runner refuses a definition that runs `release-steps`
  (`skill-dormant`, listed under `dormantSkills` in the step catalog) unless its `start` says
  `rehearsal`, and the rewritten release page waits under `scripts/staged/`.
  `scripts/tests/workflow-release.sh` replays the release through the real runner, as rehearsals,
  and proves sentence by sentence that the waiting page and the step references hold every rule of
  the page in use.
- **The step runner can take a yes or no, list a session's runs, show a step that is waiting, and
  go back to an earlier step.** A step's verdict may now be one a person confirms (the
  new `confirm` class): the run stops and asks, a yes records the verdict as accepted without
  running the step again and hands the person's words to later steps, and a no ends the run as
  declined. A run with no item is kept under its own run id, and a session still holds one open
  such run of a workflow, exactly as before: a second `start` is refused, or handed the open run,
  or replaces it. What is new is that runs of different workflows with no item may be open side by
  side, that a `start` saying `beside` begins a second run of the same workflow on purpose (the
  Release loop's next release, not switched on), that `status` with `all` lists a session's
  unfinished runs, and that a run an earlier version kept under the old name is carried on in one
  file. The new `wait` command lets a step that waits inside itself (a queue,
  a deploy) be reported as waiting, with what it waits for, until it answers. A step can send the
  run back to an earlier step (the new `rewind` class), and a contract may say that one of its
  requirements must be met after another step (`requiresAfter`). A step that asks to run again on
  its own now counts against its contract's raised limit where the catalog sets one. A hotfix
  started with no item behaves as it did; no built-in workflow that runs today uses the yes-or-no
  stop, `wait`, going back or `beside`.
- **The runner's rules where these abilities meet are written down and tested.** A step that waits
  inside itself is `waiting`; a run that waits for a person's answer in DevStride is `parked`, and
  `status` names the gate it is parked at. Going back re-decides a condition, tries again a failure
  the run had carried on past, asks a gate again, and leaves a checkpoint the run never waited for
  alone. One table says which re-issues of a step count towards stopping the run. A declined run is
  told to the tracker as interrupted, never as landed or shipped.
  `skills/run-workflow/references/workflow-runner.md` holds each rule, and two new suites prove
  them: `scripts/tests/workflow-combined.sh`, and `scripts/tests/workflow-dormant.sh`, which
  replays recorded 4.8.1 answers (Build runs, a hotfix with no item, and definitions 4.8.1 refused)
  and fails on any difference while DevStride offers none of the newer abilities.
- **Whether a rollup's children are all finished, and a guarded start for rollup workflows.**
  `rollup.py` answers whether an item rolls up (from the tracker's rollup chain) and whether every
  child of a rollup is finished (WAITING, READY, HELD, MANUAL or ASK). When selection finds nothing
  left to build but some work has landed, the loop asks it and reports the answer ("rollup ready:
  <item>", or the children still open) beside the usual "N landed, awaiting their release"; it is
  only reported, and the epic release runs exactly as before. It reads the tracker's answers as
  they come, and when the tracker says some children are hidden from the account it answers
  WAITING, never READY. A connection without the rollup tools changes nothing. The step runner starts a children-complete workflow only when its readiness
  answer is READY and its trigger is the workflow's own, and claims a rollup run with the ordinary
  story claim on the rollup item. A workflow that starts this way must end by shipping or by
  handing up to its parent; any other must have no ending.

### Changed

- **The four release check steps say a little more, for callers that read it.** `classify-release`,
  `pre-ship`, `pre-merge-check` and `post-deploy` end their answer with one small `state` block
  after the same first line, and the first three answer `NOT APPLICABLE` for a release that is
  told to them as already merged (`post-deploy` keeps its usual answers); a caller that reads only
  the first line sees no change. `pre-ship release run` sends the tower's heartbeat first when the
  session holds the tower. Under the `cut-to-deploy` scope an open release pull request is adopted
  at the start only when the tower is clear; a stale one is adopted at the claim, on the owner's
  yes.
- **One mark for everything new in a release.** A step contract that is new is written
  `"since": "unreleased"` like a new configuration key, the version registry refuses a new contract
  without it, and preparing a release names the version in the catalog and the registry together.
  A version is also refused while a release step has no reference.

### Fixed

- **A session no longer loses its live status keeper on a busy machine.** The background process
  that keeps a session's status current gave up at once when its lock was taken, so a check that
  only looked at that lock for a moment could make a new keeper quit, and the session then went
  unreported until its next hook event. A new keeper now tries for up to two seconds before
  deciding another one is already running. A real second keeper still leaves, just a little later.
- **A workflow version that shipped unused can be recorded again once the plugin can run it.**
  A version every release so far shipped unused, because no plugin could run it yet, may be
  recorded again at the same number in `workflows/registry.json`; from the first row a plugin can
  run, that version is closed and its step names are permanent. Before, the registry refused that
  re-record as soon as the plugin could run the definition, which is the one case it exists for.
  Naming a release in the registry also no longer guesses a row's note from an unrelated
  CHANGELOG entry: it takes the entry that names the workflow or contract, and otherwise writes a
  plain "Revised in <version>."

### Cost

<!-- scripts/measure-cost.sh --table --since 468d7d0eb0 @ 432240001c, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@468d7d0eb0 | tokens@468d7d0eb0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 24,000 | 8,000 | 23,992 | 7,998 | -2 | 8,000 |
| skills/review/SKILL.md | 23,986 | 7,996 | 23,986 | 7,996 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,847 | 7,949 | 23,847 | 7,949 | +0 | 8,000 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,300 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,482 | 2,828 | 8,482 | 2,828 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,385 | 2,795 | 8,385 | 2,795 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,799 | 1,600 | 4,906 | 1,636 | +36 | 1,636 |
| skills/branch-feature/SKILL.md | 3,707 | 1,236 | 3,707 | 1,236 | +0 | 1,236 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,589 | 1,197 | +1 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,484 | 1,162 | 3,547 | 1,183 | +21 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,240 | 1,080 | 3,240 | 1,080 | +0 | 1,081 |
| skills/release-steps/SKILL.md (added) | — | — | 3,071 | 1,024 | +1024 | 1,200 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,562 | 521 | +9 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,471 | 491 | 1,471 | 491 | +0 | 500 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,423 | 475 | +9 | 500 |
| alwaysOn.context (skill listing) | 6,474 | 2,158 | 6,573 | 2,191 | +33 | 2,200 |
| **total (bodies)** | 279,887 | 93,310 | 283,174 | 94,408 | +1098 | |

## [4.9.0] — 2026-11-23

### Fixed

- **The plugin runs on Windows.** On a Windows machine (Claude Code with Git for Windows and
  Python from python.org) the plugin's hooks and scripts used to stop at their first Unix-only
  call: the connection check printed nothing or "mode too open", the live-status report never
  started, and the update and release scripts failed outright. Now every hook starts Python 3
  through one small launcher that finds it on Windows too (`py -3`, `python` or `python3`, never
  the Microsoft Store placeholder), reads and writes UTF-8 whatever the system's code page, and
  gives the session's own shell commands a working `python3`. File locks, ownership checks,
  process starts and stops, shell commands and time zones go through one shared helper that does
  the Windows equivalent, and a check with no Windows counterpart (a file's Unix mode bits)
  passes instead of refusing. On macOS and Linux nothing changes.
- **On Windows, a program in the project being worked on is never run in place of a real one.**
  Looking up `claude` or `bash` on Windows never tries the current directory, so a file of that
  name inside a checkout never receives a sign-in token or a prompt. The launcher keeps the
  Python a virtual environment was made from, not the environment's own copy, because the kept
  path serves every project afterwards. The version check drops the carriage return Windows adds
  to the newest version it reads, so a current install is not reported as invalid.
- **The status line works on Windows.** The status-line launcher a repository keeps in
  `.claude/statusline.sh` now reads Windows paths and finds Python 3 there; its version marker
  moves to v3, so each repository's copy is replaced at its next session start.
- **Shell scripts keep LF line endings on every checkout.** A `.gitattributes` file stops Git for
  Windows from converting them to CRLF, which bash cannot run.

### Added

- **A Windows check for maintainers.** `scripts/windows-check.sh`, run in Git for Windows' bash,
  runs every hook command on a sample event, the connection check against a stand-in server,
  every shipped script and the Windows half of the shared helper, with a Microsoft Store
  placeholder first on the path as `python3`. `scripts/tests/fixtures/fake-windows.py` runs a
  script on macOS or Linux with the Unix-only calls removed, so most regressions show up before
  a Windows machine is involved.

### Cost

<!-- scripts/measure-cost.sh --table --since 536a4f4b9c @ 69be807794, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@536a4f4b9c | tokens@536a4f4b9c | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 24,000 | 8,000 | 24,000 | 8,000 | +0 | 8,000 |
| skills/review/SKILL.md | 23,986 | 7,996 | 23,986 | 7,996 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,847 | 7,949 | 23,847 | 7,949 | +0 | 8,000 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,482 | 2,828 | 8,482 | 2,828 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,385 | 2,795 | 8,385 | 2,795 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,799 | 1,600 | 4,799 | 1,600 | +0 | 1,600 |
| skills/branch-feature/SKILL.md | 3,707 | 1,236 | 3,707 | 1,236 | +0 | 1,236 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,484 | 1,162 | 3,484 | 1,162 | +0 | 1,162 |
| skills/merge-story/SKILL.md | 3,240 | 1,080 | 3,240 | 1,080 | +0 | 1,081 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,471 | 491 | 1,471 | 491 | +0 | 500 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,474 | 2,158 | 6,474 | 2,158 | +0 | 2,200 |
| **total (bodies)** | 279,887 | 93,310 | 279,887 | 93,310 | +0 | |

## [4.8.1] — 2026-11-22

### Added

- **Every version of every built-in workflow and step contract is on record, for good.**
  `workflows/HISTORY.md` lists, newest first, each version of the Build, Hotfix, Plan, Rebalance
  and Release workflows and each revision of every step contract: the plugin release that first
  shipped it, its date, which steps it added, removed or moved to another contract, and one line
  on what changed, back to 4.1.0. It is generated from `workflows/registry.json`, which only ever
  grows: a new version is appended as a row and named when its release is prepared, and the
  plugin's checks refuse a row edited or deleted after it shipped, a workflow changed without a
  new version number, a version that goes backwards or skips, a note that is not fit to publish
  and a page that is out of date. The registry replaces the test fixture that only remembered
  the current version. Nothing the plugin does at run time reads either file.

### Cost

<!-- scripts/measure-cost.sh --table --since b64bbed8a7 @ 54f35cd114, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@b64bbed8a7 | tokens@b64bbed8a7 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 24,000 | 8,000 | 24,000 | 8,000 | +0 | 8,000 |
| skills/review/SKILL.md | 23,986 | 7,996 | 23,986 | 7,996 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,847 | 7,949 | 23,847 | 7,949 | +0 | 8,000 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rationalize-gantt/SKILL.md | 12,332 | 4,111 | 12,332 | 4,111 | +0 | 4,200 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 8,482 | 2,828 | 8,482 | 2,828 | +0 | 2,828 |
| skills/plan/SKILL.md | 8,385 | 2,795 | 8,385 | 2,795 | +0 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 6,073 | 2,025 | 6,073 | 2,025 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 5,605 | 1,869 | 5,605 | 1,869 | +0 | 1,869 |
| skills/insert-story/SKILL.md | 4,928 | 1,643 | 4,928 | 1,643 | +0 | 1,643 |
| skills/branch-hotfix/SKILL.md | 4,799 | 1,600 | 4,799 | 1,600 | +0 | 1,600 |
| skills/branch-feature/SKILL.md | 3,707 | 1,236 | 3,707 | 1,236 | +0 | 1,236 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md | 3,591 | 1,197 | 3,591 | 1,197 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/plan-steps/SKILL.md | 3,578 | 1,193 | 3,578 | 1,193 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,484 | 1,162 | 3,484 | 1,162 | +0 | 1,162 |
| skills/merge-story/SKILL.md | 3,240 | 1,080 | 3,240 | 1,080 | +0 | 1,081 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,083 | 695 | 2,083 | 695 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,471 | 491 | 1,471 | 491 | +0 | 500 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,474 | 2,158 | 6,474 | 2,158 | +0 | 2,200 |
| **total (bodies)** | 279,887 | 93,310 | 279,887 | 93,310 | +0 | |

## [4.8.0] — 2026-11-22

### Added

- **An organization's own workflow now runs for its items.** At the start of each run the loop
  asks DevStride once which workflow applies to the item and runs it instead of the built-in one,
  on by default with nothing to set up. Nothing published, no connection or an older server means
  the built-in workflow, silently; a workflow this plugin cannot safely run (incomplete, a failed
  integrity check, a newer plugin needed, or a step list the runner refuses) means the built-in
  workflow with one plain line. The chosen workflow is pinned for the run. A custom step can run a
  skill file kept in the repository, read from the committed version only, never executed, and
  refused when it is a link, a submodule, an unsafe path, over 64 KB or not text. `workflow.py
  repository` prints the repository's name without any credential, and doctor reports whether
  the connected server offers workflows and library skills, as information, never a warning.
  Where a server's tools load on demand, the loop looks the fetch up once and never tries another
  route in its place. The one off switch is the existing `workflows` setting.
- **A workflow step can run a skill from the organization's skill library.** When a step names a
  library skill, the plugin has the agent fetch that exact pinned version through the DevStride
  connection, checks it against the fingerprint the workflow named, keeps a copy on the machine
  and hands it out for that one step only. Later runs use the saved copy, offline too, after
  checking its fingerprint again; a copy that fails is deleted and fetched once more. Text that
  cannot be fetched, is too large, is written for another kind of step or does not match its
  fingerprint fails the step with a plain reason, and no built-in skill ever runs in its place. A
  step that stands in for a required step still has to leave that step's proof. The step report
  names the library skill, its version and fingerprint, and doctor reports the saved copies: how
  many, how large, and any that fail their fingerprint. A workflow with no library step runs
  exactly as before.
- **The release's step list exists as data, not used yet.** Six built-in
  release workflow definitions now ship: one full release per clearance scope (`release`,
  `cut-to-deploy`, `merge-and-deploy`) and three partial entries (post-deploy only, documentation
  only, release notes only). They are generated from one source by
  `scripts/build-release-workflows.py`, which also picks the definition a repository runs from
  `release.clearance.scope`, so the orderings never drift. Nothing runs them yet: the release
  still follows its instructions page, and every rule is unchanged.
- **The release's steps have contracts in the catalog, not used yet.** Fifty-five release step
  contracts join `schemas/step-contracts.json`: each step's verdict line and what each answer
  means, what it hands on, and which earlier steps it needs. The production merge needs the
  review, the pre-ship checks, the owner's go-ahead and the merge confirmations, and it stands in
  for the hotfix merge so the release reuses the hotfix's deploy approval and confirmation steps
  unchanged. The four existing seam steps (classify, pre-ship, pre-merge, post-deploy) serve
  release positions with their own verdict lines. The grouped `release-steps` skill that answers
  the rest did not ship in this version, so the runner still refuses the release definitions.
- **A step's contract may allow more automatic re-runs.** A contract can raise the runner's cap of
  five automatic re-issues for its own step (`maxAutoRedo`, at most twenty), for long steps such
  as a release review that may restart several times.
- **A hotfix is a workflow the step runner can walk.** `workflows/hotfix.json` lists the hotfix as
  thirteen named steps in two phases (cut the branch, then fix and ship), so someone watching sees
  which step a hotfix session is on and what each finished step produced. It reuses the Build risk
  check, local checks and review, and adds a merge into the production branch and the approval and
  confirmation of the production deploy, each answered by the person in the session. Nothing in it
  waits on a release. The new step skill `hotfix-steps` runs every hotfix step and the two deploy
  steps, one reference per step; `hotfix-name.py` turns the hotfix branch-name rule into code with
  fixtures; and ten step contracts join the catalog, with `hotfix-fix@1` standing in for the Build
  step and `hotfix-branch@1` for the branch step. The always-on context budget rises from 2,100 to
  2,200 tokens: the hotfix steps must be startable by the runner through the Skill tool, so one
  short description joins every session's context.
- **`/devstride:plan` runs the Plan workflow.** The command, its arguments and its questions are
  unchanged; it now walks the Plan workflow one step at a time through the step runner (or, with
  no runner, reads the step list and runs each step by name), and each step's instructions live
  once, in that step's reference. The plan body drops from about 8,500 tokens to under 3,000.
- **`/devstride:rebalance` runs the Rebalance workflow.** The command, its arguments, its
  proposal and its "yes, rebalance" sign-off are unchanged; it now walks the Rebalance workflow
  one step at a time through the step runner (or, with no runner, reads the step list and runs
  each step by name), and each step's instructions live once, in that step's reference. One rule
  changes: successor specs are now drafted in the proposal step itself, never by a separate
  batch of drafting agents, because only the plan's drafting step may start those. The rebalance
  body drops from about 6,000 tokens to under 2,700.
- **Planning runs as two named step lists.** The Plan workflow (twelve steps in five phases) and
  the Rebalance workflow (thirteen steps in five phases) ship as built-in definitions the step
  runner walks one step at a time, so the Agents module can show a planning session on a named
  step. Nothing is created before the recorded sign-off and the approved drafts, each rebalance
  write needs the previous write's proof, and dating needs a verified wiring. One new step skill,
  `plan-steps`, carries the planning steps with one reference per step; `comprehend-plan` and
  `rationalize-gantt` now print their verdict line first. The planning steps must be startable by
  the runner through the Skill tool, so one short description joins every session's context.
- **The step-skill rule gains two flags.** A step whose contract says `delegates: true` (only the
  drafting step) may run one Workflow of drafting agents that never write; a step whose contract
  says `interactive: true` may hold a conversation with the person inside the step.

### Changed

- **Running the Plan or Rebalance workflow counts as planning.** The session gate classes
  `/devstride:run-workflow plan` and `/devstride:run-workflow rebalance` as authoring jobs, like
  `/devstride:plan` and `/devstride:rebalance`.
- **`/devstride:branch-hotfix` runs the Hotfix workflow.** Typing the same command cuts the same
  branch, makes the same choice about the local environment and stops at the same questions, and
  then carries on through the fix, its review, the merge into production and the deploy, each on
  the person's word. The page itself is now short: it starts the runner on `workflows/hotfix.json`,
  and with no runner available it walks the same step list by hand, needing nothing from DevStride.
  Every rule it used to carry now lives, word for word, in exactly one `hotfix-steps` reference,
  and a test proves it against the last release's page. A step skill may now run a seam step by
  name, one verb per call, as the hotfix environment step runs `local-environment`.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v4.7.0 @ 1b44730, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v4.7.0 | tokens@devstride--v4.7.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,997 | 7,999 | 24,000 | 8,000 | +1 | 8,000 |
| skills/review/SKILL.md | 23,986 | 7,996 | 23,986 | 7,996 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,994 | 7,998 | 23,847 | 7,949 | -49 | 8,000 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rationalize-gantt/SKILL.md | 11,963 | 3,988 | 12,332 | 4,111 | +123 | 4,200 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/rebalance/SKILL.md | 18,067 | 6,023 | 8,482 | 2,828 | -3195 | 2,828 |
| skills/plan/SKILL.md | 25,542 | 8,514 | 8,385 | 2,795 | -5719 | 2,795 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,622 | 1,874 | 6,073 | 2,025 | +151 | 2,100 |
| skills/insert-defect/SKILL.md | 5,255 | 1,752 | 5,605 | 1,869 | +117 | 1,869 |
| skills/insert-story/SKILL.md | 4,578 | 1,526 | 4,928 | 1,643 | +117 | 1,643 |
| skills/branch-hotfix/SKILL.md | 6,649 | 2,217 | 4,799 | 1,600 | -617 | 1,600 |
| skills/branch-feature/SKILL.md | 3,707 | 1,236 | 3,707 | 1,236 | +0 | 1,236 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/hotfix-steps/SKILL.md (added) | — | — | 3,591 | 1,197 | +1197 | 1,200 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/plan-steps/SKILL.md (added) | — | — | 3,578 | 1,193 | +1193 | 1,200 |
| skills/local-checks/SKILL.md | 3,523 | 1,175 | 3,523 | 1,175 | +0 | 1,200 |
| skills/run-workflow/SKILL.md | 3,112 | 1,038 | 3,484 | 1,162 | +124 | 1,162 |
| skills/merge-story/SKILL.md | 3,240 | 1,080 | 3,240 | 1,080 | +0 | 1,081 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,083 | 695 | +6 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,471 | 491 | 1,471 | 491 | +0 | 500 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,277 | 2,093 | 6,474 | 2,158 | +65 | 2,200 |
| **total (bodies)** | 299,545 | 99,861 | 279,887 | 93,310 | -6551 | |

## [4.7.0] — 2026-11-20

### Changed

- **A small fix on the release train lands after its landing check, not after a whole-suite run.**
  A one-off headed for the release train now runs the same local gate as every other story, at the
  width the delivery profile sets, and then lands. Before, every one-off with a full local review
  ran the repository's gate and then the entire test suite on top of it, which in a large
  repository added over an hour to an 18-file fix and repeated that hour every time the train
  moved. The full suite still runs where it is needed: when the repository's own gate decides a
  change is broad, when `profileOverrides.storyVerify` asks for it, and once in CI on the pull
  request that carries the train to the release source. After the train moves and is merged into
  the story, the local gate runs again at the same width, never wider.
- **The train moving no longer forces a new review when the fix itself is unchanged.** When other
  work lands on the release train and the train is merged into a reviewed one-off, the landing gate
  now compares the fix's own changes before and after (generated files left out, since a merge
  rewrites them) and, when they are the same, accepts the earlier review and says in the landing's
  merge commit that it was carried forward from the reviewed commit. Before, every train move
  meant a new Claude and Codex review of an identical change. Any real change to the fix still
  needs its review, a change that only re-indents code included, since in some languages that
  changes what the code does. The release's own check of the train's pull request accepts a
  carried review by the same rule, so the fix is not reviewed a second time at release. Reviews
  recorded from this release keep the fix's patch fingerprint; older ones are compared from git.
  A `generated.paths` entry written as a pattern (`gen/**`) is honoured as one.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v4.6.1 @ 000f90d, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v4.6.1 | tokens@devstride--v4.6.1 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 25,542 | 8,514 | 25,542 | 8,514 | +0 | 8,514 |
| skills/build-item/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,986 | 7,996 | 23,986 | 7,996 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 18,067 | 6,023 | 18,067 | 6,023 | +0 | 6,023 |
| skills/rationalize-gantt/SKILL.md | 11,963 | 3,988 | 11,963 | 3,988 | +0 | 3,988 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,649 | 2,217 | 6,649 | 2,217 | +0 | 2,217 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,622 | 1,874 | 5,622 | 1,874 | +0 | 1,874 |
| skills/insert-defect/SKILL.md | 5,255 | 1,752 | 5,255 | 1,752 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,578 | 1,526 | 4,578 | 1,526 | +0 | 1,527 |
| skills/branch-feature/SKILL.md | 3,707 | 1,236 | 3,707 | 1,236 | +0 | 1,236 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,593 | 1,198 | 3,523 | 1,175 | -23 | 1,200 |
| skills/merge-story/SKILL.md | 3,242 | 1,081 | 3,240 | 1,080 | -1 | 1,081 |
| skills/run-workflow/SKILL.md | 3,112 | 1,038 | 3,112 | 1,038 | +0 | 1,043 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,471 | 491 | 1,471 | 491 | +0 | 500 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,277 | 2,093 | 6,277 | 2,093 | +0 | 2,100 |
| **total (bodies)** | 299,617 | 99,885 | 299,545 | 99,861 | -24 | |

## [4.6.1] — 2026-11-20

### Fixed

- **Making the drill token no longer signs you out of your own Claude Code.** The setup step that
  makes the long-lived token for the agent health drills (`drill-token.py make`) now runs
  `claude setup-token` in a fresh, empty Claude Code folder of its own, with no inherited Claude
  or Anthropic settings, and removes that folder afterwards. Before, it ran in your everyday
  Claude Code folder, the only drill step that did, and right after making a token you could
  have to sign in again for every normal session. The browser page and the printed token still
  reach only you.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v4.6.0 @ 9bdc3e1, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v4.6.0 | tokens@devstride--v4.6.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 25,542 | 8,514 | 25,542 | 8,514 | +0 | 8,514 |
| skills/build-item/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,986 | 7,996 | 23,986 | 7,996 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 18,067 | 6,023 | 18,067 | 6,023 | +0 | 6,023 |
| skills/rationalize-gantt/SKILL.md | 11,963 | 3,988 | 11,963 | 3,988 | +0 | 3,988 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,649 | 2,217 | 6,649 | 2,217 | +0 | 2,217 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,622 | 1,874 | 5,622 | 1,874 | +0 | 1,874 |
| skills/insert-defect/SKILL.md | 5,255 | 1,752 | 5,255 | 1,752 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,578 | 1,526 | 4,578 | 1,526 | +0 | 1,527 |
| skills/branch-feature/SKILL.md | 3,707 | 1,236 | 3,707 | 1,236 | +0 | 1,236 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,593 | 1,198 | 3,593 | 1,198 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,242 | 1,081 | 3,242 | 1,081 | +0 | 1,081 |
| skills/run-workflow/SKILL.md | 3,112 | 1,038 | 3,112 | 1,038 | +0 | 1,043 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,471 | 491 | 1,471 | 491 | +0 | 500 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,277 | 2,093 | 6,277 | 2,093 | +0 | 2,100 |
| **total (bodies)** | 299,617 | 99,885 | 299,617 | 99,885 | +0 | |

## [4.6.0] — 2026-11-19

### Changed

- **The status line names each segment in words.** Every segment now starts with a short, dim
  label instead of a symbol: `Model: Opus 5 · Effort: high · Repo: acme · Checkout: main · Branch:
  feature` on the first line, and `Plugin`, `Session`, `Stage`, `PR` and `Release` on the second.
  The values keep their colours, an empty segment is still never drawn, and
  `statusLine.hiddenSegments` takes the same names as before. The plain line a repository's
  launcher prints when it finds no plugin reads `Repo: … · Branch: …` to match.

### Added

- **The status line shows when a checkout has uncommitted work.** A yellow `✗` now follows the
  branch name while the checkout has anything not yet committed: an edited file, a staged change
  or a new file git is not tracking yet. A clean checkout shows the branch alone, as before. The
  check never takes git's lock on the checkout, so a commit or rebase running at the same moment
  is never refused because the bar was drawing, and hiding the branch segment hides the mark too.

### Fixed

- **The status line catches up as soon as you run `/reload-plugins`.** After an update and a
  reload, the bar kept showing the old plugin version, drawn by the old copy, with its red
  "reload" prompt, until you next sent a prompt. Now the next redraw (within 30 seconds) shows
  the reloaded copy and its version. If the reload did not take, the next prompt brings the
  warning back, as before. Repositories receive this with the updated launcher, which the
  session-start hook offers on a work branch as it does for every launcher change.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v4.5.0 @ 413ddb8, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v4.5.0 | tokens@devstride--v4.5.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 25,542 | 8,514 | 25,542 | 8,514 | +0 | 8,514 |
| skills/build-item/SKILL.md | 23,997 | 7,999 | 23,997 | 7,999 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,986 | 7,996 | 23,986 | 7,996 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 18,067 | 6,023 | 18,067 | 6,023 | +0 | 6,023 |
| skills/rationalize-gantt/SKILL.md | 11,963 | 3,988 | 11,963 | 3,988 | +0 | 3,988 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,649 | 2,217 | 6,649 | 2,217 | +0 | 2,217 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,622 | 1,874 | 5,622 | 1,874 | +0 | 1,874 |
| skills/insert-defect/SKILL.md | 5,255 | 1,752 | 5,255 | 1,752 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,578 | 1,526 | 4,578 | 1,526 | +0 | 1,527 |
| skills/branch-feature/SKILL.md | 3,707 | 1,236 | 3,707 | 1,236 | +0 | 1,236 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,593 | 1,198 | 3,593 | 1,198 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,242 | 1,081 | 3,242 | 1,081 | +0 | 1,081 |
| skills/run-workflow/SKILL.md | 3,112 | 1,038 | 3,112 | 1,038 | +0 | 1,043 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,471 | 491 | 1,471 | 491 | +0 | 500 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,277 | 2,093 | 6,277 | 2,093 | +0 | 2,100 |
| **total (bodies)** | 299,617 | 99,885 | 299,617 | 99,885 | +0 | |

## [4.5.0] — 2026-11-19

### Added

- **Step reports that could not be sent are no longer lost, and no longer fail in silence.** When
  a run's reports cannot reach the tracker (no such tool in the session, a refusal, an outage),
  the loop now says so once, in one plain line, and carries on. The run keeps its reports on the
  machine for seven days, and once it is over, the next session that builds in the same
  repository sends them, so a run that could not report shows up late on the tracker rather
  than never. Before, the loop said
  nothing and the run simply never appeared.
  - Three new commands of the step runner (`skills/run-workflow/scripts/workflow.py`): `reported`
    (what became of a run's reports), `unsent` (this repository's runs whose reports failed, each
    shaped again in full, read-only) and `judge` (whether the newest tracked run of an item did
    every step its definition requires).
- **An epic's release pull request lists the stories without a complete step record.** Before the
  cut, the loop reads each story's runs from the tracker and lists, under `Step records` in the
  pull request body, every story with no recorded run or with a required step that was never
  reported, failed or never finished. It is a warning for the reviewer, never a block.

### Fixed

- **A step repaired by hand no longer stays recorded as failed.** When a step's answer was refused
  (a missing result key, say) and the step was then reported again with `done`, the tracker kept
  the first, failed report, because it never changes an attempt it holds as finished; the run read
  as incomplete although the step had passed. The repaired step is now reported as a later
  attempt, which the tracker shows as the newest.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v4.4.0 @ e7cf810, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v4.4.0 | tokens@devstride--v4.4.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 25,542 | 8,514 | 25,542 | 8,514 | +0 | 8,514 |
| skills/build-item/SKILL.md | 23,999 | 8,000 | 23,997 | 7,999 | -1 | 8,000 |
| skills/doctor/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,986 | 7,996 | 23,986 | 7,996 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 18,067 | 6,023 | 18,067 | 6,023 | +0 | 6,023 |
| skills/rationalize-gantt/SKILL.md | 11,963 | 3,988 | 11,963 | 3,988 | +0 | 3,988 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,649 | 2,217 | 6,649 | 2,217 | +0 | 2,217 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,622 | 1,874 | 5,622 | 1,874 | +0 | 1,874 |
| skills/insert-defect/SKILL.md | 5,255 | 1,752 | 5,255 | 1,752 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,578 | 1,526 | 4,578 | 1,526 | +0 | 1,527 |
| skills/branch-feature/SKILL.md | 3,707 | 1,236 | 3,707 | 1,236 | +0 | 1,236 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,593 | 1,198 | 3,593 | 1,198 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,242 | 1,081 | 3,242 | 1,081 | +0 | 1,081 |
| skills/run-workflow/SKILL.md | 3,129 | 1,043 | 3,112 | 1,038 | -5 | 1,043 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,471 | 491 | 1,471 | 491 | +0 | 500 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,277 | 2,093 | 6,277 | 2,093 | +0 | 2,100 |
| **total (bodies)** | 299,636 | 99,891 | 299,617 | 99,885 | -6 | |

## [4.4.0] — 2026-11-19

### Added

- **Drill sessions get their own sign-in, set up and checked like everything else.** A repository
  that starts throwaway test sessions on purpose (drills that check its agent tracking, for
  example) runs each in a Claude Code folder of its own, so none appears in the person's Claude
  Code app, and signs each in with a long-lived token the person makes once per machine. Such a
  repository now says where that token lives with the new `drillSessions.tokenFile` setting, and:
  - `/devstride:setup drills` (and the full setup run, when the setting is there) checks the token
    and, when it is missing, refused or readable by others, gives the person one command to run
    in their own terminal. That command makes the token, takes it through a hidden prompt and
    saves it owner-only. It refuses to run through an agent's prompt, so the token never lands in
    a conversation's transcript.
  - `/devstride:doctor` reports the same check as one line: `READY`, `NOT READY` with its fix, or
    `N/A` for a repository without drill sessions.
  - The check proves the token works with one tiny real request in a fresh, empty folder that is
    removed afterwards, and tells a refused token (make a new one) from a service failure (check
    again later). It never prints the token or puts it on a command line, and refuses a token file
    inside a repository, where it could be committed. A mistyped paste never replaces a working
    token. Repositories that do not set the key see no change.

### Cost

Every skill body is the same size or smaller; only references the drill-token check loads grow.

<!-- scripts/measure-cost.sh --table --since devstride--v4.3.0 @ 98affeb, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v4.3.0 | tokens@devstride--v4.3.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 25,542 | 8,514 | 25,542 | 8,514 | +0 | 8,514 |
| skills/build-item/SKILL.md | 23,999 | 8,000 | 23,999 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,995 | 7,999 | 23,994 | 7,998 | -1 | 8,000 |
| skills/review/SKILL.md | 23,986 | 7,996 | 23,986 | 7,996 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 18,067 | 6,023 | 18,067 | 6,023 | +0 | 6,023 |
| skills/rationalize-gantt/SKILL.md | 11,963 | 3,988 | 11,963 | 3,988 | +0 | 3,988 |
| skills/pr/SKILL.md | 11,538 | 3,846 | 11,538 | 3,846 | +0 | 3,846 |
| skills/ultracode-build/SKILL.md | 10,327 | 3,443 | 10,327 | 3,443 | +0 | 3,443 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,730 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,649 | 2,217 | 6,649 | 2,217 | +0 | 2,217 |
| skills/create-story/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,622 | 1,874 | 5,622 | 1,874 | +0 | 1,874 |
| skills/insert-defect/SKILL.md | 5,255 | 1,752 | 5,255 | 1,752 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,578 | 1,526 | 4,578 | 1,526 | +0 | 1,527 |
| skills/branch-feature/SKILL.md | 3,707 | 1,236 | 3,707 | 1,236 | +0 | 1,236 |
| skills/risk-check/SKILL.md | 3,598 | 1,200 | 3,598 | 1,200 | +0 | 1,200 |
| skills/local-checks/SKILL.md | 3,593 | 1,198 | 3,593 | 1,198 | +0 | 1,200 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/merge-story/SKILL.md | 3,242 | 1,081 | 3,242 | 1,081 | +0 | 1,081 |
| skills/run-workflow/SKILL.md | 3,129 | 1,043 | 3,129 | 1,043 | +0 | 1,043 |
| skills/review-story/SKILL.md | 3,020 | 1,007 | 3,020 | 1,007 | +0 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md | 2,700 | 900 | 2,700 | 900 | +0 | 900 |
| skills/capture-findings/SKILL.md | 2,696 | 899 | 2,696 | 899 | +0 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/sync-base/SKILL.md | 1,471 | 491 | 1,471 | 491 | +0 | 500 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 6,277 | 2,093 | 6,277 | 2,093 | +0 | 2,100 |
| **total (bodies)** | 299,635 | 99,892 | 299,636 | 99,891 | -1 | |

## [4.3.0] — 2026-11-18

### Added

- **The Build loop now runs from a step list, and each step is a skill of its own.** `build-item`
  hands every story to the step runner with `workflows/build.json` (now version 2, eleven steps,
  needing this release), and the runner says which step comes next, checks each step's answer and
  proof, and remembers where the run is. A loop stopped by a question, a red check or a cleared
  conversation now resumes at the exact step it stopped on, and a required step (the risk check,
  the local checks, the review) can no longer be skipped by a loop that forgot it, because the
  runner will not hand out the merge without them.
  - Eight new step skills, each with one verdict line from `schemas/step-contracts.json` and one
    result block: `claim-story` (claim the story), `story-lifecycle` (start a story and complete
    it: two steps the Build workflow alone runs, sharing one skill), `risk-check` (the bounded
    risk check and its focused verifiers), `local-checks` (the complete local gate, once, on the
    final tree), `review-story` (the fast local review or the full pull-request review),
    `merge-story` (land onto the working base, never production), `capture-findings` (file
    deferred findings and splice in discovered scope) and `sync-base` (back to the working base,
    tree clean). Each can be run by itself after a fix.
  - Five new references hold the moved procedures in full: `risk-check/references/story-risk-check.md`,
    `review-story/references/review-routes.md`, `merge-story/references/merge-paths.md`,
    `story-lifecycle/references/start.md` and `story-lifecycle/references/complete.md`; and
    `build-item/references/run-stops.md` says what the loop does when a run stops.
  - **A fix made after the risk check is screened too.** A red local check fixed on the branch, a
    review fix, or any other commit that changes the story sends it back through the risk check
    before the merge, for the story's own new change only (never another author's work that
    arrived with the base); a migration or sign-in change added by a fix gets its focused verifier
    like any other. Refreshing the base, by merging it in or rebasing, does not. This is a run-time
    cost as well as a text one: the risk check now runs again after each such commit. A re-screen
    covers the change since the last screen that was accepted, never since a refused, blocked or
    unanswered one; it is a full screen when no screen was accepted yet, or when that screen's
    commit cannot be read in this checkout (after a force-pushed rebase, or in another clone). What
    earlier screens deferred, dismissed or found to differ from the spec reaches the review, the
    findings and the completion report, except what a later screen marked as resolved, which stays
    only in the history.
  - **An interrupted story is picked up where it stopped, also from a new conversation.** The loop
    checks the story's claim, then looks for an unfinished run of the item in this repository
    before starting one, so a cleared conversation no longer starts a duplicate, a run another live
    session is driving is left alone, and the run carries on in the checkout that picks it up. A
    story whose merge landed just before an interruption still gets its completion, findings and
    sync steps, once, whatever the item's status already says. A run picked up in another checkout
    carries on only once that checkout is on the story branch. After a merge stops, the loop first
    checks whether exactly the checked commit landed: if it did, it is recorded as landed instead of
    asking for the checks again; if it landed in a way the check cannot prove (moved past by a
    fast-forward, carried in by another branch's merge, or after a release fast-forwarded the base),
    a person looks at what the base gained after the checked commit: when only a release or other
    checked work moved it on, the landing is recorded; when later work on the story itself landed,
    the run is closed and the person told that this work landed without the run's checks and
    review. A merge that only refreshed its base is never taken for a landing. A merge that landed is reported as landed even when a clean-up after it failed.
    A left-over run for a story someone else finished is closed instead of carried on.
  - **A named story or a one-off held for a release stops there**, with its branch pushed and the
    hold named, instead of being built again; a story the loop chose moves on to the next one.
  - New tests: `build-workflow-coverage.sh` (each of the 94 listed rules that left `build-item` or
    `ultracode-build` at 4.2.0 lives, with its instruction and not only its heading, in exactly one
    new home, and each reference home is read in full by its step skill), `build-workflow-run.sh`
    (the real step list driven end to end with canned answers, no model, including re-screens,
    adoption across checkouts and merge stops in a new session), `merge-commands.sh` (the git
    commands the merge and its stops spell out, run as written in throwaway repositories),
    `build-loop-rules.sh` (the loop rules that live only in prose, each in its home) and
    `build-citations.sh` (nothing cites a removed step number in either word order, with a
    mutation check).
  - **Step contract catalog:** a fourth proof binding, `story` (the story's patch at the proof's
    head equals the story's patch now, measured from the moving `origin/<workingBase>`), which the
    risk check now uses instead of `none`, the one change that is not an addition; a payload path
    kind `proof:<contract>` (an earlier step's proof) and two step paths, `step.passedProof` and
    `step.passedResult` (the step's last accepted pass), and a third, `step.passedUnreadable` (that
    pass's commit cannot be read here); payload keys `risk-check@1.previousProof`, `previousResult`
    and `baselineUnreadable`, `local-checks@1.reviewMoment`,
    `review@1.localChecksProof`, `merge@1.reviewProof`, `merge@1.localChecks` and
    `complete@1.profileSource`; optional result keys `deferrals` and `deviations` on
    `risk-check@1` and `review@1`, and `resolved` (the ids of earlier entries a re-screen fixed or
    overtook; only an entry with an `id` can be resolved) on `risk-check@1`; a risk-check proof whose `base` is not the run's
    `origin/<workingBase>`, or cannot be read, is refused; and the named rules `review-names-one-path` (a review whose
    result and proof name different paths is refused) and `risk-check-accumulates` (a re-screen's
    result is added to the earlier screen's, less the entries it resolved by id).
  - **Step runner, additively:** `resume` takes `cwd`, `landed` (only `false`) and `close` (only
    `true`); a run stopped at its merge comes back as that stop, marked `mayHaveLanded` with its
    `attempt` and `commit`, until `landed` is `false`; an adopted run is re-bound to the adopting
    checkout and named in `adoptedFrom`; a run is never adopted from another repository
    (`run-other-repository`); an adopted run hands out no step while its checkout is off the story
    branch, until its merge has finished (`wrong-branch`); and an adoption is written only with the
    resume's answer, so a refused resume changes nothing.

### Changed

- **`build-item` is now the loop around the step runner.** It still selects the story, resolves
  the profile, the working base and the route, and runs the epic release and the completion
  report; the steps between (claim, start, branch, build, risk check, local checks, review, merge,
  complete, capture, sync) are the runner's, in its new `## The run` section. The old numbered
  steps 1 to 6.5 are gone, with no alias: every citation of them now names the step skill.
- **`ultracode-build` only understands, builds and hands back.** Its risk check moved to
  `risk-check` and its complete local gate to `local-checks`, which the Build workflow runs right
  after it. It answers with `BUILD: READY | NEEDS DECISION <question> | BLOCKED [<reason>]` and a
  result block, and takes a person's reply as `answer:`. Run by itself, finish with
  `/devstride:risk-check` and `/devstride:local-checks`.
- **`branch-feature` takes the working base** (`base: <branch>`), answers with a `BRANCH:`
  verdict, refuses a dirty tree and reports an existing branch instead of failing, so the loop can
  run it again safely.
- **`run-workflow` runs the shipped Build workflow.** Use `/devstride:build-item` for the Build
  loop itself: it supplies the context the runner needs. Its reference is split in two:
  `workflow-runner.md` (driving a run, which the Build loop reads) and `workflow-contracts.md`
  (what a definition may hold and the proof each step leaves, read when writing one).
- **The local gate decides its own width.** `local-checks` now applies `profileOverrides.storyVerify`,
  the release train's full-width rule for a one-off reviewed before it lands (with
  `releaseTrain.reviewEveryLanding`, or with `releaseTrain.smallFixes` set and the change too big
  to count as small), and `generated.toleratedTypeErrors`, all of which used to sit in steps that
  no longer run the gate.
- **The fast merge never starts on a local base ahead of its remote**, and a refused push undoes
  exactly the merge it made instead of resetting the base to the remote, which could drop someone's
  unpushed commit. Moving a one-off off the train rebases and force-pushes only the story branch,
  by name, with an explicit lease, and never a protected or integration branch. Carrying a review's
  proof to a tree-identical rebase now passes the base branch's plain name, which the proof script
  requires.
- **A re-review of an open pull request goes through `pr` again**, so the pre-ship checks still run
  before the pull request is marked ready; with nothing configured locally the review takes the
  pull-request path, on the release train too.
- **Every session's always-loaded skill listing grows by eight description lines** (1,824 to
  2,093 tokens, measured): each step another workflow reuses or a person re-runs alone is its own skill, and the
  two Build-only steps share one to keep the raise down.

### Cost

The bodies below shrink where rules moved out, but a fast story now loads the eight step skills
and their references as well: the fast story loop path grows from 80,771 tokens at 4.2.0 to
103,336 tokens (`scripts/cost-budgets.json`, `paths.fastStoryLoop`), even after the runner's
reference was split so the loop reads only its driving half. On top of that text cost, a story
now runs its risk check again after each later commit that changes it.

<!-- scripts/measure-cost.sh --table --since devstride--v4.2.0 @ 97a4d43, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v4.2.0 | tokens@devstride--v4.2.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 25,535 | 8,512 | 25,542 | 8,514 | +2 | 8,514 |
| skills/build-item/SKILL.md | 23,980 | 7,994 | 23,999 | 8,000 | +6 | 8,000 |
| skills/doctor/SKILL.md | 23,995 | 7,999 | 23,995 | 7,999 | +0 | 8,000 |
| skills/review/SKILL.md | 23,970 | 7,990 | 23,986 | 7,996 | +6 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 18,067 | 6,023 | 18,067 | 6,023 | +0 | 6,023 |
| skills/rationalize-gantt/SKILL.md | 11,963 | 3,988 | 11,963 | 3,988 | +0 | 3,988 |
| skills/pr/SKILL.md | 11,205 | 3,735 | 11,538 | 3,846 | +111 | 3,846 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 10,327 | 3,443 | -1548 | 3,443 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,731 | 2,244 | 6,730 | 2,244 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,649 | 2,217 | 6,649 | 2,217 | +0 | 2,217 |
| skills/create-story/SKILL.md | 6,322 | 2,108 | 6,321 | 2,107 | -1 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,622 | 1,874 | 5,622 | 1,874 | +0 | 1,874 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,255 | 1,752 | -1 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,578 | 1,526 | -1 | 1,527 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 3,707 | 1,236 | +377 | 1,236 |
| skills/risk-check/SKILL.md (added) | — | — | 3,598 | 1,200 | +1200 | 1,200 |
| skills/local-checks/SKILL.md (added) | — | — | 3,593 | 1,198 | +1198 | 1,200 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/merge-story/SKILL.md (added) | — | — | 3,242 | 1,081 | +1081 | 1,081 |
| skills/run-workflow/SKILL.md | 2,956 | 986 | 3,129 | 1,043 | +57 | 1,043 |
| skills/review-story/SKILL.md (added) | — | — | 3,020 | 1,007 | +1007 | 1,007 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/claim-story/SKILL.md (added) | — | — | 2,875 | 959 | +959 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/story-lifecycle/SKILL.md (added) | — | — | 2,700 | 900 | +900 | 900 |
| skills/capture-findings/SKILL.md (added) | — | — | 2,696 | 899 | +899 | 900 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/sync-base/SKILL.md (added) | — | — | 1,471 | 491 | +491 | 500 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,472 | 1,824 | 6,277 | 2,093 | +269 | 2,100 |
| **total (bodies)** | 279,416 | 93,149 | 299,635 | 99,892 | +6743 | |

## [4.2.0] — 2026-11-18

### Added

- **A step runner and a catalog of step contracts. Nothing calls them yet.** Until now the order
  of the Build loop, which of its steps are required, and where a run had got to lived only in the
  agent's head and in the prose of `build-item`. This release adds the two pieces a later release
  will move that onto, and changes no existing flow: `build-item` and every other skill run
  exactly as before.
  - `schemas/step-contracts.json` lists twelve step contracts (the eleven Build steps and one for a
    repository's own step). Each says how a step must answer (one verdict line, written exactly as
    listed), what result it must hand on, what proof it must leave, and which other steps it
    requires. Hand-edited, and additive within a major version.
  - `skills/run-workflow/scripts/workflow.py` is the runner: one plain Python 3 file, standard
    library only, no network. A person, Codex or the plugin's own loop asks it `next`, runs the
    step it names, hands the step's answer back with `done`, and asks `status` to see where the run
    is; `start` and `resume` begin and continue a run. It gives the same answers after a restart or
    a cleared conversation, because the run's position is kept in a small owner-only file under
    your cache folder. It decides and records and never acts: it runs no skill, calls no tracker
    and only reads git.
  - It refuses a step list that drops, weakens, switches off or moves a required step: a merge
    cannot lack a review, green local checks or a risk check before it, and no step may repeat
    what a required step provides after a step that requires it (a second build after the review,
    say, whose changes nothing would check), whatever the steps are called and whichever skill runs
    them. It also refuses a step list that does not meet its schema in full, and one that
    holds anything shaped like a credential (`credential-in-definition`), because the step list
    is reported as written. Each refusal has a fixed code.
  - It will not say "go on to the merge" on stale checks. The local checks are bound to the exact
    tree they ran on and the review to the exact patch it read, every byte of it, white space
    included (`git patch-id --verbatim`, from a diff whose flags fix colour, prefixes, context,
    hunk joining, renames, the diff algorithm and submodules, so those git settings cannot change
    it; a git without `--verbatim` stops the run rather than guess). A refreshed base under a byte-identical
    patch keeps the review. When either goes stale it issues that step again first. Before it hands
    out the merge it reads the branch's commit once, checks both proofs against that one commit and
    hands the merge that commit to merge exactly; a merge reported as landed must name it
    (`merge-lands-what-was-checked`), and anything else stops the run. A step already handed out is
    handed back unchanged when asked again, because it may already have acted (a merge that landed
    just before a restart is reported with `done`, never run twice). A missing or malformed verdict
    stops the run and is never read as a pass, and so does a proof that disagrees with its verdict:
    "nothing configured" is believed only from the `NOT CONFIGURED` verdict, and a pass only when
    it names a command it ran and carries their receipt.
  - What it reports about a step is small: the verdict line, a few lines of evidence and https
    links, with anything shaped like a credential (an Authorization, Bearer or Basic value, a known
    token prefix, a URL with a password, or a secret, token, password or key name assigned a value
    of 7 characters or more, not all digits, in any case) dropped or withheld, and no refusal line
    echoes one. Ordinary lines that only mention such a word (`token_count=12`,
    `password_reset.py: 12 passed`) are kept. The result and
    the proof a step hands back are kept as given in the owner-only state file and passed to later
    steps; they are never reported. It hands back ready-made step reports for DevStride and never
    sends them itself.
- **`/devstride:run-workflow <workflow id> [<item>]`**, the skill that drives the runner. It is
  inert in this release: `/devstride:run-workflow build` is refused before anything is written,
  because the shipped `workflows/build.json` still uses its draft contract names
  (`unknown-contract`); the step skills the catalog names arrive in a later release, and a workflow
  naming one before then is refused (`skill-missing`). Use `/devstride:build-item` to build. Contract:
  `skills/run-workflow/references/workflow-runner.md`; canonical cases:
  `skills/run-workflow/scripts/workflow-fixtures.json`.

### Changed

- **The always-loaded skill listing grows by one line**, the new skill's description, and its
  budget rises from 1,800 to 1,900 tokens (it measures 1,824). The other rows that move do so by
  naming the new skill: `plain-language-output.md` (+11 tokens, its Cited by list), and
  `config-defaults.md` (+6) and `delivery-loop-invariants.md` (+5), which list it among the
  execution jobs; the four composed paths that load `plain-language-output.md` rise by the same 11.
  No loop loads the new skill or its reference yet.
- **`run-workflow` counts as an execution job** for the one-job-per-session gate, beside
  `build-item`.
- **The plugin's descriptions no longer count its skills.** `plugin.json`, `marketplace.json` and
  the README's status line said "thirty"; they now say "the delivery-loop skills", so the number is
  never wrong by one.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v4.1.0 @ e2b8774, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v4.1.0 | tokens@devstride--v4.1.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 25,535 | 8,512 | 25,535 | 8,512 | +0 | 8,512 |
| skills/doctor/SKILL.md | 23,995 | 7,999 | 23,995 | 7,999 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,980 | 7,994 | 23,980 | 7,994 | +0 | 7,994 |
| skills/review/SKILL.md | 23,970 | 7,990 | 23,970 | 7,990 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 18,067 | 6,023 | 18,067 | 6,023 | +0 | 6,023 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/rationalize-gantt/SKILL.md | 11,963 | 3,988 | 11,963 | 3,988 | +0 | 3,988 |
| skills/pr/SKILL.md | 11,205 | 3,735 | 11,205 | 3,735 | +0 | 3,735 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,731 | 2,244 | 6,731 | 2,244 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,649 | 2,217 | 6,649 | 2,217 | +0 | 2,217 |
| skills/create-story/SKILL.md | 6,322 | 2,108 | 6,322 | 2,108 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,622 | 1,874 | 5,622 | 1,874 | +0 | 1,874 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/run-workflow/SKILL.md (added) | — | — | 2,956 | 986 | +986 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,472 | 1,824 | +32 | 1,900 |
| **total (bodies)** | 276,460 | 92,163 | 279,416 | 93,149 | +986 | |

## [4.1.0] — 2026-11-17

### Added

- **The Build workflow ships as a written step list.** `workflows/build.json` describes the loop
  `build-item` already runs as four phases and thirteen named steps (pick up, build, review, land),
  each with the skill that runs it today. It is a description, not a new engine: the loop chooses,
  orders, gates and skips exactly as before, and nothing evaluates the file yet. The step ids are
  stable from this release on. New: `schemas/workflow.schema.json` (the shape, for editors and
  later tools) and `scripts/check-workflows.py`, which `validate.sh` runs so a release cannot ship
  a definition that breaks its own rules.
- **The loop reports each step and what it produced to DevStride, on by default.** In a session
  connected to DevStride, `build-item` now says at each of its own transitions which step it is on
  and how the last one ended: a one-line verdict, a few lines of evidence (counts, commands, a
  short commit id) and the links the loop already holds. Never session text, a prompt or a file's
  contents. It only observes, and it fails open and silently: where DevStride cannot take a report
  (an older server, no permission, no network, no connection) nothing is sent after the first
  attempt of that run, nothing is said to the person, and the work never waits, retries or stops
  because of it. Set `"workflows": null` in `.claude/ds-config.json` to switch reporting off for a
  repository, or `DEVSTRIDE_WORKFLOWS=0` for one machine. A repository with its own store names
  `workflows.commands.report` and the reports go to that command instead. New config key
  `workflows` (and `workflows.provider`, `workflows.commands`, `workflows.commands.report`); new
  helper `skills/build-item/scripts/workflow_report.py` (standard library only, no network), which
  shapes each report, caps it, removes any user or password from a repository address or link, and
  keeps a small per-run state file in the temporary directory. Contract:
  `skills/build-item/references/workflow-reports.md`.

### Changed

- **`build-item`'s instructions are slightly shorter.** The new reporting pointer and its
  fail-open sentence were paid for by removing explanation the references already carry (an
  example of the profile announcement, the reason behind the one-off bypass, a summary of the step
  order that `workflows/build.json` now states, two short notes for editors of these files, and
  one reason that now sits in `as-built.md`).
  No rule left the body. The `fastStoryLoop` load path rises by the new reference and the
  progress table's new row, because every story now reads them unless reporting is switched off.
  The first report of a run also carries the workflow definition, about 4 KB the agent passes on
  once.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v4.0.0 @ a93d635, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v4.0.0 | tokens@devstride--v4.0.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 25,535 | 8,512 | 25,535 | 8,512 | +0 | 8,512 |
| skills/doctor/SKILL.md | 23,995 | 7,999 | 23,995 | 7,999 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,992 | 7,998 | 23,980 | 7,994 | -4 | 7,994 |
| skills/review/SKILL.md | 23,970 | 7,990 | 23,970 | 7,990 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 18,067 | 6,023 | 18,067 | 6,023 | +0 | 6,023 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/rationalize-gantt/SKILL.md | 11,963 | 3,988 | 11,963 | 3,988 | +0 | 3,988 |
| skills/pr/SKILL.md | 11,205 | 3,735 | 11,205 | 3,735 | +0 | 3,735 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,731 | 2,244 | 6,731 | 2,244 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,649 | 2,217 | 6,649 | 2,217 | +0 | 2,217 |
| skills/create-story/SKILL.md | 6,322 | 2,108 | 6,322 | 2,108 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,622 | 1,874 | 5,622 | 1,874 | +0 | 1,874 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 276,472 | 92,167 | 276,460 | 92,163 | -4 | |

## [4.0.0] — 2026-11-17

### Added

- **Every Claude Code session now shows its live status in DevStride by default.** On a machine
  whose DevStride connection carries an API key, each session is reported as it happens, with
  nothing to configure: when it starts, while it works, while it waits on its person, and when it
  ends or its machine goes quiet. It works inside a git repository or not, and whether or not the
  session runs a skill. Before, a session was reported only where the repository named its own
  presence command, so everyone else's sessions were never seen. New: `hooks/presence-report.py`,
  the built-in reporter `hooks/presence.py` runs where no command is named. It sends a short fixed
  list (the session's id and name, the machine's name, the branch, the checkout folder's base
  name, an item number the branch names, the plugin version, the event with its state, the
  report interval, timestamps and why a session ended) and never
  session text, a prompt, a file's content, a path or the machine's address. It fails open and
  quietly: with a server that does not have live status yet, or no network, it prints nothing,
  never slows a turn, and tries again no sooner than 30 minutes after a refusal and 2
  minutes after a failure that may pass. Contract: `skills/setup/references/session-presence.md`.
- **One key per machine, found in one place.** The reporter uses the API key the machine's
  DevStride connection already carries: the environment (`DEVSTRIDE_API_KEY`,
  `DEVSTRIDE_API_SECRET`, `DEVSTRIDE_ORG_ID`), else the `devstride` server entry in Claude Code's
  own configuration. The plugin creates no key, stores none and never asks for one in the chat.
  The DevStride release clearance provider now finds the key the same way (new shared module
  `skills/build-item/scripts/devstride_connection.py`), so `release.clearance.credentialsFile` is
  needed only where the connection is not key-based; a configured file still wins over the
  connection's entry.
- **`/devstride:setup connect`** checks whether this machine's connection carries a key, walks the
  one step that makes it key-based (a key created in DevStride, one `claude mcp add` command in
  your own terminal, the bundled browser connection signed out) and, on a typed yes, proves it
  with a throwaway start and end. The full setup run does the same check. `/devstride:doctor` gains
  "Ready for agents": a machine connected by browser sign-in only is a FAIL, "not ready for
  agents", with that fix. A session start on such a machine says so in one line, once per machine.

### Changed

- **Breaking, and the reason this is a MAJOR version: a config with no `presence` block now means
  "report every session", where it meant "report nothing".** RELEASING.md counts changing the
  meaning of an existing config key as MAJOR, and the documented meaning of an absent block was
  that no hook sends anything. Now, where no command is named (no block, an empty block, or one
  with only `intervalMinutes`, which the schema now accepts), the built-in reporter runs, at a
  1-minute default, on any machine whose DevStride connection carries a key. **To keep the old
  behavior**, set `"presence": null` in the repository, which switches off the built-in reporter
  and any command alike, or `DEVSTRIDE_PRESENCE=0` for a machine. Nothing else breaks: no key is
  added, removed or renamed, no skill is renamed, and a repository whose block names a command
  behaves exactly as before (the command, its variables, its 20-second limit and its 5-minute
  default are unchanged, and it always wins over the built-in reporter).
- **Connecting with an API key is now the documented way to connect** (README, "Connect to
  DevStride"): one step, once per machine, serving the skills' tools and live status alike.
  Browser sign-in still works for trying the skills by hand and is labelled not ready for agents.
  Doctor no longer advises `claude mcp get` for a DevStride entry: it prints a key-based entry's
  header values.
- The tests-only variable `CLEARANCE_DEVSTRIDE_TEST_URL` is now `DEVSTRIDE_PLUGIN_TEST_URL`.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.67.0 @ 893bee6, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.67.0 | tokens@devstride--v3.67.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 25,535 | 8,512 | 25,535 | 8,512 | +0 | 8,512 |
| skills/doctor/SKILL.md | 23,994 | 7,998 | 23,995 | 7,999 | +1 | 8,000 |
| skills/build-item/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 7,999 |
| skills/review/SKILL.md | 23,970 | 7,990 | 23,970 | 7,990 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 18,067 | 6,023 | 18,067 | 6,023 | +0 | 6,023 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/rationalize-gantt/SKILL.md | 11,963 | 3,988 | 11,963 | 3,988 | +0 | 3,988 |
| skills/pr/SKILL.md | 11,205 | 3,735 | 11,205 | 3,735 | +0 | 3,735 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,731 | 2,244 | 6,731 | 2,244 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,649 | 2,217 | 6,649 | 2,217 | +0 | 2,217 |
| skills/create-story/SKILL.md | 6,322 | 2,108 | 6,322 | 2,108 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,622 | 1,874 | 5,622 | 1,874 | +0 | 1,874 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 276,472 | 92,166 | 276,472 | 92,167 | +1 | |

## [3.67.0] — 2026-11-15

### Added

- **A starting release waits a short, fixed time for work a peer says is nearly ready.** When a
  release starts and another session has declared work that is nearly ready and heading for the
  release train, the release waits for it — at most `release.coordination.peerWaitMinutes` (15,
  `0` never waits), fixed when the release starts and never extended — and carries it, where it
  used to ride a second release with its own cloud tests and deploy. With nobody nearly ready
  the release starts at once, as before. `skills/release/scripts/ship-plan.py` decides
  (`decide`), so the wait is never judged by eye; the plan lives on the `release-train` claim
  for every session to read, a session about to land is told when a release is waiting for it
  (`peer`), and the train pull request's body records the minutes waited and the units carried
  and missed (`marker`). Who drives a release is still the `release-train` claim's alone;
  hotfixes never wait and are never waited for.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.66.0 @ ab765a0, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.66.0 | tokens@devstride--v3.66.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 25,535 | 8,512 | 25,535 | 8,512 | +0 | 8,512 |
| skills/doctor/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 7,999 |
| skills/review/SKILL.md | 23,970 | 7,990 | 23,970 | 7,990 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 18,067 | 6,023 | 18,067 | 6,023 | +0 | 6,023 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/rationalize-gantt/SKILL.md | 11,963 | 3,988 | 11,963 | 3,988 | +0 | 3,988 |
| skills/pr/SKILL.md | 11,205 | 3,735 | 11,205 | 3,735 | +0 | 3,735 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,731 | 2,244 | 6,731 | 2,244 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,649 | 2,217 | 6,649 | 2,217 | +0 | 2,217 |
| skills/create-story/SKILL.md | 6,322 | 2,108 | 6,322 | 2,108 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,622 | 1,874 | 5,622 | 1,874 | +0 | 1,874 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 276,472 | 92,166 | 276,472 | 92,166 | +0 | |

## [3.66.0] — 2026-11-14

### Added

- **A migration is approved before the work joins the release train or the base branch.** With a
  written standing yes for full releases, a new or changed migration used to be asked about at
  release time, so the release stopped and every release queued behind it stopped too. Now the
  question is asked while the work is still on its own branch: `build-item` runs the check before
  it cuts an epic's or a plan's release pull request, `pr` before it opens any pull request into
  the train or the base branch, and the merge gate prints no `MERGE` line
  for a pull request into the train or the base branch whose head carries a migration the owner
  has not approved by content. The approval is committed on the branch that carries the
  migration, with trailers recording which unit waited and for how long; an unattended run
  writes one notice and moves on. `skills/release/scripts/migration-approval.py` is the check
  (`check`) and builds the approval (`entry`), reusing the release's own reading of globs, diffs
  and approvals. Content already on the train or in production is never asked about again, the
  release's own check is unchanged, and hotfixes are never held.
  `release.fullRelease.approveBeforeJoining: false` restores asking at release time only.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.65.0 @ 04b0f06, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.65.0 | tokens@devstride--v3.65.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 25,535 | 8,512 | 25,535 | 8,512 | +0 | 8,512 |
| skills/build-item/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,970 | 7,990 | 23,970 | 7,990 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 18,067 | 6,023 | 18,067 | 6,023 | +0 | 6,023 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/rationalize-gantt/SKILL.md | 11,963 | 3,988 | 11,963 | 3,988 | +0 | 3,988 |
| skills/pr/SKILL.md | 11,023 | 3,675 | 11,205 | 3,735 | +60 | 3,735 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,731 | 2,244 | 6,731 | 2,244 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,649 | 2,217 | 6,649 | 2,217 | +0 | 2,217 |
| skills/create-story/SKILL.md | 6,322 | 2,108 | 6,322 | 2,108 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,622 | 1,874 | 5,622 | 1,874 | +0 | 1,874 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 276,290 | 92,106 | 276,472 | 92,166 | +60 | |

## [3.65.0] — 2026-11-14

### Added

- **Sessions say what they are about to ship.** With a `claims` block, a session that is building,
  reviewing or landing work now declares it in the shared claims store (kind `ship-intent`): the
  unit, the branch it will merge into, how far along it is and an estimate of when it will be
  ready. `build-item` declares each story and each epic release and keeps the stage current,
  `branch-hotfix` declares a hotfix, and `pr` declares a pull request opened outside the build
  loop. A declaration is information only: nothing is refused, delayed or stopped because one is
  missing, stale or another session's, and an unreachable store is said once and then ignored.
  `skills/build-item/scripts/ship-intent.py` builds the declaration and reads every answer, so
  other tooling gets the same result; `release.coordination.enabled` (default `true`) switches it
  off, and the `ship-intent` entry of `claims.expiryMinutes` (default 20) sets how long a silent
  session stays listed.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.64.0 @ 108bedd, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.64.0 | tokens@devstride--v3.64.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 25,535 | 8,512 | 25,535 | 8,512 | +0 | 8,512 |
| skills/build-item/SKILL.md | 23,992 | 7,998 | 23,992 | 7,998 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,970 | 7,990 | 23,970 | 7,990 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 18,067 | 6,023 | 18,067 | 6,023 | +0 | 6,023 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/rationalize-gantt/SKILL.md | 11,963 | 3,988 | 11,963 | 3,988 | +0 | 3,988 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 11,023 | 3,675 | +44 | 3,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,731 | 2,244 | 6,731 | 2,244 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,649 | 2,217 | +35 | 2,217 |
| skills/create-story/SKILL.md | 6,322 | 2,108 | 6,322 | 2,108 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,622 | 1,874 | 5,622 | 1,874 | +0 | 1,874 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 276,056 | 92,027 | 276,290 | 92,106 | +79 | |

## [3.64.0] — 2026-11-14

### Fixed

- **A plan can now reach Done: the Deferred container and the plan root close themselves when
  the work under them is finished.** Until now nothing ever closed the container a plan keeps its
  postponed work in, and nothing closed the plan root, so a plan that ever had a Deferred
  container could never show Done. The new **Closing** step (`deferred-container.md`) decides,
  with `deferred-container.py settle`, what is finished: the container closes once everything in
  it is Done or closed, an epic closes once all its stories are Done (none waiting on a release),
  and the plan root closes once its own work is Done (landed work that has not reached where Done
  is recorded still counts as open) and its container is closed or absent.
  `build-item` runs it at the end of a plan, the release runs it after its train merge marks
  one-offs Done, and filing into a closed container reopens the container and a Done plan with
  it. `comprehend-plan` and `doctor` report the same decision without writing.
- **Unbuilt deferred work still keeps the plan open, on purpose.** The loop never builds, moves
  or closes a deferred item by itself: a person builds it by number or closes it by hand, and the
  report says which items keep the plan open.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.63.0 @ d34937e, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.63.0 | tokens@devstride--v3.63.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 25,535 | 8,512 | 25,535 | 8,512 | +0 | 8,512 |
| skills/build-item/SKILL.md | 23,974 | 7,992 | 23,992 | 7,998 | +6 | 7,999 |
| skills/doctor/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,970 | 7,990 | 23,970 | 7,990 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 18,067 | 6,023 | 18,067 | 6,023 | +0 | 6,023 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/rationalize-gantt/SKILL.md | 11,963 | 3,988 | 11,963 | 3,988 | +0 | 3,988 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,731 | 2,244 | 6,731 | 2,244 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,322 | 2,108 | 6,322 | 2,108 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,622 | 1,874 | +14 | 1,874 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 275,996 | 92,007 | 276,056 | 92,027 | +20 | |

## [3.63.0] — 2026-11-14

### Added

- **A plan starts on a date you choose, and each story has a length you choose.**
  `/devstride:plan` and `/devstride:rationalize-gantt` take two new options: `start <YYYY-MM-DD>`,
  the day the plan's first story begins, and `item-days <N>`, how many calendar days one story is
  assumed to take. `plan` asks for both at its sign-off when the arguments do not give them, and
  `rationalize-gantt` asks in its opening confirmation. The defaults are the day after today and
  one day per story; a run with nobody to ask uses what its caller passed, else the defaults.
  Run again later, the pass keeps the length most of the plan's open stories already have
  and, when its open stories all still lie ahead, their start date, unless you name another; extending or
  re-slicing a plan keeps both.

### Changed

- **A new plan is no longer dated into the past.** The dating pass used to put the plan's last
  story on today and count every earlier story back one day, so a plan was overdue from the moment
  it was created, and finishing its first story left that story dated after the ones waiting on
  it. It now counts forward from the start date: the first stories begin there, every story
  begins after the stories it waits on are due (the day after, along the longest chain), and no
  day in between is empty. A plan never starts today or earlier unless you name that day.
- **Finished stories keep their dates by default.** `rationalize-gantt` now re-dates only the
  stories still open unless you ask for everything, so a story that was built keeps the day it was
  finished. When a finished story is not over before an open story waiting on it would begin,
  the open stories all move later by the fewest days that fix it, and the report says so. A
  dependency line between two finished stories is left exactly as it is.
- **The dates come from a tested script.** The cascade is computed by
  `skills/rationalize-gantt/scripts/cascade-dates.py` instead of a calculation written fresh on
  each run. It also finds dependency cycles, names only the stories really in one, and writes no
  dates when it finds one. Items parked in the deferred container follow the plan at the same
  length per item, are never dated before the plan's start, and a newly parked item no longer lands on a day
  another already holds.
- **The expected-model rule says in words what the defaults mean.** Planning expects `fable` and
  building expects `opus`: family names, so `/model fable` or `/model opus` picks the newest model
  of that family with no change to the plugin, and a repository that wants another model or a pinned version sets
  `sessionModels.planning.model` or `sessionModels.runner.model`. The behaviour is unchanged.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.62.0 @ 94b2d5e, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.62.0 | tokens@devstride--v3.62.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,855 | 8,285 | 25,535 | 8,512 | +227 | 8,512 |
| skills/doctor/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,974 | 7,992 | 23,974 | 7,992 | +0 | 7,999 |
| skills/review/SKILL.md | 23,970 | 7,990 | 23,970 | 7,990 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 17,889 | 5,963 | 18,067 | 6,023 | +60 | 6,023 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 11,963 | 3,988 | +796 | 3,988 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,731 | 2,244 | 6,731 | 2,244 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,322 | 2,108 | 6,322 | 2,108 | +0 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,580 | 1,860 | +0 | 1,860 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 272,750 | 90,924 | 275,996 | 92,007 | +1083 | |

## [3.62.0] — 2026-11-13

### Added

- **Setup asks which board each kind of item goes on, and the build loop puts work there when it
  starts.** Until now nothing said where a story, a defect or an epic belongs, so each session
  guessed or asked, and planned work sat on no board at all. `/devstride:setup boards` (a full
  `/devstride:setup` asks too) reads the organization's work types and boards and asks where
  each leaf type and the release unit go. A team on a perpetual kanban answers with one board. A
  team that works in cycles answers with a board folder, and the loop uses the board in it whose
  dates cover the day the work starts, so epics can go on the increment's board and stories on
  the sprint's. Work that belongs somewhere else, by team, tag, a custom field's value or the
  part of the map it sits under, is one more rule ahead of the rest. The answer is saved as an
  ordered list, first match wins, in the new `boardPlacement.rules` config key, and only after
  the rules pass their checks and the engineer types yes to the plan shown.
  `/devstride:setup boards personal` keeps one contributor's exceptions in a file of their own,
  outside the repository, read before the team's.
- **Work is placed when it starts, not when it is planned.** `build-item` puts each item it
  picks up, and that item's release unit, on the board the rules name, before it moves the item's
  status. `create-story` and `create-defect` take a one-off's board from the rules instead of
  asking, and honour a rule that says no board (a one-off has no team or custom field when it is
  created, so a rule on either does not apply to it). An item a person put on some other board stays
  there, a cycle it was planned into that has not ended yet included; only an item left on a
  cycle that has ended is carried over to today's. Nothing is ever taken off a board, a finished
  item is never moved, and nothing but a plan goes on the Active Agents board. A board that
  cannot be resolved is one line in the progress table: placement never stops or questions the
  loop.
- **`/devstride:doctor agents` checks the rules without writing anything**: a board or folder
  that is gone, a cycle folder with no board for today or none for the day after today's cycle
  ends, a team, tag, work type or custom field the organization does not have, a kind of item no
  rule answers for, a rule placed after one that matches everything, and personal rules in
  effect or ignored.

With no `boardPlacement` block nothing changes: nothing is placed, a one-off's board is asked
as before, and personal rules are ignored.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.61.1 @ dc5ae2a, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.61.1 | tokens@devstride--v3.61.1 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,855 | 8,285 | 24,855 | 8,285 | +0 | 8,285 |
| skills/doctor/SKILL.md | 23,998 | 8,000 | 23,994 | 7,998 | -2 | 8,000 |
| skills/build-item/SKILL.md | 23,987 | 7,996 | 23,974 | 7,992 | -4 | 7,999 |
| skills/review/SKILL.md | 23,970 | 7,990 | 23,970 | 7,990 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 17,889 | 5,963 | 17,889 | 5,963 | +0 | 5,963 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,708 | 2,236 | 6,731 | 2,244 | +8 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,299 | 2,100 | 6,322 | 2,108 | +8 | 2,108 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,580 | 1,860 | +0 | 1,860 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 272,722 | 90,914 | 272,750 | 90,924 | +10 | |

## [3.61.1] — 2026-11-13

### Fixed

- **A session interrupted while the model is still thinking reads as waiting on its person, not
  stalled.** Pressing Esc before any reply text appears writes nothing to the session's transcript
  and fires no hook, so the presence keeper kept reporting the session as working, and a repository's
  health check later marked it stalled. The keeper now also reads Claude Code's own status file for
  the session's process (`${CLAUDE_CONFIG_DIR:-~/.claude}/sessions/<pid>.json`). When that file names
  this session and process and turned idle after the last prompt and the last activity, and the
  session left no background work running and no turn failed, the keeper applies the interrupt
  exactly as it does for an Esc mid-reply: the state becomes waiting, at the moment the file turned
  idle. A missing, foreign or unreadable file changes nothing.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.61.0 @ 8dced5b, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.61.0 | tokens@devstride--v3.61.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,855 | 8,285 | 24,855 | 8,285 | +0 | 8,285 |
| skills/doctor/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,987 | 7,996 | 23,987 | 7,996 | +0 | 7,999 |
| skills/review/SKILL.md | 23,970 | 7,990 | 23,970 | 7,990 | +0 | 7,999 |
| skills/release/SKILL.md | 18,793 | 6,265 | 18,793 | 6,265 | +0 | 6,265 |
| skills/rebalance/SKILL.md | 17,889 | 5,963 | 17,889 | 5,963 | +0 | 5,963 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,708 | 2,236 | 6,708 | 2,236 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,299 | 2,100 | 6,299 | 2,100 | +0 | 2,100 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,580 | 1,860 | +0 | 1,860 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,587 | 1,196 | 3,587 | 1,196 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 272,722 | 90,914 | 272,722 | 90,914 | +0 | |

## [3.61.0] — 2026-11-13

### Added

- **A release holds the production slot only while it merges and deploys, and releases queue.**
  A new value for `release.clearance.scope`, `"merge-and-deploy"`, keeps everything
  `"cut-to-deploy"` does and holds the one-at-a-time slot (the release tower) only for the merge
  into production and the deploy. Releases line up first cut, first merged: no release is cut while
  another release pull request is open into production, so the next one is cut the moment the one
  ahead merges, built on top of that merge (production is merged into the new release branch at
  once when the release source does not hold it yet), and its pre-ship checks, dev-deploy wait,
  pre-merge check, review and CI all run outside the tower while the one ahead deploys. The checks
  record a check stamp: the head's tree, the production tip and when they ran. The claim, made only
  on the go-ahead, and the moment before the merge verify it: if the release ahead was reverted, a
  hotfix landed or anything else moved production, the release is rebuilt on what is now ahead and
  checked and tested again before it may merge. The release posts a pending post-deploy status on
  its merge commit at once and hands the tower back as soon as the deploy is confirmed; its
  post-deploy check runs first, so the release behind merges the moment this one is healthy, and
  the sync of production into the release source runs after it as owed work. A release that has to
  wait after it claimed (the previous release's check still pending) gives the tower back
  (`release --step-aside`, recorded as `stepped-aside`, nothing owed). New helper scripts:
  `release_checks.py` (the stamp, and `contains`, the look after the cut) and `tower-queue.py` (the
  queue rule). Existing scopes behave exactly as before.
- **`preShipChecks[].rerunAtMerge`.** A `releaseOnly` check that can lapse while a release waits
  (a sign-in, for example) runs again at every re-claim and just before the merge under
  `merge-and-deploy`. Doctor reports it on any other entry, or together with `runAt`.
- **The build loop looks for a release to start at every story boundary.** When the release train
  holds landed work, a story that landed while another release held the train claim used to wait
  until that release finished its close-out, or until something else landed, because a lost start
  was never retried. With `release.autoStart.enabled`, the build loop now runs the start check
  after every story it lands and when its loop begins, so the next train starts soon after the
  releasing session hands the train claim on at its cut.
- **A release that levels the train after its deploy starts the next one itself.** With
  `release.autoStart.enabled`, the release that wins the train claim to level the train after its
  deploy runs the start check there (trigger 5 in `auto-start.md`); on `START` it keeps the claim,
  hands the tower back, runs its own post-deploy check and then starts the next release, instead of
  handing the claim on and waiting for another session to notice.
- **Every one-off can be reviewed when it lands, so the train's pull request needs only CI.** With
  the new `releaseTrain.reviewEveryLanding: true`, the landing gate (`review-gate.py check`) no
  longer lets a small fix land unreviewed: every one-off lands with a settled LOCAL-FULL review
  receipt at the exact commit that lands, sized to the change (a small fix gets one cycle with a
  narrower Claude pass; the CLI engine runs on every one). The receipt's first line rides in the
  landing's merge commit. The release reads those lines back with a new helper,
  `train_receipts.py`, lists every item the train carries with its receipt in the train pull
  request's body as its review evidence, and runs no review round when every commit is covered: the
  pre-ship checks run and CI starts once. Anything without a receipt (a landing from before the
  setting, a conflict resolution, a direct or snapshot-fix commit) gets a short review of just that
  difference. The production pull request's one pass over the high-risk files stays. Without the
  setting nothing changes.
- **A landing's review receipt is proven on GitHub, not by its commit message.** After LOCAL-FULL
  records a receipt, `reviewed-status.py post-landing <head> --onto <train>` posts a repository
  admin's `devstride/landing-reviewed` status on the reviewed head, and only when this checkout holds
  a settled receipt for it. `train_receipts.py` counts a landing as receipted only when that status
  verifies (`verify-landing`, the same trust rules as `devstride/reviewed`): a receipt line typed
  into a hand-made merge is reviewed on the train's pull request like any other unreceipted change.
- **`tower-queue.py --waited-minutes <m>`.** A release that stepped aside and has waited at the
  head of the queue past `release.clearance.staleMinutes` gets `ASK` (exit 3): tell the owner once
  and keep polling. It never adopts on its own.

### Changed

- **Under `merge-and-deploy` the train claim is handed on once the release pull request is open**
  (and the train re-levelled), not at the cut: the open pull request is what queues every later
  release behind it.
- **Under `merge-and-deploy` every claim after the cut names the release** (`clearance claim
  --branch <b> --pr <n>`, written on a new record and on a renewal), so a re-claim never reads as a
  release with no pull request.
- **The check stamp reads production first.** `release_checks.py tip` prints the production tip
  before the checks run and `stamp` now requires `--master <sha>`, printing `CHANGED master` (exit
  3) when production moved while the checks ran. `verify` prints `BEHIND master <tip>` (exit 3)
  when production is not contained in the release head.
- **After a re-claim the previous-release gate is read once more** before the merge, after the
  final heartbeat: a pending status steps aside again, a failure stops (an override only in the
  owner's words on the pull request), and still pending after 45 minutes stops naming the release
  and `release post-deploy only`.
- **A pre-ship hold under `merge-and-deploy`** is discharged at the final check when the settled
  tree is the stamped one, and otherwise re-runs the checks and re-stamps before it resumes.
- **`merge-and-deploy` needs `release.releaseBranchPattern`.** Doctor and setup report the scope
  without one as an ERROR, and the release stops before its cut: production is brought into the
  release branch when the release ahead merged, and without a pattern there is no release branch.
- **A repository with no post-deploy check never holds the next release.** Under `cut-to-deploy`
  and `merge-and-deploy`, `NOT CONFIGURED` now posts a `success` `release/post-deploy` status
  ("no post-deploy check configured") over the pending one, instead of leaving it pending.
- **No tower heartbeat before the `merge-and-deploy` claim.** The phases before step 4 hold
  nothing, so they are never heartbeated (one would answer not-holder and stop the release); the
  first heartbeat is `final`.
- **The backstop under `cut-to-deploy` and `merge-and-deploy`** no longer counts an open release
  pull request or a held tower as a release in flight: the train claim alone decides.
- Every later check round of a release reports against the cut head (`RELEASE_COMMIT` stays the
  first round's `<sourceHead>`).

- The post-deploy status, the previous-release gate and release holds treat `merge-and-deploy`
  exactly like `cut-to-deploy`.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.60.0 @ 4226fa4, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.60.0 | tokens@devstride--v3.60.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,855 | 8,285 | 24,855 | 8,285 | +0 | 8,285 |
| skills/doctor/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,991 | 7,997 | 23,987 | 7,996 | -1 | 7,999 |
| skills/review/SKILL.md | 23,971 | 7,991 | 23,970 | 7,990 | -1 | 7,999 |
| skills/release/SKILL.md | 18,139 | 6,047 | 18,793 | 6,265 | +218 | 6,265 |
| skills/rebalance/SKILL.md | 17,889 | 5,963 | 17,889 | 5,963 | +0 | 5,963 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,708 | 2,236 | 6,708 | 2,236 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,299 | 2,100 | 6,299 | 2,100 | +0 | 2,100 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,580 | 1,860 | +0 | 1,860 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,587 | 1,196 | +17 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 272,023 | 90,681 | 272,722 | 90,914 | +233 | |

## [3.60.0] — 2026-11-13

### Fixed

- **Stories and fixes created under a plan no longer land on the Active Agents board.** The board
  is meant to show one row per plan being built. The build loop only ever moved the plan onto it,
  but a session that planned work under a plan already on the board, or filed a one-off fix under
  it, read the plan, saw its board and gave the new epics, stories and defects the same one, so
  they appeared as rows of their own beside their parent. Nothing said which board a new item
  takes. Now `plan`, `insert-story`, `insert-defect`, `rebalance`, `create-story` and
  `create-defect` never copy a board from the parent: a planned, inserted or successor item gets
  a board only when the person named one, a one-off is offered every board except the Active
  Agents board, the plan's deferred container gets none, a follow-up parked in it gets none
  unless a person present names one, and that board is filled only by the build loop. Where an organization has child items inherit their parent's board,
  leaving the board out is not enough, so every item these skills create is given either the
  board the person named or an explicit empty board. Items already on the board are not moved;
  `doctor` still lists the stories and defects it finds there.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.59.0 @ 25465d3, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.59.0 | tokens@devstride--v3.59.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,592 | 8,198 | 24,855 | 8,285 | +87 | 8,285 |
| skills/doctor/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,991 | 7,997 | 23,991 | 7,997 | +0 | 7,999 |
| skills/review/SKILL.md | 23,971 | 7,991 | 23,971 | 7,991 | +0 | 7,999 |
| skills/release/SKILL.md | 18,139 | 6,047 | 18,139 | 6,047 | +0 | 6,049 |
| skills/rebalance/SKILL.md | 17,850 | 5,950 | 17,889 | 5,963 | +13 | 5,963 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,708 | 2,236 | 6,708 | 2,236 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,299 | 2,100 | 6,299 | 2,100 | +0 | 2,100 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,580 | 1,860 | +0 | 1,860 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 271,721 | 90,581 | 272,023 | 90,681 | +100 | |

## [3.59.0] — 2026-11-13

### Changed

- **An epic or plan reaches the release train only with its review proof.** The merge gate now
  refuses every pull request onto the release train whose head is an epic or plan integration
  branch until that branch carries the settled review's proof for this pull request (the
  `devstride/reviewed` status an admin posts when the review settles), whatever files it changes.
  Before, the gate asked for the proof only when the pull request touched a migration or deploy
  configuration path, so an epic without one merged with no proof and the release later had to
  check its whole diff file by file, as if it had never been reviewed. The refusal names the exact
  `post` command to run while the pull request is still open. A one-off onto the train is unchanged:
  it still never carries a migration or deploy path, and otherwise needs no proof. Since only an
  admin's proof counts, an epic now reaches the train only once a repository admin's session has
  settled its review.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.58.0 @ 03739dd, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.58.0 | tokens@devstride--v3.58.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,592 | 8,198 | 24,592 | 8,198 | +0 | 8,198 |
| skills/doctor/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,991 | 7,997 | 23,991 | 7,997 | +0 | 7,999 |
| skills/review/SKILL.md | 23,971 | 7,991 | 23,971 | 7,991 | +0 | 7,999 |
| skills/release/SKILL.md | 18,139 | 6,047 | 18,139 | 6,047 | +0 | 6,049 |
| skills/rebalance/SKILL.md | 17,850 | 5,950 | 17,850 | 5,950 | +0 | 5,950 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,708 | 2,236 | 6,708 | 2,236 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,299 | 2,100 | 6,299 | 2,100 | +0 | 2,100 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,580 | 1,860 | +0 | 1,860 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 271,721 | 90,581 | 271,721 | 90,581 | +0 | |

## [3.58.0] — 2026-11-12

### Fixed

- **A session's status keeper follows the plugin it has loaded.** The background process that
  sends each session's status every few minutes was started once and never replaced, so after a
  plugin update a session could keep reporting through the old version's code for the rest of its
  life. A keeper from a version that could not report "busy with my own step or background work"
  made a session waiting on its own landing check, CI or a deploy look stalled after ten minutes.
  Now a keeper leaves as soon as the session's hooks run another version, and the session's next
  hook event of any kind starts one from the loaded version. A keeper started by an earlier
  version, which has no such check, is ended once by the new version's hook; only that session's
  own keeper is touched, never another session's. Every report now names the version of the code
  actually sending it, not the version copied from the session's record, so an old sender is
  visible.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.57.0 @ 2a7fb58, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.57.0 | tokens@devstride--v3.57.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,592 | 8,198 | 24,592 | 8,198 | +0 | 8,198 |
| skills/doctor/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,991 | 7,997 | 23,991 | 7,997 | +0 | 7,999 |
| skills/review/SKILL.md | 23,971 | 7,991 | 23,971 | 7,991 | +0 | 7,999 |
| skills/release/SKILL.md | 18,139 | 6,047 | 18,139 | 6,047 | +0 | 6,049 |
| skills/rebalance/SKILL.md | 17,850 | 5,950 | 17,850 | 5,950 | +0 | 5,950 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,708 | 2,236 | 6,708 | 2,236 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,299 | 2,100 | 6,299 | 2,100 | +0 | 2,100 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,580 | 1,860 | +0 | 1,860 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 271,721 | 90,581 | 271,721 | 90,581 | +0 | |

## [3.57.0] — 2026-11-12

### Fixed

- **A session you interrupted now reads as waiting on you, not as still working.** In a repository
  that names a presence command, pressing Esc in the middle of a turn and then typing nothing left
  the session reporting `working` for as long as it stayed open, so a repository that flags
  sessions gone quiet while working raised a false alarm about a session that was only waiting for
  its person. Claude Code runs no hook at all when a turn is interrupted: not the finished-turn
  hook, and not the idle prompt either, which only follows a turn that finished on its own (3.55.0
  assumed the idle prompt covered it). Now the session's keeper, the small background process that
  already checks on the session every 10 seconds, looks at the end of the session's transcript
  while the session reports `working`. When the last thing in the conversation is Claude Code's own
  note that the person interrupted, whether Claude was writing or running a tool, the session
  reports `waiting`, usually within 40 seconds, and drops the interrupted tool call from
  `PRESENCE_BUSY_SINCE`. The same covers a permission prompt refused within its first few seconds,
  which also ends the turn without a hook. Your next prompt reports `working` again, and one
  interrupt is never applied twice. It never guesses: an interrupt from before the session's latest
  prompt, anything said in the conversation after it, a transcript that is missing, unreadable or
  still being written, or a session that is not `working` changes nothing. If you type a local
  command such as `/model` within ten seconds of the interrupt, the session reports `waiting` about
  a minute after that command instead, when Claude Code shows its idle prompt.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.56.0 @ c36af8a, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.56.0 | tokens@devstride--v3.56.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,097 | 10,699 | 32,097 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,592 | 8,198 | 24,592 | 8,198 | +0 | 8,198 |
| skills/doctor/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,991 | 7,997 | 23,991 | 7,997 | +0 | 7,999 |
| skills/review/SKILL.md | 23,971 | 7,991 | 23,971 | 7,991 | +0 | 7,999 |
| skills/release/SKILL.md | 18,139 | 6,047 | 18,139 | 6,047 | +0 | 6,049 |
| skills/rebalance/SKILL.md | 17,850 | 5,950 | 17,850 | 5,950 | +0 | 5,950 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,708 | 2,236 | 6,708 | 2,236 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,299 | 2,100 | 6,299 | 2,100 | +0 | 2,100 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,580 | 1,860 | +0 | 1,860 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 271,721 | 90,581 | 271,721 | 90,581 | +0 | |

## [3.56.0] — 2026-11-12

### Changed

- **Every item an agent picks up puts its plan on the Active Agents board, and a finished plan
  comes off.** Until now `build-item` placed the root it was given once per run and never took
  anything off. Now, at each item it picks up, it works out which plan the item belongs to and
  makes sure that plan is on the board, without asking: a `--board-root` argument for the run,
  else the nearest item whose description carries the line **Active Agents root:** this item,
  else the nearest item at the level the new `activeAgents.rootLevel` setting names (by default
  the level directly above the release unit; matched case-insensitively), else the run's plan
  root. A plan someone took off by hand comes back at the next pickup. After each merge and when
  the run ends, a plan with nothing left to build goes back to the board it came from (named in
  the placement comment, which now records that board's id), or off every board when that board
  is gone; the removal is commented. A root placed by an earlier version, whose comment names no
  board id, comes off every board. The tag is untouched: it still follows the repository's
  claims.
- **Setup and doctor always look for the board.** With no `activeAgents` block, `doctor` (and a
  plain `setup` run) now report whether an **Active Agents** board exists but is not adopted, or
  does not exist, as INFO with `/devstride:setup agents` as the fix; neither is a failure. With a
  block, doctor adds three checks: a `rootLevel` that names no level above the leaves (FAIL), a
  finished plan still on the board (FAIL, reported only: move it back by hand, or run
  `/devstride:build-item <root> --board-root <root>` yourself, whose exit takes it off), and the shared view (INFO only: none, more than one, or a starting column
  not shown).
- **The starting view adds Pull Requests and is adopted before it is created.** `setup agents`
  now adopts an existing shared board table view named "Active Agents" or starting "Active
  Agent" (the one saved most often when there are several; the rest are reported for you to
  remove, never deleted), and otherwise creates one with Item, Status, Progress, Priority, Pull
  Requests and Tags through the DevStride connection's view tools, reading it back to confirm.
  It no longer copies another view's saved format, so the "no view to learn from" owner step is
  gone. An adopted view's columns are never changed.
- `active-agents.py` gains `resolve-root`, `comment`, `came-from`, `settle` and `pick-view`;
  `classify` gains the no-block board scan, `root-level`, `done-on-board` and `view`, and every
  finding now carries its `severity`. Tested in `scripts/tests/active-agents.sh`.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.55.0 @ 5df878a, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.55.0 | tokens@devstride--v3.55.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,100 | 10,700 | 32,097 | 10,699 | -1 | 10,700 |
| skills/plan/SKILL.md | 24,592 | 8,198 | 24,592 | 8,198 | +0 | 8,198 |
| skills/doctor/SKILL.md | 23,988 | 7,996 | 23,998 | 8,000 | +4 | 8,000 |
| skills/build-item/SKILL.md | 23,953 | 7,985 | 23,991 | 7,997 | +12 | 7,999 |
| skills/review/SKILL.md | 23,971 | 7,991 | 23,971 | 7,991 | +0 | 7,999 |
| skills/release/SKILL.md | 18,139 | 6,047 | 18,139 | 6,047 | +0 | 6,049 |
| skills/rebalance/SKILL.md | 17,850 | 5,950 | 17,850 | 5,950 | +0 | 5,950 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,708 | 2,236 | 6,708 | 2,236 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,299 | 2,100 | 6,299 | 2,100 | +0 | 2,100 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,580 | 1,860 | +0 | 1,860 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 271,676 | 90,566 | 271,721 | 90,581 | +15 | |

## [3.55.0] — 2026-11-11

### Added

- **Your repository can name a session that nobody named, and Claude Code shows that same name.**
  A new config key, `session.titleCommand` (off by default), names a command the plugin runs at
  each prompt and whenever a session starts, resumes or is forked. Whatever the command prints on
  its first line becomes the session's own title, exactly as if someone had typed `/rename`, so
  the session list, the status line and anything else that reads Claude Code's name for the
  session all agree. A name a person chose with `--name` or `/rename` is never replaced: the
  plugin only changes a title it set itself, or one the command marks as a person's request with
  a second line reading `replace`. The command gets the prompt on standard input (at most 8 KB),
  the session's id and its current title, and has 3 seconds; if it fails, is slow or prints
  nothing, the session's name stays as it is and the prompt goes ahead. Claude Code only takes a
  new title at a prompt, a start, a resume or a fork, so a rename lands at the session's next
  prompt, never in the middle of a turn.

### Changed

- **Session presence now tells "waiting on you" apart from "busy in one long step".** In a
  repository that names a presence command, a session that asks you a question, shows a plan for
  approval, or sits at a permission or MCP prompt now reports `waiting`, the same as a finished
  turn; before, it kept reporting `working` until the turn ended. The idle prompt Claude Code shows
  about a minute after a finished turn or an interrupt (Esc fires no hook of its own) also reports
  `waiting`. Activity is now stamped when each tool call starts as well as when it ends, and a
  failed tool call counts too, so one long command no longer looks idle the whole time it runs.
  The command receives a new variable, `PRESENCE_BUSY_SINCE`: when the session is inside one tool
  call, or finished its turn while its own background work (a test run, a background helper)
  is still running, it holds when that started, in epoch milliseconds; otherwise it is empty. A
  finished turn with background work still running reports `working`, not `waiting`. A turn that
  ends on an API error, such as a usage limit, stamps no activity and keeps reporting `working`,
  so a repository can still tell that it has stopped. Nothing changes for a repository without a
  presence command; the extra hook on each tool call returns at once there. Two known gaps, both
  limits of Claude Code's hooks: after you approve a permission prompt the session reads `waiting`
  until that command finishes, and after an interrupt it reads `working` for about a minute.

- **The status line shows the name your repository gives the session, not a title Claude Code
  made up.** When the repository sets `session.nameCommand`, the Session segment (☻) now always
  shows that command's name. Before, once Claude Code generated its own summary title for a
  session, the bar showed that title, while everything else that used the repository's command
  still showed the repository's name, so the same session went by two names. When the session is
  renamed, the bar now looks the name up again right away instead of waiting up to 10 seconds. A
  repository without `session.nameCommand` keeps today's behaviour: the bar shows the name or title
  Claude Code has.

### Fixed

- **A reviewed epic counts as reviewed whatever its merge is titled.** The release's train check
  lets migrations and deploy configuration through only inside an epic whose pull request was
  reviewed and merged onto the train. It used to recognise that pull request only from GitHub's
  default merge title ("Merge pull request #N from ..."), so an epic merged under a custom title
  was treated as unreviewed work and its migrations were refused. The check now asks GitHub which
  pull request the merge commit belongs to, and accepts only a merged pull request whose merge
  commit is exactly that commit. The default title is read only when GitHub cannot be asked (no
  `gh`, a network error, a commit GitHub does not hold). Everything else is unchanged: the pull
  request must still be confirmed as merged onto the train from an epic or plan branch and carry
  the settled-review proof, and anything the check cannot confirm is still checked file by file
  and refused.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.54.0 @ 5df7b00, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.54.0 | tokens@devstride--v3.54.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,100 | 10,700 | 32,100 | 10,700 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,592 | 8,198 | 24,592 | 8,198 | +0 | 8,198 |
| skills/doctor/SKILL.md | 23,973 | 7,991 | 23,988 | 7,996 | +5 | 7,996 |
| skills/review/SKILL.md | 23,971 | 7,991 | 23,971 | 7,991 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,953 | 7,985 | 23,953 | 7,985 | +0 | 7,985 |
| skills/release/SKILL.md | 18,139 | 6,047 | 18,139 | 6,047 | +0 | 6,049 |
| skills/rebalance/SKILL.md | 17,850 | 5,950 | 17,850 | 5,950 | +0 | 5,950 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,708 | 2,236 | 6,708 | 2,236 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,299 | 2,100 | 6,299 | 2,100 | +0 | 2,100 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,580 | 1,860 | +0 | 1,860 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 271,661 | 90,561 | 271,676 | 90,566 | +5 | |

## [3.54.0] — 2026-11-11

### Changed

- **The status line always comes from the plugin version your session has loaded, and a plugin
  release no longer changes a file in your repository.** Until now `setup` copied the whole status
  line into the repository as `.claude/statusline.sh`, and the session-start hook brought that copy
  forward after each release that changed the bar. The hook does not run on `/reload-plugins`, and
  it deliberately leaves a committed file alone on the base branch, a detached checkout and
  protected branches, so after such a release the bar stayed old until someone refreshed the copy
  and committed it. Now the repository commits a small launcher under the same name. Each time the
  bar is drawn, the launcher finds the plugin copy this session has loaded and runs the status
  line that copy ships. After `/devstride:update` and `/reload-plugins` the new bar appears by
  itself at your next prompt: no modified file, nothing to commit. Two sessions on different
  plugin versions each show their own. Your `statusLine` setting stays exactly as it is, including
  a command that runs `.claude/statusline.sh` and then a script of your own.
  **The one-time move.** A repository that already has the copy is moved by the session-start hook
  the first time a session starts on a work branch (or by `doctor`, which now reports a copy and
  offers the move): the hook replaces the copy with the launcher, keeps the old file as
  `devstride/statusline.bak` in the git directory, and asks you to commit it. Commit and merge it
  once and every checkout has it. The rules are the ones the refresh always had: a file whose
  `managed` line you deleted is yours and is never touched, `statusLine.autoUpdate: false` switches
  the hook off, and a committed file is not rewritten on the base branch, a detached checkout or a
  protected branch, where the old copy keeps working until the launcher arrives by a pull.
  Sessions still running an older plugin leave the launcher alone: it carries a marker of its own
  that they do not take for a copy. `setup` writes the launcher for a new repository.
  **When no plugin can be found** (the plugin is not installed for this person, or its files are
  gone) the launcher shows a plain line with the directory and the branch instead of an empty bar.
  Because the launcher always shows something, a bar alone no longer proves the plugin's status
  line ran: `bash .claude/statusline.sh --which` prints the plugin copy whose status line drew
  the bar, and nothing when the bar is only the plain line (no copy found, or its status line
  failed or printed nothing). `setup` and `doctor` pass a status line only when that answer
  names a plugin copy and the bar is not empty, and `doctor` refuses to remove a personal
  `statusLine` setting until the shared launcher passes the same test. `doctor` warns only about a
  leftover full copy; a file whose `managed` line you deleted is reported as yours, with no
  warning, and `doctor` does not offer the personal-setting cleanup beside it.
  **What the launcher trusts.** The session's record and the launcher's own one-minute note of
  where the plugin is both name a script that then runs, so the launcher reads them only when
  their folder and the file are your own, are not links, and cannot be written by anyone else.
  Anything else is ignored and the next place is tried.
  The session-start record's `statusLine` value names a launcher as `launcher-<n>`, for example
  `updated:3.48.0:launcher-1` for the move and `held:3.48.0:launcher-1` for a copy waiting on a
  work branch. Maintainers: `statusline.sh` no longer carries a `managed` marker and a release no
  longer raises one; only a change to the launcher itself raises the launcher's own number.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.53.0 @ 396944b, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.53.0 | tokens@devstride--v3.53.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,100 | 10,700 | +1 | 10,700 |
| skills/plan/SKILL.md | 24,592 | 8,198 | 24,592 | 8,198 | +0 | 8,198 |
| skills/review/SKILL.md | 23,971 | 7,991 | 23,971 | 7,991 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,972 | 7,991 | 23,973 | 7,991 | +0 | 7,992 |
| skills/build-item/SKILL.md | 23,953 | 7,985 | 23,953 | 7,985 | +0 | 7,985 |
| skills/release/SKILL.md | 18,139 | 6,047 | 18,139 | 6,047 | +0 | 6,049 |
| skills/rebalance/SKILL.md | 17,850 | 5,950 | 17,850 | 5,950 | +0 | 5,950 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,708 | 2,236 | 6,708 | 2,236 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,299 | 2,100 | 6,299 | 2,100 | +0 | 2,100 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,580 | 1,860 | +0 | 1,860 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 271,655 | 90,560 | 271,661 | 90,561 | +1 | |

## [3.53.0] — 2026-11-11

### Changed

- **The merge gate refuses a merge onto the release train that would carry a migration or deploy
  configuration without its review proof.** When a pull request's base is the configured release
  train (`releaseTrain.branch`) and any file it changes, by new or old name, matches
  `release.releaseBranchFixExclusions`, `merge-gate.py` now prints `MERGE` only if the head carries
  the settled review's `devstride/reviewed` proof for that pull request into that base (the same
  `reviewed-status.py verify` the release's train check uses). With no proof it refuses and prints
  the exact `post` command, pinned to the repository and still valid because the pull request is
  open. A proof GitHub cannot read is an `ERROR`. A head that is not an epic or plan integration
  branch is refused even with a proof, because the train check would refuse it anyway. Before, a reviewed pull request could merge onto the train without
  its proof. Nothing complained until the next release's train check refused the unit's
  migrations, usually unattended and hours later, when a merged pull request can no longer take a
  proof. `review` treats `NOT POSTED` for such a pull request as a stop before the merge instead of
  degradation. The gate reads the consuming repository's `.claude/ds-config.json` (new `--config`
  to name another). It must run in a checkout of the repository it inspects, or be given
  `--config`: outside one it is now an `ERROR` instead of a silent pass. A checkout with no config,
  or a config with no train, leaves the rule doing nothing.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.52.0 @ cd96ddc, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.52.0 | tokens@devstride--v3.52.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,592 | 8,198 | 24,592 | 8,198 | +0 | 8,198 |
| skills/doctor/SKILL.md | 23,972 | 7,991 | 23,972 | 7,991 | +0 | 7,992 |
| skills/review/SKILL.md | 23,971 | 7,991 | 23,971 | 7,991 | +0 | 7,999 |
| skills/build-item/SKILL.md | 23,953 | 7,985 | 23,953 | 7,985 | +0 | 7,985 |
| skills/release/SKILL.md | 18,139 | 6,047 | 18,139 | 6,047 | +0 | 6,049 |
| skills/rebalance/SKILL.md | 17,850 | 5,950 | 17,850 | 5,950 | +0 | 5,950 |
| skills/ultracode-build/SKILL.md | 14,973 | 4,991 | 14,973 | 4,991 | +0 | 4,991 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,708 | 2,236 | 6,708 | 2,236 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,299 | 2,100 | 6,299 | 2,100 | +0 | 2,100 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,580 | 1,860 | +0 | 1,860 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 271,655 | 90,560 | 271,655 | 90,560 | +0 | |

## [3.52.0] — 2026-11-11

### Added

- **One "Needs you" list: a run nobody is watching writes a judgement call down and moves on,
  instead of sitting idle on it.** A repository switches it on by naming a tracker tag in
  `.claude/ds-config.json` under the new `needsYou` block: `needsYou.label` (the tag),
  `needsYou.view` (optional: the saved view of that tag, only ever quoted to people) and
  `needsYou.fallbackItem` (optional: the item that holds an entry belonging to no item, such as a
  release). The tracker cannot prove who wrote a reply, so a reply is never an authorization, and
  there are two kinds of entry. A **choice** is a judgement call whose every option the run may
  already take by its existing rules: the comment mentions the plan's owner, asks in one plain
  line, recommends a lettered option and ends `Needs you: open`. The next `build-item` run under
  that plan takes a reply only when it comes from the plan owner's account and is just one of the
  letters; it records the letter in the thread before acting and removes the tag. It never carries
  out an option's wording as read from the tracker: when it reaches the question again it lists its
  options afresh and takes the letter only if that option still stands, else it asks again, saying
  the options changed. A choice is queued only by `build-item` on an item it is building; a
  release, a stop before any item is chosen, and anything on the fallback item are notices. A
  paused story resumes on its own unmerged branch, found in git by the item number, never from
  tracker text. Any other text in a reply is ignored and named in the run's report. A **notice**
  (`Needs you: in a session`) covers everything that is the owner's own yes: a production merge,
  approving a migration, waiving a check, taking over another session's work, anything destructive
  or touching production. No skill acts on a reply to a notice; it only makes the wait visible, and
  is closed once the action was taken in a session or no longer applies. Whether anyone is there to
  answer is decided by the top-level run; an attended run asks in the conversation as before. The
  run that queued an entry skips that item and carries on, never waiting on it or reminding. An
  unattended release that stops before its merge still sends its one notification and waits; it
  adds a notice and nothing else changes. When the tracker cannot be reached, the tag is missing or
  a write is refused, the run says so once and stops that item as before. Without `needsYou.label`
  nothing changes. The rule lives in one new contract,
  `skills/build-item/references/needs-you.md`, cited once each by `build-item`, `ultracode-build`,
  `review`, `release` and `doctor`.
- **`doctor config` reports whether the Needs-you list is on**, its tag and view, and warns when
  the tracker has no tag of that name or the fallback item cannot be found. It writes nothing.

### Changed

- **Budgets.** `release` 5,995 → 6,049 and `ultracode-build` 4,946 → 4,991 for their one-sentence
  citations; `auto-start.md`, `config-defaults.md` and the generated `seam-registry.md` for the new
  keys; the three composed paths that load those bodies by the same amounts. `build-item`, `review`
  and `doctor` gained their citation inside their existing budgets, by dropping duplicated
  rationale pointers and descriptive wording, no rule.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.51.0 @ 1f331c8, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.51.0 | tokens@devstride--v3.51.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,592 | 8,198 | 24,592 | 8,198 | +0 | 8,198 |
| skills/review/SKILL.md | 23,980 | 7,994 | 23,971 | 7,991 | -3 | 7,999 |
| skills/doctor/SKILL.md | 23,974 | 7,992 | 23,972 | 7,991 | -1 | 7,992 |
| skills/build-item/SKILL.md | 23,881 | 7,961 | 23,953 | 7,985 | +24 | 7,985 |
| skills/release/SKILL.md | 17,982 | 5,994 | 18,139 | 6,047 | +53 | 6,049 |
| skills/rebalance/SKILL.md | 17,850 | 5,950 | 17,850 | 5,950 | +0 | 5,950 |
| skills/ultracode-build/SKILL.md | 14,838 | 4,946 | 14,973 | 4,991 | +45 | 4,991 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,708 | 2,236 | 6,708 | 2,236 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,299 | 2,100 | 6,299 | 2,100 | +0 | 2,100 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,580 | 1,860 | +0 | 1,860 |
| skills/insert-defect/SKILL.md | 5,258 | 1,753 | 5,258 | 1,753 | +0 | 1,753 |
| skills/insert-story/SKILL.md | 4,581 | 1,527 | 4,581 | 1,527 | +0 | 1,527 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 271,302 | 90,442 | 271,655 | 90,560 | +118 | |

## [3.51.0] — 2026-11-11

### Added

- **Planning and build skills say when the session is not running the model and effort the
  repository expects, and ask once whether to switch.** A repository sets what it expects in
  `.claude/ds-config.json` under the new `sessionModels` block: `sessionModels.planning.model` and
  `sessionModels.planning.effort` for `plan`, `insert-story`, `insert-defect` and `rebalance`
  (defaults `fable` and `high`), `sessionModels.runner.model` and `sessionModels.runner.effort`
  for `build-item` and `ultracode-build` (defaults `opus` and `high`), and `sessionModels.check`
  (`false` switches the check off). When one of those skills starts in a session running something
  else, it says so in one line and asks once: switch, or carry on. Only the person can switch, so
  on "switch" it names the two commands to type (`/model <name>`, `/effort <level>`) and waits; on
  "carry on" it proceeds. It says nothing when the session matches or its model and effort are not
  known. A run driven by another skill, a loop or a scheduled prompt is never asked and never
  waits: it carries on and names the difference in its final report. Planning also says, in the
  same line and without asking, when the delivery profile in force is not `extended`. Helper agents
  keep their task-sized routing. The rule lives in one new contract,
  `skills/plan/references/session-models.md`, which each of the six skills cites.
- **The per-session record now holds the session's live model and effort.**
  `hooks/session-runtime.py` takes the model from the session-start payload when it carries one,
  the effort from a new `PreToolUse` hook (`seen`: one small local read before each tool call, no
  network, no subprocess, and a write only when the value changed), and both from the shipped
  status line, whose payload carries them live. Its new `models --role planning|runner` mode prints
  one JSON line, `{role, expected, running, verdict}`, with the verdict `match`, `mismatch`,
  `unknown` or `off`. A model alias matches a running id by family and never as a substring, a
  `[1m]` suffix is ignored, a full id matches the same model however it is reached (a provider prefix or version and a release date are ignored too), and `default`, `best` and `opusplan`
  cannot be compared, so they read as `unknown`. Every error reads as `unknown`.
- **`doctor config` reports the two expected models and efforts** with their source (configured or
  shipped default), and warns about a model name that is neither a documented alias nor a full
  `claude-…` id, or an effort outside the five levels. It checks the shape of a name only: which
  models an account offers cannot be read locally. The config validator accepts the new keys and
  rejects an effort outside `low`, `medium`, `high`, `xhigh`, `max`.

### Changed

- **The shipped status line passes its payload's model and effort to the session record.** The
  bar itself looks the same. A repository's managed copy picks the change up at the release that
  raises the file's `ds-statusline: managed` marker.
- **`doctor` body trimmed to make room:** the worked example beside "skip shell builtins" and the
  reason beside the `conventionsDoc` check are gone; both rules stay.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.50.0 @ 6640654, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.50.0 | tokens@devstride--v3.50.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,454 | 8,152 | 24,592 | 8,198 | +46 | 8,198 |
| skills/review/SKILL.md | 23,980 | 7,994 | 23,980 | 7,994 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,942 | 7,981 | 23,974 | 7,992 | +11 | 7,992 |
| skills/build-item/SKILL.md | 23,745 | 7,915 | 23,881 | 7,961 | +46 | 7,985 |
| skills/release/SKILL.md | 17,982 | 5,994 | 17,982 | 5,994 | +0 | 5,995 |
| skills/rebalance/SKILL.md | 17,712 | 5,904 | 17,850 | 5,950 | +46 | 5,950 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,838 | 4,946 | +61 | 4,946 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,708 | 2,236 | 6,708 | 2,236 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 6,299 | 2,100 | 6,299 | 2,100 | +0 | 2,100 |
| skills/comprehend-plan/SKILL.md | 5,580 | 1,860 | 5,580 | 1,860 | +0 | 1,860 |
| skills/insert-defect/SKILL.md | 5,120 | 1,707 | 5,258 | 1,753 | +46 | 1,753 |
| skills/insert-story/SKILL.md | 4,443 | 1,481 | 4,581 | 1,527 | +46 | 1,527 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 270,399 | 90,140 | 271,302 | 90,442 | +302 | |

## [3.50.0] — 2026-11-10

### Added

- **Planning skills accept an optional originating Service Desk ticket and link it to the item they
  create; `comprehend-plan` reports the tickets linked to a plan.** Pass `--ticket <ticket
  number>[,<ticket number>]` to `plan`, `create-story`, `create-defect`, `insert-story` or
  `insert-defect`. Each ticket is checked to be a Service Desk ticket (it has a requester) before
  the linked item is created, then linked with an `originating_ticket` relationship: `plan` links
  the plan root once, at the hierarchy sign-off; the other four link the item they create (a
  DEFERRED placement links nothing). The flag is taken out of the arguments first, so a ticket
  number is never read as the parent. A
  number that is not a ticket is named and skipped. On a DevStride that does not yet support the
  relationship, the skill says so once and carries on without the link, and never substitutes
  another relationship type; any other refusal is shown as the server worded it. The procedure
  lives in one new contract, `skills/plan/references/originating-ticket.md`, which each skill
  cites. `comprehend-plan` records each item's originating tickets and adds a **Linked tickets**
  section to its report: each ticket, its status and the plan item it is linked to, read-only.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.49.0 @ 064c6c9, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.49.0 | tokens@devstride--v3.49.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,079 | 8,027 | 24,454 | 8,152 | +125 | 8,152 |
| skills/review/SKILL.md | 23,980 | 7,994 | 23,980 | 7,994 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,942 | 7,981 | 23,942 | 7,981 | +0 | 7,985 |
| skills/build-item/SKILL.md | 23,745 | 7,915 | 23,745 | 7,915 | +0 | 7,985 |
| skills/release/SKILL.md | 17,982 | 5,994 | 17,982 | 5,994 | +0 | 5,995 |
| skills/rebalance/SKILL.md | 17,712 | 5,904 | 17,712 | 5,904 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,708 | 2,236 | +168 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 6,299 | 2,100 | +169 | 2,100 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,580 | 1,860 | +126 | 1,860 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 5,120 | 1,707 | +135 | 1,707 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,443 | 1,481 | +135 | 1,481 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 267,821 | 89,282 | 270,399 | 90,140 | +858 | |

## [3.49.0] — 2026-11-09

### Added

- **Soft shape targets for plans.** The delivery-profile contract has a new "Shape targets (soft)"
  table: how many stories an epic and how many epics a capability usually hold at each profile's
  grain (`prototype` 2–4 and 2–4, `standard` 3–8 and 3–7, `extended` 2–5 and 3–7), with the
  calibration behind them. They are starting points from one team's data, not knobs or override
  keys. `plan` quotes them with the grain when it proposes stories and asks once about merging an
  epic above its range; `plan`'s final review and `rebalance`'s report carry a shape-against-target
  line. Nothing refuses or blocks a plan for missing a range.
- **`scripts/tests/profile-default.sh`** checks that the contract, every skill that resolves a
  profile, setup, doctor, the config registry and the README name the same default, that an
  unknown or retired value still falls back to `standard`, and that the shape targets stay a soft
  table.

### Changed

- **The shipped default delivery profile is now `extended`** (it was `standard`). It reaches only a
  repository whose `.claude/ds-config.json` has no `profile` key: its next plan is cut at the larger
  grain, about a release-unit-day per story, with the shape targets in the planning summary, and its
  one-off items and plans without a `Delivery profile:` marker build and review at `extended`'s size
  knobs (up to four understand readers; merge review may widen to HIGH-RISK). Every
  safety knob, fix floor and floor is unchanged, because `extended` already uses `standard`'s, and
  so are the three keys setup writes from the profile. A repository that wants the previous default
  sets `"profile": "standard"`. An explicit `profile`, a plan root's `Delivery profile:` marker and
  a profile word in a skill's arguments are untouched, plans already sliced are not re-sliced, and
  an unknown or retired value (`enterprise`) still reads as `standard`, said out loud.
- **Setup and doctor say which default is in force.** Setup's profile question offers `extended`
  first, as the default, and on a config with no `profile` key says that the default moved and
  that `standard` keeps the finer grain. Doctor reports an absent key as `profile: extended — key
  absent, shipped default`, with the one-key way back; the explanation lives in
  `skills/doctor/references/silent-failures.md` and `skills/setup/references/config-defaults.md`.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.48.0 @ ddd52ec, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.48.0 | tokens@devstride--v3.48.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,079 | 8,027 | -5 | 8,040 |
| skills/review/SKILL.md | 23,995 | 7,999 | 23,980 | 7,994 | -5 | 7,999 |
| skills/doctor/SKILL.md | 23,945 | 7,982 | 23,942 | 7,981 | -1 | 7,985 |
| skills/build-item/SKILL.md | 23,745 | 7,915 | 23,745 | 7,915 | +0 | 7,985 |
| skills/release/SKILL.md | 17,984 | 5,995 | 17,982 | 5,994 | -1 | 5,995 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,712 | 5,904 | -4 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 267,868 | 89,298 | 267,821 | 89,282 | -16 | |

## [3.48.0] — 2026-11-09

### Added

- **The status line names the session.** A new Session segment (☻, key `session`) on the second
  line shows this session's name, right after the plugin version, so two terminals side by side say
  which agent is which. It reads the status-line payload's `session_name` (a session started with
  `--name` or renamed), else the first line of a new config key, `session.nameCommand`: a
  repository's own command for naming sessions, run from the repository root with
  `CLAUDE_CODE_SESSION_ID` exported. The command runs out of band and is cached for about 10
  seconds under `$TMPDIR`, so the first draw of a new session can lack the segment for a moment.
  Nothing is written to the plugin directory or the repository. No name and no command means no
  segment, and `statusLine.hiddenSegments: ["session"]` hides it. The managed status-line marker is
  raised, so installed copies are brought forward at the next session start.
- **The release clearance records the holder's session name.** `claim`, a renewing claim and
  `adopt` store an optional `session` display name beside the holder:
  `CLEARANCE_SESSION_NAME` when a repository wrapper sets it, else the claim session name. It is
  cleaned (no control characters or `|`, at most 64 characters), kept by heartbeats, carried in
  `status --json`, and shown in the human status line as `held by <user> on <machine> (session
  <name>)`. `status --short` is unchanged. It is display only: the holder still decides who holds
  the clearance, and older records without it read as before. The DevStride store's claim
  `sessionName` follows the same rule.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.47.0 @ 9881ad1, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.47.0 | tokens@devstride--v3.47.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/review/SKILL.md | 23,995 | 7,999 | 23,995 | 7,999 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,955 | 7,985 | 23,945 | 7,982 | -3 | 7,985 |
| skills/build-item/SKILL.md | 23,745 | 7,915 | 23,745 | 7,915 | +0 | 7,985 |
| skills/release/SKILL.md | 17,984 | 5,995 | 17,984 | 5,995 | +0 | 5,995 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 267,878 | 89,301 | 267,868 | 89,298 | -3 | |

## [3.47.0] — 2026-11-09

### Changed

- **The merge gate reads the checks last.** `skills/pr/scripts/merge-gate.py` now reads and judges
  everything that is not a check first (the pull request's state, review threads, rulesets, classic
  protection, the base compare and the classic rule), then the head's checks (the run listing, the
  pull request again with its check rollup, and the run listing again), then the test merge
  commit's when GitHub holds one, and gives its verdict with no further read. GitHub does not
  re-check required checks at an `--admin` merge, so a check that turns red after the gate read it
  is not seen; for the head's checks that window was every read after them (about 2.4 seconds) and
  is now one run listing, plus the test merge commit's three reads when there is one. It is
  narrowed, not closed: only GitHub enforcing the checks at merge time (auto-merge or a merge
  queue) closes it.
  The two readings of the pull request must agree (state, draft, head, base, merge state, review
  decision, test merge commit), or the gate reads everything afresh, and refuses if it keeps
  changing. Replayed over the last 32 merged devstride pull requests: the same verdict as before on
  every one, with and without `--all-green`.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.46.0 @ 0343736, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.46.0 | tokens@devstride--v3.46.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/review/SKILL.md | 23,995 | 7,999 | 23,995 | 7,999 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,955 | 7,985 | 23,955 | 7,985 | +0 | 7,985 |
| skills/build-item/SKILL.md | 23,745 | 7,915 | 23,745 | 7,915 | +0 | 7,985 |
| skills/release/SKILL.md | 17,984 | 5,995 | 17,984 | 5,995 | +0 | 5,995 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 267,878 | 89,301 | 267,878 | 89,301 | +0 | |

## [3.46.0] — 2026-11-09

### Added

- **Honest estimates of when work will be live.** Agents no longer give a clock time or a duration
  for when work will be live before it has landed on the release train or the release source (for
  an epic, before its release pull request merges); they say which steps remain. Once work lands,
  the new `skills/release/scripts/estimate.py quote` gives a range with a confidence (for example
  "live between 12:45 PM and 4:45 PM CST, 8 in 10 chance"), measured from the last 14 days of the
  repository's own git history: every landing, when it reached the production branch, and the ones
  still waiting. The range is conditional on how long the work has already waited, so a quote asked
  for later is still honest. With too little history it gives no range rather than a guess. The
  quote is posted on the item as a comment with a machine-readable token, and when a release's
  deploy is confirmed each shipped item's quote is scored (inside the range, early or late, by how
  many minutes) on the item too, so accuracy can be reported. `estimate.py backtest` replays the
  method over recent history and says how many quotes would have been right. New setting
  `release.estimates.deployMinutes` (default 0): the time from the production merge to live.
  Contract: `skills/release/references/estimates.md`.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.45.0 @ d129a1a, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.45.0 | tokens@devstride--v3.45.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/review/SKILL.md | 23,995 | 7,999 | 23,995 | 7,999 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,955 | 7,985 | 23,955 | 7,985 | +0 | 7,985 |
| skills/build-item/SKILL.md | 23,677 | 7,893 | 23,677 | 7,893 | +0 | 7,985 |
| skills/release/SKILL.md | 17,984 | 5,995 | 17,984 | 5,995 | +0 | 5,995 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 267,810 | 89,279 | 267,810 | 89,279 | +0 | |

## [3.45.0] — 2026-11-09

### Added

- **A release backstop: work that has waited too long on the release train gets released.**
  Releases still start whenever work is ready; nothing here delays or limits them. The new
  `release.backstop` setting adds a check meant to run on a schedule (`/devstride:release
  backstop`, by hand or from a scheduled session; a dispatcher can run
  `skills/release/scripts/backstop.py due` directly). It starts a release only when the oldest
  landing on the train has waited longer than `maxWaitMinutes` (default 120, at most 1440,
  measured from the landing's merge time in git), no release is in progress (no open release pull
  request, and the release clearance free when one is configured), and no release hold applies.
  Otherwise it does nothing and says why. Machines checking at the same time for the same waiting work compete for
  one claim, so only one of them starts the release; if that release stops early, the backstop
  tries again at most once per `maxWaitMinutes` while the work still waits. `mode` is `off` by default.
  `shadow` records in the claims store what the check would have started and changes nothing.
  `live` starts the release through the same path as an automatic start, and is meant to be
  switched on only after the shadow records have been checked. The setting needs a `claims` block,
  and `doctor` reports a backstop without one as an error.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.44.3 @ 2925d1e, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.44.3 | tokens@devstride--v3.44.3 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/review/SKILL.md | 23,995 | 7,999 | 23,995 | 7,999 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,955 | 7,985 | 23,955 | 7,985 | +0 | 7,985 |
| skills/build-item/SKILL.md | 23,677 | 7,893 | 23,677 | 7,893 | +0 | 7,985 |
| skills/release/SKILL.md | 18,000 | 6,000 | 17,984 | 5,995 | -5 | 5,995 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 267,826 | 89,284 | 267,810 | 89,279 | -5 | |

## [3.44.3] — 2026-11-08

### Fixed

- **A release no longer gives up its clearance hand-back or heartbeat while its own keeper is
  still stamping the clearance.** When the store turned a change away but the clearance had not
  visibly moved yet, the built-in providers retried twice straight away and then stopped with an
  error; on a fast machine that took about a tenth of a second, so the session's own keeper
  landing a stamp at that moment could fail `release` or `heartbeat`. They now wait a little
  longer before each retry (a quarter second, doubling, close to four seconds in all) and only
  then report the store's refusal.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.44.2 @ ba7f577, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.44.2 | tokens@devstride--v3.44.2 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/review/SKILL.md | 23,995 | 7,999 | 23,995 | 7,999 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,955 | 7,985 | 23,955 | 7,985 | +0 | 7,985 |
| skills/build-item/SKILL.md | 23,677 | 7,893 | 23,677 | 7,893 | +0 | 7,985 |
| skills/release/SKILL.md | 18,000 | 6,000 | 18,000 | 6,000 | +0 | 6,000 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 267,826 | 89,284 | 267,826 | 89,284 | +0 | |

## [3.44.2] — 2026-11-08

### Changed

- **The release skill's main file is shorter; how each step is done now lives in two references it
  reads when it reaches them.** `skills/release/SKILL.md` keeps the order of the steps, each step's
  outcome lines and the hard floors, and drops from about 8,000 to about 6,000 tokens, well under
  its 8,000-token ceiling. The release pull request's body and how the release review is run
  (steps 1 to 2c) moved to `references/release-pr.md`, read before step 1; what the owner's
  go-ahead recap carries, what is checked on the yes, and how the merge and deploy are confirmed
  (steps 4 and 5a) moved to `references/merge-and-deploy.md`, read before step 4. Text that only
  repeated the clearance, release-branch and documentation references was removed. Release
  behaviour is unchanged: every rule, condition and verdict is still read on the same run.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.44.1 @ b1b211e, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.44.1 | tokens@devstride--v3.44.1 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/review/SKILL.md | 23,995 | 7,999 | 23,995 | 7,999 | +0 | 7,999 |
| skills/doctor/SKILL.md | 23,955 | 7,985 | 23,955 | 7,985 | +0 | 7,985 |
| skills/build-item/SKILL.md | 23,677 | 7,893 | 23,677 | 7,893 | +0 | 7,985 |
| skills/release/SKILL.md | 23,947 | 7,983 | 18,000 | 6,000 | -1983 | 6,000 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 273,773 | 91,267 | 267,826 | 89,284 | -1983 | |

## [3.44.1] — 2026-11-08

### Fixed

- **A local review engine can no longer hang waiting on its input.** Every launch of
  `review.localCommand` or `review.localAssistCommand` now redirects stdin, from the prompt file or
  `/dev/null`. A launch that inherited the session's stdin could wait forever for input that never
  closed, using no CPU and printing nothing, which looks like a slow review rather than a stuck one.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.44.0 @ 9ad2893, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.44.0 | tokens@devstride--v3.44.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/review/SKILL.md | 23,991 | 7,997 | 23,995 | 7,999 | +2 | 7,999 |
| skills/doctor/SKILL.md | 23,955 | 7,985 | 23,955 | 7,985 | +0 | 7,985 |
| skills/release/SKILL.md | 23,947 | 7,983 | 23,947 | 7,983 | +0 | 7,983 |
| skills/build-item/SKILL.md | 23,677 | 7,893 | 23,677 | 7,893 | +0 | 7,985 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 273,769 | 91,265 | 273,773 | 91,267 | +2 | |

## [3.44.0] — 2026-11-08

### Added

- **Presence reports say when a session last did anything, so a hung session can be told from a
  busy one.** A new hook after every tool use stamps the session's last activity, and every
  presence report now carries it as `PRESENCE_ACTIVE_AT` (epoch milliseconds of the last start,
  prompt, tool use or finished turn; empty from older records). The keeper beats while the
  session's process lives, so a hung turn still beats: a `working` report whose last activity is
  long past is hung, or in one long command (activity is stamped after a tool use, not before). A tool use in a session reported as `waiting` (a turn a
  notification started, with no prompt) now reports `working`. `story-claims.md` notes that a
  repository's presence command may keep story claims alive while the session is active and
  release them at its end.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.43.0 @ eb2b3b9, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.43.0 | tokens@devstride--v3.43.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/review/SKILL.md | 23,991 | 7,997 | 23,991 | 7,997 | +0 | 7,997 |
| skills/doctor/SKILL.md | 23,955 | 7,985 | 23,955 | 7,985 | +0 | 7,985 |
| skills/release/SKILL.md | 23,947 | 7,983 | 23,947 | 7,983 | +0 | 7,983 |
| skills/build-item/SKILL.md | 23,677 | 7,893 | 23,677 | 7,893 | +0 | 7,985 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 273,769 | 91,265 | 273,769 | 91,265 | +0 | |

## [3.43.0] — 2026-11-08

### Changed

- **Every claim names its machine and session the same way.** Story claims no longer ask the agent
  for "the short hostname": a new helper, `skills/build-item/scripts/claim_record.py`, prints the
  machine, the session's own name and a payload with the same four keys every time (`sessionId`,
  `checkout`, `branch`, `pluginVersion`, null when unknown), and `story-claims.md` § The record has
  the agent pass them verbatim on every claim and the payload on every heartbeat. The machine is
  `DEVSTRIDE_MACHINE_NAME` when a repository's machine setup recorded it, else the hostname without
  `.local`, lower-cased with other characters turned to hyphens — the spelling the product's own
  command line uses. Release clearance and the presence hook use the same machine name (so
  `PRESENCE_MACHINE` and a clearance record's `machine` may change spelling), and a DevStride
  clearance claim or adoption now carries the session name. The session name is read from Claude
  Code's own session record (under `CLAUDE_CONFIG_DIR` when set), else `DEVSTRIDE_SESSION`.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.42.0 @ bb87ba3, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.42.0 | tokens@devstride--v3.42.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/review/SKILL.md | 23,991 | 7,997 | 23,991 | 7,997 | +0 | 7,997 |
| skills/doctor/SKILL.md | 23,955 | 7,985 | 23,955 | 7,985 | +0 | 7,985 |
| skills/release/SKILL.md | 23,947 | 7,983 | 23,947 | 7,983 | +0 | 7,983 |
| skills/build-item/SKILL.md | 23,677 | 7,893 | 23,677 | 7,893 | +0 | 7,985 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 273,769 | 91,265 | 273,769 | 91,265 | +0 | |

## [3.42.0] — 2026-11-08

### Added

- **Every running session reports itself, not only the ones holding a claim.** A repository that
  names a presence command in `.claude/ds-config.json` (`presence.command`, with an optional
  `presence.intervalMinutes`, default 5) gets one report per session from the plugin's hooks: at
  session start, on prompts, when a turn finishes and Claude waits for its person, and at session
  end (with its reason, such as `clear`). A small detached keeper per session reports every
  interval while the session's Claude Code process lives, so a session working through one long
  turn stays visible, and reports `end` (reason `gone`) when that process is killed or crashes.
  Each report runs the repository's own command with the event, the state (`starting`, `working`,
  `waiting`, `ended`), the session id, machine, checkout, branch, the item number the branch
  carries, the plugin version and the interval in its environment. The plugin contacts no tracker
  itself and changes nothing when the block is absent. New hook: `hooks/presence.py` (fails open,
  prints nothing); contract: `skills/setup/references/session-presence.md`.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.41.0 @ 4a77b54, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.41.0 | tokens@devstride--v3.41.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/review/SKILL.md | 23,991 | 7,997 | 23,991 | 7,997 | +0 | 7,997 |
| skills/doctor/SKILL.md | 23,955 | 7,985 | 23,955 | 7,985 | +0 | 7,985 |
| skills/release/SKILL.md | 23,947 | 7,983 | 23,947 | 7,983 | +0 | 7,983 |
| skills/build-item/SKILL.md | 23,677 | 7,893 | 23,677 | 7,893 | +0 | 7,985 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 273,769 | 91,265 | 273,769 | 91,265 | +0 | |

## [3.41.0] — 2026-11-08

### Added

- **The item's author hears when a change could cost money, cut someone off or break a caller.**
  Once per item, on the final reviewed diff and before the merge, `build-item` checks for four
  consequences: new billable infrastructure, removing something callers still use, removing
  someone's access, and a change that could break a published interface (an API, webhook, tool,
  command or documented URL). Each finding names its category, the file and the changed lines, and
  one plain sentence on who or what is affected. When there is one, the loop posts an internal
  DevStride comment on the item that @-mentions the item's creator, and puts a line in the run's
  recap. It is a notice, not a gate: the build, review, merge and release carry on. A new
  dependency-free helper, `skills/build-item/scripts/consequence-notices.py`, keeps the parts that
  must not rest on judgment:
  - it refuses a finding whose file and lines the diff did not change;
  - it renders the comment;
  - it posts nothing when the same notice is already on the item;
  - it withdraws an earlier notice the final change no longer supports.
  An epic's release checks the release unit too. The production release (steps 4 and 6) and the
  epic release recap repeat every notice the release carries, so the owner sees them before the
  yes. Before repeating them, the release checks each notice against its own diff and withdraws
  or replaces any that a later change made untrue. The new `consequenceNotices` block can turn the check off (`enabled`), name more people to
  mention (`notify`) and add the repository's own categories (`categories`). `/devstride:doctor`
  checks the block.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.40.0 @ e9670db, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.40.0 | tokens@devstride--v3.40.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/review/SKILL.md | 23,991 | 7,997 | 23,991 | 7,997 | +0 | 7,997 |
| skills/doctor/SKILL.md | 23,870 | 7,957 | 23,955 | 7,985 | +28 | 7,985 |
| skills/release/SKILL.md | 23,971 | 7,991 | 23,947 | 7,983 | -8 | 7,983 |
| skills/build-item/SKILL.md | 23,482 | 7,828 | 23,677 | 7,893 | +65 | 7,985 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 273,513 | 91,180 | 273,769 | 91,265 | +85 | |

## [3.40.0] — 2026-11-08

### Changed

- **A story that ships differently from its description now updates its linked specs too.** Before,
  the build loop's completion step kept the original description in a comment and rewrote the
  item, so a Knowledge Base spec linked to that item quietly fell behind. Now `build-item` sends
  the as-built description through DevStride's `record_as_built_change` tool, which updates the
  item, comments a short summary of what changed, and writes a note into every linked spec, or
  marks the spec out of sync when it cannot. The original description is still kept in a comment. Because that note can reach customers, the step keeps branch, commit
  and tool names out of it. A server without the tool, or an item it refuses, gets the previous
  behaviour.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.39.0 @ 3f5146b, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.39.0 | tokens@devstride--v3.39.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/review/SKILL.md | 23,991 | 7,997 | 23,991 | 7,997 | +0 | 7,997 |
| skills/release/SKILL.md | 23,971 | 7,991 | 23,971 | 7,991 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,870 | 7,957 | 23,870 | 7,957 | +0 | 7,960 |
| skills/build-item/SKILL.md | 23,758 | 7,920 | 23,482 | 7,828 | -92 | 7,920 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 273,789 | 91,272 | 273,513 | 91,180 | -92 | |

## [3.39.0] — 2026-11-08

### Changed

- **A release unit now needs proof of its review, not just a branch name.** Before, the release
  train's exclusion check let an epic's pull request carry migrations and deploy configuration
  onto the train whenever its branch looked like an epic branch and `gh` confirmed the merge.
  Anyone who can push can name a branch like an epic. Now a settled review leaves a durable proof
  on GitHub: `review` posts a `devstride/reviewed` commit status on the final reviewed head
  (`skills/review/scripts/reviewed-status.py post <sha> --pr <n> --base <base>`) on a READY
  outcome, naming the pull request and the base it was reviewed against (a pull request retargeted
  since gets none), and `build-item` 5b carries it to a tree-identical rebase (`--from`).
  `train_exclusions.py` accepts a unit only when its merged head (the merge's second parent)
  carries that status for that same pull request into the train, so a story's review into an epic
  branch never proves the epic's merge. Only an account with admin permission on the repository
  counts; statuses from others, bots and deleted accounts are ignored, and an admin withdraws a
  proof by posting `failure`. A unit without proof is checked file by file like any other commit
  and listed in the new `unprovenUnits` output with the reason; GitHub unreadable while reading a
  proof is an error (exit 2), never a guess. Units merged before 2026-11-10 00:00 UTC
  (`GRANDFATHERED_BEFORE`, by GitHub's `mergedAt`; a day after this release, so running sessions
  can update first) keep the old rule and are listed in `grandfatheredUnits`. A post that does not
  count (the poster is not an admin) says so at once. Failing to post is reported, never a stop.
  The check's own `git` calls now ignore local colour, signature, relative-diff and replace-object
  settings.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.38.0 @ 9b52fb6, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.38.0 | tokens@devstride--v3.38.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/review/SKILL.md | 23,979 | 7,993 | 23,991 | 7,997 | +4 | 7,997 |
| skills/release/SKILL.md | 23,971 | 7,991 | 23,971 | 7,991 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,870 | 7,957 | 23,870 | 7,957 | +0 | 7,960 |
| skills/build-item/SKILL.md | 23,581 | 7,861 | 23,758 | 7,920 | +59 | 7,920 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 273,600 | 91,209 | 273,789 | 91,272 | +63 | |

## [3.38.0] — 2026-11-08

### Added

- **One merge gate for every merge: `skills/pr/scripts/merge-gate.py <n> <head>`.** Before, the
  rule that an approver's admin merge happens only when every required check is green on that
  exact commit was a habit, and an admin merge could bypass a red check. Now `release` (step 4 and
  the release branch's train merge), the standing-yes route and `build-item` (story, train and
  epic-release merges) run the gate and then exactly the command it prints. It prints `MERGE gh pr
  merge <n> --repo <owner>/<name> --merge --match-head-commit <head>` only for an open, non-draft
  pull request still at that head (the reviewed head, never the live one), with every required
  check passed on its newest run there. The required checks are the base's rulesets, its classic
  protection and whatever GitHub marks required. Pending, failed, cancelled or missing refuses
  and names the check. An unresolved review thread or a change request also refuses. It adds
  `--admin` only when GitHub reads the pull request BLOCKED with all of that true, at least one
  required check and no approval it would skip, so an admin merge never bypasses a conflict, an
  out-of-date branch, a missing approval or a red check. `REFUSE` exits 2 and `ERROR`
  (GitHub unreadable) exits 1; neither merges. `--delete-branch` and a train merge's `--subject`
  carry through, quoted so the line runs as printed. A test fails the build if any skill text
  carries its own `--admin`. A check is one (name, app, workflow) or one commit status: a re-run supersedes the run before it, but a green check never hides a failing same-name check from another workflow or app, or a same-name commit status. A rule's app restriction (`integration_id`, `app_id`) is kept. The base branch is URL-encoded in REST paths, and the printed command names `--repo`, so it acts on the pull request that was inspected. The production-to-source sync merge goes through the gate too. A check passes as GitHub reads it: SUCCESS, or SKIPPED or NEUTRAL (a workflow that skips a job with nothing to test), but a skipped newest run never hides an older executed run of that check that failed or is still pending, and a required check's skip passes only with evidence that CI ran: another job of its own workflow run succeeded, or an older run of that check did. A run where every job skipped (a draft's held CI, still the newest just after the ready flip) refuses. A workflow run from an event GitHub does not count toward a pull request's checks (`workflow_dispatch`, `schedule`) is ignored, so a manual run never stands in for a failed one. Each trigger event's runs are judged apart, so a later push run never hides a failed pull_request run; any job still pending refuses, and so does any run of that workflow and event still going (the Actions API lists every run at the commit, so a newer run that has not created the check yet holds it) or a newer one that ended red without reporting it; the newest run is chosen by workflow run number (check-run ids do not follow run order when runs overlap), and an older run that is red still counts when it was re-run after the run the verdict rests on began (a re-run keeps its old number; job times cannot order runs; a first attempt never supersedes a higher-numbered run, even within the same second). A red run that never reported the check counts unless a later run of its workflow and event passed with a job that executed (a run where every job skipped clears nothing). The runs at a commit are listed just before and just after its checks are read, and any change between the two (a re-run finishing mid-read) is a fresh read. Same-name jobs in one run are siblings that must all pass. A required check that also ran on the test merge commit must pass there, and any reviewer whose latest review requests changes refuses even when reviews are not required. A base that requires up-to-date branches is compared, and a head behind it refuses. Classic protection reads as "none" only for GitHub's two no-protection 404 answers. A BLOCKED pull request on a base with a rule type the gate cannot judge (signed commits included) refuses rather than bypassing it with `--admin`. A base or head that moves while the gate reads, or a test merge commit GitHub is regenerating, gets one fresh read before it refuses. With `--admin`, the classic protection rule that applies must require nothing the gate cannot prove (deployments, signed commits, linear history, a locked branch, or reviews without an approval). `--all-green` holds every check, not only the required ones, to the same rule; the production merge in `release` uses it. Replayed over the last 40 merged pull requests of a consuming repository, the gate refuses none. Invariant M19.

### Changed

- **A review in which no engine returned a result fails, on every path.** Before, if Claude's
  review and the CLI engine both crashed or timed out, the round could still settle and the code
  could merge or land as reviewed. Now an engine's result is its findings or its explicit
  no-findings verdict; a crash, kill, timeout, non-zero exit, empty or unparseable output is not
  one. `review-gate.py` has two new commands. `engine` judges one CLI run from its exit status and
  output file (empty output and a timeout are failures whatever was printed). `round` takes every
  engine's result for a cycle, and exits 2 with one line naming each engine and why it failed when
  none returned a result. The review skill runs both every cycle on the pull request path and on
  LOCAL-FULL, and a FAILED round is never settled, flipped, recorded or merged. **The LOCAL-FULL
  receipt is now schema 2**: each engine is `{engine, result, reason?}` with result `findings`,
  `no-findings` or `failed`. `record` refuses bare engine names, a round with no result and a
  failed `claude`. `check` refuses a schema-1 receipt, because it cannot show that any engine
  returned, so a one-off reviewed before this release is reviewed again before it lands. The merge
  body names each engine's result. The shared fixtures carry the new cases. LOCAL-ONLY, which triages a hand-off and launches no engine, runs no round; release's identical-tree high-risk pass runs one, and a FAILED round stops before the pull request is marked ready. `round` refuses `engine`'s `returned` with the mapping to make (read the output, then `findings`, `no-findings` or `failed`), and `record` refuses an engine that reported findings with an empty findings list. Each engine's recorded result is its latest across the review, so a Claude-only follow-up cycle keeps the CLI engine's earlier result. Invariant F11.
- Review body, LOCAL-FULL reference, invariants and three composed-path budgets raised by what
  this rule costs (review body 7,870 → 7,993 tokens, under the 8,000 ceiling). The merge gate
  raises the build-item body (7,790 → 7,820), three references and the composed paths; the release
  body fell (7,989 → 7,987) because step 4 now leaves the draft and green-head checks to the gate.

### Fixed

- **The auto-start race test no longer fails on Ubuntu 26.04 runners.** Its stand-in claims store
  took a claim with the `mkdir` command, and the uutils coreutils that Ubuntu ships from 25.10
  reports success to both of two racing `mkdir` runs on one path (about 1 in 12 races on the CI
  image), so both starters "won". The test now claims with Python's `os.mkdir`, one system call,
  which never let both win in 3,000 races there. The plugin's own locks were never affected: they
  use `O_EXCL` and `flock` system calls, not the command.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.37.0 @ ce2b8ab, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.37.0 | tokens@devstride--v3.37.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/review/SKILL.md | 23,602 | 7,868 | 23,979 | 7,993 | +125 | 7,993 |
| skills/release/SKILL.md | 23,967 | 7,989 | 23,971 | 7,991 | +2 | 8,000 |
| skills/doctor/SKILL.md | 23,870 | 7,957 | 23,870 | 7,957 | +0 | 7,960 |
| skills/build-item/SKILL.md | 23,368 | 7,790 | 23,581 | 7,861 | +71 | 7,861 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 273,006 | 91,011 | 273,600 | 91,209 | +198 | |

## [3.37.0] — 2026-11-07

### Added

- **The owner's written standing yes covers full releases.** A new setting, `release.fullRelease`,
  records it: `standingYes`, the date the owner wrote it (`ownerDecision`), the migration file
  patterns (`migrationGlobs`) and the owner's migration approvals (`approvedMigrations`). With it
  on, a release of any class merges and deploys without an in-the-moment yes when it is at exactly
  its reviewed head, is not a draft, every gate is green (required checks, zero open threads,
  pre-ship passed unwaived, pre-merge clear, the previous release checked, the dev deploy done, the
  release alone on final) and every migration file it adds or changes is approved by content: the
  file's git blob id is in `approvedMigrations`. A new migration, an edited one or a deleted one
  still asks; a renumbered one with the same content does not. A migration that is a link or a
  submodule, a file name with a control character, an approval dated after today, or a local copy
  of production that is not the pull request's live base also asks. The helper cannot tell who
  wrote an approval: each is added on the owner's own words in a commit of its own, and the recap
  and merge comment name every approved migration a release carries. `standing-yes.py` decides
  both routes and prints the one comment to post on the merged pull request, dated. `doctor` warns
  when the yes cannot take effect and refuses a malformed approval. Invariant M18.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.36.0 @ ee8743d, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.36.0 | tokens@devstride--v3.36.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/release/SKILL.md | 23,999 | 8,000 | 23,967 | 7,989 | -11 | 8,000 |
| skills/doctor/SKILL.md | 23,870 | 7,957 | 23,870 | 7,957 | +0 | 7,960 |
| skills/review/SKILL.md | 23,602 | 7,868 | 23,602 | 7,868 | +0 | 7,870 |
| skills/build-item/SKILL.md | 23,368 | 7,790 | 23,368 | 7,790 | +0 | 7,790 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 273,038 | 91,022 | 273,006 | 91,011 | -11 | |

## [3.36.0] — 2026-11-07

### Added

- **Release holds are data on the item.** A line `Release hold: not before <date>` (or an instant
  with its offset) or `Release hold: after <item> is live` in an item's description keeps that work
  off the release path. A new dependency-free helper, `skills/build-item/scripts/release-holds.py`,
  decides it from the item and its ancestors, with fixtures beside it. Dates are read in one zone,
  the new setting `release.holdTimeZone` (IANA, default UTC). "Live" means deployed and checked:
  `release/post-deploy` success on the production merge (`cut-to-deploy`; other scopes count the
  merge). A hold line that does not parse holds, naming the item and the line. `build-item` checks
  before a one-off merges onto the train or the base branch and before an epic releases; held work
  waits on its own branch. `release` checks every item before the train snapshot and before the cut,
  and stops naming the held item; taking work back off the train is the owner's call.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.35.0 @ 4f74ad3, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.35.0 | tokens@devstride--v3.35.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/release/SKILL.md | 23,994 | 7,998 | 23,999 | 8,000 | +2 | 8,000 |
| skills/doctor/SKILL.md | 23,870 | 7,957 | 23,870 | 7,957 | +0 | 7,960 |
| skills/review/SKILL.md | 23,602 | 7,868 | 23,602 | 7,868 | +0 | 7,870 |
| skills/build-item/SKILL.md | 23,003 | 7,668 | 23,368 | 7,790 | +122 | 7,790 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 272,668 | 90,898 | 273,038 | 91,022 | +124 | |

## [3.35.0] — 2026-11-07

### Added

- **One landing gate for the release train, usable outside Claude.** A new dependency-free helper,
  `skills/build-item/scripts/review-gate.py`, decides whether a one-off may merge onto the train:
  `check` answers `small` (the small-fix rule, reused from `routing.py`), `reviewed` (a LOCAL-FULL
  review was recorded at exactly this head, tree and merge base) or `not-applicable` (not a train
  landing, or no `releaseTrain.smallFixes`), with the text for the merge commit; anything else exits
  2 with one line naming `/devstride:review local-full <base>`. `record` writes the receipt a
  settled LOCAL-FULL review leaves under the repository's git directory, shared by its worktrees
  on that machine. `build-item` runs `check` before every fast merge onto the train, and a
  repository's own landing command can run the same file. Fixtures beside it hold the canonical
  cases. A receipt is admitted only when it is itself settled (every finding closed, at least one
  cycle, Claude plus the configured CLI engine when `review.localCommand` is set). LOCAL-FULL can
  now also be run on its own as `/devstride:review local-full <base>`; its procedure moved to
  `skills/review/references/local-full.md`.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.34.0 @ e937727, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.34.0 | tokens@devstride--v3.34.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/release/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,870 | 7,957 | 23,870 | 7,957 | +0 | 7,960 |
| skills/review/SKILL.md | 23,943 | 7,981 | 23,602 | 7,868 | -113 | 7,870 |
| skills/build-item/SKILL.md | 23,003 | 7,668 | 23,003 | 7,668 | +0 | 7,670 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 273,009 | 91,011 | 272,668 | 90,898 | -113 | |

## [3.34.0] — 2026-11-07

### Changed

- **A one-off over the small-fix limit gets its full review before it lands on the release train,
  on the landing machine.** With `releaseTrain.smallFixes` set, a train one-off that is not a small
  fix (over either limit, a binary file, or a high-risk path) now runs `review` in a new
  **LOCAL-FULL** mode at build-item step 4a: Claude and the configured CLI engine at merge-boundary
  depth, with the full cycle target and P1 continuation, and the local gate at
  `storyVerify: full`, with no pull request, no cloud reviewer and no CI run. The merge-commit body
  records the mode, the cycles and every finding's disposition. Previously such a fix got only
  the bounded story risk check, and its first full review was the train's pull request at release
  time, where a late find held up the whole release. The train's pull request into the base stays
  the batch's one CI run, so the change adds no cloud runner cost.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.33.0 @ 13cb10e, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.33.0 | tokens@devstride--v3.33.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/release/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,290 | 7,764 | 23,943 | 7,981 | +217 | 7,990 |
| skills/doctor/SKILL.md | 23,870 | 7,957 | 23,870 | 7,957 | +0 | 7,960 |
| skills/build-item/SKILL.md | 22,960 | 7,654 | 23,003 | 7,668 | +14 | 7,670 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 272,313 | 90,780 | 273,009 | 91,011 | +231 | |

## [3.33.0] — 2026-11-07

### Changed

- **A release records when it starts waiting for the owner.** With `release.clearance` set, step 4
  now heartbeats the phase `final` as it presents READY, before the owner's yes; `merging` follows
  on the yes. The owner's wait is then its own phase instead of the tail of `pre-ship`, so a measure
  of how long releases wait for a go-ahead has a reliable start, and the `pre-ship` stuck alarm no
  longer counts the wait. `final` has no stuck budget by default.

### Fixed

- **A story merged onto a branch that is not the base is never marked Done by item-status.** Routing's
  `explicit` target (for example an epic branch in an older naming) and `integration` target now
  land like an epic merge: the merged status plus "merged onto <branch> at <sha>; Done when it
  reaches <release target>". Only the item's own pull request into the base branch is Done; a wrong
  Done could never be undone, since nothing moves an item out of a done-type status. The
  reference now names the item's team's status collection for an item on no board.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.32.0 @ d7a94f8, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.32.0 | tokens@devstride--v3.32.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/release/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,870 | 7,957 | 23,870 | 7,957 | +0 | 7,960 |
| skills/review/SKILL.md | 23,290 | 7,764 | 23,290 | 7,764 | +0 | 7,770 |
| skills/build-item/SKILL.md | 22,960 | 7,654 | 22,960 | 7,654 | +0 | 7,660 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 272,313 | 90,780 | 272,313 | 90,780 | +0 | |

## [3.32.0] — 2026-11-07

### Added

- **One rule for an item's status as its build starts and lands.** A new dependency-free helper,
  `skills/build-item/scripts/item-status.py decide`, answers which status a leaf item moves to and
  which comment it gets: In Progress at the start; the merged status (`Review` by default) plus the
  landed comment when it lands on an epic or plan integration branch or on the release train; Done
  when its own pull request reaches the base branch. It never moves an item out of a done-type
  status, resolves statuses by name inside the item's collection, and makes no network call; the
  caller applies its answer and reads the item back. `build-item` steps 1 and 6 use it, and other
  tools (a repository's own CLI) can run the same file. Fixtures beside it hold the canonical cases.

### Changed

- **A one-off merged onto the release train now moves to the merged status**, as a story merged
  onto an epic branch does, so the board shows it is waiting for a release instead of leaving it
  In Progress. It still becomes Done only when the release ships it.

### Fixed

- **A release no longer tries to start itself from a train that isn't on origin.** The auto-start
  check (`auto-start.py check`) now looks the configured `releaseTrain.branch` up on origin before
  fetching it, by the same rule the routing helper uses. When nothing has landed yet it skips
  quietly. When the train was renamed and the old `train/*` branch is still the only one on origin,
  it names the rename and the commands that cut it over, instead of failing on a fetch of a branch
  that doesn't exist. When several other `train/*` branches exist, it asks which one is live.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.31.0 @ 413187c, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.31.0 | tokens@devstride--v3.31.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/release/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,870 | 7,957 | 23,870 | 7,957 | +0 | 7,960 |
| skills/review/SKILL.md | 23,290 | 7,764 | 23,290 | 7,764 | +0 | 7,770 |
| skills/build-item/SKILL.md | 22,964 | 7,655 | 22,960 | 7,654 | -1 | 7,660 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 272,317 | 90,781 | 272,313 | 90,780 | -1 | |

## [3.31.0] — 2026-11-05

### Fixed

- **A renamed release train is no longer created beside the old one.** When the configured
  `releaseTrain.branch` is not on origin but exactly one other `train/*` branch is, the routing
  helper (`target` and `release-target`) now uses that branch instead of creating a second, empty
  train that would strand the one-offs the first one carries, and its reason names the rename
  (old → configured name) with the commands that perform it; the old branch is deleted only if
  nothing landed on it since the copy. With several other `train/*` branches it asks which one is
  live. A release stops and names the rename instead of releasing without the train.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.30.0 @ 6dc01a6, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.30.0 | tokens@devstride--v3.30.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 24,094 | 8,032 | 24,094 | 8,032 | +0 | 8,040 |
| skills/release/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,870 | 7,957 | 23,870 | 7,957 | +0 | 7,960 |
| skills/review/SKILL.md | 23,290 | 7,764 | 23,290 | 7,764 | +0 | 7,770 |
| skills/build-item/SKILL.md | 22,806 | 7,602 | 22,964 | 7,655 | +53 | 7,660 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,893 | 3,631 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,201 | 1,734 | 5,201 | 1,734 | +0 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 272,159 | 90,728 | 272,317 | 90,781 | +53 | |

## [3.30.0] — 2026-11-05

### Added

- Opt-in plan-scope release: a `Release scope: plan` line on a plan root sends each epic's release to a plan integration branch (`planIntegrationBranches.pattern`), satisfies cross-epic blockers once landed there, and releases the whole plan to the release train when nothing non-deferred remains; new routing helpers `release-target` and `epic-base` with shared examples.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.29.0 @ a45df39, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.29.0 | tokens@devstride--v3.29.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/plan/SKILL.md | 23,967 | 7,989 | 24,094 | 8,032 | +43 | 8,040 |
| skills/release/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,870 | 7,957 | 23,870 | 7,957 | +0 | 7,960 |
| skills/review/SKILL.md | 23,290 | 7,764 | 23,290 | 7,764 | +0 | 7,770 |
| skills/build-item/SKILL.md | 22,009 | 7,337 | 22,806 | 7,602 | +265 | 7,610 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,837 | 3,613 | 10,893 | 3,631 | +18 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,099 | 1,700 | 5,201 | 1,734 | +34 | 1,740 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 271,077 | 90,368 | 272,159 | 90,728 | +360 | |

## [3.29.0] — 2026-11-04

### Added

- `release.autoStart.enabled` (with a `claims` block) lets a train landing or a finished release start the next release under a one-winner `release-train` claim, which also guards every train phase; `release.lightRelease.standingYes` merges a light release identical to its reviewed tree on the owner's standing yes. Both default off. `doctor` reports `autoStart` without `claims` as an error.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.28.0 @ 6da5253, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.28.0 | tokens@devstride--v3.28.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/release/SKILL.md | 23,995 | 7,999 | 23,994 | 7,998 | -1 | 8,000 |
| skills/plan/SKILL.md | 23,967 | 7,989 | 23,967 | 7,989 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,870 | 7,957 | 23,870 | 7,957 | +0 | 7,960 |
| skills/review/SKILL.md | 23,290 | 7,764 | 23,290 | 7,764 | +0 | 7,770 |
| skills/build-item/SKILL.md | 22,009 | 7,337 | 22,009 | 7,337 | +0 | 7,340 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,837 | 3,613 | 10,837 | 3,613 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,099 | 1,700 | 5,099 | 1,700 | +0 | 1,700 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 3,537 | 1,179 | 3,537 | 1,179 | +0 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 271,078 | 90,369 | 271,077 | 90,368 | -1 | |

## [3.28.0] — 2026-11-04

### Added

- A `releaseOnly` pre-ship check with `runAt: "train"` runs on the release-train snapshot before the train merges (outside release clearance under `release.clearance.scope: "cut-to-deploy"`), and is not repeated at the release's step 2b when it passed there on the same snapshot.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.27.0 @ fce4448, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.27.0 | tokens@devstride--v3.27.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/release/SKILL.md | 23,985 | 7,995 | 23,995 | 7,999 | +4 | 8,000 |
| skills/plan/SKILL.md | 23,967 | 7,989 | 23,967 | 7,989 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,870 | 7,957 | 23,870 | 7,957 | +0 | 7,960 |
| skills/review/SKILL.md | 23,290 | 7,764 | 23,290 | 7,764 | +0 | 7,770 |
| skills/build-item/SKILL.md | 22,009 | 7,337 | 22,009 | 7,337 | +0 | 7,340 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,837 | 3,613 | 10,837 | 3,613 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,099 | 1,700 | 5,099 | 1,700 | +0 | 1,700 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/pre-ship/SKILL.md | 2,901 | 967 | 3,537 | 1,179 | +212 | 1,200 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 270,432 | 90,153 | 271,078 | 90,369 | +216 | |

## [3.27.0] — 2026-11-04

### Added

- **`release.clearance.scope: "cut-to-deploy"` holds the release tower only from the cut to a
  confirmed deploy.** It claims clearance at the cut instead of before the train, and hands it
  back once the deploy is confirmed. The post-deploy check then runs as the first owed item. Its
  result is posted as the `release/post-deploy` commit status on the production merge commit,
  and the next release refuses to merge (never to cut) until that status is success. A new
  `post-deploy only` argument finishes a check whose session stopped after the hand-back. Two
  new scripts, `post-deploy-status.sh` and `previous-release-gate.sh`, do the posting and the
  reading. The key is accepted in both clearance shapes, and `doctor` and `setup validate` reject
  any other value. The default, `release`, keeps today's behaviour, and no new status is posted.
- The commands shape of `release.clearance` now also accepts `phaseBudgetMinutes`, which a
  repository-supplied provider reads too.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.26.0 @ dea5b60, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.26.0 | tokens@devstride--v3.26.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,095 | 10,699 | 32,095 | 10,699 | +0 | 10,700 |
| skills/release/SKILL.md | 23,998 | 8,000 | 23,985 | 7,995 | -5 | 8,000 |
| skills/plan/SKILL.md | 23,967 | 7,989 | 23,967 | 7,989 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,859 | 7,953 | 23,870 | 7,957 | +4 | 7,960 |
| skills/review/SKILL.md | 23,290 | 7,764 | 23,290 | 7,764 | +0 | 7,770 |
| skills/build-item/SKILL.md | 22,009 | 7,337 | 22,009 | 7,337 | +0 | 7,340 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,837 | 3,613 | 10,837 | 3,613 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,099 | 1,700 | 5,099 | 1,700 | +0 | 1,700 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/pre-ship/SKILL.md | 2,901 | 967 | 2,901 | 967 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 270,434 | 90,154 | 270,432 | 90,153 | -1 | |

## [3.26.0] — 2026-11-04

### Changed

- **The status line is two lines, labelled with symbols.** Line 1 says where you are
  (`◆` model, `↯` effort, `▣` repository, `⑂` checkout, `⎇` branch); line 2 what is in flight
  (`⊞` plugin, `▲` stage, `⇄` pull request, `⚑` release), printed only when it has something on
  it. Segment keys in `statusLine.hiddenSegments` are unchanged. The plugin segment now always
  shows the version this session runs, dim while current. The managed status line moves to v3.26.0
  and replaces marked copies at the next session start as before.
- **The status line redraws every 30 seconds.** Setup and the doctor repair write
  `"refreshInterval": 30` in the `statusLine` setting (an existing setting gets only that key);
  doctor reports a shared setting without it.

### Added

- **A running session hears about a newer plugin.** Every prompt now refreshes the
  newest-release cache in the background when it is older than 30 minutes (one bounded fetch at a
  time per machine), so a release published mid-session reaches the status line without a restart.
  When the session runs an older plugin than it could, the prompt hook adds one line asking Claude
  to tell you (a newer copy is installed: you type `/reload-plugins`) or to ask you (a newer
  release is published: on yes it runs `/devstride:update`). Once per session per version; never on
  a `/loop` or autonomous wakeup, never with `updateCheck: false` or
  `DEVSTRIDE_PLUGIN_UPDATE_CHECK=0`, and in a repository that pins the plugin never an update and
  only a reload onto the pinned version. It changes nothing on its own: automatic
  updates still happen only at session start.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.25.0 @ 31adb1b, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.25.0 | tokens@devstride--v3.25.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,072 | 10,691 | 32,095 | 10,699 | +8 | 10,700 |
| skills/release/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/plan/SKILL.md | 23,967 | 7,989 | 23,967 | 7,989 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,860 | 7,954 | 23,859 | 7,953 | -1 | 7,960 |
| skills/review/SKILL.md | 23,290 | 7,764 | 23,290 | 7,764 | +0 | 7,770 |
| skills/build-item/SKILL.md | 22,009 | 7,337 | 22,009 | 7,337 | +0 | 7,340 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,837 | 3,613 | 10,837 | 3,613 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,099 | 1,700 | 5,099 | 1,700 | +0 | 1,700 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/pre-ship/SKILL.md | 2,901 | 967 | 2,901 | 967 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,374 | 1,792 | 5,374 | 1,792 | +0 | 1,800 |
| **total (bodies)** | 270,412 | 90,147 | 270,434 | 90,154 | +7 | |

## [3.25.0] — 2026-11-04

### Added

- **`/devstride:setup agents` — the Active Agents board, tag and shared view.** A new opt-in setup
  mode, the only one that writes to DevStride: it reads first, prints the organization and every
  change (each tag group as its exact before and after), waits for a typed yes, then creates or
  adopts the board, the tag, the tag's place in every plan-root type's tag group (always the
  merged full list, never only the new tag), a shared table view copied from an existing view's
  format (or reported as an owner step when there is none to learn from), and the
  `activeAgents` block. It never moves, edits or untags an item. Running it again changes nothing.
- **The `activeAgents` block** (`boardId`, `tagName`, `tagColor`, `staleMinutes`,
  `commands.start` with `<root>`, `commands.end`). Absent or null, the plugin writes nothing to
  DevStride for this feature and runs nothing.
- **The build loop places the plan root and runs your commands.** In plan mode, `build-item`
  moves the root (never a story) onto the board once per run with a comment naming the board it
  came from, runs `start` once, and runs `end` at every terminal exit; each command gets only an
  item number for `<root>`, a 10-second limit, and fails open.
- **`/devstride:doctor agents`**, read-only: the block, the board, the tag, the tag allowed on
  every plan-root type, stories on the board, the tag on a Done item, and both commands found
  (never run).
- `skills/setup/scripts/active-agents.py` does every check, merge, substitution and run for all
  three, tested in `scripts/tests/active-agents.sh`.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.24.0 @ a14d9a9, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.24.0 | tokens@devstride--v3.24.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,094 | 10,698 | 32,072 | 10,691 | -7 | 10,700 |
| skills/release/SKILL.md | 23,998 | 8,000 | 23,998 | 8,000 | +0 | 8,000 |
| skills/plan/SKILL.md | 23,967 | 7,989 | 23,967 | 7,989 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,700 | 7,900 | 23,860 | 7,954 | +54 | 7,960 |
| skills/review/SKILL.md | 23,290 | 7,764 | 23,290 | 7,764 | +0 | 7,770 |
| skills/build-item/SKILL.md | 21,717 | 7,239 | 22,009 | 7,337 | +98 | 7,340 |
| skills/rebalance/SKILL.md | 17,724 | 5,908 | 17,724 | 5,908 | +0 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,837 | 3,613 | 10,837 | 3,613 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 9,575 | 3,192 | 9,575 | 3,192 | +0 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 6,202 | 2,068 | 6,202 | 2,068 | +0 | 2,500 |
| skills/create-story/SKILL.md | 5,793 | 1,931 | 5,793 | 1,931 | +0 | 1,940 |
| skills/comprehend-plan/SKILL.md | 5,099 | 1,700 | 5,099 | 1,700 | +0 | 1,700 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/pre-ship/SKILL.md | 2,901 | 967 | 2,901 | 967 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,349 | 1,783 | 5,374 | 1,792 | +9 | 1,800 |
| **total (bodies)** | 269,982 | 90,002 | 270,412 | 90,147 | +145 | |

## [3.24.0] — 2026-11-04

### Added

- **One deferred container, for follow-ups as well as bugs.** `create-story deferred <item#>`
  parks a postponed follow-up that is not a bug (tech debt, a clean-up, hardening, a dated
  after-deploy step) beside `create-defect deferred <item#>`, in the same container directly under
  the plan root. The rules live in one place, `skills/build-item/references/deferred-container.md`,
  which every caller cites: how the container is found (its title, or a legacy title, compared
  after trimming, collapsing whitespace and ignoring case), what happens when two match (the
  lowest number is used, the others are reported and never filed into), that a closed container
  is reopened and reused rather than duplicated, and the repair procedure that merges a duplicate.
  `skills/build-item/scripts/deferred-container.py` decides the match and the container's members,
  so no caller decides by eye.
- **`defects.deferredContainerLegacyTitles`**, an array of earlier container titles that still
  identify the container. The built-in `Deferred defects` is always matched; a configured list
  only adds to it. Doctor's config check warns about an empty title and notes a current title
  that is also listed as a legacy one.
- **Deferred items are dated after the plan.** `rationalize-gantt` keeps the container's members
  out of the cascade and the violation pass, then dates each open one on its own day after the
  plan's last value leaf (`skills/rationalize-gantt/scripts/deferred-dates.py`), keeping the date
  of an item that already starts later. Filing never writes a date.
- **"Still open in Deferred."** When a plan reaches zero remaining stories, `build-item`'s closing
  report lists the container's open items; `comprehend-plan` reports the container in its own
  section. `plan` and `rebalance` skip its members in their no-orphans checks, and `rebalance`
  never merges, splits, renumbers or archives one.

### Changed

- **The default container title is now `Deferred`** (it was `Deferred defects`). Containers created
  under the old title keep being found, because `Deferred defects` is a built-in legacy title, so
  no running plan gets a second container. An older plugin ignores
  `defects.deferredContainerLegacyTitles` and keeps looking for its own default, so a repository
  that sets either key, or relies on the new default, must require this release.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.23.1 @ 1eadf8a, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.23.1 | tokens@devstride--v3.23.1 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,094 | 10,698 | 32,094 | 10,698 | +0 | 10,700 |
| skills/release/SKILL.md | 23,975 | 7,992 | 23,998 | 8,000 | +8 | 8,000 |
| skills/plan/SKILL.md | 23,891 | 7,964 | 23,967 | 7,989 | +25 | 8,000 |
| skills/doctor/SKILL.md | 23,700 | 7,900 | 23,700 | 7,900 | +0 | 7,900 |
| skills/review/SKILL.md | 23,261 | 7,754 | 23,290 | 7,764 | +10 | 7,770 |
| skills/build-item/SKILL.md | 21,640 | 7,214 | 21,717 | 7,239 | +25 | 7,300 |
| skills/rebalance/SKILL.md | 17,409 | 5,803 | 17,724 | 5,908 | +105 | 5,910 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,837 | 3,613 | 10,837 | 3,613 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 7,902 | 2,634 | 9,575 | 3,192 | +558 | 3,200 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/create-defect/SKILL.md | 7,483 | 2,495 | 6,202 | 2,068 | -427 | 2,500 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 5,793 | 1,931 | +598 | 1,940 |
| skills/comprehend-plan/SKILL.md | 4,583 | 1,528 | 5,099 | 1,700 | +172 | 1,700 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/pre-ship/SKILL.md | 2,901 | 967 | 2,901 | 967 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,368 | 1,790 | 5,349 | 1,783 | -7 | 1,800 |
| **total (bodies)** | 266,760 | 88,928 | 269,982 | 90,002 | +1074 | |

## [3.23.1] — 2026-11-03

### Changed

- **Branch references: instructions only some runs need move out of the skill body.** A step that
  only some runs reach (an epic release firing; a cloud reviewer in scope) may keep its heading,
  step number, gate and gate phrases in the body and point, with "Read … in full before acting
  on …", at a `load: contract` reference that holds the rest. CONTRIBUTING.md and invariant T3
  state the four conditions; the rule-loss check re-pins every moved phrase to its new file. The
  epic-release steps of `build-item` step 8 move to `references/epic-release-steps.md` and the
  cloud-reviewer request and wait of `review` steps 1–2 to `references/cloud-reviewers.md`. No
  behaviour changes: every run still reads the same instructions before acting, including
  step 0's recovery close-out after an owner merged an epic release and every cloud re-request. A
  story's fast path reads about 1,000 fewer tokens; an epic release with cloud reviewers about 1,000
  more and a production release about 400 more, because those runs now also read the moved files.
  `step-skills.sh` follows such a pointer when it looks for a step skill's call.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.23.0 @ d695701, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.23.0 | tokens@devstride--v3.23.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,094 | 10,698 | 32,094 | 10,698 | +0 | 10,700 |
| skills/release/SKILL.md | 23,975 | 7,992 | 23,975 | 7,992 | +0 | 8,000 |
| skills/plan/SKILL.md | 23,891 | 7,964 | 23,891 | 7,964 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,700 | 7,900 | 23,700 | 7,900 | +0 | 7,900 |
| skills/review/SKILL.md | 23,999 | 8,000 | 23,261 | 7,754 | -246 | 7,760 |
| skills/build-item/SKILL.md | 23,991 | 7,997 | 21,640 | 7,214 | -783 | 7,300 |
| skills/rebalance/SKILL.md | 17,409 | 5,803 | 17,409 | 5,803 | +0 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,837 | 3,613 | 10,837 | 3,613 | +0 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 7,902 | 2,634 | 7,902 | 2,634 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,483 | 2,495 | 7,483 | 2,495 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,583 | 1,528 | 4,583 | 1,528 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/pre-ship/SKILL.md | 2,901 | 967 | 2,901 | 967 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,368 | 1,790 | 5,368 | 1,790 | +0 | 1,800 |
| **total (bodies)** | 269,849 | 89,957 | 266,760 | 88,928 | -1029 | |

## [3.23.0] — 2026-11-03

### Added

- **Small fixes on the release train skip their own review pass.** Optional
  `releaseTrain.smallFixes` (`{maxFiles, maxChangedLines}`) marks a fast one-off as small when its
  diff stays within both limits, holds no binary file and touches nothing on the high-risk list
  (`release.productionReview.highRiskPaths` plus `release.releaseBranchFixExclusions`). A small fix
  keeps its build-time risk check and local gate but skips the separate local-only review pass; the
  train's pull request is the batch's one full review and one CI run. `routing.py small` decides it.
- **A late one-off can restart the train's review.** Optional `releaseTrain.lateArrivals`:
  `"restart"` absorbs a one-off that lands while the train's pull request is under review: review
  stops with `LATE-ARRIVAL`, the release absorbs it and runs the review again over the whole
  snapshot, so the late work never gets a review round of its own. The window closes at the first
  ready-flip or after three restarts, whichever comes first; later landings ship with the next
  release, so CI still runs once. Absent or `"offer"` keeps today's behaviour: it joins only on the
  owner's word, before the ready-flip.
- **Small fixes skip their own review pass only when their risk check found nothing**, so every
  finding still reaches the lessons store; `routing.py small` reads NUL-separated `git diff
  --numstat -z` and refuses input whose NULs were lost.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.22.0 @ 49fcdf8, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.22.0 | tokens@devstride--v3.22.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,094 | 10,698 | 32,094 | 10,698 | +0 | 10,700 |
| skills/review/SKILL.md | 23,994 | 7,998 | 23,999 | 8,000 | +2 | 8,000 |
| skills/build-item/SKILL.md | 23,995 | 7,999 | 23,991 | 7,997 | -2 | 8,000 |
| skills/release/SKILL.md | 23,975 | 7,992 | 23,975 | 7,992 | +0 | 8,000 |
| skills/plan/SKILL.md | 23,891 | 7,964 | 23,891 | 7,964 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,700 | 7,900 | 23,700 | 7,900 | +0 | 7,900 |
| skills/rebalance/SKILL.md | 17,409 | 5,803 | 17,409 | 5,803 | +0 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,669 | 3,557 | 10,837 | 3,613 | +56 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 7,902 | 2,634 | 7,902 | 2,634 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,483 | 2,495 | 7,483 | 2,495 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,583 | 1,528 | 4,583 | 1,528 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/pre-ship/SKILL.md | 2,901 | 967 | 2,901 | 967 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,368 | 1,790 | 5,368 | 1,790 | +0 | 1,800 |
| **total (bodies)** | 269,680 | 89,901 | 269,849 | 89,957 | +56 | |

## [3.22.0] — 2026-11-03

### Changed

- **The support train is now the release train.** The config key is `releaseTrain` (`supportTrain` is
  still read by name when `releaseTrain` is absent; `doctor` notes it, and a file carrying both is an
  error). Snapshots are `release-train-<date>`, titled `Release train:`, with the range marker
  `devstride:release-train`; the release still finds and finishes a pull request from before the
  rename. A repository whose merge rules admit only `*/*/support-train-*` must add
  `*/*/release-train-*` before updating.
- **A reviewed release unit may carry migrations and infrastructure on the train.** The exclusion
  check (`skills/release/scripts/train_exclusions.py`) now covers only work no pull request
  reviewed: fast-merged one-offs, direct commits and snapshot fixes. Optional
  `release.migrationRenumber` allows a byte-identical migration renumber forced by merging the
  source into the snapshot, and optional `release.devDeployVerification` makes the release wait for
  the development deploy before the production merge, when the release touches an excluded path.
  The check compares each merge with git's own merge of its parents, so it needs git 2.38 or newer,
  and it stops (exit 2) on a merge whose conflicts it cannot account for, rather than check less.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.21.0 @ 93ecbab, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.21.0 | tokens@devstride--v3.21.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,094 | 10,698 | 32,094 | 10,698 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,999 | 8,000 | 23,995 | 7,999 | -1 | 8,000 |
| skills/review/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/release/SKILL.md | 23,961 | 7,987 | 23,972 | 7,991 | +4 | 8,000 |
| skills/plan/SKILL.md | 23,891 | 7,964 | 23,891 | 7,964 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,698 | 7,900 | 23,700 | 7,900 | +0 | 7,900 |
| skills/rebalance/SKILL.md | 17,409 | 5,803 | 17,409 | 5,803 | +0 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,655 | 4,885 | 14,655 | 4,885 | +0 | 4,900 |
| skills/pr/SKILL.md | 10,669 | 3,557 | 10,669 | 3,557 | +0 | 3,600 |
| skills/rationalize-gantt/SKILL.md | 7,902 | 2,634 | 7,902 | 2,634 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,483 | 2,495 | 7,483 | 2,495 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,583 | 1,528 | 4,583 | 1,528 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/pre-ship/SKILL.md | 2,901 | 967 | 2,901 | 967 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,425 | 809 | 2,425 | 809 | +0 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,368 | 1,790 | 5,368 | 1,790 | +0 | 1,800 |
| **total (bodies)** | 269,668 | 89,897 | 269,677 | 89,900 | +3 | |

## [3.21.0] — 2026-11-03

### Added

- **Claims: build-item claims a story before starting it and skips one another agent holds; new
  optional `claims` config block; `release.clearance.provider` accepts `devstride`.** With
  `claims` set (`{ "provider": "devstride" }`, or your own `commands` for `claim`, `heartbeat` and
  `release`, plus optional `expiryMinutes` per kind), `build-item` claims each story before moving
  it to In Progress, so two agents on two machines never build the same one. A story another live
  agent holds is skipped for the next candidate; one you named, or the resumed one, stops and says
  who holds it, on which machine and since when; an expired claim is taken over. Each step and
  build phase renews the claim, and completion releases it with outcome `done`. A stop leaves the
  claim to expire (240 minutes for a story by default), so a person can resume it in that window.
  When claims are unavailable — the server has no claim tools, the key lacks
  `MANAGE_AGENT_CLAIMS`, or it cannot be reached — the loop carries on without them and says so
  once. Hotfixes never claim. Without a `claims` block nothing changes. Contract:
  `skills/build-item/references/story-claims.md`.
- **A DevStride release permit.** `release.clearance.provider: "devstride"` keeps the one cleared
  release as a DevStride claim instead of a git ref, with the same six verbs, verdict lines, exit
  codes and `status --json` shape as `github`; pull-request facts still come from `gh`. Credentials
  come from the environment or from `release.clearance.credentialsFile`, which must be your own
  regular file with no group or other access. The key, the secret and the session's holder are
  never printed. Both providers now share one core, and a new `identity` verb prints the holder
  so every skill uses one rule.
- **`/devstride:doctor`** reports the `claims` block, checks that the DevStride MCP server lists
  `claim_work` when the provider is `devstride`, and accepts the `devstride` release permit
  (running its `status` once, checking credentials without printing them).

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.20.0 @ 81a7156, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.20.0 | tokens@devstride--v3.20.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,094 | 10,698 | 32,094 | 10,698 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,891 | 7,964 | 23,999 | 8,000 | +36 | 8,000 |
| skills/review/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/release/SKILL.md | 23,961 | 7,987 | 23,961 | 7,987 | +0 | 8,000 |
| skills/plan/SKILL.md | 23,891 | 7,964 | 23,891 | 7,964 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,561 | 7,854 | 23,698 | 7,900 | +46 | 7,900 |
| skills/rebalance/SKILL.md | 17,409 | 5,803 | 17,409 | 5,803 | +0 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,470 | 4,824 | 14,655 | 4,885 | +61 | 4,900 |
| skills/pr/SKILL.md | 10,669 | 3,557 | 10,669 | 3,557 | +0 | 3,600 |
| skills/rationalize-gantt/SKILL.md | 7,902 | 2,634 | 7,902 | 2,634 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,483 | 2,495 | 7,483 | 2,495 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,545 | 2,182 | 6,545 | 2,182 | +0 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,583 | 1,528 | 4,583 | 1,528 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/pre-ship/SKILL.md | 2,901 | 967 | 2,901 | 967 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md | 2,614 | 872 | 2,614 | 872 | +0 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md | 2,406 | 802 | 2,425 | 809 | +7 | 900 |
| skills/local-environment/SKILL.md | 2,066 | 689 | 2,066 | 689 | +0 | 700 |
| skills/post-deploy/SKILL.md | 1,974 | 658 | 1,974 | 658 | +0 | 700 |
| skills/lease-checkout/SKILL.md | 1,892 | 631 | 1,892 | 631 | +0 | 700 |
| skills/return-checkout/SKILL.md | 1,716 | 572 | 1,716 | 572 | +0 | 600 |
| skills/write-release-notes/SKILL.md | 1,563 | 521 | 1,563 | 521 | +0 | 600 |
| skills/pre-merge-check/SKILL.md | 1,536 | 512 | 1,536 | 512 | +0 | 600 |
| skills/classify-release/SKILL.md | 1,397 | 466 | 1,397 | 466 | +0 | 500 |
| alwaysOn.context (skill listing) | 5,368 | 1,790 | 5,368 | 1,790 | +0 | 1,800 |
| **total (bodies)** | 269,219 | 89,747 | 269,668 | 89,897 | +150 | |

## [3.20.0] — 2026-11-02

### Added

- **Ten step skills: every hook the release loop calls can be run, and re-run, by itself.**
  `update-docs`, `sync-knowledge-base`, `write-release-notes`, `pre-ship`, `post-deploy`,
  `local-environment`, `lease-checkout`, `return-checkout`, `classify-release` and
  `pre-merge-check` each run exactly one hook your config names and print a fixed verdict first
  (for example `PRE-SHIP: PASS (3 ran, 0 waived)` or `RELEASE CLASS: FULL`). `release`, `build-item`, `pr`
  and `branch-hotfix` now call them instead of carrying the same paragraphs, so a step that failed
  is re-run by name (`/devstride:update-docs`). With a hook unset a step says `NOT CONFIGURED` (or
  its stated default) and the caller carries on; the four safety steps take the stricter path when
  their hook is missing or cannot answer: an unclassified release is FULL, a broken pre-ship check
  fails, an unreadable post-deploy or pre-merge answer is NOT RUN and the owner is asked. The shared
  rule is `skills/release/references/step-skills.md`. Nothing is renamed or removed, and with none
  of the new keys set every orchestrator runs the same hooks in the same order as before.
- **Five new optional keys**, all `null` by default:
  - `docs.knowledgeBaseSyncSkill` — a local skill that syncs a knowledge base after documentation
    was published live; `release` calls it right after the docs update, owes it as
    `knowledge-base` at the hand-back, and a failure never undoes the documentation push.
  - `release.classifySkill` — says whether a release is light or full; printed in the release's
    delta summary and passed to pre-ship commands as `RELEASE_CLASS`. Unset: every release is FULL.
  - `release.preMergeSkill` — says whether production needs anything before the merge; run before
    the owner is asked for the go-ahead. Unset: the summary says **pre-merge production check: not
    configured**. Contract for both: `skills/release/references/release-safety-hooks.md`.
  - `pool.checkout` / `pool.checkin` — your repository's own commands for leasing and returning a
    pool checkout; `build-item` uses them when set and keeps its generic lease rule otherwise.
    Contract: `skills/build-item/references/checkout-pool-commands.md`.
- **A neutrality check** (`scripts/check-neutrality.sh`, run by the script tests and as its own
  release-guard step) fails when the shipped text names one repository's own tooling — its command
  launcher and command families, its data set and database vendor, checkout names, its production
  deploy workflow, the pool-lease phrase, or an item number the hygiene allow list does not hold.
  It reads each shipped file's path as well as its contents, tolerates flags and extra spaces in a
  command (`ds -u script …`), matches a production deploy workflow however it is spelt, and flags a
  consumer's own local skill names (`ds-<word>-<word>`) — never the plugin's own `ds-config` or
  `ds-lessons` — and its demo data set (`golden dataset`, `golden build` …) without flagging a
  generic golden file or test. Exceptions go in `scripts/neutrality-allow.txt`, one exact
  substring with a reason (today only the plugin's own status-line cache file names).

### Changed

- **The release clearance's holder variable is `CLEARANCE_HOLDER_TOKEN`.** The older name,
  `DEVSTRIDE_LEASE_TOKEN`, is still read when the new one is unset, and the new name wins when both
  are set; the one-time token printed to a plain terminal now says to export the new name.
- **A repository that mirrors the holder identity rule outside the plugin must read
  `CLEARANCE_HOLDER_TOKEN` too, with the new name winning** — for example a merge guard that
  computes the same holder from the token or the session ids to decide whether this session holds
  the clearance. Until it does, a session that exports only the new name is not recognised there.
- **`pre-ship` takes `--skip <name>` and `--only <names>`.** `--skip` is the owner's explicit
  waiver at a release, reported as `WAIVED` and never assumed; `--only` re-runs just the failed or
  affected checks after a fix. A failure names every failed check, not the first. At a release,
  every `releaseOnly` or `always` check is selected (the hold fires whenever one exists, as before
  the split), and each `onlyWhenTouched` check the release does not touch is listed with its reason.
- **A release classifies itself again right before its pre-ship checks**, at the head they test,
  so a merge, review fix or hotfix since the start can no longer leave a stale `RELEASE_CLASS`.
- **Documentation results say what really happened.** `update-docs` adds `CURRENT` (nothing to
  change), says `PUBLISHED` only on evidence the docs are live, and `STAGED` for a draft or a docs
  pull request awaiting the owner. Each result maps to the close-out's `docs` value and to what
  stays owed (`skills/release/references/docs-hooks.md`): a failed docs, knowledge-base or
  release-notes run stays owed; a staged one names the owner action in the recap; a docs hook that
  names a missing skill is reported when the release plans its documentation and is never owed. The
  knowledge-base sync is planned only beside a valid docs hook and runs only when the docs were
  published; its re-run line and the `no docs` catch-up print complete, runnable commands, each
  followed by the `owed --done` command that settles the item once it succeeds.
- **`build-item` leases a pool checkout once per run and keeps it across stories**, returning it
  at a terminal exit or a hand-over after its final sync, and on every exit from selecting the
  next item (nothing left, an ambiguous plan, an item already done). `pool.checkout` and
  `pool.checkin` are set together or not at all: one alone is a config error the validator (and
  `doctor`) reports, and both steps refuse to run, so a lease is never taken that nothing returns.
  The validator gains its own `x-setTogether` keyword for this.
- **`doctor` section 7 checks every skill-shaped hook in one loop** (the docs skills, the
  knowledge-base sync, the post-deploy check and the two release safety hooks): unset is N/A, a
  named skill must exist, and only the docs skills' and the knowledge-base sync's read-only `check`
  is run.

### Cost

- **`alwaysOnContext` raised from 1,300 to 1,800 tokens** (measured 1,787): every session loads the
  skill listing, and each new step adds a description line to it.
- New: the ten step bodies (454 to 967 tokens each; `pre-ship` 967 and `update-docs` 872 carry the
  waivers, narrowed re-runs and docs verdicts) and three contracts (`step-skills.md` 971,
  `release-safety-hooks.md` 1,116, `checkout-pool-commands.md` 1,321). `docs-hooks.md` grows to
  4,146 with the documentation plan and the per-verdict owed table.
- Bodies: `release` 7,998 → 7,987, `build-item` 8,000 → 7,964, `pr` 3,763 → 3,557, `doctor` 7,952
  → 7,854, `branch-hotfix` 2,107 → 2,182, `review` 7,996 → 7,998.
- Composed paths, re-baselined to what they now load: `productionReleaseGate` 66,012 → 74,519
  (+12.9%: the seven release-side steps, `step-skills.md` and `release-safety-hooks.md`, and the
  docs-hooks and clearance growth); `fastStoryLoop` 58,408 → 61,802 (+5.8%: the lease pair,
  `step-skills.md` and `checkout-pool-commands.md`); `epicReleaseGate` 70,180 → 74,338 (+5.9%:
  `pre-ship`, `update-docs`, `step-skills.md` and `docs-hooks.md`). The steps load only when
  called, so a run that calls none of them pays only the always-on listing.

<!-- scripts/measure-cost.sh --table --since devstride--v3.19.0 @ 34ccd3e, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.19.0 | tokens@devstride--v3.19.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,094 | 10,698 | 32,094 | 10,698 | +0 | 10,700 |
| skills/review/SKILL.md | 23,987 | 7,996 | 23,994 | 7,998 | +2 | 8,000 |
| skills/release/SKILL.md | 23,994 | 7,998 | 23,961 | 7,987 | -11 | 8,000 |
| skills/plan/SKILL.md | 23,891 | 7,964 | 23,891 | 7,964 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,999 | 8,000 | 23,891 | 7,964 | -36 | 8,000 |
| skills/doctor/SKILL.md | 23,856 | 7,952 | 23,561 | 7,854 | -98 | 7,900 |
| skills/rebalance/SKILL.md | 17,409 | 5,803 | 17,409 | 5,803 | +0 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,470 | 4,824 | 14,470 | 4,824 | +0 | 4,900 |
| skills/pr/SKILL.md | 11,289 | 3,763 | 10,669 | 3,557 | -206 | 3,600 |
| skills/rationalize-gantt/SKILL.md | 7,902 | 2,634 | 7,902 | 2,634 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,483 | 2,495 | 7,483 | 2,495 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,321 | 2,107 | 6,545 | 2,182 | +75 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,583 | 1,528 | 4,583 | 1,528 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/pre-ship/SKILL.md (added) | — | — | 2,901 | 967 | +967 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/update-docs/SKILL.md (added) | — | — | 2,614 | 872 | +872 | 900 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| skills/sync-knowledge-base/SKILL.md (added) | — | — | 2,406 | 802 | +802 | 900 |
| skills/local-environment/SKILL.md (added) | — | — | 2,066 | 689 | +689 | 700 |
| skills/post-deploy/SKILL.md (added) | — | — | 1,974 | 658 | +658 | 700 |
| skills/lease-checkout/SKILL.md (added) | — | — | 1,892 | 631 | +631 | 700 |
| skills/return-checkout/SKILL.md (added) | — | — | 1,716 | 572 | +572 | 600 |
| skills/write-release-notes/SKILL.md (added) | — | — | 1,563 | 521 | +521 | 600 |
| skills/pre-merge-check/SKILL.md (added) | — | — | 1,536 | 512 | +512 | 600 |
| skills/classify-release/SKILL.md (added) | — | — | 1,397 | 466 | +466 | 500 |
| alwaysOn.context (skill listing) | 3,697 | 1,233 | 5,368 | 1,790 | +557 | 1,800 |
| **total (bodies)** | 249,979 | 83,331 | 269,219 | 89,747 | +6416 | |

## [3.19.0] — 2026-11-02

### Added

- **The config file has a published JSON Schema, and doctor and setup check it.** Every key and
  every hook the skills read is now listed once, with its shape, default and the skill steps that
  call it; the schema (`schemas/ds-config.schema.json`) and the readable table
  (`skills/setup/references/seam-registry.md`) are generated from that list. `/devstride:doctor`
  and setup's validation checklist run it against your `.claude/ds-config.json`: a wrong shape (a
  list where a command belongs, both forms of `release.clearance`, `release.docsRepo`) fails, and
  an unknown key is a warning that suggests the key you probably meant, where before an unknown key
  was silently ignored. Point an editor at the schema with a top-level `"$schema"` for completion.
- **`repoLocalKeys`.** A list of key prefixes your own repository's tools read; the check leaves
  them alone.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.18.1 @ 74e50a0, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.18.1 | tokens@devstride--v3.18.1 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,094 | 10,698 | -1 | 10,700 |
| skills/build-item/SKILL.md | 23,999 | 8,000 | 23,999 | 8,000 | +0 | 8,000 |
| skills/release/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,987 | 7,996 | 23,987 | 7,996 | +0 | 8,000 |
| skills/plan/SKILL.md | 23,891 | 7,964 | 23,891 | 7,964 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,968 | 7,990 | 23,856 | 7,952 | -38 | 7,952 |
| skills/rebalance/SKILL.md | 17,409 | 5,803 | 17,409 | 5,803 | +0 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,470 | 4,824 | 14,470 | 4,824 | +0 | 4,900 |
| skills/pr/SKILL.md | 11,289 | 3,763 | 11,289 | 3,763 | +0 | 3,800 |
| skills/rationalize-gantt/SKILL.md | 7,902 | 2,634 | 7,902 | 2,634 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,483 | 2,495 | 7,483 | 2,495 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,583 | 1,528 | 4,583 | 1,528 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| alwaysOn.context (skill listing) | 3,697 | 1,233 | 3,697 | 1,233 | +0 | 1,300 |
| **total (bodies)** | 250,093 | 83,370 | 249,979 | 83,331 | -39 | |

## [3.18.1] — 2026-11-02

### Changed

- **The update check treats the repository's own maintainer files as unshipped.** `CLAUDE.md`,
  `.github/` and `.claude/` join the root documents and `scripts/` on the list of paths a commit
  after a release may change without a new version: `/devstride:update` and the session-start
  check still install the release beneath such a commit. As with every widening, machines on
  3.18.0 or older still count those paths as shipped until they update to this release.
- **This repository now runs the delivery loop it ships.** Maintainers get a committed loop config,
  a `plugin-release` skill that prepares and verifies a release, and three required checks on every
  pull request into `main`: the version-bump guard (now run once, when a draft is marked ready for
  review), an allowed branch shape, and a scan that keeps private references out of this public
  repository. Nothing changes for installations beyond the update check above.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.18.0 @ b7c7bab, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.18.0 | tokens@devstride--v3.18.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,999 | 8,000 | 23,999 | 8,000 | +0 | 8,000 |
| skills/release/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,987 | 7,996 | 23,987 | 7,996 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,968 | 7,990 | 23,968 | 7,990 | +0 | 8,000 |
| skills/plan/SKILL.md | 23,891 | 7,964 | 23,891 | 7,964 | +0 | 8,000 |
| skills/rebalance/SKILL.md | 17,409 | 5,803 | 17,409 | 5,803 | +0 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,470 | 4,824 | 14,470 | 4,824 | +0 | 4,900 |
| skills/pr/SKILL.md | 11,289 | 3,763 | 11,289 | 3,763 | +0 | 3,800 |
| skills/rationalize-gantt/SKILL.md | 7,902 | 2,634 | 7,902 | 2,634 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,483 | 2,495 | 7,483 | 2,495 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,583 | 1,528 | 4,583 | 1,528 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| alwaysOn.context (skill listing) | 3,697 | 1,233 | 3,697 | 1,233 | +0 | 1,300 |
| **total (bodies)** | 250,093 | 83,370 | 250,093 | 83,370 | +0 | |

## [3.18.0] — 2026-11-01

### Changed

- **`/devstride:doctor` no longer blocks the build that follows it.** Doctor is a read-only
  check that people are told to run first, so running `/devstride:doctor` and then
  `/devstride:build-item` in one session used to be refused with "start it in a new session".
  Doctor is now neutral in the one-job-class-per-session gate, like `/devstride:update`. When the
  gate does block a command, its message now offers `--same-session` first and warns that `/clear`
  ends the session, giving up anything it holds, such as a checkout lease.
- **Doctor reads the whole checkout in one run.** When the plugin is behind, doctor now records
  `/devstride:update` as the first next action and carries on through every remaining section,
  instead of stopping there and needing a second run after the update.
- **Doctor's seven-day CI measurement is opt-in.** The run-once audit, the slowest network-bound
  part of a full run, now runs only on `/devstride:doctor ci --audit`. A plain run prints one
  line pointing to `/devstride:ci-audit`, which measures the same thing.

### Fixed

- **The session-start hook no longer leaves committed status lines modified.** It used to rewrite
  `.claude/statusline.sh` in every checkout whenever the plugin shipped a newer copy, even where
  the repository's own branch already had that copy, leaving trees dirty with content they were
  about to receive anyway and blocking tooling that refuses a dirty tree. For a committed status
  line it now leaves the work tree alone when the branch's upstream (or `origin/<baseBranch>`)
  already carries the newer copy, and prints one line instead:
  `status line v<x> is already on <ref>; pull to get it`. It also leaves it alone, silently, on a detached checkout and on the
  base, production or any `protectedBranches` branch. On a feature branch it still refreshes the
  file and asks you to commit it; that advice is no longer printed anywhere else. The session
  record's `statusLine` gains two values, `on-upstream:<old>:<new>:<ref>` and `held:<old>:<new>`.
- **The status line's backup no longer lands in the work tree.** The previous copy is now kept as
  `devstride/statusline.bak` in the repository's git directory
  (`git rev-parse --git-common-dir`), so a refresh no longer leaves an untracked `.claude/statusline.sh.bak`
  behind. A `.bak` left by an earlier version is not touched; delete it when you no longer need it.
  A folder that is not a git repository keeps the backup beside the file, as before.
- **The plugin's update check no longer fails while the status line is running.** The status line
  loaded one of the plugin's Python helpers on every refresh, and Python saved a compiled copy of it
  (`hooks/__pycache__/`) inside the installed plugin. The update check counted that copy as a
  foreign file and refused with `installed-payload-mismatch`; deleting it did not help, because the
  next refresh wrote it again. The status line now compiles the helper from its source, so nothing
  is written into the plugin, and the update check ignores Python cache folders and compiled files
  that are not part of the release. The managed status line's marker moves to v3.18.0, so every
  repository's copy picks up the change. **A machine still on 3.17.0 runs the old check**, so update
  it once with the native commands: `claude plugin marketplace update devstride`, then
  `claude plugin update devstride@devstride --scope project`, then restart sessions.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.17.0 @ 010d6e1, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.17.0 | tokens@devstride--v3.17.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,999 | 8,000 | 23,999 | 8,000 | +0 | 8,000 |
| skills/release/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,987 | 7,996 | 23,987 | 7,996 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,962 | 7,988 | 23,968 | 7,990 | +2 | 8,000 |
| skills/plan/SKILL.md | 23,891 | 7,964 | 23,891 | 7,964 | +0 | 8,000 |
| skills/rebalance/SKILL.md | 17,409 | 5,803 | 17,409 | 5,803 | +0 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,470 | 4,824 | 14,470 | 4,824 | +0 | 4,900 |
| skills/pr/SKILL.md | 11,289 | 3,763 | 11,289 | 3,763 | +0 | 3,800 |
| skills/rationalize-gantt/SKILL.md | 7,902 | 2,634 | 7,902 | 2,634 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,483 | 2,495 | 7,483 | 2,495 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,583 | 1,528 | 4,583 | 1,528 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| alwaysOn.context (skill listing) | 3,697 | 1,233 | 3,697 | 1,233 | +0 | 1,300 |
| **total (bodies)** | 250,087 | 83,368 | 250,093 | 83,370 | +2 | |

## [3.17.0] — 2026-10-31

### Added

- **The status line says when this session runs an older plugin than it could.** A session keeps
  the plugin copy it loaded until `/reload-plugins` or a restart, so after an update on disk
  nothing in the session said it was still on the old one. A new `Plugin` segment now shows, in
  red, `3.15.0 → 3.16.0 · /reload-plugins` when a newer copy is installed than this session
  loaded, and, in yellow, `3.16.0 (3.16.1 out · /devstride:update)` when this session runs the
  installed copy and a newer release is published (not while the repository pins the plugin or
  switches `plugin.updateCheck` off). Nothing renders otherwise, and nothing renders whenever the
  running version cannot be read. `statusLine.hiddenSegments` hides it like any other segment
  (key `plugin`). The managed status line moves to `v3.17.0`.
- **A per-session record of the loaded plugin.** New `hooks/session-runtime.py`, registered on
  every SessionStart (no matcher: startup, resume, clear and compact) and every prompt, writes
  `${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/sessions/<session_id>.json` with the version the
  loaded copy carries; it is rewritten on every prompt, so the first prompt after a reload records
  what was actually loaded, and records older than 7 days are pruned. Its `check --session <id>
  [--repo <dir>]` prints the verdict (`reload`, `update`, `current`, `unknown`) for the status line
  and for any repository tooling that wants it; a `/reload-plugins` after the record was written
  reads as `current` until the next prompt, so a successful reload never shows a false warning.
  python3 and the standard library only; every failure exits 0 silently.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.16.0 @ ad4bff9, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.16.0 | tokens@devstride--v3.16.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,999 | 8,000 | 23,999 | 8,000 | +0 | 8,000 |
| skills/release/SKILL.md | 23,994 | 7,998 | 23,994 | 7,998 | +0 | 8,000 |
| skills/review/SKILL.md | 23,987 | 7,996 | 23,987 | 7,996 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,962 | 7,988 | 23,962 | 7,988 | +0 | 8,000 |
| skills/plan/SKILL.md | 23,891 | 7,964 | 23,891 | 7,964 | +0 | 8,000 |
| skills/rebalance/SKILL.md | 17,409 | 5,803 | 17,409 | 5,803 | +0 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,470 | 4,824 | 14,470 | 4,824 | +0 | 4,900 |
| skills/pr/SKILL.md | 11,289 | 3,763 | 11,289 | 3,763 | +0 | 3,800 |
| skills/rationalize-gantt/SKILL.md | 7,902 | 2,634 | 7,902 | 2,634 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,483 | 2,495 | 7,483 | 2,495 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,583 | 1,528 | 4,583 | 1,528 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| alwaysOn.context (skill listing) | 3,697 | 1,233 | 3,697 | 1,233 | +0 | 1,300 |
| **total (bodies)** | 250,087 | 83,368 | 250,087 | 83,368 | +0 | |

## [3.16.0] — 2026-10-31

### Changed

- **A release hands its clearance back as soon as the next release could safely start.** With
  `release.clearance` set, the release used to hold clearance through documentation, release notes
  and the whole close-out, so every other session waited on work no release depends on. It now
  hands back at the new step **5b**: once the post-deploy check has passed (including anything the
  check must publish before the next release), production is synced into the release source, the
  release branch is deleted and the support train is level. Documentation (now **5c**), the
  post-deploy check's own close-out (**5d**, below) and release notes (now **5e**) run after the
  hand-back, in the same session, one at a time. A failed check, or a 5b that stops early, still
  keeps clearance for the retry. Step 6 is now the recap. The `docs` heartbeat phase is gone.
- **One release session, never two.** The release skill now says plainly that steps 5a–6 run in
  order in one session, and that a release session that may still be running is never resumed,
  re-invoked or messaged in a way that starts a second copy — two copies close out twice.

### Added

- **Close-out owed.** `release --owed <item>` (repeatable) records the work still owed after the
  hand-back in a local file beside the clearance record; `status` shows it (`Close-out owed: …`,
  `closeOutOwed` in `--json`, and a `close-out owed · …` short line while nothing is held), and the
  new `owed [--done <item>] [--clear] [--release <name>] [--pr <n>]` command settles it (this
  session's own entry first), so a session that
  dies after the hand-back leaves a visible trace. A repository-supplied provider may add
  `commands.owed`; without it the recap names the owed work.
- **Stuck-phase alarm.** The clearance record now carries `phaseStartedAt`, stamped when a
  heartbeat changes the phase. `release.clearance.phaseBudgetMinutes` (new; defaults `pre-ship`
  120, `deploy` 60, `close-out` 45 minutes; `0` switches a phase off) marks a live release whose
  phase has run past its budget as STUCK: `status`, every BUSY line, `--json` (`stuck`,
  `phaseMinutes`, `phaseBudgetMinutes`) and the status line (red) show it with the holder's session
  and machine. `claim --wait` ends once with exit `5` when it finds the holder stuck, so the waiting
  session tells the owner, then waits on with `--ignore-stuck`. STUCK never takes over: adopting a
  stuck clearance that is still alive needs `adopt --yes --original-stopped`, the owner's word that
  the original session has stopped.
- **`close-out` mode for the post-deploy check.** A `release.postDeployCheckSkill` that also owns
  work nothing else waits on (messages owed once a release is live, local clean-up) prints
  `CLOSE-OUT OWED: <list>` after its evidence; the release then invokes it once more with
  `close-out` after documentation, outside the clearance. A skill that prints no such line is never
  invoked that way.

### Upgrading

- Nothing to change for the hand-back. A repository whose post-deploy check does long work after
  health (clean-up, sending messages) should move it into the new `close-out` mode, so it no longer
  holds the clearance. A repository that wraps the provider's commands can pass `--owed` through
  `release` and expose `owed`.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.15.1 @ 49cfac1, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.15.1 | tokens@devstride--v3.15.1 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,999 | 8,000 | 23,999 | 8,000 | +0 | 8,000 |
| skills/release/SKILL.md | 23,957 | 7,986 | 23,994 | 7,998 | +12 | 8,000 |
| skills/review/SKILL.md | 23,987 | 7,996 | 23,987 | 7,996 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,962 | 7,988 | 23,962 | 7,988 | +0 | 8,000 |
| skills/plan/SKILL.md | 23,891 | 7,964 | 23,891 | 7,964 | +0 | 8,000 |
| skills/rebalance/SKILL.md | 17,409 | 5,803 | 17,409 | 5,803 | +0 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,470 | 4,824 | 14,470 | 4,824 | +0 | 4,900 |
| skills/pr/SKILL.md | 11,289 | 3,763 | 11,289 | 3,763 | +0 | 3,800 |
| skills/rationalize-gantt/SKILL.md | 7,902 | 2,634 | 7,902 | 2,634 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,483 | 2,495 | 7,483 | 2,495 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,583 | 1,528 | 4,583 | 1,528 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| alwaysOn.context (skill listing) | 3,697 | 1,233 | 3,697 | 1,233 | +0 | 1,300 |
| **total (bodies)** | 250,050 | 83,356 | 250,087 | 83,368 | +12 | |

## [3.15.1] — 2026-10-30

### Fixed

- **Skills use the status and workstream names DevStride serves.** DevStride renamed lanes to
  statuses and folders to workstreams and is retiring the old aliases. `rationalize-gantt` no
  longer sends the deprecated `folders` key with every `bulk_update_items` call (only `workItems`
  is required), the one-off handoff gives `create_item` the board's not-started `statusId`
  instead of `laneId`, and `build-item`, `comprehend-plan`, `plan`, `rebalance` and
  `create-defect` say status where they said lane.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.15.0 @ f2b8515, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.15.0 | tokens@devstride--v3.15.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,999 | 8,000 | 23,999 | 8,000 | +0 | 8,000 |
| skills/review/SKILL.md | 23,987 | 7,996 | 23,987 | 7,996 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,962 | 7,988 | 23,962 | 7,988 | +0 | 8,000 |
| skills/release/SKILL.md | 23,957 | 7,986 | 23,957 | 7,986 | +0 | 8,000 |
| skills/plan/SKILL.md | 23,888 | 7,963 | 23,891 | 7,964 | +1 | 8,000 |
| skills/rebalance/SKILL.md | 17,406 | 5,802 | 17,409 | 5,803 | +1 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,470 | 4,824 | 14,470 | 4,824 | +0 | 4,900 |
| skills/pr/SKILL.md | 11,289 | 3,763 | 11,289 | 3,763 | +0 | 3,800 |
| skills/rationalize-gantt/SKILL.md | 7,936 | 2,646 | 7,902 | 2,634 | -12 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,481 | 2,494 | 7,483 | 2,495 | +1 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,575 | 1,525 | 4,583 | 1,528 | +3 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| alwaysOn.context (skill listing) | 3,697 | 1,233 | 3,697 | 1,233 | +0 | 1,300 |
| **total (bodies)** | 250,068 | 83,362 | 250,050 | 83,356 | -6 | |

## [3.15.0] — 2026-10-30

### Added

- **`release.deployApproval`**: an optional command that approves a production deploy that waits
  for one (a protected environment, a manual gate). The release skill runs it right after the
  production merge (step 5a, so a resumed release approves too) with the merge commit as `RELEASE_COMMIT`, because the owner's yes to the
  release is the approval of its deploy: exit 0 means approved and read back, `2` means the deploy
  is not waiting yet and is retried on an interval, anything else stops the release. The owner is
  never sent to a provider's interface to approve, and a yes voided by a head change voids the
  approval. Unset, the deploy runs on its own exactly as before. `doctor` checks it resolves; set
  it by hand (`setup` does not ask).

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.14.0 @ b90948b, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.14.0 | tokens@devstride--v3.14.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,999 | 8,000 | 23,999 | 8,000 | +0 | 8,000 |
| skills/review/SKILL.md | 23,987 | 7,996 | 23,987 | 7,996 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,987 | 7,996 | 23,962 | 7,988 | -8 | 8,000 |
| skills/plan/SKILL.md | 23,888 | 7,963 | 23,888 | 7,963 | +0 | 8,000 |
| skills/release/SKILL.md | 23,659 | 7,887 | 23,788 | 7,930 | +43 | 8,000 |
| skills/rebalance/SKILL.md | 17,406 | 5,802 | 17,406 | 5,802 | +0 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,470 | 4,824 | 14,470 | 4,824 | +0 | 4,900 |
| skills/pr/SKILL.md | 11,289 | 3,763 | 11,289 | 3,763 | +0 | 3,800 |
| skills/rationalize-gantt/SKILL.md | 7,936 | 2,646 | 7,936 | 2,646 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,481 | 2,494 | 7,481 | 2,494 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,575 | 1,525 | 4,575 | 1,525 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| alwaysOn.context (skill listing) | 3,697 | 1,233 | 3,697 | 1,233 | +0 | 1,300 |
| **total (bodies)** | 249,795 | 83,271 | 249,899 | 83,306 | +35 | |

## [3.14.0] — 2026-10-30

### Added

- **`review.localEffort`** (`initial`, `followUp`, `safety`): the reasoning tier the local CLI's
  `<effort>` receives per round kind. The first full round keeps the repository's deepest tier, a
  contextual follow-up over the fixes runs at the `followUp` tier, and a round verifying a fix for
  a verified P1 or serious P2 runs at `safety` (absent → `initial`). Each launch records the tier
  and the field that chose it in the ledger. Absent key → the task/risk route, as before. Contract:
  `skills/review/references/delta-re-review.md` § Local effort per round.
- **Absorb late train landings** (`release`, `release-branch.md` §1 step 4a): a one-off that lands
  on the support train after the release cut its snapshot is named while the snapshot pull request
  is still a draft, and on the owner's instruction the release merges the train at a named commit
  into the snapshot, rewrites the range marker, title and body so close-out marks exactly what
  shipped, and gives the absorbed range its own full review by every configured engine, outside
  the cycle budget, before the ready-flip. Only the new train work is checked against the
  exclusions; after the ready-flip the offer closes and later landings ship next time.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.13.0 @ 72ef985, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.13.0 | tokens@devstride--v3.13.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,999 | 8,000 | 23,999 | 8,000 | +0 | 8,000 |
| skills/review/SKILL.md | 23,900 | 7,967 | 23,987 | 7,996 | +29 | 8,000 |
| skills/doctor/SKILL.md | 23,987 | 7,996 | 23,987 | 7,996 | +0 | 8,000 |
| skills/plan/SKILL.md | 23,888 | 7,963 | 23,888 | 7,963 | +0 | 8,000 |
| skills/release/SKILL.md | 23,560 | 7,854 | 23,659 | 7,887 | +33 | 7,900 |
| skills/rebalance/SKILL.md | 17,406 | 5,802 | 17,406 | 5,802 | +0 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,470 | 4,824 | 14,470 | 4,824 | +0 | 4,900 |
| skills/pr/SKILL.md | 11,289 | 3,763 | 11,289 | 3,763 | +0 | 3,800 |
| skills/rationalize-gantt/SKILL.md | 7,936 | 2,646 | 7,936 | 2,646 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,481 | 2,494 | 7,481 | 2,494 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,575 | 1,525 | 4,575 | 1,525 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| alwaysOn.context (skill listing) | 3,697 | 1,233 | 3,697 | 1,233 | +0 | 1,300 |
| **total (bodies)** | 249,609 | 83,209 | 249,795 | 83,271 | +62 | |

## [3.13.0] — 2026-10-29

### Added — opt-in release economies: review once, test once

Every key below is optional and opt-in; a repository that sets none sees no change.

- **`release.productionReview`** (`reviewIdenticalTree`, `highRiskPaths`, `highRiskEngine`): when the
  production pull request's tree is identical to the tree a full review settled on the way into
  `releaseSource`, `release` skips the merge-gate review there and runs one pass of
  `highRiskEngine` over the changed files under `highRiskPaths` only, then hands the pull request
  to `review`'s pre-ship resume, which marks it ready and settles CI. A tree that differs (a fix on
  the release branch, a hotfix merge) gets `review`'s follow-up over the difference, with its own
  scope rules. Contract: `skills/release/references/review-once.md`.
- **`onlyWhenTouched: true` on a `releaseOnly` pre-ship check**: the check runs only when the
  release diff — taken at the head as it stands when the checks run, recomputed when the head
  moves — touches its `pathGlobs` (reported when skipped). Without the field, `pathGlobs` on a
  `releaseOnly` entry stays ignored and the check runs at every release, as before.
- **`release.syncWorkflow`**: when a workflow syncs the production branch back into the source,
  the release close-out waits for it (and stops with its link if it is left open) instead of
  opening a second sync pull request.
- **A support train that carries reviewed release units** (only with `release.productionReview`
  set): with `epicIntegrationBranches.releaseTarget` set to the support train's branch, a finished epic joins
  the train through its reviewed release pull request, and the train pull request's review covers
  only the fast-merged one-offs, not the epics already reviewed.

### Changed

- Budget ratchets raised by exactly the text above: the `release` body 7,800 → 7,900,
  `setup/references/config-defaults.md` 12,900 → 13,050; `release/references/review-once.md` is
  budgeted at 1,100.

### Fixed

- **The status line's cache ages on Linux machines with uutils coreutils** (Ubuntu's newer
  `stat`): it now reads modification times with the GNU form first, so cached segments expire
  correctly instead of every call reading stale or missing data.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.12.0 @ 5f429f3, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.12.0 | tokens@devstride--v3.12.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,096 | 10,699 | 32,096 | 10,699 | +0 | 10,700 |
| skills/build-item/SKILL.md | 23,999 | 8,000 | 23,999 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,987 | 7,996 | 23,987 | 7,996 | +0 | 8,000 |
| skills/review/SKILL.md | 23,900 | 7,967 | 23,900 | 7,967 | +0 | 8,000 |
| skills/plan/SKILL.md | 23,888 | 7,963 | 23,888 | 7,963 | +0 | 8,000 |
| skills/release/SKILL.md | 23,332 | 7,778 | 23,560 | 7,854 | +76 | 7,900 |
| skills/rebalance/SKILL.md | 17,406 | 5,802 | 17,406 | 5,802 | +0 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,470 | 4,824 | 14,470 | 4,824 | +0 | 4,900 |
| skills/pr/SKILL.md | 11,289 | 3,763 | 11,289 | 3,763 | +0 | 3,800 |
| skills/rationalize-gantt/SKILL.md | 7,936 | 2,646 | 7,936 | 2,646 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,481 | 2,494 | 7,481 | 2,494 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,575 | 1,525 | 4,575 | 1,525 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| alwaysOn.context (skill listing) | 3,697 | 1,233 | 3,697 | 1,233 | +0 | 1,300 |
| **total (bodies)** | 249,381 | 83,133 | 249,609 | 83,209 | +76 | |

## [3.12.0] — 2026-10-19

### Changed — BREAKING: the `enterprise` delivery profile is retired

- **Three profiles, not four**: `prototype`, `standard` and `extended`. The `enterprise` column is
  gone from the contract (`skills/plan/references/delivery-profiles.md`) and from `setup`'s
  defaults table. Its grain (one loop-hour stories, foundation work standing alone) cut work into
  pieces so small that review and merge ceremony cost more than the error exposure they removed —
  one program produced 70 stories where 28 sufficed — and every one of its rigor knobs is
  expressible as an override: `profileOverrides` with `fixFloor: "all-confirmed"`,
  `storyVerify: "full"`, `maxLocalReviewRounds: 2`, `understandReaders: 6`, plus
  `review.pollTimeoutMinutes: 20`. The contract documents that recipe, and `fixFloor`,
  `storyVerify` and `understandReaders` are now named override keys.
- **A `profile` of `enterprise` — in config or in a plan root's `Delivery profile:` marker — is an
  UNKNOWN profile.** Every skill that resolves a profile (`plan`, `rebalance`, `build-item`,
  `ultracode-build`, `review`, `setup`, `doctor`) falls back to `standard` and says so in its
  orientation line, with the override recipe, never silently. `rebalance <root> extended` (or
  `standard`) rewrites a marker.
- Grain order is now `standard` < `prototype` < `extended`; `setup` offers three choices; `doctor`
  names three.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.11.0 @ 1003a40, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.11.0 | tokens@devstride--v3.11.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,098 | 10,700 | 32,096 | 10,699 | -1 | 10,700 |
| skills/build-item/SKILL.md | 23,979 | 7,993 | 23,999 | 8,000 | +7 | 8,000 |
| skills/doctor/SKILL.md | 23,990 | 7,997 | 23,987 | 7,996 | -1 | 8,000 |
| skills/review/SKILL.md | 23,900 | 7,967 | 23,900 | 7,967 | +0 | 8,000 |
| skills/plan/SKILL.md | 23,922 | 7,974 | 23,888 | 7,963 | -11 | 8,000 |
| skills/release/SKILL.md | 23,332 | 7,778 | 23,332 | 7,778 | +0 | 7,800 |
| skills/rebalance/SKILL.md | 17,218 | 5,740 | 17,406 | 5,802 | +62 | 5,900 |
| skills/ultracode-build/SKILL.md | 14,398 | 4,800 | 14,470 | 4,824 | +24 | 4,900 |
| skills/pr/SKILL.md | 11,289 | 3,763 | 11,289 | 3,763 | +0 | 3,800 |
| skills/rationalize-gantt/SKILL.md | 7,936 | 2,646 | 7,936 | 2,646 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,481 | 2,494 | 7,481 | 2,494 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,321 | 2,107 | 6,321 | 2,107 | +0 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,575 | 1,525 | 4,575 | 1,525 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| alwaysOn.context (skill listing) | 3,697 | 1,233 | 3,697 | 1,233 | +0 | 1,300 |
| **total (bodies)** | 249,140 | 83,053 | 249,381 | 83,133 | +80 | |

## [3.11.0] — 2026-10-18

### Added

- **Release clearance: one cleared release at a time, across every machine and account.** A
  repository whose releases are cut from more than one machine, or by more than one person or
  agent, can set `release.clearance` (`{ "provider": "github" }`, or five commands of its own).
  The release skill then CLAIMS clearance before it touches the support train or cuts a release
  branch (step 0a, `claim --wait`), waits and names who holds it when denied, heartbeats each
  phase so a crashed session cannot hold the runway forever, and hands clearance back as the
  last act of its close-out — after the sync pull request and the branch deletion, so a failed
  post-deploy check keeps it for the retry. A stale clearance (heartbeat older than
  `staleMinutes`, default 20) whose pull request merged or closed, or that never opened one, is
  reclaimed by the next claim; one whose pull request is still open is ADOPTED with the owner's
  yes, on the existing adopted-release-branch path, never deleted. Nothing ever blocks a hotfix:
  `branch-hotfix` never claims, and the release in flight learns of a landed hotfix from the
  provider's `status` and re-reviews. Absent or null, nothing changes.
  - **The built-in provider** (`skills/release/scripts/clearance-github.sh`) keeps the clearance in
    the custom ref `refs/clearance/release`, pointing at a tag object whose message is the record
    (holder, user, machine, purpose, phase, branch, pull request, takenAt, heartbeatAt). Every move
    of the ref is a compare-and-swap through `git push --force-with-lease` — a claim expects no
    ref, a heartbeat, adoption or stale takeover expects exactly the object it read — so there is
    no look-then-act anywhere; the ref is neither a branch nor a tag, so it triggers no workflow
    and matches no ruleset pattern. It needs git and `gh`. A claim starts a detached keeper that
    re-stamps the heartbeat while the claiming agent process lives, so a long review or deploy
    wait never reads as stale and a crashed agent goes stale on schedule. It writes a local record
    (`~/.cache/devstride/release-clearance/<owner>__<repo>.json`, one per repository) so a hook can answer "does this session hold
    clearance?" without the network. The holder identity is the same rule as a pool lease
    (`DEVSTRIDE_LEASE_TOKEN`, else the agent session ids, else a printed token).
  - **The contract** — five commands (`claim`, `status`, `heartbeat`, `release`, `adopt`), their
    exit codes and first lines — is `skills/release/references/clearance.md`, so a repository can
    supply its own provider. `status` lists the oldest open release pull request (on final), the
    ones waiting, and every hotfix landed since the claim — derived from GitHub, never recorded.
  - **The status line gains a `Release` segment** (`release/26-10-17 · alice · ci`, `· STALE`
    past the threshold) from the provider's `status --short`, cached like the PR segment and blank
    when clear; the managed script marker is now v3.2.0. Transient: never asked about.
  - **`setup ci` offers a fifth mechanic, release ordering**, once clearance is set: the
    `release-tower` GitHub check from `skills/setup/references/ci-templates/` — `pull_request_target`
    on the production branch, run from the default branch, the head never checked out — which
    passes a hotfix head, the oldest open release pull request and a pull request carrying
    `releaseTower.overrideLabel` (default `release-tower-override`), holds a later release pull
    request with "<head> (#n) is on final; this release waits" and re-runs it by itself when the
    one ahead closes, and gives any other head a retarget line. Making it required on the production
    branch's ruleset is the owner's change, after it has posted green on a real release.
  - `doctor` audits `release.clearance` (both keys, an unknown provider, a missing verb, an
    unreadable ref) and recognizes `releaseTower`.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.10.0 @ aaf7445, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.10.0 | tokens@devstride--v3.10.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,012 | 10,671 | 32,098 | 10,700 | +29 | 10,700 |
| skills/doctor/SKILL.md | 23,987 | 7,996 | 23,990 | 7,997 | +1 | 8,000 |
| skills/build-item/SKILL.md | 23,979 | 7,993 | 23,979 | 7,993 | +0 | 8,000 |
| skills/plan/SKILL.md | 23,922 | 7,974 | 23,922 | 7,974 | +0 | 8,000 |
| skills/review/SKILL.md | 23,900 | 7,967 | 23,900 | 7,967 | +0 | 8,000 |
| skills/release/SKILL.md | 21,836 | 7,279 | 23,332 | 7,778 | +499 | 7,800 |
| skills/rebalance/SKILL.md | 17,218 | 5,740 | 17,218 | 5,740 | +0 | 5,800 |
| skills/ultracode-build/SKILL.md | 14,398 | 4,800 | 14,398 | 4,800 | +0 | 4,800 |
| skills/pr/SKILL.md | 11,289 | 3,763 | 11,289 | 3,763 | +0 | 3,800 |
| skills/rationalize-gantt/SKILL.md | 7,936 | 2,646 | 7,936 | 2,646 | +0 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,481 | 2,494 | 7,481 | 2,494 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,034 | 2,012 | 6,321 | 2,107 | +95 | 2,200 |
| skills/insert-defect/SKILL.md | 4,714 | 1,572 | 4,714 | 1,572 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,575 | 1,525 | 4,575 | 1,525 | +0 | 1,600 |
| skills/insert-story/SKILL.md | 4,037 | 1,346 | 4,037 | 1,346 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| alwaysOn.context (skill listing) | 3,697 | 1,233 | 3,697 | 1,233 | +0 | 1,300 |
| **total (bodies)** | 247,268 | 82,429 | 249,140 | 83,053 | +624 | |

## [3.10.0] — 2026-10-06

### Fixed

- **An epic's stories are Done when the epic reaches its release target, not when they merge onto
  its integration branch.** `build-item` marked every story Done at its merge onto the epic's
  branch, so a board showed whole epics as finished while their release pull request was still a
  draft and none of that code had been fully reviewed or reached the base branch. A story merged
  onto its epic's branch is now *landed*: it moves to a "merged, awaiting release" status (below),
  always gets a comment naming the branch and merge commit, and keeps the dates of that merge.
  Right after the epic's release pull request merges, step 8 closes out the epic itself — a comment
  naming that pull request, and Done where the epic tracks a status — and then marks every landed
  story Done with a comment linking that pull request. It writes no dates, so it needs no scheduler
  check and leaves the plan's chart as it was. A one-off on the support train keeps its own shape:
  a comment, its status unchanged, Done when `release` ships the train.
  - **Blocking follows.** A blocker the integration branch's git history shows as landed satisfies
    a story in the same epic, so an epic still runs story after story. The merged status alone
    never does, since a column of that name often holds an open code review. A blocker in a
    different epic is satisfied only when Done, so the next epic waits until the previous one has
    shipped.
  - **Edges between epics run one way.** Two epics each waiting on the other could never release.
    The loop reports such a wait as a release-unit cycle naming the edge to repoint, instead of a
    plain "blocked"; `insert-story` and `insert-defect` put a story spliced next to landed work in
    that work's epic; and `plan` wires edges between epics one way only.
  - **The record is the git history the loop already writes** — the integration branch's
    first-parent merge subjects, read the way `release` reads the support train — so nothing new
    is stored on the items. A story pull request merged into an integration branch, or into the
    support train, sets GitHub's default merge subject explicitly, so a repository that names merge
    commits after the pull request title still leaves the story's number to read, for the epic's
    close-out and for `release` closing the train's one-offs. The epic's release pull request is cut
    merge-only: when its base moves during review the base is merged in, never rebased, so the
    story merges it is read from stay intact.
  - **A release nobody closed out is finished by the next run.** When an owner merges the release
    (auto-release off), or a run stops right after the merge, the next `/devstride:build-item
    <root>` finds the stories' landed comments, sees their merges on the release target, reads the
    stories from the release merge commit, closes out the epic and marks the stories Done, before
    choosing what to build. The epic is closed out before its stories and every part skips what is
    already done, so a run that stops part-way leaves a story open for the next run to finish from.
    This keys on the comment, never the status, which may be switched off or missing. A landed
    story whose merge the git history does not show is reported, and the loop asks.
  - **A story is never built twice, even when named by number.** `/devstride:build-item <story>` on
    a story that is Done, landed or waiting on the support train reports where it stands and stops
    before marking it In Progress; a landed one whose release has merged is closed out first.
    Before, a story named by number was built again whatever its state.
  - **A run that finds an epic with every story landed reports "N landed, awaiting their
    release"**, not "plan complete", and with auto-release on it cuts that epic's release. The
    remaining-story count that triggers the epic release ignores landed stories, so an epic still
    releases at zero.
  - **Skills that read DevStride but not git** — `comprehend-plan`, `insert-story`/`insert-defect`,
    `rationalize-gantt` and `rebalance` — count a story as landed when it is in the merged status or
    carries the landed comment. `comprehend-plan` reports landed stories separately; a splice
    treats them as not open; `rationalize-gantt` counts them as done when re-dating only open work;
    `rebalance` leaves them untouched and does not mistake one for a running loop.

### Changed

- **A minor review finding is dismissed with its reason, not filed as deferred work.** A finding
  left unfixed — below the profile's fix floor, or outside the story's scope — that is minor (not a
  P1, not a security finding, and not both likely to happen and material) is now dismissed with a
  one-line reason in the pull request or merge commit, and nothing is filed for it. Only a finding
  worth filing, and deliberately postponed, still becomes a deferred defect beside the plan; scope
  a review finds missing is always spliced in as a story. Before, `build-item` filed every such
  finding as a deferred defect, which filled deferred containers with work nobody would build.
  `review` defines "worth filing" once, at its triage step, and every other skill uses that
  definition. `release` files the deferrals its own review and the support train's pull request
  hand back the same way — a deferred defect beside the plan, never spliced into its order — and
  leaves a dismissed finding dismissed.

### Added

- **`epicIntegrationBranches.mergedStatusName`** (default `"Review"`) names the status a landed
  story moves to. It is matched by name in each work type's status collection, so one setting
  works in any organization; `null`, or an organization with no status of that name, leaves the
  story's status as it is, with the comment and the git history as the record. The status is only
  the visible signal: the build loop decides from the git history and the comment.

### Documentation

- **The README now opens with how the loop works and why**: five ideas (a walkable plan,
  release units, fast mode, review before CI, and profiles with human decisions kept human). It
  links to the full explanation on docs.devstride.com.

### Upgrading

- Stories already marked Done by an earlier version stay Done and keep satisfying their
  dependents. Only stories merged from this version on wait for their epic's release.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.9.0 @ 1f8a34f, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.9.0 | tokens@devstride--v3.9.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,012 | 10,671 | 32,012 | 10,671 | +0 | 10,700 |
| skills/doctor/SKILL.md | 23,987 | 7,996 | 23,987 | 7,996 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,987 | 7,996 | 23,979 | 7,993 | -3 | 8,000 |
| skills/plan/SKILL.md | 23,813 | 7,938 | 23,922 | 7,974 | +36 | 8,000 |
| skills/review/SKILL.md | 24,000 | 8,000 | 23,900 | 7,967 | -33 | 8,000 |
| skills/release/SKILL.md | 21,726 | 7,242 | 21,836 | 7,279 | +37 | 7,300 |
| skills/rebalance/SKILL.md | 17,062 | 5,688 | 17,218 | 5,740 | +52 | 5,800 |
| skills/ultracode-build/SKILL.md | 14,333 | 4,778 | 14,398 | 4,800 | +22 | 4,800 |
| skills/pr/SKILL.md | 11,291 | 3,764 | 11,289 | 3,763 | -1 | 3,800 |
| skills/rationalize-gantt/SKILL.md | 7,755 | 2,585 | 7,936 | 2,646 | +61 | 2,700 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,288 | 2,430 | 7,481 | 2,494 | +64 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,034 | 2,012 | 6,034 | 2,012 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 4,730 | 1,577 | 4,714 | 1,572 | -5 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,468 | 1,490 | 4,575 | 1,525 | +35 | 1,600 |
| skills/insert-story/SKILL.md | 4,025 | 1,342 | 4,037 | 1,346 | +4 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| alwaysOn.context (skill listing) | 3,697 | 1,233 | 3,697 | 1,233 | +0 | 1,300 |
| **total (bodies)** | 246,461 | 82,160 | 247,268 | 82,429 | +269 | |

## [3.9.0] — 2026-10-02

### Added

- **The routing rule is now one runnable file.** `skills/build-item/scripts/routing.py` decides
  where an item lands — its nearest epic's integration branch, the support train, or the base
  branch — and names its branches, with JSON in and out and no dependencies beyond Python 3.
  `build-item` follows its answer instead of re-deriving the rule from prose, and Codex, scripts or
  people can run the same file and get the same answer. `routing-fixtures.json` beside it holds the
  canonical examples, so a repository that implements the rule in its own tooling can test that
  implementation against them and fail when the two drift.
  The caller says whether the item is a one-off (`oneOff`: a one-off filed under an Epic never
  uses that epic's branch) and, when the config has no `hierarchyRoles`, passes the roles it
  resolved from the organization's work-type hierarchy (`roles`); without either source of roles
  the helper stops with an error rather than guessing. `epicSlug` carries the epic's slug under a
  repository's own `epicIntegrationBranches.slugRule`.

### Fixed

- **An epic's integration branch cut under an earlier naming is found again.** The fallback
  lookup `*/<epic-number>-*` matched only two-segment names, so a dated branch such as
  `jane/26-10-01/I200-release-trains` was missed and the loop could cut a second integration branch
  for the same epic. Any branch on origin whose last path segment starts with the epic's number
  (with or without an `epic-` marker) now stops the loop with a question instead.
- **A pattern without `<epic-number>` is matched on the epic's title slug**, as the working-base
  text always said, instead of matching every integration branch.
- **A branch named explicitly as the working base is refused** when it is the release source or
  matches `release.releaseBranchPattern`, not only when `protectedBranches` lists it.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.8.0 @ 66f8fef, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.8.0 | tokens@devstride--v3.8.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,012 | 10,671 | 32,012 | 10,671 | +0 | 10,700 |
| skills/review/SKILL.md | 24,000 | 8,000 | 24,000 | 8,000 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,987 | 7,996 | 23,987 | 7,996 | +0 | 8,000 |
| skills/build-item/SKILL.md | 23,996 | 7,999 | 23,987 | 7,996 | -3 | 8,000 |
| skills/plan/SKILL.md | 23,813 | 7,938 | 23,813 | 7,938 | +0 | 8,000 |
| skills/release/SKILL.md | 21,726 | 7,242 | 21,726 | 7,242 | +0 | 7,300 |
| skills/rebalance/SKILL.md | 17,062 | 5,688 | 17,062 | 5,688 | +0 | 5,700 |
| skills/ultracode-build/SKILL.md | 14,333 | 4,778 | 14,333 | 4,778 | +0 | 4,800 |
| skills/pr/SKILL.md | 11,291 | 3,764 | 11,291 | 3,764 | +0 | 3,800 |
| skills/rationalize-gantt/SKILL.md | 7,755 | 2,585 | 7,755 | 2,585 | +0 | 2,600 |
| skills/ci-audit/SKILL.md | 7,570 | 2,524 | 7,570 | 2,524 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,288 | 2,430 | 7,288 | 2,430 | +0 | 2,500 |
| skills/branch-hotfix/SKILL.md | 6,034 | 2,012 | 6,034 | 2,012 | +0 | 2,100 |
| skills/insert-defect/SKILL.md | 4,730 | 1,577 | 4,730 | 1,577 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,468 | 1,490 | 4,468 | 1,490 | +0 | 1,500 |
| skills/insert-story/SKILL.md | 4,025 | 1,342 | 4,025 | 1,342 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,999 | 1,333 | 3,999 | 1,333 | +0 | 1,400 |
| skills/push/SKILL.md | 3,005 | 1,002 | 3,005 | 1,002 | +0 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,577 | 859 | 2,577 | 859 | +0 | 900 |
| alwaysOn.context (skill listing) | 3,697 | 1,233 | 3,697 | 1,233 | +0 | 1,300 |
| **total (bodies)** | 246,470 | 82,163 | 246,461 | 82,160 | -3 | |

## [3.8.0] — 2026-10-01

### Upgrading

- **The release freeze is gone, whatever your configuration says.** Earlier versions froze the
  release source while a release pull request was ready: `release` settled or parked every open
  pull request into it before cutting, and `build-item` waited to merge until the release shipped.
  From 3.8.0 nothing is frozen and `ci.freezeBaseWhileReleasePrReady` is ignored. Without a release
  branch, a merge beneath a ready release pull request now advances its head, and the release's
  head check sends the review round again before the owner is asked. To keep merges from touching
  the release at all, set `release.releaseBranchPattern` (below). This is released as a MINOR
  rather than a MAJOR, deliberately: the key is not renamed or redefined, and the behaviour it
  guarded is replaced by an opt-in that removes its cause. Every other new behaviour is off until
  its key is set.

### Added

- **Releases can be cut as their own protected branch.** With `release.releaseBranchPattern` (for
  example `"release/<YY-MM-DD>[-n]"`), `release` cuts a branch from the release source and opens
  the production pull request from it, so the source keeps receiving merges while the release is
  reviewed; those merges ship in the next release. Without the key, the release pull request's head
  is the release source, as before.
  - The branch is protected: fixes are new commits, never a rebase, amend or force-push. A hotfix
    that reaches production meanwhile is merged into it and re-reviewed.
  - `release.releaseBranchFixExclusions` lists paths a fix on a release branch may not touch
    (deploy configuration, migrations). Such a fix is refused: merge it to the source normally,
    abandon the release branch and re-cut (`-2`, `-3` …).
  - After the release, `release` syncs production back into the source by pull request — without
    it, fixes made on the release branch would never reach the source — then deletes the release
    branch once both contain it.
- **One-off work can ride a support train.** With `supportTrain.branch`, an item with no release
  unit above it lands on one long-lived branch instead of the base branch; `supportTrain.fastMerges`
  lets it merge there after the local risk check and gate, without a pull request of its own. With
  `release.mergeTrainBeforeCut`, every release first takes a snapshot of the train (merged with the
  source), opens its pull request into the source, runs the full review, the pre-ship checks and CI
  once, merges it and marks each one-off it carried Done; the live train is then brought up to
  date. One-offs that land on the train meanwhile ship in the next release. A one-off is Done only
  when the train reaches the source. One-offs touching the fix-exclusion paths keep the base
  branch, and a train configured without `release.mergeTrainBeforeCut` is bypassed rather than
  stranding work.
- **`protectedBranches` entries may be patterns** (`release/*`). One anchored matching rule — `*`
  within a path segment, `**` across segments, a date token, an optional `-<n>` — is used for
  protected branches, the release pattern and the fix exclusions.
- `doctor` warns when a release pattern has no matching protected-branch entry, reports a support
  train missing on the remote as created on first use, and reports each cloud reviewer's
  `requestPolicy`.

### Changed

- **A cloud reviewer can be asked once, at the final head.** With `requestPolicy: "final-head"` on
  a `review.automatedReviewers` entry, the reviewer is not requested when the pull request opens or
  on fix rounds; it is requested once, when every other finding is settled, on the head about to
  release CI — and once more only after a fix commit that answered one of its own findings (a
  verified P1 or serious P2 keeps the no-cap safety rule). Without the key, every round, as before.
- `build-item` finds an existing epic integration branch by matching `epicIntegrationBranches.pattern`
  (anchored) instead of a fixed shape, so a pattern that marks epic branches (for example
  `epic-<epic-number>-…`) still resolves. A branch found only by the old `*/<epic-number>-*` shape
  makes the loop ask rather than reuse it silently.
- `setup` no longer writes `ci.freezeBaseWhileReleasePrReady`; `ci-audit` points release-preview
  reruns at release branches instead.

### Removed

- The release freeze and `build-item`'s merge guard (see Upgrading).

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.7.0 @ cccb8a6, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.7.0 | tokens@devstride--v3.7.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,092 | 10,698 | 32,012 | 10,671 | -27 | 10,700 |
| skills/review/SKILL.md | 23,987 | 7,996 | 24,000 | 8,000 | +4 | 8,000 |
| skills/build-item/SKILL.md | 23,909 | 7,970 | 23,996 | 7,999 | +29 | 8,000 |
| skills/doctor/SKILL.md | 23,984 | 7,995 | 23,987 | 7,996 | +1 | 8,000 |
| skills/plan/SKILL.md | 23,813 | 7,938 | 23,813 | 7,938 | +0 | 8,000 |
| skills/release/SKILL.md | 18,909 | 6,303 | 21,726 | 7,242 | +939 | 7,300 |
| skills/rebalance/SKILL.md | 17,062 | 5,688 | 17,062 | 5,688 | +0 | 5,700 |
| skills/ultracode-build/SKILL.md | 14,333 | 4,778 | 14,333 | 4,778 | +0 | 4,800 |
| skills/pr/SKILL.md | 10,991 | 3,664 | 11,291 | 3,764 | +100 | 3,800 |
| skills/rationalize-gantt/SKILL.md | 7,755 | 2,585 | 7,755 | 2,585 | +0 | 2,600 |
| skills/ci-audit/SKILL.md | 7,466 | 2,489 | 7,570 | 2,524 | +35 | 2,600 |
| skills/create-defect/SKILL.md | 7,174 | 2,392 | 7,288 | 2,430 | +38 | 2,500 |
| skills/branch-hotfix/SKILL.md | 5,846 | 1,949 | 6,034 | 2,012 | +63 | 2,100 |
| skills/insert-defect/SKILL.md | 4,730 | 1,577 | 4,730 | 1,577 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,468 | 1,490 | 4,468 | 1,490 | +0 | 1,500 |
| skills/insert-story/SKILL.md | 4,025 | 1,342 | 4,025 | 1,342 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,887 | 1,296 | 3,999 | 1,333 | +37 | 1,400 |
| skills/push/SKILL.md | 2,875 | 959 | 3,005 | 1,002 | +43 | 1,100 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,447 | 816 | 2,577 | 859 | +43 | 900 |
| alwaysOn.context (skill listing) | 3,666 | 1,222 | 3,697 | 1,233 | +11 | 1,300 |
| **total (bodies)** | 242,552 | 80,858 | 246,470 | 82,163 | +1305 | |

## [3.7.0] — 2026-09-28

### Added

- **A cloud reviewer can be limited to pull requests into chosen branches.** A new optional `baseBranches` list on a `review.automatedReviewers` entry means the reviewer is requested only when a pull request's base is exactly one of those branches. For example, `["main"]` keeps a per-use reviewer such as Copilot on production releases and hotfixes, while the local engines cover every other pull request. Without the key, nothing changes: the reviewer is requested on every pull request.
  - A reviewer the scope leaves out is announced as not requested. It is never requested or waited on, and it is never reported as a failed engine.
  - One safety rule: if the local review engine fails on a pull request where every cloud reviewer was left out, no independent engine has reviewed it. `review` then stops for a human review, exactly as when every configured engine fails.
  - The match is against the pull request's own base branch on GitHub, re-read on every review run, so a retargeted pull request is re-scoped. A value that is not a list of names is treated as absent: a typo costs money, never coverage.
  - `doctor` reports each reviewer's scope and warns when the list is empty, which would mean the reviewer never runs. `setup` never writes the key.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.6.0 @ 8c5f11c, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.6.0 | tokens@devstride--v3.6.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,092 | 10,698 | 32,092 | 10,698 | +0 | 10,700 |
| skills/review/SKILL.md | 23,685 | 7,895 | 23,987 | 7,996 | +101 | 8,000 |
| skills/doctor/SKILL.md | 23,925 | 7,975 | 23,984 | 7,995 | +20 | 8,000 |
| skills/build-item/SKILL.md | 23,902 | 7,968 | 23,909 | 7,970 | +2 | 8,000 |
| skills/plan/SKILL.md | 23,813 | 7,938 | 23,813 | 7,938 | +0 | 8,000 |
| skills/release/SKILL.md | 18,900 | 6,300 | 18,909 | 6,303 | +3 | 6,400 |
| skills/rebalance/SKILL.md | 17,062 | 5,688 | 17,062 | 5,688 | +0 | 5,700 |
| skills/ultracode-build/SKILL.md | 14,333 | 4,778 | 14,333 | 4,778 | +0 | 4,800 |
| skills/pr/SKILL.md | 10,893 | 3,631 | 10,991 | 3,664 | +33 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 7,755 | 2,585 | 7,755 | 2,585 | +0 | 2,600 |
| skills/ci-audit/SKILL.md | 7,466 | 2,489 | 7,466 | 2,489 | +0 | 2,500 |
| skills/create-defect/SKILL.md | 7,174 | 2,392 | 7,174 | 2,392 | +0 | 2,400 |
| skills/branch-hotfix/SKILL.md | 5,846 | 1,949 | 5,846 | 1,949 | +0 | 2,000 |
| skills/insert-defect/SKILL.md | 4,730 | 1,577 | 4,730 | 1,577 | +0 | 1,600 |
| skills/comprehend-plan/SKILL.md | 4,468 | 1,490 | 4,468 | 1,490 | +0 | 1,500 |
| skills/insert-story/SKILL.md | 4,025 | 1,342 | 4,025 | 1,342 | +0 | 1,400 |
| skills/create-story/SKILL.md | 3,887 | 1,296 | 3,887 | 1,296 | +0 | 1,300 |
| skills/push/SKILL.md | 2,875 | 959 | 2,875 | 959 | +0 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 2,447 | 816 | 2,447 | 816 | +0 | 900 |
| alwaysOn.context (skill listing) | 3,666 | 1,222 | 3,666 | 1,222 | +0 | 1,300 |
| **total (bodies)** | 242,077 | 80,699 | 242,552 | 80,858 | +159 | |

## [3.6.0] — 2026-09-27

### Added

- **A fourth delivery profile, `extended`,** for coarser, multi-hour stories. It sits beside `prototype`, `standard` and `enterprise`, and only the size-shaped knobs move: story grain of about one release-unit-day, uncapped spec depth, up to four understand readers, and review breadth that may reach HIGH-RISK. Every safety knob and every floor is exactly `standard`'s. `plan`, `rebalance` and `build-item` accept the word, and `setup` offers it. The grain order is now stated: enterprise < standard < prototype < extended. `rebalance` sizes successors to the target profile's grain.

### Changed

- **Every loop skill now reads as a goal, the rules that must hold, and its hard floors, instead of a numbered script.** This covers `plan`, `comprehend-plan`, `rationalize-gantt`, `rebalance`, `build-item`, `ultracode-build`, `branch-feature`, `review`, `pr`, `push`, `release` and `branch-hotfix`. Nothing a skill guarantees has moved:
  - review settles before CI, and CI runs once;
  - an owner says yes before production;
  - the checkout-pool lease is taken;
  - auth and migration diffs get their immediate verifier;
  - named-field reads, looked-up item numbers, the auto-scheduler-off rule, and "MCP writes are production" hold.
- **Callers need no changes.** `review`'s step numbers (6, 6.5, 7, 7.1, 7.1b, 7.3) and mode names (DRIVEN, LOCAL-ONLY, PRE-SHIP HOLD, PRE-SHIP RESUME) are unchanged.
- **`build-item` and `review` fit under the ordinary 8,000-token ceiling** and leave the grandfathered list; only `plan` and `setup` remain on it. Every composed path costs 4,200–4,700 fewer tokens:
  - epic release gate: 68,500 → 64,300;
  - fast story loop: 59,500 → 54,900;
  - production release gate: 61,400 → 56,700.
- **Shared references replace restated steps.**
  - `insert-story` and `insert-defect` now share `skills/plan/references/splice-mechanics.md`.
  - `create-story` and `create-defect` share `skills/create-story/references/one-off-handoff.md`.
  - The checkout-pool lease protocol lives in `build-item/references/ground-truth-at-start.md`.
- **`review` (LOCAL-ONLY mode) and `pr` name the hand-off `build-item` passes them:** story review ledger, verification receipt, dismissed findings, deferrals, deviations and the untracked-deferral list. `pr` now puts deferrals, deviations and dismissals in the body, as `build-item` always said it would.
- **`branch-feature` and `branch-hotfix` take their date from `branchNaming.dateFormat`.** `branch-hotfix` previously hard-coded `MM-DD-YY`.
- **`delivery-loop-invariants.md` is one themed rules document** instead of round-by-round sections: 134 rules and 6 editing disciplines, with 20 near-duplicates merged and every clause kept. The needle-check block is byte-identical.

### Upgrading

- **Nothing to change in `.claude/ds-config.json`.** No key was added, removed or redefined, and `extended` is a new value for the existing `profile` key.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.5.1 @ e8cff12, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.5.1 | tokens@devstride--v3.5.1 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 32,077 | 10,693 | 32,092 | 10,698 | +5 | 10,700 |
| skills/doctor/SKILL.md | 23,989 | 7,997 | 23,925 | 7,975 | -22 | 8,000 |
| skills/build-item/SKILL.md | 36,589 | 12,197 | 23,902 | 7,968 | -4229 | 8,000 |
| skills/plan/SKILL.md | 34,637 | 11,546 | 23,813 | 7,938 | -3608 | 8,000 |
| skills/review/SKILL.md | 34,109 | 11,370 | 23,685 | 7,895 | -3475 | 7,900 |
| skills/release/SKILL.md | 23,985 | 7,995 | 18,900 | 6,300 | -1695 | 6,300 |
| skills/rebalance/SKILL.md | 23,936 | 7,979 | 17,062 | 5,688 | -2291 | 5,700 |
| skills/ultracode-build/SKILL.md | 17,326 | 5,776 | 14,333 | 4,778 | -998 | 4,800 |
| skills/pr/SKILL.md | 13,321 | 4,441 | 10,893 | 3,631 | -810 | 3,700 |
| skills/rationalize-gantt/SKILL.md | 10,400 | 3,467 | 7,755 | 2,585 | -882 | 2,600 |
| skills/ci-audit/SKILL.md | 7,466 | 2,489 | 7,466 | 2,489 | +0 | 2,500 |
| skills/create-defect/SKILL.md | 10,222 | 3,408 | 7,174 | 2,392 | -1016 | 2,400 |
| skills/branch-hotfix/SKILL.md | 9,015 | 3,005 | 5,846 | 1,949 | -1056 | 2,000 |
| skills/insert-defect/SKILL.md | 14,052 | 4,684 | 4,730 | 1,577 | -3107 | 1,600 |
| skills/comprehend-plan/SKILL.md | 6,459 | 2,153 | 4,468 | 1,490 | -663 | 1,500 |
| skills/insert-story/SKILL.md | 13,370 | 4,457 | 4,025 | 1,342 | -3115 | 1,400 |
| skills/create-story/SKILL.md | 7,049 | 2,350 | 3,887 | 1,296 | -1054 | 1,300 |
| skills/push/SKILL.md | 3,908 | 1,303 | 2,875 | 959 | -344 | 1,000 |
| skills/update/SKILL.md | 2,799 | 933 | 2,799 | 933 | +0 | 1,000 |
| skills/branch-feature/SKILL.md | 3,185 | 1,062 | 2,447 | 816 | -246 | 900 |
| alwaysOn.context (skill listing) | 3,637 | 1,213 | 3,666 | 1,222 | +9 | 1,300 |
| **total (bodies)** | 327,894 | 109,305 | 242,077 | 80,699 | -28606 | |

## [3.5.1] — 2026-09-11

### Fixed

- **`/devstride:update` runs as written.** A skill's shell command does not receive `CLAUDE_PLUGIN_ROOT` — only hooks do — so the helper stopped every skill run with `plugin-root-missing`. `--root` now falls back to the copy holding the helper, which is the loaded copy when a skill runs it by full path, and the skill passes `--root` explicitly.
- **A docs-only commit after a release no longer blocks every update.** The helper required the marketplace checkout to sit exactly on the newest tag, while `scripts/check-version-bump.sh` lets a change that ships nothing land without a release — so #25, merged eight minutes after 3.5.0, stopped `/devstride:update` and the session-start auto-update on every machine with `marketplace-checkout-untagged`. A checkout that descends from the tag and changes only inert maintainer files (the root documents and `scripts/`) now serves that release; any other difference still blocks, and the result names the shipped paths. The installed skills, hooks and manifest — everything a session runs — are still proved against the tag, and an install already on the release is no longer flagged for repair because `main` moved on in docs.

- **Project installs work across checkouts and repositories.** `/devstride:update` stopped with `project-install-unbound` whenever another repository had a project install of the same version (installs of one version share one cache folder), and in every linked git worktree. Now another repository's installs are ignored, and a project or local install is bound in every checkout of its repository, in either direction, as Claude Code applies it. Two installs recorded in checkouts of the same repository remain the ambiguity that stops `/devstride:update`, now naming each one's folder. The update, and any repair command (in a subshell, so the session's shell stays put), runs in the checkout the install is recorded in; that checkout's pin holds the copy from a worktree too, and the result names the config that pins it or fails to parse. The session-start check neither auto-updates a copy recorded in another checkout (`shared-checkout-auto-deferred`) nor recommends an update that checkout's pin will refuse (`bound-checkout-pinned`, or `bound-checkout-pin-drift` when the copy is not on that pin), naming the file that pins it.

- **The docs-only rule works on a shallow marketplace copy.** Claude Code clones a marketplace with `--depth 1` and only ever pulls, so a copy cloned after the tag lacked the release commit and was reported as rewritten history. The helper now deepens that copy once — HEAD and the working tree do not move, and nothing fetched is trusted except by its hash — and reports `release-commit-unavailable` if the release still cannot be found. A deepen that fails or runs out of time reports `marketplace-deepen-failed`, a leftover `.git/shallow.lock` is named (`marketplace-shallow-lock`) with the step that clears it instead of a retry that cannot succeed, and a command the helper stops gets SIGTERM before SIGKILL so git can remove its own locks.
- **A path goes unverified only when the release agrees.** Which files may differ from the tag is read from the release being installed as well as from the running helper; only paths both list as inert are skipped, so an older helper honours a release that narrows the list. A shipped symlink may point only at a shipped regular file of the same release — not a directory, another link, a letter-case variant or an inert path.
- **The version-bump check reads escaped paths, and the release's own list.** It lists changed paths with `-z`, so a `scripts/` file with an accented name is still maintainer tooling, and it applies the inert list of the release the change follows — the rule the updater will apply.

### Changed

- **Project scope is the recommended install.** Install commands in the README, RELEASING and doctor say `--scope project`, update commands name the scope `claude plugin list` shows, and `/devstride:update`'s advice for a duplicate install keeps the project copy. They say why: a repository's `plugin.autoUpdate` and `plugin.pin` govern only a copy bound to it, a machine-wide copy is shared by every repository on the machine, and a machine-wide copy beside a project copy is the ambiguity that stops `/devstride:update`. A machine-wide install still works. The README also says that a project install writes `enabledPlugins` into the committed `.claude/settings.json` (`--scope local` installs for one person), what `plugin.pin` and `plugin.autoUpdate` really govern, and that a marketplace pin holds every repository on the machine — and its pinning recipe reinstalls every repository's copy. Doctor prints an install line only when no copy is bound to the repository, with the uninstall for a stray machine-wide copy.
- **One definition of "ships nothing".** `scripts/check-version-bump.sh` (#25) reads the inert-path list from the update helper, so any change outside it — not only `skills/`, `hooks/` and the manifest — needs a version bump, and a skill moved into `scripts/` still counts as shipped.

### Upgrading

- **On 3.1.0–3.5.0, `/devstride:update` can stop with `plugin-root-missing`** on current Claude Code — the defect fixed here. Update once with the README's two native commands (`claude plugin marketplace update devstride`, then `claude plugin update <id> --scope <scope>` with the id and scope `claude plugin list` shows) and reload; from 3.5.1 the skill runs as written. Until most machines run 3.5.1, `main` stays exactly on the newest tag.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.5.0 @ 918fd0c, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.5.0 | tokens@devstride--v3.5.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/build-item/SKILL.md | 36,589 | 12,197 | 36,589 | 12,197 | +0 | 12,200 |
| skills/plan/SKILL.md | 34,637 | 11,546 | 34,637 | 11,546 | +0 | 11,600 |
| skills/review/SKILL.md | 34,109 | 11,370 | 34,109 | 11,370 | +0 | 11,400 |
| skills/setup/SKILL.md | 32,077 | 10,693 | 32,077 | 10,693 | +0 | 10,700 |
| skills/doctor/SKILL.md | 23,978 | 7,993 | 23,989 | 7,997 | +4 | 8,000 |
| skills/release/SKILL.md | 23,985 | 7,995 | 23,985 | 7,995 | +0 | 8,000 |
| skills/rebalance/SKILL.md | 23,936 | 7,979 | 23,936 | 7,979 | +0 | 8,000 |
| skills/ultracode-build/SKILL.md | 17,326 | 5,776 | 17,326 | 5,776 | +0 | 5,800 |
| skills/insert-defect/SKILL.md | 14,052 | 4,684 | 14,052 | 4,684 | +0 | 4,700 |
| skills/insert-story/SKILL.md | 13,370 | 4,457 | 13,370 | 4,457 | +0 | 4,500 |
| skills/pr/SKILL.md | 13,321 | 4,441 | 13,321 | 4,441 | +0 | 4,500 |
| skills/rationalize-gantt/SKILL.md | 10,400 | 3,467 | 10,400 | 3,467 | +0 | 3,500 |
| skills/create-defect/SKILL.md | 10,222 | 3,408 | 10,222 | 3,408 | +0 | 3,500 |
| skills/branch-hotfix/SKILL.md | 9,015 | 3,005 | 9,015 | 3,005 | +0 | 3,100 |
| skills/ci-audit/SKILL.md | 7,466 | 2,489 | 7,466 | 2,489 | +0 | 2,500 |
| skills/create-story/SKILL.md | 7,049 | 2,350 | 7,049 | 2,350 | +0 | 2,400 |
| skills/comprehend-plan/SKILL.md | 6,459 | 2,153 | 6,459 | 2,153 | +0 | 2,200 |
| skills/push/SKILL.md | 3,908 | 1,303 | 3,908 | 1,303 | +0 | 1,400 |
| skills/branch-feature/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,100 |
| skills/update/SKILL.md | 2,347 | 783 | 2,799 | 933 | +150 | 1,000 |
| alwaysOn.context (skill listing) | 3,637 | 1,213 | 3,637 | 1,213 | +0 | 1,300 |
| **total (bodies)** | 327,431 | 109,151 | 327,894 | 109,305 | +154 | |

## [3.5.0] — 2026-09-11

### Added

- **The configured local review engine is verified to run read-only.** `skills/setup/scripts/check-review-engine.sh` parses `review.localCommand` and `review.localAssistCommand` against the engine catalogue and prints one verdict per command; setup validation check 3 and doctor §6 run it. A catalogued engine whose command lacks its sandbox flag is a FAIL with the exact fix, a command that switches the sandbox off or widens it fails whatever the engine, and an uncatalogued engine is UNVERIFIABLE, held to the contract only. `validation-checklist.md` gains the failure-mode rows. Prompted by a run in which a hand-written `codex review` with no sandbox flag inherited a machine default of full write access, and one review round wrote files — including a config carrying a live credential — into the working tree it was reviewing. A test pins every template the catalogue ships to pass the check; the previously published pre-3.0 template did not.
- **`codex review` is a second catalogued Codex engine**, with its tradeoff stated: a structured findings item and its own read-only flag (`-c sandbox_mode=read-only`; it refuses `--sandbox` and `--ephemeral`), against no stdin context and no ledger carry. Setup's migration proposal for base-only commands now carries that tradeoff instead of presenting context mode as strictly better, and is not offered when `review.maxLocalReviewRounds` is 1. The contract states that a CLI is settled by running it, never by reading its help: `codex review --help` lists a stdin prompt that the parser refuses beside `--base`.
- **One job class per session.** A `UserPromptSubmit` hook (`hooks/session-gate.sh`) records each top-level `/devstride:<skill>` command's class per session under `<git-common-dir>/devstride/session/` and blocks a command that would mix an authoring job (setup, plan, doctor, ci-audit, rebalance, rationalize-gantt, comprehend-plan) with an execution job (build-item, pr, review, release, push, create-story, create-defect, insert-story, insert-defect), with a plain-language reason and `/clear` as the cure. `build-item` walking many stories is one job. Escape hatches: `--same-session` on the command, `session.jobClassGate: false` in config, `DEVSTRIDE_SESSION_GATE=0`. The hook fails open on every error. New config key `session.jobClassGate`.
- **Deferred defects live beside the plan, not inside its chain.** Below-floor review findings that are defects are now filed by `build-item` step 6.5 through `create-defect`'s new deferred placement: a container titled `defects.deferredContainerTitle` (default "Deferred defects") directly under the plan root, no execution-order prefix, no `blocked_by` splice, a related-to relationship to the item whose review produced it, and no delivery phase. The loop never auto-selects an item there and never treats the container as a release unit at zero. Discovered scope still splices in through `insert-story`. Under every profile. New config key `defects.deferredContainerTitle`. Prompted by a prototype-profile run that spliced a large number of deferred defects into a plan's execution order.
- **`epicIntegrationBranches.autoRelease` accepts `"ask"`.** `true` and `false` keep their meaning; `"ask"` stops at zero remaining leaves and asks per release unit before the release pull request is cut and merged. Setup offers it in the interview and doctor reports it as a legal value.
- **Every reference declares how it must be loaded.** A `load:` frontmatter field (`contract` | `rationale` | `digest` | `tooling`) opens every flat reference; `measure-cost.sh --check` fails without one, caps a `digest` at 400 words, and requires a `digest:` field to name an existing sibling. `detector-evidence.md` gains a digest and setup's Phase A pointer reads the digest for an `ambiguous` result, §A6 of the full file when running A6, and the full file only before changing a detector. Doctor's profile-contradiction check reads the profile table of `config-defaults.md` rather than the whole file, and review no longer points a runtime step at the 50 KB invariants file.

### Changed

- **Setup notices the wrong branch.** Phase A1 compares HEAD with an existing config's `baseBranch` when that branch resolves on origin, says so, and offers to switch before inspecting anything — a config on a stale branch describes a repository that no longer exists.
- **Attribution precedence is stated.** `prBodyTemplate.noAiAttribution` governs the pull-request body and outranks a harness or session instruction to add attribution; commit trailers follow push's rule. A release-skill parenthetical that asserted one repository's value as universal now names the shipped default.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.4.2 @ 2baec7b, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.4.2 | tokens@devstride--v3.4.2 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/build-item/SKILL.md | 36,581 | 12,194 | 36,589 | 12,197 | +3 | 12,200 |
| skills/plan/SKILL.md | 34,654 | 11,552 | 34,637 | 11,546 | -6 | 11,600 |
| skills/review/SKILL.md | 34,163 | 11,388 | 34,109 | 11,370 | -18 | 11,400 |
| skills/setup/SKILL.md | 31,945 | 10,649 | 32,077 | 10,693 | +44 | 10,700 |
| skills/release/SKILL.md | 23,985 | 7,995 | 23,985 | 7,995 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,974 | 7,992 | 23,978 | 7,993 | +1 | 8,000 |
| skills/rebalance/SKILL.md | 23,936 | 7,979 | 23,936 | 7,979 | +0 | 8,000 |
| skills/ultracode-build/SKILL.md | 17,326 | 5,776 | 17,326 | 5,776 | +0 | 5,800 |
| skills/insert-defect/SKILL.md | 14,052 | 4,684 | 14,052 | 4,684 | +0 | 4,700 |
| skills/insert-story/SKILL.md | 13,370 | 4,457 | 13,370 | 4,457 | +0 | 4,500 |
| skills/pr/SKILL.md | 13,013 | 4,338 | 13,321 | 4,441 | +103 | 4,500 |
| skills/rationalize-gantt/SKILL.md | 10,400 | 3,467 | 10,400 | 3,467 | +0 | 3,500 |
| skills/create-defect/SKILL.md | 7,352 | 2,451 | 10,222 | 3,408 | +957 | 3,500 |
| skills/branch-hotfix/SKILL.md | 9,015 | 3,005 | 9,015 | 3,005 | +0 | 3,100 |
| skills/ci-audit/SKILL.md | 7,466 | 2,489 | 7,466 | 2,489 | +0 | 2,500 |
| skills/create-story/SKILL.md | 7,049 | 2,350 | 7,049 | 2,350 | +0 | 2,400 |
| skills/comprehend-plan/SKILL.md | 6,459 | 2,153 | 6,459 | 2,153 | +0 | 2,200 |
| skills/push/SKILL.md | 3,908 | 1,303 | 3,908 | 1,303 | +0 | 1,400 |
| skills/branch-feature/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,100 |
| skills/update/SKILL.md | 2,347 | 783 | 2,347 | 783 | +0 | 800 |
| alwaysOn.context (skill listing) | 3,532 | 1,178 | 3,637 | 1,213 | +35 | 1,300 |
| **total (bodies)** | 324,180 | 108,067 | 327,431 | 109,151 | +1084 | |

## [3.4.2] — 2026-09-08

### Changed

- **Recaps describe behaviour, never mechanism.** `plain-language-output.md` — the human-output rule every skill reads — now states the shape a recap of finished work takes: one paragraph per item, a bold headline naming the outcome with the item number, what a person experiences now, what happened before, and the conditions in everyday words; no class, method, column, enum, flag or setting names and no word for how the code does it. A wanted/not-wanted pair shows the difference, and the **Built** and **Merged / Released** recap templates are written in that shape. Prompted by a release recap that was accurate in every word and unusable by the person deciding whether to ship.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.4.1 @ 63a55f5, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.4.1 | tokens@devstride--v3.4.1 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/build-item/SKILL.md | 36,581 | 12,194 | 36,581 | 12,194 | +0 | 12,200 |
| skills/plan/SKILL.md | 34,654 | 11,552 | 34,654 | 11,552 | +0 | 11,600 |
| skills/review/SKILL.md | 34,163 | 11,388 | 34,163 | 11,388 | +0 | 11,400 |
| skills/setup/SKILL.md | 31,945 | 10,649 | 31,945 | 10,649 | +0 | 10,700 |
| skills/release/SKILL.md | 23,985 | 7,995 | 23,985 | 7,995 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,974 | 7,992 | 23,974 | 7,992 | +0 | 8,000 |
| skills/rebalance/SKILL.md | 23,936 | 7,979 | 23,936 | 7,979 | +0 | 8,000 |
| skills/ultracode-build/SKILL.md | 17,326 | 5,776 | 17,326 | 5,776 | +0 | 5,800 |
| skills/insert-defect/SKILL.md | 14,052 | 4,684 | 14,052 | 4,684 | +0 | 4,700 |
| skills/insert-story/SKILL.md | 13,370 | 4,457 | 13,370 | 4,457 | +0 | 4,500 |
| skills/pr/SKILL.md | 13,013 | 4,338 | 13,013 | 4,338 | +0 | 4,400 |
| skills/rationalize-gantt/SKILL.md | 10,400 | 3,467 | 10,400 | 3,467 | +0 | 3,500 |
| skills/branch-hotfix/SKILL.md | 9,015 | 3,005 | 9,015 | 3,005 | +0 | 3,100 |
| skills/ci-audit/SKILL.md | 7,466 | 2,489 | 7,466 | 2,489 | +0 | 2,500 |
| skills/create-defect/SKILL.md | 7,352 | 2,451 | 7,352 | 2,451 | +0 | 2,500 |
| skills/create-story/SKILL.md | 7,049 | 2,350 | 7,049 | 2,350 | +0 | 2,400 |
| skills/comprehend-plan/SKILL.md | 6,459 | 2,153 | 6,459 | 2,153 | +0 | 2,200 |
| skills/push/SKILL.md | 3,908 | 1,303 | 3,908 | 1,303 | +0 | 1,400 |
| skills/branch-feature/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,100 |
| skills/update/SKILL.md | 2,347 | 783 | 2,347 | 783 | +0 | 800 |
| alwaysOn.context (skill listing) | 3,532 | 1,178 | 3,532 | 1,178 | +0 | 1,200 |
| **total (bodies)** | 324,180 | 108,067 | 324,180 | 108,067 | +0 | |

## [3.4.1] — 2026-09-03

### Fixed

- **`release` no longer skips the deploy confirmation when a post-deploy check is configured.** Step 5a skipped the confirmation whenever neither documentation nor release notes would run, which the `release.postDeployCheckSkill` contract (invoked only after a confirmed deploy) never allowed: the check would have measured the previous release, or an in-flight rollout. The skip now also requires that key to be unset.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.4.0 @ 373329f, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.4.0 | tokens@devstride--v3.4.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/build-item/SKILL.md | 36,581 | 12,194 | 36,581 | 12,194 | +0 | 12,200 |
| skills/plan/SKILL.md | 34,654 | 11,552 | 34,654 | 11,552 | +0 | 11,600 |
| skills/review/SKILL.md | 34,163 | 11,388 | 34,163 | 11,388 | +0 | 11,400 |
| skills/setup/SKILL.md | 31,945 | 10,649 | 31,945 | 10,649 | +0 | 10,700 |
| skills/release/SKILL.md | 23,985 | 7,995 | 23,985 | 7,995 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,974 | 7,992 | 23,974 | 7,992 | +0 | 8,000 |
| skills/rebalance/SKILL.md | 23,936 | 7,979 | 23,936 | 7,979 | +0 | 8,000 |
| skills/ultracode-build/SKILL.md | 17,326 | 5,776 | 17,326 | 5,776 | +0 | 5,800 |
| skills/insert-defect/SKILL.md | 14,052 | 4,684 | 14,052 | 4,684 | +0 | 4,700 |
| skills/insert-story/SKILL.md | 13,370 | 4,457 | 13,370 | 4,457 | +0 | 4,500 |
| skills/pr/SKILL.md | 13,013 | 4,338 | 13,013 | 4,338 | +0 | 4,400 |
| skills/rationalize-gantt/SKILL.md | 10,400 | 3,467 | 10,400 | 3,467 | +0 | 3,500 |
| skills/branch-hotfix/SKILL.md | 9,015 | 3,005 | 9,015 | 3,005 | +0 | 3,100 |
| skills/ci-audit/SKILL.md | 7,466 | 2,489 | 7,466 | 2,489 | +0 | 2,500 |
| skills/create-defect/SKILL.md | 7,352 | 2,451 | 7,352 | 2,451 | +0 | 2,500 |
| skills/create-story/SKILL.md | 7,049 | 2,350 | 7,049 | 2,350 | +0 | 2,400 |
| skills/comprehend-plan/SKILL.md | 6,459 | 2,153 | 6,459 | 2,153 | +0 | 2,200 |
| skills/push/SKILL.md | 3,908 | 1,303 | 3,908 | 1,303 | +0 | 1,400 |
| skills/branch-feature/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,100 |
| skills/update/SKILL.md | 2,347 | 783 | 2,347 | 783 | +0 | 800 |
| alwaysOn.context (skill listing) | 3,532 | 1,178 | 3,532 | 1,178 | +0 | 1,200 |
| **total (bodies)** | 324,180 | 108,067 | 324,180 | 108,067 | +0 | |

## [3.4.0] — 2026-09-02

### Added

- **`review.mandatoryLenses`** — a repository can force its own review lens on its own risk
  surface. Each entry names a lens, the anchored path globs that select it, and the question a
  finder must answer for every changed hunk. When a file in the diff matches, `ultracode-build`
  phase 3 and the merge-boundary adversarial review each add ONE focused finder for it, on the
  same footing as the forced security lens — the breadth ceiling and the delivery profile never
  remove it — and the local review engine receives the question as a hypothesis through
  `<context>`. Findings are verified like any other; a matched entry is reported as
  `mandatory lens <name>: ran (N findings)`, an unmatched one is not mentioned, and a malformed
  one is named once and ignored. `doctor` validates entry shape and warns on a glob that would
  match every file. `setup` never writes entries. Contract:
  `skills/ultracode-build/references/mandatory-lenses.md`.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.3.0 @ 6fcda45, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.3.0 | tokens@devstride--v3.3.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/build-item/SKILL.md | 36,581 | 12,194 | 36,581 | 12,194 | +0 | 12,200 |
| skills/plan/SKILL.md | 34,654 | 11,552 | 34,654 | 11,552 | +0 | 11,600 |
| skills/review/SKILL.md | 34,186 | 11,396 | 34,163 | 11,388 | -8 | 11,400 |
| skills/setup/SKILL.md | 31,945 | 10,649 | 31,945 | 10,649 | +0 | 10,700 |
| skills/release/SKILL.md | 23,985 | 7,995 | 23,985 | 7,995 | +0 | 8,000 |
| skills/doctor/SKILL.md | 23,994 | 7,998 | 23,974 | 7,992 | -6 | 8,000 |
| skills/rebalance/SKILL.md | 23,936 | 7,979 | 23,936 | 7,979 | +0 | 8,000 |
| skills/ultracode-build/SKILL.md | 16,798 | 5,600 | 17,326 | 5,776 | +176 | 5,800 |
| skills/insert-defect/SKILL.md | 14,052 | 4,684 | 14,052 | 4,684 | +0 | 4,700 |
| skills/insert-story/SKILL.md | 13,370 | 4,457 | 13,370 | 4,457 | +0 | 4,500 |
| skills/pr/SKILL.md | 13,013 | 4,338 | 13,013 | 4,338 | +0 | 4,400 |
| skills/rationalize-gantt/SKILL.md | 10,400 | 3,467 | 10,400 | 3,467 | +0 | 3,500 |
| skills/branch-hotfix/SKILL.md | 9,015 | 3,005 | 9,015 | 3,005 | +0 | 3,100 |
| skills/ci-audit/SKILL.md | 7,466 | 2,489 | 7,466 | 2,489 | +0 | 2,500 |
| skills/create-defect/SKILL.md | 7,352 | 2,451 | 7,352 | 2,451 | +0 | 2,500 |
| skills/create-story/SKILL.md | 7,049 | 2,350 | 7,049 | 2,350 | +0 | 2,400 |
| skills/comprehend-plan/SKILL.md | 6,459 | 2,153 | 6,459 | 2,153 | +0 | 2,200 |
| skills/push/SKILL.md | 3,908 | 1,303 | 3,908 | 1,303 | +0 | 1,400 |
| skills/branch-feature/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,100 |
| skills/update/SKILL.md | 2,347 | 783 | 2,347 | 783 | +0 | 800 |
| alwaysOn.context (skill listing) | 3,532 | 1,178 | 3,532 | 1,178 | +0 | 1,200 |
| **total (bodies)** | 323,695 | 107,905 | 324,180 | 108,067 | +162 | |

## [3.3.0] — 2026-09-02

### Added

- **Ground truth before the loop acts.** `build-item` step 0 and `release` step 0 now begin with
  `git fetch --prune origin` and a read of what other authors landed on the branches the run will
  touch, say explicitly when another session appears active, and treat every fact carried in
  from handoff memory — the integration branch, the last shipped story, "nothing else has
  landed" — as a claim to verify against the remote before acting on it. Rationale and the
  two quiet failure shapes it prevents: `skills/build-item/references/ground-truth-at-start.md`.
- **`localEnvironment.fetchOnSessionStart`** (default `false`). When `true`, the session-start
  hook runs a bounded, prompt-free `git fetch --prune origin` for the repository root and prints
  one line only when the current branch is behind its upstream. It never blocks a session — a
  hung fetch is killed at the deadline and every failure stays silent — and it runs whether or
  not the plugin update check is enabled. Covered by `scripts/tests/session-fetch.sh`.
- **`release.postDeployCheckSkill`** — a post-deploy health seam, shaped like the documentation
  hooks: the name of a LOCAL skill that checks production after a deploy. `release` invokes it
  once the deploy is confirmed and before documentation, release notes and the close-out, with
  `check` and a `{productionBranch, mergeCommit, deployConfirmedAt}` payload. The skill's first
  line is `POST-DEPLOY HEALTH: PASS`, `FAIL` or `NOT RUN`; `FAIL` stops the release for a
  rollback decision, `NOT RUN` is reported as degradation and asked about, and an absent key
  reports **not configured**. `doctor` checks a configured name resolves to an existing skill.
  Contract: `skills/release/references/post-deploy-check.md`.

### Changed

- **Human-facing output** (`plain-language-output.md`) gains two rules: a claim about repository
  or delivery state (merged, published, CI green, "nothing else has landed", another session
  active) is read from `origin`/`gh`/the live target at the moment it is made — never from the
  local checkout, a summary or memory — and is labelled **unverified** when it cannot be; and
  every handoff, plan or reviewer prompt ends with two explicit lists, **steps the loop does**
  and **steps you must do yourself** (an empty second list says "nothing required from you").
- Budget ratchets raised with the text that needed them: `release` body 7,900 → 8,000 (its hard
  ceiling; the additions were paid for by trimming rationale that already lives in
  `release-gates.md` and `docs-hooks.md`), `plain-language-output.md`, `config-defaults.md`,
  `delivery-loop-invariants.md`, and the composed paths that load them. `build-item` and `doctor` stay at their ceilings — their
  additions were paid for by trimming duplicated rationale in the same bodies.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.2.0 @ c5425ef, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.2.0 | tokens@devstride--v3.2.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/build-item/SKILL.md | 36,580 | 12,194 | 36,581 | 12,194 | +0 | 12,200 |
| skills/plan/SKILL.md | 34,654 | 11,552 | 34,654 | 11,552 | +0 | 11,600 |
| skills/review/SKILL.md | 34,186 | 11,396 | 34,186 | 11,396 | +0 | 11,400 |
| skills/setup/SKILL.md | 31,945 | 10,649 | 31,945 | 10,649 | +0 | 10,700 |
| skills/doctor/SKILL.md | 23,999 | 8,000 | 23,994 | 7,998 | -2 | 8,000 |
| skills/release/SKILL.md | 23,631 | 7,877 | 23,985 | 7,995 | +118 | 8,000 |
| skills/rebalance/SKILL.md | 23,936 | 7,979 | 23,936 | 7,979 | +0 | 8,000 |
| skills/ultracode-build/SKILL.md | 16,798 | 5,600 | 16,798 | 5,600 | +0 | 5,600 |
| skills/insert-defect/SKILL.md | 14,052 | 4,684 | 14,052 | 4,684 | +0 | 4,700 |
| skills/insert-story/SKILL.md | 13,370 | 4,457 | 13,370 | 4,457 | +0 | 4,500 |
| skills/pr/SKILL.md | 13,013 | 4,338 | 13,013 | 4,338 | +0 | 4,400 |
| skills/rationalize-gantt/SKILL.md | 10,400 | 3,467 | 10,400 | 3,467 | +0 | 3,500 |
| skills/branch-hotfix/SKILL.md | 9,015 | 3,005 | 9,015 | 3,005 | +0 | 3,100 |
| skills/ci-audit/SKILL.md | 7,466 | 2,489 | 7,466 | 2,489 | +0 | 2,500 |
| skills/create-defect/SKILL.md | 7,352 | 2,451 | 7,352 | 2,451 | +0 | 2,500 |
| skills/create-story/SKILL.md | 7,049 | 2,350 | 7,049 | 2,350 | +0 | 2,400 |
| skills/comprehend-plan/SKILL.md | 6,459 | 2,153 | 6,459 | 2,153 | +0 | 2,200 |
| skills/push/SKILL.md | 3,908 | 1,303 | 3,908 | 1,303 | +0 | 1,400 |
| skills/branch-feature/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,100 |
| skills/update/SKILL.md | 2,347 | 783 | 2,347 | 783 | +0 | 800 |
| alwaysOn.context (skill listing) | 3,532 | 1,178 | 3,532 | 1,178 | +0 | 1,200 |
| **total (bodies)** | 323,345 | 107,789 | 323,695 | 107,905 | +116 | |

## [3.2.0] — 2026-08-29

### Changed

- **The local review engine is model-agnostic, and setup and doctor now say so.** The mechanism
  never was Codex-specific — `review.localCommand` is a command line, and any CLI that resolves on
  `PATH`, takes the prompt on stdin via `<context>` (or a diff base via `<base>`), writes findings
  to stdout and can run read-only qualifies. But `setup` A7 probed `command -v codex` and nothing
  else, only Codex had an offered template, and validation and `doctor` carried Codex-shaped
  special cases with no equivalent for anything else — so a team running Grok, Gemini, DeepSeek or
  an open-weight model locally had a supported path that nothing told them about.
  A7 now probes every catalogued engine and **always offers to name another**, building a template
  to the contract for one it does not know. Setup's validation and doctor's roster check are
  contract-level: an uncatalogued engine is held to the contract and **never faulted for being
  unrecognised**, with catalogued extras applied only where the engine is recognised.
  **Codex remains what setup offers when nothing else is chosen** — a leading model whose template
  is verified — as a default, not a requirement.
- Invariant D generalized from "Local Codex" to the local CLI engine: **a killed engine is
  indistinguishable from one that found nothing** is true of every engine, not just one, and it is
  the trap most likely to make an unfamiliar reviewer look like a clean pass.

### Added

- `skills/setup/references/review-engines.md` — the engine contract (four requirements), the two
  launch shapes, how to choose, and the catalogue. Ships Codex verified plus a generic shape to
  adapt; names Grok, Gemini, DeepSeek and locally-served open-weight models as equally capable,
  and states why no unverified command line is shipped for them: an invocation that silently fails
  reads as "no findings".


### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.1.1 @ 0e577f2, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.1.1 | tokens@devstride--v3.1.1 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/build-item/SKILL.md | 36,580 | 12,194 | 36,580 | 12,194 | +0 | 12,200 |
| skills/plan/SKILL.md | 34,654 | 11,552 | 34,654 | 11,552 | +0 | 11,600 |
| skills/review/SKILL.md | 34,194 | 11,398 | 34,186 | 11,396 | -2 | 11,400 |
| skills/setup/SKILL.md | 31,855 | 10,619 | 31,945 | 10,649 | +30 | 10,700 |
| skills/doctor/SKILL.md | 23,955 | 7,985 | 23,999 | 8,000 | +15 | 8,000 |
| skills/rebalance/SKILL.md | 23,936 | 7,979 | 23,936 | 7,979 | +0 | 8,000 |
| skills/release/SKILL.md | 23,631 | 7,877 | 23,631 | 7,877 | +0 | 7,900 |
| skills/ultracode-build/SKILL.md | 16,798 | 5,600 | 16,798 | 5,600 | +0 | 5,600 |
| skills/insert-defect/SKILL.md | 14,052 | 4,684 | 14,052 | 4,684 | +0 | 4,700 |
| skills/insert-story/SKILL.md | 13,370 | 4,457 | 13,370 | 4,457 | +0 | 4,500 |
| skills/pr/SKILL.md | 13,013 | 4,338 | 13,013 | 4,338 | +0 | 4,400 |
| skills/rationalize-gantt/SKILL.md | 10,400 | 3,467 | 10,400 | 3,467 | +0 | 3,500 |
| skills/branch-hotfix/SKILL.md | 9,015 | 3,005 | 9,015 | 3,005 | +0 | 3,100 |
| skills/ci-audit/SKILL.md | 7,466 | 2,489 | 7,466 | 2,489 | +0 | 2,500 |
| skills/create-defect/SKILL.md | 7,352 | 2,451 | 7,352 | 2,451 | +0 | 2,500 |
| skills/create-story/SKILL.md | 7,049 | 2,350 | 7,049 | 2,350 | +0 | 2,400 |
| skills/comprehend-plan/SKILL.md | 6,459 | 2,153 | 6,459 | 2,153 | +0 | 2,200 |
| skills/push/SKILL.md | 3,908 | 1,303 | 3,908 | 1,303 | +0 | 1,400 |
| skills/branch-feature/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,100 |
| skills/update/SKILL.md | 2,347 | 783 | 2,347 | 783 | +0 | 800 |
| alwaysOn.context (skill listing) | 3,532 | 1,178 | 3,532 | 1,178 | +0 | 1,200 |
| **total (bodies)** | 323,219 | 107,746 | 323,345 | 107,789 | +43 | |

## [3.1.1] — 2026-08-29

### Fixed

- **The status line no longer renders values in ANSI bright black.** That slot is where most
  themes put comment text, and many set it at or very near the background, so `Checkout: main`,
  a `draft` pull request number and a low effort level could come out invisible while their
  labels still rendered — reading as a lookup that had broken rather than a quiet value. Those
  three now use DIM, an attribute on the theme's own foreground, which cannot collide with the
  background and degrades to full-brightness text on a terminal that ignores it. Colour is left
  to values worth looking at. The `ds-statusline: managed` marker moves to v3.1.1 so the
  session-start refresh carries the fix to repositories that already have the script.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.1.0 @ 7975ff6, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.1.0 | tokens@devstride--v3.1.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/build-item/SKILL.md | 36,580 | 12,194 | 36,580 | 12,194 | +0 | 12,200 |
| skills/plan/SKILL.md | 34,654 | 11,552 | 34,654 | 11,552 | +0 | 11,600 |
| skills/review/SKILL.md | 34,194 | 11,398 | 34,194 | 11,398 | +0 | 11,400 |
| skills/setup/SKILL.md | 31,855 | 10,619 | 31,855 | 10,619 | +0 | 10,700 |
| skills/doctor/SKILL.md | 23,955 | 7,985 | 23,955 | 7,985 | +0 | 8,000 |
| skills/rebalance/SKILL.md | 23,936 | 7,979 | 23,936 | 7,979 | +0 | 8,000 |
| skills/release/SKILL.md | 23,631 | 7,877 | 23,631 | 7,877 | +0 | 7,900 |
| skills/ultracode-build/SKILL.md | 16,798 | 5,600 | 16,798 | 5,600 | +0 | 5,600 |
| skills/insert-defect/SKILL.md | 14,052 | 4,684 | 14,052 | 4,684 | +0 | 4,700 |
| skills/insert-story/SKILL.md | 13,370 | 4,457 | 13,370 | 4,457 | +0 | 4,500 |
| skills/pr/SKILL.md | 13,013 | 4,338 | 13,013 | 4,338 | +0 | 4,400 |
| skills/rationalize-gantt/SKILL.md | 10,400 | 3,467 | 10,400 | 3,467 | +0 | 3,500 |
| skills/branch-hotfix/SKILL.md | 9,015 | 3,005 | 9,015 | 3,005 | +0 | 3,100 |
| skills/ci-audit/SKILL.md | 7,466 | 2,489 | 7,466 | 2,489 | +0 | 2,500 |
| skills/create-defect/SKILL.md | 7,352 | 2,451 | 7,352 | 2,451 | +0 | 2,500 |
| skills/create-story/SKILL.md | 7,049 | 2,350 | 7,049 | 2,350 | +0 | 2,400 |
| skills/comprehend-plan/SKILL.md | 6,459 | 2,153 | 6,459 | 2,153 | +0 | 2,200 |
| skills/push/SKILL.md | 3,908 | 1,303 | 3,908 | 1,303 | +0 | 1,400 |
| skills/branch-feature/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,100 |
| skills/update/SKILL.md | 2,347 | 783 | 2,347 | 783 | +0 | 800 |
| alwaysOn.context (skill listing) | 3,532 | 1,178 | 3,532 | 1,178 | +0 | 1,200 |
| **total (bodies)** | 323,219 | 107,746 | 323,219 | 107,746 | +0 | |

## [3.1.0] — 2026-08-29

### Added

- **`/devstride:update` updates the DevStride copy that is actually in use.** It preserves the
  installed `devstride` or `ds` name and scope, requires the canonical marketplace at the newest
  tag commit, compares the installed files with that tag, and then asks the user to reload. It
  stops instead of guessing when an install is pinned, managed, unbound, or ambiguous.

### Changed

- **Manual updates and automatic updates now share one install resolver.** The session-start hook
  still updates only an opted-in, repository-bound project/local install. Both paths now recognize
  a stale loaded cache path, fail closed on malformed config/cache/install data, serialize the
  shared marketplace, preserve its cache on refresh failure, bound and clean up child processes,
  and re-read the exact installed row before claiming success.
- **Updating no longer always requires a full restart.** `/reload-plugins` activates a newly
  installed version in supported Claude Code releases; the handoff requires a clean DevStride load
  result, with restart as the fallback. Doctor reports the fix but never invokes this explicit-only
  command on the user's behalf.

### Tests

- Added deterministic coverage for exact user/project scopes, the `ds` alias, stale loaded copies,
  pins, managed and duplicate installs, missing or offline marketplaces, source/tag/payload truth,
  poisoned caches, malformed config, concurrency, process/output deadlines, false CLI success,
  post-update verification, repair safety, and the reload handoff.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v3.0.0 @ fda58a3, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v3.0.0 | tokens@devstride--v3.0.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/build-item/SKILL.md | 36,580 | 12,194 | 36,580 | 12,194 | +0 | 12,200 |
| skills/plan/SKILL.md | 34,654 | 11,552 | 34,654 | 11,552 | +0 | 11,600 |
| skills/review/SKILL.md | 34,194 | 11,398 | 34,194 | 11,398 | +0 | 11,400 |
| skills/setup/SKILL.md | 31,855 | 10,619 | 31,855 | 10,619 | +0 | 10,700 |
| skills/doctor/SKILL.md | 23,819 | 7,940 | 23,955 | 7,985 | +45 | 8,000 |
| skills/rebalance/SKILL.md | 23,936 | 7,979 | 23,936 | 7,979 | +0 | 8,000 |
| skills/release/SKILL.md | 23,631 | 7,877 | 23,631 | 7,877 | +0 | 7,900 |
| skills/ultracode-build/SKILL.md | 16,798 | 5,600 | 16,798 | 5,600 | +0 | 5,600 |
| skills/insert-defect/SKILL.md | 14,052 | 4,684 | 14,052 | 4,684 | +0 | 4,700 |
| skills/insert-story/SKILL.md | 13,370 | 4,457 | 13,370 | 4,457 | +0 | 4,500 |
| skills/pr/SKILL.md | 13,013 | 4,338 | 13,013 | 4,338 | +0 | 4,400 |
| skills/rationalize-gantt/SKILL.md | 10,400 | 3,467 | 10,400 | 3,467 | +0 | 3,500 |
| skills/branch-hotfix/SKILL.md | 9,015 | 3,005 | 9,015 | 3,005 | +0 | 3,100 |
| skills/ci-audit/SKILL.md | 7,466 | 2,489 | 7,466 | 2,489 | +0 | 2,500 |
| skills/create-defect/SKILL.md | 7,352 | 2,451 | 7,352 | 2,451 | +0 | 2,500 |
| skills/create-story/SKILL.md | 7,049 | 2,350 | 7,049 | 2,350 | +0 | 2,400 |
| skills/comprehend-plan/SKILL.md | 6,459 | 2,153 | 6,459 | 2,153 | +0 | 2,200 |
| skills/push/SKILL.md | 3,908 | 1,303 | 3,908 | 1,303 | +0 | 1,400 |
| skills/branch-feature/SKILL.md | 3,185 | 1,062 | 3,185 | 1,062 | +0 | 1,100 |
| skills/update/SKILL.md (added) | — | — | 2,347 | 783 | +783 | 800 |
| alwaysOn.context (skill listing) | 3,532 | 1,178 | 3,532 | 1,178 | +0 | 1,200 |
| **total (bodies)** | 320,736 | 106,918 | 323,219 | 107,746 | +828 | |

## [3.0.0] — 2026-08-29

### Added

- **One canonical engineering-economy contract** now governs planning and implementation: challenge
  materially slower or more complex directions, search the repository/dependencies/standard library
  first, evaluate mature open source for commodity capability, keep confirmed reuse DRY, and apply
  YAGNI before introducing abstractions, toggles, compatibility layers, or custom machinery.
- **Task- and risk-sized model routing.** Mechanical read-only work uses `haiku`/`low`, routine work
  uses `sonnet`/`medium` or `high`, a separate `opus` critic is reserved for consequential ambiguity,
  and `opus`/`xhigh` is reserved for critical boundaries and merge gates. The main model remains
  inherited; `max` requires an explicit evaluated override. An optional read-only
  `review.localAssistCommand` can ask Codex for one parallel second opinion on ambiguous designs,
  critical contracts, or stubborn diagnosis without adding a routine review pass.
- **Cumulative review ledgers and exact-tree verification receipts.** Every follow-up reviewer gets
  stable finding IDs, prior dispositions, fix commits, and reviewed heads, which prevents reviewers
  from rediscovering or reversing settled findings. Passing command results can be reused only when
  tree SHA, relevant config, exact command list, and clean-worktree state still match. Every settled
  PR also keeps one sanitized final marker so aggregate production review can reuse its dispositions.
- **One plain-English output contract now covers all nineteen skills.** Questions lead with the
  decision and its consequence; agent/tool output is translated instead of pasted; exact risk and
  evidence remain visible. Each completed item, pull request, merge, release, doctor finding and
  doctor repair ends with a short outcome-first recap. Composed skills reuse the contract instead of
  loading it repeatedly.

### Changed

- **`review.localReReviewScope` now selects one shared scope for each Claude, local CLI and
  cloud review.** The legacy name remains, but `"full"` no longer widens only the local engine while
  other reviewers inspect a delta. This existing config key's reach changes, so this is a major
  release under the plugin's compatibility policy.

- **Routine stories use a bounded risk screen; full adversarial review runs at merge boundaries.**
  Authentication, migrations, irreversible state, and deployed contracts still receive isolated
  high-risk verification. Direct pull requests, release-unit merges, and production merges retain
  the full independent gate instead of paying for it on every intermediate story as well.
- **Two adversarial cycles is the normal target, with an uncapped release-safety floor.** Every
  contextual pass shares one cumulative ledger and latest-reviewed-head scope across Claude, local
  CLI, cloud, rebase, pre-ship and CI-repair review. A verified P1 or serious P2 (likelihood = likely
  and impact = material) forces fix, checks and another pass until clear; lower findings cannot
  extend the target, and no-progress retries stop for human help. CI repair still allows only two
  pushes per settle, and pending CI gets at most two bounded polls.
- **CI-last is now a floor for every delivery profile.** Pull requests stay draft until review and
  uncovered pre-ship checks settle, then CI runs on the final head. Cloud-review registration proof
  overlaps local review instead of adding a registration-window delay. Repositories with no CI are
  valid; repositories with costly pull-request workflows whose complete hold cannot be proven stop
  for setup repair rather than silently spending CI early.
- **Verification is deduplicated by evidence.** Standard story builds run targeted tests and type
  checks, the complete suite waits for the release-unit boundary, an exact receipt can satisfy a
  later identical gate, and commands already covered by final-head CI are not repeated locally.
- **Session-start update checks are safer and more useful.** Opted-in automatic updates apply only
  to an exact repository-bound project/local install, then verify the installed version before
  claiming success. Shared user/managed installs and ambiguous scopes are never mutated; they get
  an exact manual command and restart instruction. Status-line refresh remains independent of
  update-check opt-outs, uses atomic replacement, and refuses linked source, target or backup files.
- **Doctor now finds personal status-line settings.** It inspects shared, repository-local and user
  settings every run. Cleanup waits until the shared replacement is committed, unchanged, renders
  directly and is not disabled by accessible settings, then asks separately before removing only
  one personal `statusLine` key. A user value is only the fallback for repositories without their
  own line. Other settings and scripts remain, and the removed key gets a durable private backup;
  managed, command-line and trust overrides remain report-only boundaries.
- **Cost controls now cover the whole load.** All skill bodies and references have ratcheting
  budgets, three representative composed paths have aggregate budgets, and code-level hard body
  ceilings prevent an ordinary body from growing past 8,000 tokens or a grandfathered body from
  exceeding its frozen cap.

### Tests

- Added eighteen deterministic session-start/update checks, 37 personal-status-line behavioral
  safety checks, a
  plugin-wide plain-English output contract suite, a
  cycle-N latest-reviewed-head scope case, an executable two-cycle-target/safety-continuation
  contract, and expanded cost tests for hard ceilings, reference/composed-path budgets,
  missing-path detection, and non-bypassable caps. The invariant sample grew from 135 to 173
  needles for the new merge-boundary contracts.

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v2.8.0 @ 80ef5a6, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v2.8.0 | tokens@devstride--v2.8.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/build-item/SKILL.md | 36,530 | 12,177 | 36,580 | 12,194 | +17 | 12,200 |
| skills/plan/SKILL.md | 35,372 | 11,791 | 34,654 | 11,552 | -239 | 11,600 |
| skills/review/SKILL.md | 34,331 | 11,444 | 34,194 | 11,398 | -46 | 11,400 |
| skills/setup/SKILL.md | 35,566 | 11,856 | 31,855 | 10,619 | -1237 | 10,700 |
| skills/rebalance/SKILL.md | 23,893 | 7,965 | 23,936 | 7,979 | +14 | 8,000 |
| skills/doctor/SKILL.md | 27,694 | 9,232 | 23,819 | 7,940 | -1292 | 8,000 |
| skills/release/SKILL.md | 24,561 | 8,187 | 23,631 | 7,877 | -310 | 7,900 |
| skills/ultracode-build/SKILL.md | 20,246 | 6,749 | 16,798 | 5,600 | -1149 | 5,600 |
| skills/insert-defect/SKILL.md | 13,873 | 4,625 | 14,052 | 4,684 | +59 | 4,700 |
| skills/insert-story/SKILL.md | 13,191 | 4,397 | 13,370 | 4,457 | +60 | 4,500 |
| skills/pr/SKILL.md | 12,005 | 4,002 | 13,013 | 4,338 | +336 | 4,400 |
| skills/rationalize-gantt/SKILL.md | 10,221 | 3,407 | 10,400 | 3,467 | +60 | 3,500 |
| skills/branch-hotfix/SKILL.md | 8,836 | 2,946 | 9,015 | 3,005 | +59 | 3,100 |
| skills/ci-audit/SKILL.md | 7,695 | 2,565 | 7,466 | 2,489 | -76 | 2,500 |
| skills/create-defect/SKILL.md | 7,173 | 2,391 | 7,352 | 2,451 | +60 | 2,500 |
| skills/create-story/SKILL.md | 6,870 | 2,290 | 7,049 | 2,350 | +60 | 2,400 |
| skills/comprehend-plan/SKILL.md | 6,280 | 2,094 | 6,459 | 2,153 | +59 | 2,200 |
| skills/push/SKILL.md | 4,116 | 1,372 | 3,908 | 1,303 | -69 | 1,400 |
| skills/branch-feature/SKILL.md | 3,006 | 1,002 | 3,185 | 1,062 | +60 | 1,100 |
| alwaysOn.context (skill listing) | 3,868 | 1,290 | 3,532 | 1,178 | -112 | 1,200 |
| **total (bodies)** | 331,459 | 110,492 | 320,736 | 106,918 | -3574 | |

## [2.8.0] — 2026-08-28

### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v2.6.0 @ 2f91192, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v2.6.0 | tokens@devstride--v2.6.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/build-item/SKILL.md | 36,530 | 12,177 | 36,530 | 12,177 | +0 | 12,200 |
| skills/setup/SKILL.md | 35,100 | 11,700 | 35,566 | 11,856 | +156 | 11,900 |
| skills/plan/SKILL.md | 35,372 | 11,791 | 35,372 | 11,791 | +0 | 11,800 |
| skills/review/SKILL.md | 34,331 | 11,444 | 34,331 | 11,444 | +0 | 11,450 |
| skills/doctor/SKILL.md | 25,310 | 8,437 | 27,694 | 9,232 | +795 | 9,300 |
| skills/release/SKILL.md | 24,561 | 8,187 | 24,561 | 8,187 | +0 | 8,200 |
| skills/rebalance/SKILL.md | 23,893 | 7,965 | 23,893 | 7,965 | +0 | 8,000 |
| skills/ultracode-build/SKILL.md | 20,246 | 6,749 | 20,246 | 6,749 | +0 | 6,800 |
| skills/insert-defect/SKILL.md | 13,873 | 4,625 | 13,873 | 4,625 | +0 | 4,700 |
| skills/insert-story/SKILL.md | 13,191 | 4,397 | 13,191 | 4,397 | +0 | 4,400 |
| skills/pr/SKILL.md | 12,005 | 4,002 | 12,005 | 4,002 | +0 | 4,400 |
| skills/rationalize-gantt/SKILL.md | 10,221 | 3,407 | 10,221 | 3,407 | +0 | 3,500 |
| skills/branch-hotfix/SKILL.md | 8,836 | 2,946 | 8,836 | 2,946 | +0 | 3,000 |
| skills/ci-audit/SKILL.md | 7,695 | 2,565 | 7,695 | 2,565 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,173 | 2,391 | 7,173 | 2,391 | +0 | 2,400 |
| skills/create-story/SKILL.md | 6,870 | 2,290 | 6,870 | 2,290 | +0 | 2,300 |
| skills/comprehend-plan/SKILL.md | 6,280 | 2,094 | 6,280 | 2,094 | +0 | 2,100 |
| skills/push/SKILL.md | 4,116 | 1,372 | 4,116 | 1,372 | +0 | 1,400 |
| skills/branch-feature/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,100 |
| alwaysOn.context (skill listing) | 3,779 | 1,260 | 3,868 | 1,290 | +30 | 1,300 |
| **total (bodies)** | 328,609 | 109,541 | 331,459 | 110,492 | +951 | |

### Changed

- **`doctor` is now two phases: it diagnoses, then offers to fix what it found.** Phase 1 is the
  skill as it was — READ-ONLY, walking every section, printing every "Fix:" as text. Phase 2 comes
  after the finished report: one numbered list of the findings doctor can repair, **one question
  for the batch**, then repairs in order, each re-verified by re-running its own Phase 1 check.
  Nothing is repaired during diagnosis — a run that stopped to fix the first problem would bury the
  other two, and learning all of them in one run is what doctor is for. Invoked non-interactively
  it repairs nothing and prints the offer list as a recommendation; other skills call doctor, and
  none of them consented to a write.
- **Eligibility is a fixed classification, not a judgement made in the moment** — new reference
  `skills/doctor/references/repairs.md`, which doctor must read before offering anything. Tier A is
  repaired directly and qualifies only if every write lands inside this repository's `.claude/`,
  needs no network or account, changes no git state, is undone by reverting a file, and can be
  verified by a Phase 1 check — today that is the status line alone. Tier B is *offered as the
  command that already owns the fix* (`gh auth login`, `gh auth refresh`, `claude plugin update`,
  `/devstride:setup`, `/devstride:setup docs`), never reimplemented, because a second copy of
  setup's config writer would drift and the drifted copy is the one running while somebody believes
  they ran setup. Tier C is reported only: workflow files, git state, DevStride records,
  machine-wide configuration, anything reaching a deployed stage. **A finding absent from the table
  is tier C** — absence is a decision, not a gap to fill by analogy.
- **The status-line repair itself.** Doctor writes `.claude/statusline.sh` from the shipped
  reference and merges the `statusLine` key into `.claude/settings.json`, then proves it renders.
  It never overwrites an existing `.claude/statusline.sh` — the commonest half-configured
  repository is the one that already has the script and lacks the setting — and never writes the
  key to `.claude/settings.local.json`, which is conventionally gitignored and would recreate the
  one-machine-only problem being fixed. Git is untouched: the files are left uncommitted and the
  owner is told, because until they are committed the status line is still only one machine's.
  Phase E3 of `setup` remains the authority on the mechanics.

### Added

- **`statusLine.hiddenSegments`** — segment keys (`model`, `effort`, `repo`, `checkout`, `branch`,
  `stage`, `pr`) this repository has confirmed do not apply. A blank segment is already invisible,
  so this is not primarily about hiding: it **records the decision**, which is what stops `setup`
  and `doctor` asking about it again. An unrecognized key is inert.
- **`setup` and `doctor` now ask about a blank segment — but only a structurally blank one.** New
  reference `skills/setup/references/statusline-segments.md` holds the segment table and splits
  blanks into transient (`model`, `effort`, `branch`, and a `pr` on a branch that simply has none)
  and structural (`stage` — the one blank whose cause is genuinely ambiguous, since a repository
  that deploys nothing and one whose `stage.resolve` was never configured look identical). Only the
  structural kind becomes a question; asking about the transient ones every run would turn a
  diagnostic into an interrogation and train people to skip the answers that matter. The question
  has three ends: configure it (`stage.resolve`), record it as not applicable
  (`statusLine.hiddenSegments`), or — on silence or "I don't know" — **write nothing and say the
  question is open**. Silence is never taken as "not applicable".
- **The session-start hook now refreshes the repository's copy of the status line.**
  `.claude/statusline.sh` is a copy, so no plugin update could ever reach it; a fix to the shipped
  script stayed shipped and never arrived. The hook now compares the two on every session start (a
  local file compare, no network) and brings an older copy forward. It replaces the file **only**
  while it still carries the shipped `# ds-statusline: managed v<x.y.z>` marker on line 2, keeps
  the previous copy as `.claude/statusline.sh.bak`, and **never creates** a status line that is not
  already there — that needs consent, which is `setup`'s and `doctor`'s business. **Deleting the
  marker line is how an owner takes the file over for good**, which is what the marker itself says.
  Opt out per repository with `statusLine.autoUpdate: false`. The outcome is recorded in the
  per-repo cache record so `doctor` can report what the last session start did.

### Fixed

- **A status-line segment with no value no longer renders as a bare label.** Every segment now goes
  through one `seg` helper that drops the label, the value and the separator together when the
  value is empty, so a repository without a stage, a branch without a pull request, or a payload
  without a model name simply shows nothing there — never `Checkout:` with blank space after it. A
  dangling label is worse than a missing segment: it reads as a value that failed to load and sends
  people looking for a break that is not there. Two cases that used to produce one are also fixed
  at the source: a detached HEAD with no commit yet rendered `Branch: (detached)` with nothing in
  front of it, and a truncated PR cache line rendered `PR: #412 ` with an empty state.
- **A status line configured only at the user level no longer reports as N/A.** `doctor` scoped its
  check to `.claude/statusline.sh` and a repository-level `statusLine`, so a machine whose status
  line lives in `~/.claude/settings.json` — which renders perfectly for its owner and for nobody
  else — passed as "this repository has none". That is the exact fresh-clone asymmetry the check
  exists to catch, and it was invisible to the one person able to fix it. It is now a WARNING that
  names the asymmetry and offers the tier A repair. Added to the silent-failures table.

### Tests

- `scripts/tests/statusline.sh` (14 cases) asserts on **every** case it covers that no label is
  ever left dangling, plus `hiddenSegments`, linked worktrees, detached HEAD, config resolved from
  a subdirectory, a corrupt config, and the PR cache.
- `scripts/tests/statusline-refresh.sh` (8 cases) covers the session-start refresh: an older copy
  replaced with a `.bak` kept, a current copy silent, a newer copy never downgraded, an **unmarked
  file never touched**, no status line never created, `autoUpdate:false` honoured, the outcome
  recorded, and the hook still exiting 0.

### Budgets

- `doctor` 8,500 → 9,300 and `setup` 11,700 → 11,900 tokens, raised with the text that needs them
  per the ratchet's own rule. The tier table, the segment table, the interview and the config
  contract went to references rather than into either body.

## [2.6.0] — 2026-08-28

### Added

- **The loop knows what a deployment stage is** — a new `stage` block in
  `.claude/ds-config.json`: `resolve` (a command whose stdout is the stage THIS checkout deploys
  to, the same shape as `localEnvironment.instanceName`) and `productionStages` (the names where a
  deploy reaches real users, because no name is universal). Both default to nothing, and most
  repositories legitimately have no stage — `resolve: null` records that somebody looked, which an
  absent block cannot. `setup` gains detector **A10**, which proposes a command from the shapes it
  finds (`sst.config.*` beside `.sst/stage`, `serverless.yml`, `Pulumi.*.yaml`, a Terraform
  workspace, a `*_STAGE` variable) but never reports one as `detected`: finding the tooling does
  not say how a given checkout picks its stage. The loop only ever READS a stage — it never
  creates, changes or tears one down.
- **`release` names the stage at the production gate.** "This merge deploys to `<stage>`" beside
  `release.autoDeployOnMerge`, so the go-ahead is an informed one rather than a sentence the owner
  has read many times.
- **`branch-hotfix` says which stage the checkout points at before touching a database**, and
  **STOPS to ask** when that stage is in `productionStages`. A `recreate` aimed at a production
  stack is the worst outcome that skill can produce, and no config value authorizes it in advance.
- **`setup` can write the repository a status line** (new Phase **E3**, offered every run):
  `Model · Effort · Repo · Checkout · Branch · Stage · PR`, every segment labelled, each omitted
  when it does not apply. **Checkout** distinguishes the main checkout from a linked worktree —
  under `epicIntegrationBranches` the loop puts work in worktrees, so "which checkout am I in"
  stops being obvious exactly when it starts to matter — and **Stage** appears only where A10
  found one, red for a `productionStages` name. Effort is read from the session transcript, the
  only reliable source: the status-line payload carries no effort field, and the persisted
  `effortLevel` is only the default. The shipped script is repo-agnostic and reads the consuming
  repository's config at runtime, so it is copied verbatim, is identical everywhere, and is safe
  to re-copy; `setup` never overwrites one it did not write.
- **`doctor` reports both**, and treats absence as N/A rather than failure. It runs `stage.resolve`
  once and fails a command that exits non-zero with output or prints several lines — consumers read
  one line and treat empty as absent, so a noisy command silently renders the wrong stage. It runs
  the status line once and requires non-empty output, and fails a `statusLine` setting whose script
  is missing or gitignored: that renders nothing and reports no error.

### Changed

- Body budgets raised for the four skills carrying the new text: `setup` 10,700 → 11,700,
  `doctor` 8,000 → 8,500, `release` 8,000 → 8,200, `branch-hotfix` 2,800 → 3,000. Rationale went
  to references first — detector A10's evidence to `detector-evidence.md` §A10, the stage
  reporting argument to `silent-failures.md` §4 — and only the imperatives stayed in the bodies.


### Cost

<!-- scripts/measure-cost.sh --table --since devstride--v2.5.0 @ 1294199, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v2.5.0 | tokens@devstride--v2.5.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/build-item/SKILL.md | 36,530 | 12,177 | 36,530 | 12,177 | +0 | 12,200 |
| skills/plan/SKILL.md | 35,372 | 11,791 | 35,372 | 11,791 | +0 | 11,800 |
| skills/setup/SKILL.md | 31,921 | 10,641 | 35,100 | 11,700 | +1059 | 11,700 |
| skills/review/SKILL.md | 34,331 | 11,444 | 34,331 | 11,444 | +0 | 11,450 |
| skills/doctor/SKILL.md | 23,972 | 7,991 | 25,310 | 8,437 | +446 | 8,500 |
| skills/release/SKILL.md | 23,989 | 7,997 | 24,561 | 8,187 | +190 | 8,200 |
| skills/rebalance/SKILL.md | 23,893 | 7,965 | 23,893 | 7,965 | +0 | 8,000 |
| skills/ultracode-build/SKILL.md | 20,246 | 6,749 | 20,246 | 6,749 | +0 | 6,800 |
| skills/insert-defect/SKILL.md | 13,873 | 4,625 | 13,873 | 4,625 | +0 | 4,700 |
| skills/insert-story/SKILL.md | 13,191 | 4,397 | 13,191 | 4,397 | +0 | 4,400 |
| skills/pr/SKILL.md | 12,005 | 4,002 | 12,005 | 4,002 | +0 | 4,400 |
| skills/rationalize-gantt/SKILL.md | 10,221 | 3,407 | 10,221 | 3,407 | +0 | 3,500 |
| skills/branch-hotfix/SKILL.md | 8,135 | 2,712 | 8,836 | 2,946 | +234 | 3,000 |
| skills/ci-audit/SKILL.md | 7,695 | 2,565 | 7,695 | 2,565 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,173 | 2,391 | 7,173 | 2,391 | +0 | 2,400 |
| skills/create-story/SKILL.md | 6,870 | 2,290 | 6,870 | 2,290 | +0 | 2,300 |
| skills/comprehend-plan/SKILL.md | 6,280 | 2,094 | 6,280 | 2,094 | +0 | 2,100 |
| skills/push/SKILL.md | 4,116 | 1,372 | 4,116 | 1,372 | +0 | 1,400 |
| skills/branch-feature/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,100 |
| alwaysOn.context (skill listing) | 3,779 | 1,260 | 3,779 | 1,260 | +0 | 1,300 |
| **total (bodies)** | 322,819 | 107,612 | 328,609 | 109,541 | +1929 | |
## [2.5.0] — 2026-08-27

### Changed

- **Four more bodies compressed — three of them to the 8,000-token destination.** `release`
  9,175 → 7,997 (gates reasoning to the new `skills/release/references/release-gates.md`),
  `doctor` 9,942 → 7,991 (the symptom table and explanations to the new
  `skills/doctor/references/silent-failures.md`; the four-events evidence now cites
  `detector-evidence.md` — one home, two citers), `rebalance` 9,150 → 7,965 (the write-order
  reasoning to the new `skills/rebalance/references/recoverable-write-order.md`), and `plan`
  15,581 → 11,791 (the worked mini-example to `worked-example.md`, the release-unit shaping
  rationale to `release-unit-shaping.md`; its remainder is the interactive-loop rules — the
  8,000 destination stays open for it). Budgets ratcheted accordingly; `ultracode-build`
  measured 6,749 and was not touched.
- **`build-item`'s body is a quarter smaller.** The two worked progress tables and their
  reasoning moved to the new `skills/build-item/references/progress-table.md`; step 8's
  epic-release narrative and the one-off bypass rationale to the new
  `skills/build-item/references/epic-release.md`; the profile-resolution restatement became a
  citation of the contract. 15,732 → ~12,113 tokens, budget 15,800 → 12,200; every rule and
  scoped needle kept.
- **`review`'s body is a third smaller.** The roster table, mode rationale and poll-shape
  evidence moved to the new `skills/review/references/roster-and-modes.md`; the flip-race
  mechanics, gate-job semantics and red-CI classification to the new
  `skills/review/references/ci-settle.md`; the lessons write's self-verification argument to
  `lessons-format.md`. 16,905 → ~11,374 tokens, budget ratcheted 17,000 → 11,450; every step
  number, mode definition, rule and needle kept. The 8,000-token destination remains open here
  too.
- **`setup`'s body is less than half its former size.** Detector evidence, failure anecdotes and
  interview rationale moved to two new references (`detector-evidence.md`,
  `interview-rationale.md`) behind runtime pointers; Phase G's run rules joined
  `validation-checklist.md`, which that phase already reads by mandate. 23,127 → ~10,641 tokens
  (−54%), budget ratcheted to 10,700; every rule, table, candidate list and needle kept — the
  epic's 8,000-token destination for this body remains open, reachable only by cutting rules.
- **Bodies keep rules; references carry rationale — the split is now a written convention,
  proven on `pr`.** CONTRIBUTING.md carries the split rule, the pointer form, the reference
  naming/placement rule, the 8,000-token body budget and the move procedure; the invariants
  file gains a dead-reference check (a reference not REACHABLE from a root an agent reads —
  directly, or via a citation from a reachable reference — fails `validate.sh --needles`). `pr`'s
  body drops its pre-ship-hold and body-convention rationale into two new references, keeping
  every imperative.

### Cost

Every skill body now sits under a committed budget — three more bodies at the epic's
8,000-token destination, and the four heaviest as recorded floors above it. Measured by the
harness's method (`tokens = ceil(utf8_bytes / 3)`, frontmatter included) at three refs —
`devstride--v1.2.0`, `devstride--v2.4.0` and the release commit; cross-check any row with
`bash scripts/measure-cost.sh --table --since devstride--v2.4.0`, whose two-ref output this
three-ref summary extends:

| skill | 1.2.0 | 2.4.0 | 2.5.0 | Δ vs 2.4.0 | references (2.5.0) |
|---|---|---|---|---|---|
| branch-feature | 1,002 | 1,002 | 1,002 | 0 | 0 |
| branch-hotfix | 1,465 | 2,712 | 2,712 | 0 | 0 |
| build-item | 15,713 | 15,732 | 12,177 | -3,555 | 3 |
| ci-audit | 2,352 | 2,565 | 2,565 | 0 | 0 |
| comprehend-plan | 2,094 | 2,094 | 2,094 | 0 | 0 |
| create-defect | 2,391 | 2,391 | 2,391 | 0 | 0 |
| create-story | 2,290 | 2,290 | 2,290 | 0 | 0 |
| doctor | 9,046 | 9,942 | 7,991 | -1,951 | 2 |
| insert-defect | 4,625 | 4,625 | 4,625 | 0 | 0 |
| insert-story | 4,397 | 4,397 | 4,397 | 0 | 0 |
| plan | 15,581 | 15,581 | 11,791 | -3,790 | 4 |
| pr | 4,295 | 4,348 | 4,002 | -346 | 2 |
| push | 1,372 | 1,372 | 1,372 | 0 | 0 |
| rationalize-gantt | 3,407 | 3,407 | 3,407 | 0 | 1 |
| rebalance | 9,150 | 9,150 | 7,965 | -1,185 | 1 |
| release | 9,054 | 9,175 | 7,997 | -1,178 | 2 |
| review | 16,297 | 16,905 | 11,444 | -5,461 | 8 |
| setup | 22,153 | 23,127 | 10,641 | -12,486 | 5 |
| ultracode-build | 6,783 | 6,749 | 6,749 | 0 | 1 |
| **all bodies** | **133,467** | **137,564** | **107,612** | **-29,952** | |
| one build-item iteration (build-item + ultracode-build + review) | 38,793 | 39,386 | 30,370 | -9,016 | |

The always-on cost (hooks + manifest) is unchanged. Four bodies remain above 8,000 — setup
(10,641), review (11,444), plan (11,791), build-item (12,177) — each a recorded floor where the
remainder is rules the convention forbids cutting; 8,000 stays their destination.

## [2.4.0] — 2026-08-27

### Changed

- **HIGH-RISK verification fans out per file-group, not per finding.** `ultracode-build` phase
  3 Stage B gave every finding its own `effort: 'max'` verifier at HIGH-RISK — routinely the
  "twenty-five agents" the CONTAINED bullet contrasts itself with, paid on every story under
  `enterprise`. Verification is now grouped by anchor file by
  `skills/ultracode-build/scripts/group-findings.py` (at most 5 findings and 3 files per group,
  deterministic, sorted output; every lens validated and every path normalised, so the floor
  cannot fail open on a capital letter or a `./`), each verifier returning one verdict per
  finding id, with a defective return re-run per finding. An auth-boundary finding is never grouped — its own
  verifier at every breadth, Floor 2 of the profile contract. The new profile knob
  `verificationGrouping` (`per-file` under every profile) is an override target:
  `profileOverrides.verificationGrouping: "per-finding"` restores the old fan-out. Rationale
  and sizing examples moved to `skills/ultracode-build/references/review-fanout.md`.
- **Round 2 of the local CLI review reads the fixes, not the whole diff.** `review` step 5 used to
  re-run the engine with the same `--base`, so under `enterprise` every cycle with a fixable
  finding paid a full `xhigh` read of the entire pull request to review a few fix commits. Round
  2 is now scoped to `<round-1 head>...HEAD` by `skills/review/scripts/rereview-scope.sh`, which
  falls back to the whole diff by a computed rule — a file round 1 never touched, more than half
  its lines rewritten, or a rebase — never by judgement. No fix commits means no round 2 and no
  round spent. On codex-cli 0.147.0 `--base` accepts a bare SHA, but neither `--base` nor
  `--commit` can be combined with custom instructions; the reference records what that means.
- **The wait for a cloud reviewer is learned, not fixed.** `review` step 2 used one bound —
  `pollTimeoutMinutes`, 20 minutes under `enterprise` — polled every ~30 s, so a reviewer that
  never answered cost the whole bound and ≈ 40 API calls. It now runs
  `skills/review/scripts/wait-for-reviewers.sh`: a 20 s → 90 s backoff (≤ 16 ticks per 20-minute
  bound), an exit on the tick the review lands, and a per-reviewer bound learned on this machine
  — that reviewer's p95 latency plus 120 s, never below the registration window, never above
  `pollTimeoutMinutes`, and the full bound while the cache is cold. Latency is learned from
  GitHub's own timestamps, never from the tick that noticed the review, so the bound cannot
  inflate itself. A reviewer that stops the wait at its learned bound is reported exactly as a
  timeout is; a review that lands later is caught by the zero-unresolved checks, as before.

### Added

- `review.adaptiveReviewerWait` — absent means on; `false` pins the fixed bound (the cadence and
  the learning still apply). An operator hand-edit, never written by `setup`.
- `~/.cache/devstride-plugin/reviewer-latency.json` — the per-machine latency ring, 20 samples
  per reviewer keyed by GraphQL bot id; advisory, never an error; delete it to start cold.
  `doctor` reports what it holds and the bound it implies.
- `skills/review/references/reviewer-latency.md` — the rule, the reasoning and the fixture shape.
- `review.localReReviewScope` — absent means `"delta"`; `"full"` pins the whole-diff re-review.
  And a `<context>` placeholder for `review.localCommand`: round 2 replaces it with `-` and feeds
  a distilled account of round 1 on stdin (the range, each finding, what was fixed where and what
  was dismissed why). Both operator hand-edits; a template without `<context>` keeps working,
  and one without `<base>` (the pre-placeholder shape) has ` --base <value>` appended as before.
- `skills/review/references/delta-re-review.md` — the scope rule, the threshold, the CLI facts.

- **A cost harness, so "how much does a skill cost to load" is a number, not an estimate.**
  `scripts/measure-cost.sh` measures every skill body, every reference, every shipped script and
  the always-on session cost with one fixed method (`ceil(bytes / 3)` — simple on purpose, so
  anyone can cross-check it with `wc -c`, and its bias cancels across a before/after table).
  `scripts/cost-budgets.json` commits a budget per body, a ratchet: lower freely, raise only in the
  same commit as the text that needs it. `scripts/measure-cost.sh --check` fails on a breach, a
  missing budget or a stale one; `--table --since <tag>` prints the before/after table each
  release's CHANGELOG now carries. `scripts/validate.sh` runs every pre-release check in one
  command and is what RELEASING.md step 0 now names; `scripts/tests/run.sh` is where script tests
  live from here on.

### Cost

Generated by `scripts/measure-cost.sh --table --since devstride--v2.3.0`, at the merged head:

```
<!-- scripts/measure-cost.sh --table --since devstride--v2.3.0 @ de23992, method: tokens = ceil(utf8_bytes / 3); bytes as `wc -c` -->
| File | bytes@devstride--v2.3.0 | tokens@devstride--v2.3.0 | bytes now | tokens now | Δ tokens | budget |
|---|---:|---:|---:|---:|---:|---:|
| skills/setup/SKILL.md | 69,211 | 23,071 | 69,379 | 23,127 | +56 | 23,200 |
| skills/review/SKILL.md | 50,719 | 16,907 | 50,714 | 16,905 | -2 | 17,000 |
| skills/build-item/SKILL.md | 47,196 | 15,732 | 47,196 | 15,732 | +0 | 15,800 |
| skills/plan/SKILL.md | 46,743 | 15,581 | 46,743 | 15,581 | +0 | 15,600 |
| skills/doctor/SKILL.md | 28,905 | 9,635 | 29,826 | 9,942 | +307 | 9,950 |
| skills/release/SKILL.md | 27,525 | 9,175 | 27,525 | 9,175 | +0 | 9,200 |
| skills/rebalance/SKILL.md | 27,448 | 9,150 | 27,448 | 9,150 | +0 | 9,200 |
| skills/ultracode-build/SKILL.md | 20,349 | 6,783 | 20,246 | 6,749 | -34 | 6,800 |
| skills/insert-defect/SKILL.md | 13,873 | 4,625 | 13,873 | 4,625 | +0 | 4,700 |
| skills/insert-story/SKILL.md | 13,191 | 4,397 | 13,191 | 4,397 | +0 | 4,400 |
| skills/pr/SKILL.md | 12,885 | 4,295 | 13,044 | 4,348 | +53 | 4,400 |
| skills/rationalize-gantt/SKILL.md | 10,221 | 3,407 | 10,221 | 3,407 | +0 | 3,500 |
| skills/branch-hotfix/SKILL.md | 8,135 | 2,712 | 8,135 | 2,712 | +0 | 2,800 |
| skills/ci-audit/SKILL.md | 7,695 | 2,565 | 7,695 | 2,565 | +0 | 2,600 |
| skills/create-defect/SKILL.md | 7,173 | 2,391 | 7,173 | 2,391 | +0 | 2,400 |
| skills/create-story/SKILL.md | 6,870 | 2,290 | 6,870 | 2,290 | +0 | 2,300 |
| skills/comprehend-plan/SKILL.md | 6,280 | 2,094 | 6,280 | 2,094 | +0 | 2,100 |
| skills/push/SKILL.md | 4,116 | 1,372 | 4,116 | 1,372 | +0 | 1,400 |
| skills/branch-feature/SKILL.md | 3,006 | 1,002 | 3,006 | 1,002 | +0 | 1,100 |
| alwaysOn.context (skill listing) | 3,779 | 1,260 | 3,779 | 1,260 | +0 | 1,300 |
| **total (bodies)** | 411,541 | 137,184 | 412,681 | 137,564 | +380 | |
```

## [2.3.0] — 2026-08-27

### Fixed

- **`recreate`'s `<name>` binds to whatever instance the command acts on, not always a new one.**
  2.2.0 told `branch-hotfix` to bind it to "a NEW instance name distinct from the one in use",
  which quietly ruled out the simplest and safest shape a repository can offer: an in-place
  rebuild of the current instance's database. It also does not survive contact with tooling that
  reuses an existing branch — such a tool cannot check out the hotfix branch a second time,
  because `branch-hotfix` has just created it in the current worktree.
  The rule is now about the outcome that matters: **the session must still be in a working
  instance afterwards** — never a torn-down directory, never a detached HEAD in a checkout the
  rebuilt instance no longer belongs to, because a config command cannot move the caller and the
  skill would then verify its own postcondition from the wrong place.

### Added

- **`localEnvironment.recreateMode`** — `"inPlace"` or `"newInstance"`, saying which of the two
  shapes `recreate` is. The command text cannot be read for this: a wrapper script is opaque, and
  each wrong guess fails in its own way — an in-place command treated as second-instance leaves the
  session on the schema-ahead database, and the reverse resets an instance somebody is using.
  Required whenever `recreate` carries `<name>`; `branch-hotfix` stops and asks when it is missing
  rather than picking one.
- **`localEnvironment.instanceName`** — a command whose output is the name of the instance the
  current checkout belongs to. An in-place `recreate` that carries `<name>` cannot be resolved
  without it: nothing else in the block identifies the current instance, and guessing from a
  directory name resets a different one, which on a shared machine destroys somebody else's data
  silently. `branch-hotfix` stops and asks when it is needed and absent.

## [2.2.0] — 2026-08-27

### Added

- **`localEnvironment.recreate`** — the tooling's "a fresh instance built from `<base>`". It exists
  because `migrate` and `seed` almost always only go FORWARD: migrations do not un-apply and a seed
  rewrites rows, not schema. So an instance living on development-branch schema cannot be brought
  back to a production-branch base by running them, and nothing in the previous contract said so.

### Fixed

- **`branch-hotfix` no longer leaves an isolated instance ahead of the code it is running.** A
  hotfix branches from the production branch, which is older than whatever the instance has been
  living on — a BACKWARD transition, where running `migrate` then `seed` leaves the schema ahead
  and the fix can validate against a schema production does not have, or fail for reasons that have
  nothing to do with it. The skill now uses `recreate` when it is set, prefers standing up a NEW
  instance over destroying the one the session is working in, falls back to migrate+seed only when
  `recreate` is absent or null and the schema is known not to have diverged, and **says which path
  it took** — every path reads identically as "the environment was reset" and only some are sound.
  When there is no safe command and the schema has diverged, it STOPS and asks rather than
  restarting the server and carrying on. An absent key is read as the shipped `null`, which is
  what every configuration written before this release has.
- **`doctor` warns when the gap exists**: a null `recreate` alongside a non-null `migrate` under
  `instanceBoundTo: directory` means the hotfix path has no way back. `setup` A9 asks for the
  command rather than inferring it — nothing in a file distinguishes a rebuild from a reseed.

## [2.1.0] — 2026-08-27

### Fixed

- **The tree-identical skip is now judged on whether it can fire, not on whether the step is
  there.** `doctor` and `setup` detected pattern C by looking for a step comparing `HEAD^{tree}` —
  but that comparison reads `HEAD^2`, which never resolves over a default depth-1 checkout, so a
  repository could carry the step, be told it had the mechanic, and re-test every promotion at
  full cost with nothing explaining the minutes. The pattern has two comparison paths and they do
  not need the same things: the fast-forward fallback works at any checkout depth, while the
  merge-promotion path reads `HEAD^2` and needs that parent present. Without it the skip is not
  dead but **conditional** — it keeps working while the base tip has not moved and silently stops
  as soon as it has, which on a busy base is most promotions. Both skills now report that state as
  **present but inert**, judging the effect (any checkout depth of 0 or 2+, or a deepening fetch)
  rather than a literal flag, and `setup ci` offers the diff on its own. The validation checklist
  gains the symptom.

## [2.0.0] — 2026-08-26

**Why a major version.** `ci.expectedRunsPerPullRequest` changes meaning: it now counts executed
runs **per workflow** on a pull request, not as one aggregate across every workflow. Under the
repository's own rule, changing what an existing `.claude/ds-config.json` key means is a MAJOR bump,
however small the edit. Migration is one number: if your config keeps the default `1`, nothing to
do — a full-stack pull request that runs several workflows once each is now reported correctly
instead of as an excess. If you had raised it to tolerate the old aggregate count, set it back to
the number of executed runs you actually expect from each workflow (almost always `1`).

### Fixed

- **Review step 7.3 has a remedy for the GitHub mergeability stall that actually works.** When a
  ready flip starts no run and the pull request reads `mergeable_state: unknown` with no merge
  commit, close+reopen does not clear it (observed twice, including on this repository's own
  pull request #7): GitHub creates no runs at all — not even skipped ones — for existing heads,
  repo-wide. What clears it is a NEW head. The skill now escalates in order — close+reopen, then
  ONE empty commit (`git commit --allow-empty`) when the stall persists ~60 s later — bounded to
  one per settle, then stops and surfaces a GitHub-side incident instead of looping. An empty
  commit does not change the patch, so no re-review fires — but only a commit whose tree equals
  its parent's, which `--allow-empty` alone does not guarantee, so the rule requires a clean
  index, verifies the tree afterwards, and pushes to the pull request's own head ref rather than
  whatever is checked out. Invariant F7 and needles pin it;
  `build-item` and step 7.5 point at the escalation instead of restating close+reopen
  (invariants total 101 → 104: F7 plus the new section S).
- **`doctor` no longer reports a finding on a correctly configured draft-convention check** —
  1 finding on such a repository before, 0 after. The
  "convention-only workflow" exemption in `doctor` §5, `setup` A5 and validation check 6
  recognised only the `opened`-only shape; the better shape subscribes to `opened`,
  `converted_to_draft` and `ready_for_review` so a failure at a non-draft open is superseded by a
  pass on the same SHA when the person converts to draft. The definition now lives once, under
  pattern D of the CI cost patterns (opened plus optionally those two events, never
  `synchronize`; one run-only job, no checkout, fails on a non-draft open, passes otherwise), and
  the workflow is removed from the population before the four-events, concurrency and draft-gate checks. The
  `opened`-only shape stays exempt as a subset.
- **Pattern C's tree-identical skip could silently never fire.** The checkout must use
  `fetch-depth: 2` AND the step must `--deepen=1` the production ref: a depth-1 checkout leaves
  `HEAD` a shallow boundary that a later `--depth=2` fetch may not deepen, so `HEAD^2` never
  resolves and the promotion is re-tested every time. The snippet and prose say so.

### Changed

- **`ci.expectedRunsPerPullRequest` is read per workflow, not as an aggregate** (the change behind
  the major version — see above). A full-stack
  pull request legitimately executes several workflows once each; 1.2.0 reported that as
  "5 executed runs; expected 1". `review` step 8 now reports one line per workflow that executed
  and names a SECOND run of the SAME workflow as the excess, with a fourth cause — the empty
  re-trigger commit above, an excess only when that workflow had already executed. `ci-audit`
  classifies per (pull request, workflow) and its headline ratio is executed runs over the
  distinct workflows that executed per pull request; `doctor`'s run-once line uses the same
  ratio. The key's name, type and default are unchanged; only its meaning is.
- Pattern D (the draft-convention check) is now the three-event shape shown in
  `ci-cost-patterns.md`; repositories on
  the older `opened`-only shape can re-copy it to get the pass-on-conversion behaviour.

## [1.2.0] — 2026-08-26

### Added

- **`localEnvironment` config block** — `create`, `seed`, `migrate`, `teardown` (a command or
  `null` each) and `instanceBoundTo` (`directory` / `branch` / `none`): how a repository stands up
  an isolated local instance, if it can. `setup` gathers candidates and asks (detector A9);
  `doctor` reports the block and probes its commands; `branch-hotfix` reads `migrate` then `seed`
  instead of asking every time. `build-item`'s serial-execution rule is restated against what
  actually constrains it — shared test infrastructure and production writes — rather than against
  the assumption that every repository has exactly one working tree and one database, an
  assumption a per-checkout instance quietly breaks.

- **The plugin tells you when it is behind.** A `SessionStart` hook (`hooks/version-check.sh`)
  compares the version *this session is running* — read from the loaded copy, not from disk —
  against the newest release tag, and prints the two exact update commands (with the installed id
  and scope it read, never assumed) when a newer one exists. Silent when current or offline: it
  speaks only when there is something to do. Never blocks a session, never exits non-zero; the
  network call is capped at five seconds and cached for six hours. `doctor` reports when it last
  ran and what it found. New config block `plugin` — `updateCheck` (default `true`), `autoUpdate`
  (default `false`: apply at session start and ask for a restart — the only safe moment, since a
  mid-loop update would change skill behaviour between build steps), `pin` (hold a version
  deliberately; reported once, never nagged). `DEVSTRIDE_PLUGIN_UPDATE_CHECK=0` disables it.
- `doctor`'s version-currency recipe moved to `skills/doctor/references/version-currency.md`, the
  one place the hook and the skill both cite.

### Changed

- **Verification names its path.** A verdict that rests on having looked — a browser, a running
  service, a manual run — now reports "verified X via path Y" and lists the routes to the same
  state that were not tried; a bare "verified" is under-specified. `ultracode-build` phase 3
  states the rule in full (and its tests/false-green lens now flags a fix verified on one path
  to a state other paths reach); `review` step 4 applies it at triage. Written after a UI fix
  passed every automated gate, was confirmed by opening the link, and shipped with a hole on two
  routes nobody had named.

### Fixed

- `RELEASING.md` described this repository as a port target whose skill text is overwritten from
  an upstream copy. That predates the dogfood cutover; this repository is the source of truth and
  is edited directly.

## [1.1.0] — 2026-08-26

### Added

- **`ci-audit` skill.** Measures what CI actually costs, from `gh` alone: executed workflow runs
  per pull request (the design is one), post-merge push minutes by branch, release pull requests
  re-run by a moving base, and the named offenders with their likely cause. Runs, not minutes,
  are what the Actions usage page counts — and a draft-gated run whose jobs all skip is the gate
  working, not a cost — so the skill counts executed jobs and their minutes.
- **`setup ci`** — an opt-in write mode (like `setup docs`) and the only path by which setup
  touches a workflow: it detects which of four CI-cost mechanics each pull-request workflow
  carries, shows the exact diff for each missing one, and applies only the accepted diffs. The
  mechanics and the measurements behind them are in
  `skills/setup/references/ci-cost-patterns.md`: the draft gate; per-pull-request `concurrency`
  with cancel-in-progress; a tree-identical skip on production-branch pushes (a promotion merge
  has the same tree the base branch just tested); a check that fails a non-draft pull request
  opened by a person, with the convention in the message.
- Config keys `ci.freezeBaseWhileReleasePrReady` (default `true`) and
  `ci.expectedRunsPerPullRequest` (default `1`).

### Changed

- **`release`** settles the release source before cutting (merge or park every ready pull request
  into it), refuses to proceed past the flip while the base moves, and re-checks at the owner
  gate that nothing merged beneath the release pull request. **`build-item`** will not merge into
  the base branch while a ready release pull request exists — it waits for that release to merge.
  Every merge beneath a ready release pull request re-runs its merge preview and stales the
  reviewed diff; on one repository that was 18% of test minutes.
- **`review`** step 8 reports executed CI runs on the pull request it settled against
  `ci.expectedRunsPerPullRequest`, naming the cause of each extra run; a repeat is a lesson.
- **`doctor`** warns (never fails) when a pull-request workflow lacks `concurrency` or a
  production-branch push lacks the tree-identical skip, and reports the last seven days'
  executed-runs-per-pull-request ratio.

## [1.0.0] — 2026-08-26

**Why a major version.** `release.docsRepo` changes meaning — the plugin no longer acts on it —
and `releaseNotesWhen` is retired. Per [RELEASING.md](RELEASING.md), changing what an existing
`.claude/ds-config.json` key means is a MAJOR bump, however small the edit. Migration is one
command: `/devstride:setup docs`.

### Changed

- **`release` no longer writes release notes on its own judgement, and no longer edits
  documentation itself.** The documentation phase now invokes a LOCAL skill in the consuming
  repository (`docs.updateSkill`) with a structured delta payload — what shipped, per item, in plain
  English — and that skill owns where docs live and how they are published. Core documentation is
  still updated by default when a skill is registered (`no docs` suppresses it) — but now only
  after the production merge is confirmed and the deploy verified, so public documentation never
  describes functionality still waiting on the owner's approval. **Release notes are
  opt-in**: `--release-notes true|draft`, default `false`, written in a new post-merge step only
  after the production merge is confirmed and the deploy verified live (`release.deployVerification`
  when configured, otherwise owner confirmation). The `releaseNotesWhen` policy is gone on purpose:
  no skill in the plugin decides that a delta "warrants" a note. `docs only` and a new
  `release-notes only` run either phase alone against an already-shipped release.
- **`setup`** asks three documentation questions — where docs live, how they are updated, how
  release notes are pushed — plus an optional deploy-verification command, and **scaffolds the two
  local skills** from shipped templates (never overwriting one that exists). Its validation phase
  runs each registered skill's read-only `check` mode. A legacy `release.docsRepo` block is offered
  as a one-step migration: scaffold from its values, write `docs.*`, remove the block.
- **`doctor`** gains a `docs` section: each hook's skill exists and is not gitignored, its `check`
  mode passes, a legacy `docsRepo` block is reported, and an unregistered documentation system is
  N/A rather than a failure.

### Added

- Config keys `docs.updateSkill`, `docs.releaseNotesSkill`, `docs.updateOnEpicRelease` and
  `release.deployVerification`. The contract — keys, payload shape, the `update` / `publish` /
  `draft` / `check` modes a local skill must accept — is
  `skills/release/references/docs-hooks.md`; the scaffold templates are
  `skills/setup/references/docs-skill-templates/`.
- `build-item` step 8 can update documentation when a release unit's release pull request merges,
  behind `docs.updateOnEpicRelease` (default `false`). Never release notes.

### Deprecated

- `release.docsRepo`. `release` no longer acts on it: it reports the shape as deprecated, names
  `/devstride:setup docs` as the migration, and runs without docs. `setup` migrates it; `doctor`
  flags it.

## [0.10.0] — 2026-08-25

### Added

- **Delivery profiles.** One user-facing choice — `prototype`, `standard`, or `enterprise` — now
  sets how much rigor the loop spends per unit of work: how finely `plan` slices stories and how
  deep each spec goes, how many readers `ultracode-build` fans out and how wide its adversarial
  review may go, which verified findings are fixed in-story, how many local review rounds `review`
  runs, which local gate a story must hold before it merges, and how long the loop waits for a
  cloud reviewer. The canonical contract is `skills/plan/references/delivery-profiles.md`; every
  skill cites it. Resolution order: an explicit profile word in the invoking skill's arguments →
  a `Delivery profile:` marker line in the plan root's description → `profile` in
  `.claude/ds-config.json` → `standard`. Four config keys that already exist on their own
  (`epicIntegrationBranches.autoRelease`, `fastStoryMerges.enabled`, `review.pollTimeoutMinutes`,
  the three `review.*` CI-ordering booleans) win over a profile default when present. Floors no
  profile removes: one Claude adversarial pass at NARROW or wider on every story; the security
  lens on any diff touching the auth boundary; at least one engine behind a fast merge; a green
  local gate before merge; the full configured roster and CI on the release PR.
- **`profile` and `profileOverrides` config keys.** `setup` asks which profile and writes it, plus
  the profile-consistent values of the derived keys — saying out loud when `prototype` sets
  `autoRelease: true`. `doctor` reports the effective profile, its source, and any key that
  contradicts it.
- **`/devstride:rebalance <root> <profile>`** — the eighteenth skill. Re-slices a live plan's
  NOT-STARTED leaves to a new profile: merges fine stories into vertical slices (or splits coarse
  ones), embeds the absorbed specs in the successor so no detail is lost, archives the absorbed
  originals with a pointer (never deletes), rewires dependency edges, numbers successors with the
  splice convention, rewrites the root marker, and re-dates the not-done items. Shows a
  before/after table and requires sign-off before writing; refuses to run while a build loop is
  active on the same plan.
- **A bounded review loop.** `maxLocalReviewRounds` caps total runs of the local CLI reviewer per
  story (0 / 1 / 2 by profile); after the cap, the last round's findings are fixed without a
  re-review and anything further that is not P1 or security is deferred with a rationale. A
  `fixFloor` (`p1-security` / `likely-important` / `all-confirmed`) decides which verified
  findings are fixed in-story. Verification defaults to REFUTED unless reproducible.
- **Fail-fast cloud-reviewer registration.** A `requestReviews` call must be proven registered
  (the per-reviewer `review_requested` timeline event) within two minutes or that reviewer is
  dropped for the run and reported — never waited out. `review.pollTimeoutMinutes` now bounds
  only the wait for a REGISTERED reviewer's review.

### Changed

- **The default rigor is now `standard`, not what is now called `enterprise`.** Every skill
  previously ran at a single, maximum rigor: up to six readers per story, HIGH-RISK review breadth
  whenever in doubt, every confirmed finding fixed, unbounded re-review rounds, a 20-minute
  reviewer poll. Measured on a real greenfield project that shape cost hours and dozens of review
  agents per story. A repository that wants the previous behaviour sets `"profile": "enterprise"`
  in `.claude/ds-config.json`; a repository with no `profile` key now runs `standard`.
- `review.pollTimeoutMinutes` takes the profile's default (5 / 10 / 20) when absent from config.
- A public consuming repository can keep tracker numbers out of commits and branch names with
  `itemTagFormat: ""` and an integration-branch pattern without `<epic-number>`; the keys already
  tolerated this and the documentation now says so.

## [0.9.0] — 2026-08-18

### Added

- **Repository-aware branch-role suggestions in setup and doctor.** Setup now recognizes exact
  common production branch names (`main`, `master`, `production`, `prod`) and pre-production
  development names (`develop`, `development`, `staging`, `stage`, `canary`, `test`, `testing`,
  `qa`) among branches that actually exist on `origin`. One unambiguous pair is proposed for all
  four delivery roles; multiple matches remain a user decision. Doctor now checks the effective
  configured-or-fallback roles against the remote and prints the concrete mapping setup would use
  when a static `develop` or `master` fallback does not exist. Neither skill guesses from a
  substring, and doctor remains read-only.

### Changed

- **User-facing hierarchy language says “parent item,” not “container.”** Planning and setup retain
  container/leaf as an internal classification, but their prompts and reports now use parent item,
  grouping item, or the organization's actual work type so developers do not mistake a DevStride
  hierarchy node for a Docker container.

## [0.8.1] — 2026-08-18

### Added

- **A check that proves a skill edit dropped no rule** —
  `skills/review/references/delivery-loop-invariants.md`, referenced from `CONTRIBUTING.md`. It
  catalogues 83 hard-won facts these skills encode and carries a runnable grep for whether any has
  gone missing. Run it whenever you edit skill text: compressing or re-wording is exactly when a
  rule disappears along with the paragraph carrying it, and it disappears quietly — the prose still
  reads well, so nothing looks wrong.

  It is candid about its limits, including two it demonstrated on itself while being written: it
  originally read its own catalogue, which made it pass unconditionally, and several needles missed
  on rules that were plainly present under rewritten wording. A miss means *go and look*, never
  *a rule was lost*.

## [0.8.0] — 2026-08-18

### Fixed

- **The draft-gate check failed repositories whose CI hold works.** It counted a job as gated only
  when *every* job in its `needs` closure was gated. GitHub's default job condition requires all
  dependencies to succeed, so one skipped dependency skips the dependent — meaning **any** gated
  dependency is enough. The wrong test rejected exactly the layout it was written for: a cheap gate
  job carrying the draft condition, an ungated utility job beside it, and the expensive job
  depending on both. It also called a job gated when `if: always()` opts it out of that default and
  it genuinely does run on drafts.
- **The trigger-event check had the matching gap.** It required `ready_for_review`, correctly, but
  declaring `types` explicitly *replaces* GitHub's defaults rather than adding to them — so a list
  naming only that event fixes the ready-flip and breaks everything after it. All four events are
  required now, including `opened`, which looks droppable under the draft hold and is not: a
  standalone review on a non-draft pull request skips the flip and settles against CI that, without
  it, was never created.

### Added

- **A `ds` marketplace entry**, pointing at the same plugin, so the install line can be typed as
  `ds@devstride`. Same skills, same version, one manifest — the entry is a name, not a fork.
  **It shortens the install spelling only:** measured on a real alias install, the skill namespace
  comes from the plugin manifest's name, so commands remain `/devstride:<skill>` either way. Install
  one entry or the other, never both — they install as separate plugins from one source, so both
  means two copies on disk and every skill twice.
  Update commands take the id you installed under (`claude plugin list` shows it); the diagnostic no
  longer assumes either name.

## [0.7.0] — 2026-08-18

### Added

- **`/devstride:setup`** — a guided setup command, so a new repository does not start with a blank
  `.claude/ds-config.json` and a reference page. It inspects the repository and works out what the
  config should say — package manager, verify commands, CI provider and its draft gating, branch
  roles, review engines, conventions doc — reporting every value with the evidence behind it and a
  status of `detected`, `ambiguous` or `unknown`, then asks only about what it could not settle.

  **It ends by running what it wrote.** Verify commands are invoked for real, branch refs resolved,
  declared review engines probed, work-type roles re-checked against the organization. Every check
  runs even after one fails, and the repository is called loop-ready only with zero failures —
  skipped and unverifiable are reported as themselves, never folded into a pass. Each failure maps to
  a shipped failure-mode table with the exact fix.

  Built in three phases — inspection, then the interview and write, then this validation pass — with
  **no version bump until the last of them landed**, because `version` is the install cache key and a
  bump partway through would have put a command that stops halfway into everyone's install. That
  constraint is now satisfied: the bump ships with this release.

## [0.6.0] — 2026-08-17

### Added

- **`/devstride:doctor`** — a read-only setup check. Every prerequisite of this loop currently fails
  silently: a missing or unauthenticated `gh`, a DevStride connection whose signed-out symptom is
  *absent tools* rather than an error, a config typo that reads as an unset key, workflow jobs never
  gated on draft (so the review-before-CI design simply never engages), and a test command left
  unset while fast merges make the local suites the only gate. `doctor` reports each with what
  breaks and the command that fixes it, walks every section rather than stopping at the first
  failure, and never changes anything — which is what makes it safe as the first thing you run.

## [0.5.0] — 2026-08-17

### Added

Four config keys existed but nothing read them, so the behaviour they describe was hardcoded to one
repository's conventions. They are now honoured:

- **`itemTagFormat`** — the shape of the work-item tag in commit messages. It was fixed at
  `[I#####]`; a repo whose tracker uses `PROJ-123` can now say so.
- **`review.localReviewerName`** — the local review engine's display name. The skills called it
  "Codex" in every roster announcement regardless of what was actually configured.
- **`epicIntegrationBranches.slugRule`** — how to derive a branch slug from a title. Without it each
  run invented its own slugging, so the same release unit could be named two ways.
- **`epicIntegrationBranches.releaseTarget`** — where a completed release unit lands. It was
  hardcoded to the base branch; a repo that stages releases elsewhere can now point it there.

### Changed

- `push` named `verify.typecheckCombined` in its config header while its step read
  `verify.typecheck`. Both keys exist so nothing broke, but a skill should not name a key it does
  not read. It now reads the array form, with the combined form as an explicit fallback.
- `push` shipped one repository's toolchain as its defaults — a specific package-manager invocation
  and a specific generated file path. Both are gone; the defaults are now the config keys
  themselves, and no monorepo literal remains anywhere in `skills/`.

## [0.4.3] — 2026-08-17

### Changed

- `CONTRIBUTING.md` records four disciplines for editing skills without silently losing rules —
  cut the why before the what; a rationale moved away from its mechanism becomes false; walk the
  config keys both ways; presence is not correctness. Each names a failure this text has actually
  suffered, and each fails without erroring.

## [0.4.2] — 2026-08-17

### Fixed

- **`ultracode-build` cited a config key that does not exist.** It asked for
  `verify.singleTestCommand` when the key is `verify.testSingle`, so the build phase would look up
  a missing key and guess how to run the touched test suite — silently, since an absent key does
  not error. Found by auditing every one of the 50 config keys the skills cite against a real
  config; it was the only mismatch.

## [0.4.1] — 2026-08-17

### Changed

- **This repo is now canonical for the skills.** DevStride's own monorepo has cut over to
  installing the plugin like any other customer, so skill text is developed and released here
  rather than ported in. `CONTRIBUTING.md` updated accordingly — skill pull requests are welcome.

## [0.4.0] — 2026-08-17

### Fixed

Six logic defects in the skills, all pre-existing rather than introduced by packaging, plus the
holes found while fixing them.

- **Pre-ship checks ran after the pull request had already been marked ready and CI had settled**,
  so a failing one forced a fix onto reviewed, tested code and CI re-ran on a patch no engine had
  seen. `review` now supports a caller-declared pre-ship hold (7.1b) with a named `PRE-SHIP RESUME`
  re-entry mode; `pr` and `release` declare it and discharge it at a new step 2c.
- **`push` staged only tracked files**, so a change introducing a new file committed and pushed
  without it while reporting success.
- **`insert-story` / `insert-defect` created an edge-less orphan** when a plan had no selectable
  next item — which `build-item` then classified as unplanned work and shipped straight to the base
  branch. Now distinguishes a finished plan (attach after the last completed item, numbered as a
  dotted splice) from a blocked one (stop and surface it).
- **`rationalize-gantt` could not terminate on a dependency cycle**, the very thing `plan` relies
  on it to catch. It now isolates strongly connected components first and stops before writing any
  date, naming the real cycle members rather than the innocent nodes feeding them.
- **`build-item` demanded a pull-request reference for fast-merge stories that have none**,
  inviting a fabricated one; it now cites the merge commit and integration branch, and the release
  step actually links the release pull request it promises.
- **`build-item` left a stale remote branch** after every fast merge, and now deletes it — only
  once the integration push has succeeded.

### Changed

- `CONTRIBUTING.md`: port a change as a patch, never a file copy. A wholesale copy silently reverts
  the generalizations that make the text repo-agnostic.

## [0.3.4] — 2026-08-17

### Fixed

- **The pinning and unpinning recipes left you with no plugin.** `claude plugin marketplace remove`
  uninstalls every plugin that came from that marketplace, and re-adding the marketplace does not
  bring it back — both recipes now include the required `claude plugin install` step.
- **"Updates are never automatic" was too absolute.** Auto-update is a per-marketplace setting, off
  by default but available in `/plugin` → the marketplace → Enable auto-update. Documented alongside
  the manual path.
- Corrected which safeguard catches a forgotten version bump: it is `claude plugin tag` refusing to
  re-create an existing tag, not its manifest-agreement check — the marketplace entry carries no
  version to disagree with.

### Changed

- The release checklist now validates the skills and both manifests before tagging, pushes `main`
  before the tag (so a public tag can never point at a commit that is not on the branch), re-points
  the changelog's `[unreleased]` link, verifies the release actually installs, and ends with an
  announce step.
- Stated what to do when `Unreleased` is empty.

## [0.3.3] — 2026-08-17

### Fixed

- **Pinning is much simpler than previously documented.** Append `@<tag>` to the marketplace source
  (`devstride/claude-plugin@devstride--v0.3.2`) — the earlier instructions had users cloning a tag
  and adding the directory, which worked but was unnecessary.
- Noted that `claude plugin update` acts on the **user** scope by default, so a project-, local- or
  managed-scope install needs a matching `--scope` or the command reports the plugin isn't installed
  and changes nothing.

### Changed

- The release checklist now covers updating the README's version line and validating both manifests
  separately, so neither can be missed on a future release.
- Clarified the compatibility promise: **new** config keys are a MINOR change; removing, renaming or
  redefining an existing one is MAJOR. The previous wording implied any config-key change was MAJOR,
  contradicting the table beside it.

## [0.3.2] — 2026-08-17

### Fixed

- **The documented update path did not work.** Updates are not automatic: a fresh session leaves an
  installed plugin at its existing version, and refreshing the marketplace reports success without
  touching the install. Upgrading needs `claude plugin marketplace update devstride` **and**
  `claude plugin update devstride@devstride` (fully-qualified — the bare name reports "not found"),
  then a restart.
- The pinning example now cites the current release tag.

## [0.3.1] — 2026-08-17

### Added

- `CHANGELOG.md` and `RELEASING.md`: a documented release process — how to choose a version number,
  the checklist for cutting a release, how to tag, and how updates reach installed users.
- README section on versioning, updates and pinning.

## [0.3.0] — 2026-08-17

### Added

- **The DevStride MCP server is bundled.** Installing the plugin brings the DevStride connection
  with it — no separate MCP setup. The bundled server uses OAuth: you sign in once through the
  browser and no credential is stored or committed.
- README section covering sign-in, switching organization, connecting without a browser (CI and
  other headless environments), and trimming the advertised tool catalog.

### Changed

- **Sign-in is a required step, not a lazy prompt.** Until you connect the server it contributes no
  tools at all, and nothing prompts you — run `/mcp` after installing.
- Signing in grants read **and write** access to the organization you pick, at the level you have in
  the app. There is no sandbox mode.

## [0.2.0] — 2026-08-17

### Added

- **The fifteen delivery-loop skills**, invocable as `/devstride:<name>`. Planning: `plan`,
  `comprehend-plan`, `insert-story`, `insert-defect`, `rationalize-gantt`. Delivery: `build-item`,
  `ultracode-build`, `review`, `pr`, `push`, `branch-feature`, `branch-hotfix`, `create-story`,
  `create-defect`, `release`.
- `CONTRIBUTING.md` recording the transition-period sync direction: skill text is developed upstream
  and ported here, so skill-prose pull requests are declined for now while issues and
  packaging/manifest pull requests are welcome.

## [0.1.0] — 2026-08-17

### Added

- Initial scaffold: plugin manifest, marketplace entry, MIT license, and repository conventions.
  Installed an empty plugin — no skills yet.

[unreleased]: https://github.com/devstride/claude-plugin/compare/devstride--v7.18.1...HEAD
[7.18.1]: https://github.com/devstride/claude-plugin/compare/devstride--v7.18.0...devstride--v7.18.1
[7.18.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.17.0...devstride--v7.18.0
[7.17.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.16.0...devstride--v7.17.0
[7.16.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.15.3...devstride--v7.16.0
[7.15.3]: https://github.com/devstride/claude-plugin/compare/devstride--v7.15.2...devstride--v7.15.3
[7.15.2]: https://github.com/devstride/claude-plugin/compare/devstride--v7.15.1...devstride--v7.15.2
[7.15.1]: https://github.com/devstride/claude-plugin/compare/devstride--v7.15.0...devstride--v7.15.1
[7.15.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.14.1...devstride--v7.15.0
[7.14.1]: https://github.com/devstride/claude-plugin/compare/devstride--v7.14.0...devstride--v7.14.1
[7.14.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.13.0...devstride--v7.14.0
[7.13.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.12.0...devstride--v7.13.0
[7.12.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.11.0...devstride--v7.12.0
[7.11.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.10.0...devstride--v7.11.0
[7.10.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.9.0...devstride--v7.10.0
[7.9.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.8.0...devstride--v7.9.0
[7.8.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.7.0...devstride--v7.8.0
[7.7.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.6.0...devstride--v7.7.0
[7.6.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.5.0...devstride--v7.6.0
[7.5.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.4.0...devstride--v7.5.0
[7.4.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.3.0...devstride--v7.4.0
[7.3.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.2.0...devstride--v7.3.0
[7.2.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.1.0...devstride--v7.2.0
[7.1.0]: https://github.com/devstride/claude-plugin/compare/devstride--v7.0.0...devstride--v7.1.0
[7.0.0]: https://github.com/devstride/claude-plugin/compare/devstride--v6.13.0...devstride--v7.0.0
[6.13.0]: https://github.com/devstride/claude-plugin/compare/devstride--v6.12.0...devstride--v6.13.0
[6.12.0]: https://github.com/devstride/claude-plugin/compare/devstride--v6.11.0...devstride--v6.12.0
[6.11.0]: https://github.com/devstride/claude-plugin/compare/devstride--v6.10.0...devstride--v6.11.0
[6.10.0]: https://github.com/devstride/claude-plugin/compare/devstride--v6.9.1...devstride--v6.10.0
[6.9.1]: https://github.com/devstride/claude-plugin/compare/devstride--v6.9.0...devstride--v6.9.1
[6.9.0]: https://github.com/devstride/claude-plugin/compare/devstride--v6.8.1...devstride--v6.9.0
[6.8.1]: https://github.com/devstride/claude-plugin/compare/devstride--v6.8.0...devstride--v6.8.1
[6.8.0]: https://github.com/devstride/claude-plugin/compare/devstride--v6.7.0...devstride--v6.8.0
[6.7.0]: https://github.com/devstride/claude-plugin/compare/devstride--v6.6.0...devstride--v6.7.0
[6.6.0]: https://github.com/devstride/claude-plugin/compare/devstride--v6.5.0...devstride--v6.6.0
[6.5.0]: https://github.com/devstride/claude-plugin/compare/devstride--v6.4.0...devstride--v6.5.0
[6.4.0]: https://github.com/devstride/claude-plugin/compare/devstride--v6.3.0...devstride--v6.4.0
[6.3.0]: https://github.com/devstride/claude-plugin/compare/devstride--v6.2.0...devstride--v6.3.0
[6.2.0]: https://github.com/devstride/claude-plugin/compare/devstride--v6.1.0...devstride--v6.2.0
[6.1.0]: https://github.com/devstride/claude-plugin/compare/devstride--v6.0.0...devstride--v6.1.0
[6.0.0]: https://github.com/devstride/claude-plugin/compare/devstride--v5.8.0...devstride--v6.0.0
[5.8.0]: https://github.com/devstride/claude-plugin/compare/devstride--v5.7.0...devstride--v5.8.0
[5.7.0]: https://github.com/devstride/claude-plugin/compare/devstride--v5.6.1...devstride--v5.7.0
[5.6.1]: https://github.com/devstride/claude-plugin/compare/devstride--v5.6.0...devstride--v5.6.1
[5.6.0]: https://github.com/devstride/claude-plugin/compare/devstride--v5.5.0...devstride--v5.6.0
[5.5.0]: https://github.com/devstride/claude-plugin/compare/devstride--v5.4.0...devstride--v5.5.0
[5.4.0]: https://github.com/devstride/claude-plugin/compare/devstride--v5.3.0...devstride--v5.4.0
[5.3.0]: https://github.com/devstride/claude-plugin/compare/devstride--v5.2.0...devstride--v5.3.0
[5.2.0]: https://github.com/devstride/claude-plugin/compare/devstride--v5.1.0...devstride--v5.2.0
[5.1.0]: https://github.com/devstride/claude-plugin/compare/devstride--v5.0.1...devstride--v5.1.0
[5.0.1]: https://github.com/devstride/claude-plugin/compare/devstride--v5.0.0...devstride--v5.0.1
[5.0.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.16.0...devstride--v5.0.0
[4.16.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.15.1...devstride--v4.16.0
[4.15.1]: https://github.com/devstride/claude-plugin/compare/devstride--v4.15.0...devstride--v4.15.1
[4.15.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.14.0...devstride--v4.15.0
[4.14.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.13.0...devstride--v4.14.0
[4.13.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.12.0...devstride--v4.13.0
[4.12.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.11.0...devstride--v4.12.0
[4.11.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.10.0...devstride--v4.11.0
[4.10.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.9.0...devstride--v4.10.0
[4.9.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.8.1...devstride--v4.9.0
[4.8.1]: https://github.com/devstride/claude-plugin/compare/devstride--v4.8.0...devstride--v4.8.1
[4.8.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.7.0...devstride--v4.8.0
[4.7.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.6.1...devstride--v4.7.0
[4.6.1]: https://github.com/devstride/claude-plugin/compare/devstride--v4.6.0...devstride--v4.6.1
[4.6.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.5.0...devstride--v4.6.0
[4.5.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.4.0...devstride--v4.5.0
[4.4.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.3.0...devstride--v4.4.0
[4.3.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.2.0...devstride--v4.3.0
[4.2.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.1.0...devstride--v4.2.0
[4.1.0]: https://github.com/devstride/claude-plugin/compare/devstride--v4.0.0...devstride--v4.1.0
[4.0.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.67.0...devstride--v4.0.0
[3.67.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.66.0...devstride--v3.67.0
[3.66.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.65.0...devstride--v3.66.0
[3.65.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.64.0...devstride--v3.65.0
[3.64.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.63.0...devstride--v3.64.0
[3.63.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.62.0...devstride--v3.63.0
[3.62.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.61.1...devstride--v3.62.0
[3.61.1]: https://github.com/devstride/claude-plugin/compare/devstride--v3.61.0...devstride--v3.61.1
[3.61.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.60.0...devstride--v3.61.0
[3.60.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.59.0...devstride--v3.60.0
[3.59.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.58.0...devstride--v3.59.0
[3.58.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.57.0...devstride--v3.58.0
[3.57.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.56.0...devstride--v3.57.0
[3.56.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.55.0...devstride--v3.56.0
[3.55.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.54.0...devstride--v3.55.0
[3.54.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.53.0...devstride--v3.54.0
[3.53.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.52.0...devstride--v3.53.0
[3.52.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.51.0...devstride--v3.52.0
[3.51.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.50.0...devstride--v3.51.0
[3.50.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.49.0...devstride--v3.50.0
[3.49.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.48.0...devstride--v3.49.0
[3.48.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.47.0...devstride--v3.48.0
[3.47.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.46.0...devstride--v3.47.0
[3.46.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.45.0...devstride--v3.46.0
[3.45.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.44.3...devstride--v3.45.0
[3.44.3]: https://github.com/devstride/claude-plugin/compare/devstride--v3.44.2...devstride--v3.44.3
[3.44.2]: https://github.com/devstride/claude-plugin/compare/devstride--v3.44.1...devstride--v3.44.2
[3.44.1]: https://github.com/devstride/claude-plugin/compare/devstride--v3.44.0...devstride--v3.44.1
[3.44.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.43.0...devstride--v3.44.0
[3.43.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.42.0...devstride--v3.43.0
[3.42.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.41.0...devstride--v3.42.0
[3.41.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.40.0...devstride--v3.41.0
[3.40.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.39.0...devstride--v3.40.0
[3.39.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.38.0...devstride--v3.39.0
[3.38.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.37.0...devstride--v3.38.0
[3.37.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.36.0...devstride--v3.37.0
[3.36.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.35.0...devstride--v3.36.0
[3.35.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.34.0...devstride--v3.35.0
[3.34.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.33.0...devstride--v3.34.0
[3.33.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.32.0...devstride--v3.33.0
[3.32.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.31.0...devstride--v3.32.0
[3.31.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.30.0...devstride--v3.31.0
[3.30.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.29.0...devstride--v3.30.0
[3.29.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.28.0...devstride--v3.29.0
[3.28.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.27.0...devstride--v3.28.0
[3.27.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.26.0...devstride--v3.27.0
[3.26.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.25.0...devstride--v3.26.0
[3.25.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.24.0...devstride--v3.25.0
[3.24.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.23.1...devstride--v3.24.0
[3.23.1]: https://github.com/devstride/claude-plugin/compare/devstride--v3.23.0...devstride--v3.23.1
[3.23.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.22.0...devstride--v3.23.0
[3.22.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.21.0...devstride--v3.22.0
[3.21.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.20.0...devstride--v3.21.0
[3.20.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.19.0...devstride--v3.20.0
[3.19.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.18.1...devstride--v3.19.0
[3.18.1]: https://github.com/devstride/claude-plugin/compare/devstride--v3.18.0...devstride--v3.18.1
[3.18.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.17.0...devstride--v3.18.0
[3.17.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.16.0...devstride--v3.17.0
[3.16.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.15.1...devstride--v3.16.0
[3.15.1]: https://github.com/devstride/claude-plugin/compare/devstride--v3.15.0...devstride--v3.15.1
[3.15.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.14.0...devstride--v3.15.0
[3.14.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.13.0...devstride--v3.14.0
[3.13.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.12.0...devstride--v3.13.0
[3.12.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.11.0...devstride--v3.12.0
[3.11.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.10.0...devstride--v3.11.0
[3.10.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.9.0...devstride--v3.10.0
[3.9.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.8.0...devstride--v3.9.0
[3.8.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.7.0...devstride--v3.8.0
[3.7.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.6.0...devstride--v3.7.0
[3.6.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.5.1...devstride--v3.6.0
[3.5.1]: https://github.com/devstride/claude-plugin/compare/devstride--v3.5.0...devstride--v3.5.1
[3.5.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.4.2...devstride--v3.5.0
[3.4.2]: https://github.com/devstride/claude-plugin/compare/devstride--v3.4.1...devstride--v3.4.2
[3.4.1]: https://github.com/devstride/claude-plugin/compare/devstride--v3.4.0...devstride--v3.4.1
[3.4.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.3.0...devstride--v3.4.0
[3.3.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.2.0...devstride--v3.3.0
[3.2.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.1.1...devstride--v3.2.0
[3.1.1]: https://github.com/devstride/claude-plugin/compare/devstride--v3.1.0...devstride--v3.1.1
[3.1.0]: https://github.com/devstride/claude-plugin/compare/devstride--v3.0.0...devstride--v3.1.0
[3.0.0]: https://github.com/devstride/claude-plugin/compare/devstride--v2.8.0...devstride--v3.0.0
[2.8.0]: https://github.com/devstride/claude-plugin/compare/devstride--v2.6.0...devstride--v2.8.0
[2.6.0]: https://github.com/devstride/claude-plugin/compare/devstride--v2.5.0...devstride--v2.6.0
[2.5.0]: https://github.com/devstride/claude-plugin/compare/devstride--v2.4.0...devstride--v2.5.0
[2.4.0]: https://github.com/devstride/claude-plugin/compare/devstride--v2.3.0...devstride--v2.4.0
[2.3.0]: https://github.com/devstride/claude-plugin/compare/devstride--v2.2.0...devstride--v2.3.0
[2.2.0]: https://github.com/devstride/claude-plugin/compare/devstride--v2.1.0...devstride--v2.2.0
[2.1.0]: https://github.com/devstride/claude-plugin/compare/devstride--v2.0.0...devstride--v2.1.0
[2.0.0]: https://github.com/devstride/claude-plugin/compare/devstride--v1.2.0...devstride--v2.0.0
[1.2.0]: https://github.com/devstride/claude-plugin/compare/devstride--v1.1.0...devstride--v1.2.0
[1.1.0]: https://github.com/devstride/claude-plugin/compare/devstride--v1.0.0...devstride--v1.1.0
[1.0.0]: https://github.com/devstride/claude-plugin/compare/devstride--v0.10.0...devstride--v1.0.0
[0.10.0]: https://github.com/devstride/claude-plugin/compare/devstride--v0.9.0...devstride--v0.10.0
[0.9.0]: https://github.com/devstride/claude-plugin/compare/devstride--v0.8.1...devstride--v0.9.0
[0.8.1]: https://github.com/devstride/claude-plugin/compare/devstride--v0.8.0...devstride--v0.8.1
[0.8.0]: https://github.com/devstride/claude-plugin/compare/devstride--v0.7.0...devstride--v0.8.0
[0.7.0]: https://github.com/devstride/claude-plugin/compare/devstride--v0.6.0...devstride--v0.7.0
[0.6.0]: https://github.com/devstride/claude-plugin/compare/devstride--v0.5.0...devstride--v0.6.0
[0.5.0]: https://github.com/devstride/claude-plugin/compare/devstride--v0.4.3...devstride--v0.5.0
[0.4.3]: https://github.com/devstride/claude-plugin/compare/devstride--v0.4.2...devstride--v0.4.3
[0.4.2]: https://github.com/devstride/claude-plugin/compare/devstride--v0.4.1...devstride--v0.4.2
[0.4.1]: https://github.com/devstride/claude-plugin/compare/devstride--v0.4.0...devstride--v0.4.1
[0.4.0]: https://github.com/devstride/claude-plugin/compare/devstride--v0.3.4...devstride--v0.4.0
[0.3.4]: https://github.com/devstride/claude-plugin/compare/devstride--v0.3.3...devstride--v0.3.4
[0.3.3]: https://github.com/devstride/claude-plugin/compare/devstride--v0.3.2...devstride--v0.3.3
[0.3.2]: https://github.com/devstride/claude-plugin/compare/devstride--v0.3.1...devstride--v0.3.2
[0.3.1]: https://github.com/devstride/claude-plugin/compare/devstride--v0.3.0...devstride--v0.3.1
[0.3.0]: https://github.com/devstride/claude-plugin/compare/devstride--v0.2.0...devstride--v0.3.0
[0.2.0]: https://github.com/devstride/claude-plugin/compare/devstride--v0.1.0...devstride--v0.2.0
[0.1.0]: https://github.com/devstride/claude-plugin/releases/tag/devstride--v0.1.0
