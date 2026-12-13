---
load: contract
---
# Shipped config defaults — the exact values `setup` writes

The values `setup` writes for keys that detection and the interview cannot produce. **Copy them
verbatim**, never paraphrased or "improved": the delivery skills read these keys as literal
strings, and a reworded value no longer matches.

**Not one blob to paste, though.** A few values marked below are *decisions*, computed per
repository from what the run found; they appear here for their shape and reasoning, and each says
so where it appears.

Where a key's value comes from detection, an interview answer or the work-type mapping, that source
wins and nothing here applies. This file covers the remainder.

## Delivery profile

```json
{ "profile": "extended" }
```

The one interview answer that moves several keys at once. What each profile means, every knob it
sets, the floors no profile removes, and the rule that a key present in the file beats the profile's
default all live in the contract,
`${CLAUDE_PLUGIN_ROOT}/skills/plan/references/delivery-profiles.md` — read it before asking the
question, and cite it rather than restating it. This file records only what setup writes: the word
itself, and the profile's values for the three knobs that also exist as their own config keys. All
three rows are copied from the contract's table; the fast-merge row's rule is spelled out in the
next section:

| Key | `prototype` | `standard` | `extended` |
|---|---|---|---|
| `epicIntegrationBranches.autoRelease` | `true` | `false` | `false` |
| `epicIntegrationBranches.fastStoryMerges.enabled` | `true` whenever `verify.typecheck` is set — the built-in risk screen is the local review floor | the existing rule, below | the existing rule, below |
| `review.pollTimeoutMinutes` | `5` | `10` | `10` |

Under every profile `fastStoryMerges.enabled` still turns on the repository's own commands and
roster — the profile decides which precondition applies, never whether one does.
`profile` is written on every run, `extended` included: an absent key reads as `extended` too, but a
re-run cannot tell a chosen default from a question never asked, and the doctor cannot report a
source for it.

**The shipped default moved from `standard` to `extended` after 3.48.0.** In a repository whose
file has no `profile` key, the next plan is cut at the larger grain (about a release-unit-day per
story) with the contract's shape targets in its summary, and one-off items and plans without a
`Delivery profile:` marker build and review at `extended`'s size knobs (up to four understand
readers, merge review that may widen to HIGH-RISK). Every safety knob, fix floor and floor is
unchanged, and so are the three keys above (`extended` writes `standard`'s values). When setup asks
the question it says what the answer moves (the three keys in the table above), and on a file with
no `profile` key it also says that the default moved and that answering `standard` keeps the finer
grain the repository ran before. An explicit `profile`, a plan root's marker and a skill argument
are untouched; a retired or unknown value still reads as `standard`.

`profileOverrides` is optional and **omitted by default** — setup never writes it. It is the
operator's hand-edit for pinning one knob under a profile, and its vocabulary is the contract's.

## Branch naming

```json
{
  "branchNaming": {
    "pattern": "<prefix>/<MM-DD-YY>/<slug>",
    "prefixSource": "git user.name first name, lowercased; ask if empty or ambiguous",
    "dateFormat": "MM-DD-YY"
  }
}
```

`prefixSource` is prose the branch skills read and act on, not a format string — which is why it
must be copied rather than summarized.

## Integration branches

```json
{
  "integrationBranch": null,
  "epicIntegrationBranches": {
    "enabled": true,
    "pattern": "<prefix>/<MM-DD-YY>/<epic-number>-<epic-title-slug>",
    "slugRule": "epic title kebab-cased, lowercased, [a-z0-9-] only, execution-order bracket prefix stripped, truncated to ~6 words",
    "releaseTarget": "baseBranch",
    "fastStoryMerges": {
      "enabled": "DECIDED PER REPOSITORY — see below; never copied from here",
      "requireLocalVerifyGreen": true,
      "epicReleaseIsFirstCloudPass": true
    },
    "autoRelease": false,
    "deleteBranchAfterRelease": true,
    "mergedStatusName": "Review"
  }
}
```

Two of these come from the profile rather than from this block. **`fastStoryMerges.enabled` above is
deliberately not a copyable value** — writing `true` from this file would enable fast merges on a
repository that cannot safely use them — and `autoRelease` is the profile's, shown here at its
`standard` value:

- **`autoRelease: false`** under `standard` and `extended` — a release unit merging to the base
  branch without a human saying so is something an owner should switch on after watching the loop
  run, not inherit on day one. **`prototype` writes `true`**, and setup says so out loud at the
  write, naming the base branch: where that branch is production, or is promoted to it without a
  gate, this is a release with nobody's hand on it, and the owner must hear that from setup rather
  than discover it from a deploy.
- **`fastStoryMerges.enabled`** — under `standard` and `extended`, write `true` when
  `verify.test` and `verify.typecheck` are set; the full suite is available for the release boundary,
  while story gates use the profile's narrower width. Under `prototype`, `verify.typecheck` is
  enough. Every fast story still gets the built-in risk screen and exact-tree verification
  receipt; a local CLI is an optional targeted support engine, not a routine merge precondition.
  Otherwise write `false` and say which verification command was missing —
  a `false` under `prototype` contradicts the profile, and the doctor will report it as such.
- **`autoRelease` has a THIRD legal value, `"ask"`.** `build-item` stops at zero remaining leaves
  and asks the OWNER, once per release unit, before cutting or merging that unit's release PR;
  nothing is cut until they answer. Where no owner can answer (an unattended or headless run) it
  behaves as `false`: the loop stops release-ready and says the ask went unanswered. **No profile
  produces `"ask"`**; it is written only when the operator chooses it, in the interview or by hand,
  and is honoured like any other present key.
- **`releaseTarget`** names where a completed release unit lands. The shipped `"baseBranch"` means
  the base branch itself; a repository that stages releases elsewhere names that branch here. Naming
  the release train's branch (`releaseTrain.branch`) makes a finished epic join the train through
  its reviewed release pull request, so every release carries epics and one-offs to the base branch
  together, CI once (`skills/release/references/review-once.md`).
- **Optional release economies** (`release.productionReview`, `onlyWhenTouched` on a `releaseOnly`
  check): absent by default; each lets a repository that reviews and tests
  fully on the way into `releaseSource` skip repeating that on the way to production. Contract:
  `skills/release/references/review-once.md`.
- **`preShipChecks[].runAt`**: `"train"`, valid only on a `when: "releaseOnly"` entry (anything else
  is a config error), and not together with `onlyWhenTouched` (also a config error). The check runs on
  the release-train snapshot before the train merges (outside release clearance under
  `release.clearance.scope: "cut-to-deploy"`), and is not repeated at the release's `pre-ship-release` step when it passed there on the same snapshot
  (the only automatic skip there; otherwise `pre-ship-release` runs it). Absent, a `releaseOnly` check runs at `pre-ship-release` as before.
- **`preShipChecks[].rerunAtMerge`**: `true` on a `when: "releaseOnly"` entry (anything else, or
  together with `runAt`, is a config error). Under `release.clearance.scope: "merge-and-deploy"`
  the entry, which passed before the tower claim, runs again (`pre-ship release run --only`) at
  every re-claim and just before the merge: for a check whose result can lapse while a release
  waits, such as a sign-in. Elsewhere it changes nothing.
- **A story is Done when its release unit reaches `releaseTarget`**, not when it merges onto the
  integration branch. Until then it is *landed*
  (`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/next-unblocked.md`): it satisfies blockers
  only inside its own release unit (anywhere once in a status that clears blockers), and `build-item` step 8 marks it Done once the release pull
  request merges — with `autoRelease` off, the next `/devstride:build-item <root>` run after the
  owner merges it does.
- **`mergedStatusName`** is the status a landed story moves to, matched by NAME in each work type's
  status collection (never an id, so one config serves every organization). Absent → `"Review"`;
  `null` → the story keeps its status. An organization with no status of that name keeps the
  story's status too, and the loop says so; the comment and the git history still record it.

### Plan integration branches

```json
{
  "planIntegrationBranches": {
    "pattern": "<prefix>/<MM-DD-YY>/plan-<plan-number>-<plan-title-slug>"
  }
}
```

Absent by default, and setup never writes it unasked. It names the branch a plan whose root carries
a `Release scope: plan` line releases its epics onto, then releases as one unit into
`releaseTarget` (`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/plan-scope.md`). Unset, a plan carrying that line stops with a config gap; without the line
nothing reads it. Its slug follows `epicIntegrationBranches.slugRule`.

## Deferred work

```json
{
  "defects": {
    "deferredContainerTitle": "Deferred",
    "deferredContainerLegacyTitles": ["Deferred defects"]
  }
}
```

- **`deferredContainerTitle`** is the title of the ONE container directly under the plan root that
  holds work a person deliberately postpones — a bug through `create-defect deferred <item#>`,
  anything else through `create-story deferred <item#>`, or what `plan` and `rebalance` park. A
  build, risk-check or review finding never goes there: it is fixed, noted on the planned item that
  fixes it, built next as a one-off, or dismissed. It is a parking lot beside the plan, not a stage
  of it. Finding, reopening and creating it, and every
  rule below: `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/deferred-container.md`.
- **`deferredContainerLegacyTitles`** lists earlier titles that still identify the container. The
  built-in `Deferred defects` is always matched, so a configured list only ADDS to it. Matching is
  exact after trimming, collapsing whitespace and ignoring case; a title that only contains the
  word is not a match.
- Items in that container are **never spliced into the execution chain** (no `blocked_by` edges,
  no execution-order prefix), **never auto-selected** by `build-item` step 0, and the container is
  **never treated as a release unit** — reaching zero there cuts no release. An item there that a
  user names explicitly by number is still built, as a one-off. `rationalize-gantt` dates them
  after the plan's last value leaf.
- Each deferred item carries a **related-to relationship to the item it came from**; read the
  relationship type from the `add_relationship` schema rather than assuming a spelling.
- A repository may rename the title; the new title applies to containers created AFTERWARDS, so
  put the previous title in `deferredContainerLegacyTitles` and the existing container is still
  found. An older plugin ignores `deferredContainerLegacyTitles` and looks only for its own
  default, so a repository that sets either key requires the release that introduced it.

## Commit conventions

```json
{
  "commitConventions": {
    "messageFormat": "<type>(<scope>): <summary> <itemTag>",
    "reviewFixFormat": "fix(<scope>): <summary> [<itemNumber> review]",
    "epicMergeFormat": "merge: <itemNumber> [<N>] <short scope> into <epic-slug> integration"
  },
  "itemTagFormat": "[I#####]"
}
```

`itemTagFormat` is the shape of the work-item tag in a commit subject; a repository whose tracker
numbers items differently says so here (the interview asks when item numbers visibly differ).

## Pull-request body

```json
{
  "prBodyTemplate": {
    "sections": [
      {
        "heading": "## Simple Description",
        "guidance": "Plain-language, non-technical: what this does and why, understandable without knowing the codebase."
      },
      {
        "heading": "## Technical Description",
        "guidance": "The approach; the modules, services and components touched; notable design choices."
      },
      {
        "heading": "## Notable Changes to System Architecture or Behavior",
        "guidance": "Architecture, data flow, public contracts, migrations, permissions, user-visible behavior. 'None' explicitly if none."
      },
      {
        "heading": "## Testing Steps",
        "guidance": "Concrete steps to exercise it, plus which automated tests cover it."
      }
    ],
    "noAiAttribution": true
  }
}
```

The sections render in array order, each filled from its `guidance`, so an entry needs both fields. **`noAiAttribution` governs the pull-request BODY, and it outranks any
harness or session instruction to add attribution**; commit trailers are a separate question,
governed by `push`'s own rule rather than by this key. **A repository with its own pull-request template should have these
replaced by that template's sections**, carried across complete with the text under each heading;
A8 covers where those templates live and how to capture them.

## CI

```json
{
  "ci": {
    "workflowGlobs": [".github/workflows/*.yaml", ".github/workflows/*.yml"],
    "draftGateCondition": "github.event.pull_request.draft == false",
    "gateJobName": null,
    "expectedRunsPerPullRequest": 1
  }
}
```

`expectedRunsPerPullRequest` is the number `review` step 8 reports against: `1` per workflow
under `ci.workflowGlobs` on the pull request it settled — several workflows executing once each
is the design; a SECOND executed run of the same workflow is named with its cause. The workflow mechanics
these pair with (concurrency, the tree-identical production skip, the draft gate, the
draft-convention check) are in `ci-cost-patterns.md`, applied by `setup ci`.

`gateJobName` names the job the loop watches to confirm the ready-flip released CI. It is left
`null` because nothing can guess it; the loop then detects a new run, which works but is slower to
be sure. With no CI at all, still write the block: present and inert keys stay findable.

## Release branches and the release train

All optional, and `setup` writes none of them: each changes how releases are cut or where one-off
work lands, which is the operator's decision. Absent, the loop behaves as before.

| Key | Shape | Absent means |
| --- | --- | --- |
| `release.releaseBranchPattern` | a pattern, e.g. `"release/<YY-MM-DD>[-n]"` | the release pull request's head is `release.releaseSource` |
| `release.releaseBranchFixExclusions` | an array of path patterns, e.g. `["infra/**", "db/migrations/**"]` | no fix commit is refused on a release branch |
| `release.syncWorkflow` | a workflow file, e.g. `"sync-master-into-develop.yaml"` | `release` opens its own pull request syncing production into the source |
| `release.mergeTrainBeforeCut` | boolean | `false`: nothing is merged into the source before the cut |
| `release.migrationRenumber` | `{ "sqlGlobs": [...], "metaGlobs": [...] }` | a migration renumber on the train snapshot is refused like any other migration change |
| `release.devDeployVerification` | a shell command (exit 0 deployed, 2 not yet, 1 failed) | the release does not wait for a development deploy |
| `releaseTrain.branch` | a branch name, e.g. `"train/support"` | one-offs use `baseBranch` |
| `releaseTrain.fastMerges` | boolean | `false`: a one-off on the train takes the full per-story pull-request ritual, into the train |
| `releaseTrain.smallFixes` | `{ "maxFiles": 5, "maxChangedLines": 500 }` | no fix counts as small: every fast one-off gets its own local review pass |
| `releaseTrain.lateArrivals` | `"restart"` or `"offer"` | `"offer"`: a one-off landing during the train's review joins only on the owner's word, before the ready-flip |
| `releaseTrain.reviewEveryLanding` | `true` | `false`: a small fix lands with no review of its own and the train's pull request reviews it; `true`: every one-off lands with a review receipt and the train's pull request needs only CI (`release-branch.md` §1 step 4) |
| `protectedBranches` entries | exact names or patterns, e.g. `"release/*"` | exact names only |

`releaseTrain` was called `supportTrain` before this release. The plugin reads `releaseTrain` first and,
when only `supportTrain` is present, honours it by name; `doctor` notes it and says to rename it, and a file
carrying both keys is a config error.

Patterns follow one anchored rule (`*` within a path segment, `**` across segments, `<YY-MM-DD>`,
a trailing `[-n]`): `${CLAUDE_PLUGIN_ROOT}/skills/release/references/branch-patterns.md`.

- **`release.releaseBranchPattern`** — `release` cuts each production release as a protected
  branch from `release.releaseSource` (`-2`, `-3` … on a re-cut) and opens the release pull request
  from it, so the source keeps receiving merges while the release is reviewed. Fixes are new
  commits on that branch; a hotfix merges into it; after the release `release` syncs the production
  branch back into the source by pull request and deletes the release branch. **Add a matching
  entry to `protectedBranches`** (doctor warns when none matches).
- **`release.releaseBranchFixExclusions`** — paths a fix commit on a release branch may not touch
  (deploy configuration, database migrations). Such a fix goes to the source by a normal pull
  request; the release branch is abandoned and re-cut. The same list keeps one-offs that touch
  those paths off the release train. A reviewed release unit (an epic's pull request merged onto
  the train, its merged head carrying an admin's `devstride/reviewed` status for it) may carry such paths on the train: the release's exclusion check covers only work no
  pull request reviewed (`skills/release/scripts/train_exclusions.py`).
- **`release.migrationRenumber`** — optional `{ "sqlGlobs": [...], "metaGlobs": [...] }`. Merging
  the source into the train snapshot can force a reviewed migration to take a new number; with this
  key set, a commit whose only excluded-path changes are that migration file deleted and re-added
  under a new name with byte-identical content (plus files under `metaGlobs`) is allowed, and the
  release pull request reports it. Absent, a renumber is refused like any migration change.
- **`release.devDeployVerification`** — optional command shaped like `release.deployVerification`,
  run with `RELEASE_COMMIT` = the head the release pull request merges from the source (`<sourceHead>`, the cut, with a release branch; `<reviewedHead>` without one): exit 0 deployed to the
  development environment, 2 not deployed yet, 1 the development deploy failed. When it is set AND
  the release delta touches a `release.releaseBranchFixExclusions` path, `release` runs it at its `go-ahead` phase
  after the owner's yes and before the production merge, polling every 60 s for at most 45 minutes
  on exit 2; exit 1 or the timeout STOPS, never merging production over a failed development deploy.
  A release touching no such path does not wait.
- **`release.syncWorkflow`** — a workflow that syncs the production branch into the source after
  every push to production; `release` then waits for it instead of opening a duplicate.
- **`release.mergeTrainBeforeCut` and `releaseTrain.*`** — one-off work batches on one long-lived
  branch (with `fastMerges`, merged there without a pull request of its own after the local risk
  check and gate). Before each cut `release` opens the train's pull request into the source, runs
  the full review and CI once, merges it, and marks each one-off it carried Done; after the release
  it fast-forwards the train. A one-off is Done only when the train reaches the source.
- **The release freeze is gone.** Before 3.8.0 a `ci` switch froze the release source while a
  release pull request was ready; it is now ignored whatever its value, and setup no longer writes it.

## Release clearance, the release tower and claims

Optional, and `setup` writes none of them except `claims`, which it offers (below): each changes how work is sequenced across machines, the
operator's decision. Absent, nothing is claimed and nothing is shown — except `workflows`, which
keeps and sends a run's history with no other key set (its paragraph below).

**Setup offers `claims`.** When the DevStride connection offers `claim_work`, setup asks once ("claim each story, so two people's agents do not build the same one? It holds while DevStride is reachable and the key may claim") and on a yes writes `"claims": { "provider": "devstride" }`; a no, or no such tool, writes nothing. It asks with Phase D's questions, before the write, and says what a yes also switches on: each release takes one claim so only one session runs it, sessions show what they are about to ship, and a starting release may wait up to 15 minutes for work a peer says is nearly ready (`release.coordination.enabled: false` turns the last two off).

| Key | Shape | Absent means |
| --- | --- | --- |
| `release.clearance` | `null`, `{ "provider": "github" }` (optional `ref`, `staleMinutes`, `waitMinutes`, `phaseBudgetMinutes`, `stuckAlert`), `{ "provider": "devstride" }` (optional `credentialsFile`, `staleMinutes`, `waitMinutes`, `phaseBudgetMinutes`, `stuckAlert`), or `{ "commands": { "claim", "status", "heartbeat", "release", "adopt", "owed"?, "identity"? } }` | no clearance: `release` runs as before, the `release` status-line segment never renders |
| `claims` | `null`, `{ "provider": "devstride" }`, or `{ "commands": { "claim", "heartbeat", "release", "get"?, "list"? } }`, each with optional `expiryMinutes` | no claims: `build-item` claims nothing and says nothing |
| `workflows` | absent, `{}`, or `null` | on: each run asks DevStride which workflow applies, and the step runner keeps the run's history and sends it itself with the machine's own DevStride key |
| `releaseTower` | `{ "overrideLabel": "release-tower-override", "hotfixPattern": "*/hotfix/**" }` | those two defaults |
| `release.autoStart.enabled` | boolean; needs `claims` | `false`: a release starts only when someone runs `release` |
| `release.coordination.enabled` | boolean; needs `claims` | `true`: with a `claims` block, sessions say what they are about to ship |
| `release.coordination.peerWaitMinutes` | integer 0..120; needs `claims` | `15`: a starting release waits that long at most for a nearly-ready peer; `0` never waits |
| `release.lightRelease.standingYes` | boolean; needs `release.classifySkill` | `false`: every production merge waits for the owner's in-the-moment yes |
| `release.fullRelease` | `{ "standingYes", "ownerDecision": "YYYY-MM-DD", "migrationGlobs": [...], "approvedMigrations": [{ "blob", "path", "item", "approved" }] }`; needs `release.clearance` | no written standing yes: a release that is not light asks |

- **`release.clearance`** — one cleared release at a time, for every machine and account that
  releases this repository. `release` claims clearance before it touches the release train or
  cuts anything, waits and says who holds it when denied, heartbeats each phase, and hands it
  back once the post-deploy check passed and the source, release branch and train are settled —
  before notes and the check's own close-out, which it records as owed (docs ran first); a stale clearance
  (heartbeat older than `staleMinutes`, default 20) whose pull request is still open is adopted
  with the owner's yes, never deleted. `phaseBudgetMinutes` (defaults `pre-ship` 120, `deploy` 60,
  `close-out` 45; `0` switches one off) marks a live release STUCK past its phase's budget — an
  alarm, never a takeover. `scope` (either shape) `"release"` (default, the above) or
  `"cut-to-deploy"`: claimed at the cut, handed back once the deploy is confirmed; the post-deploy
  check then runs as owed work, posts the `release/post-deploy` commit status, and the next release
  refuses to merge until it is success (`clearance.md`). `"merge-and-deploy"` is `cut-to-deploy`
  with the tower claimed only for the merge and the deploy: releases queue first cut, first
  merged (no cut while another release pull request is open), each cut on top of the one ahead's
  merge and checked and CI-tested outside the tower while that one deploys, a check stamp
  verified at the claim and just before the merge (a moved production means a rebuild), and the
  tower handed back at deploy-confirmed, the sync running after the post-deploy check.
  The built-in `github` provider keeps the clearance in the custom ref `refs/clearance/release`
  (every move a compare-and-swap through `git push --force-with-lease`; neither a branch nor a
  tag) and needs only git and `gh`; a claim starts a detached keeper that heartbeats while the
  claiming agent lives. The `devstride`
  provider keeps it as a DevStride claim (kind `release-tower`) and needs the DevStride API
  credentials: in the environment, in `credentialsFile` (a KEY=VALUE file that must not be
  readable by group or others, mode 0600), or, with neither, the key the machine's DevStride
  connection itself carries, so `credentialsFile` is needed only where that connection is not
  key-based. A repository may supply its own five commands instead
  (`owed` and `identity` are optional). **A block with both `provider` and `commands`, or a `provider`
  other than `github` or `devstride`, is a config error.** Nothing ever blocks a hotfix. Contract:
  `${CLAUDE_PLUGIN_ROOT}/skills/release/references/clearance.md`.
- **`releaseTower`** — read by the `release-tower` GitHub check that `setup ci` offers once
  clearance is set (the floor the clearance is the speed bump for): `overrideLabel` passes a pull
  request an owner approved by hand, `hotfixPattern` names the heads that are never held (the
  provider's `status` reads the pattern too, to list hotfix landings). Making the check required on the production branch's
  ruleset is the owner's change, after it has posted green on one real release pull request.
- **`claims`** — one agent per story across machines: `build-item` claims each story (kind `story`)
  before In Progress, heartbeats each step, releases it when done; a story another live agent holds
  is skipped, or STOPS a named one. `provider: devstride` uses the agent's own DevStride connection;
  `commands` supplies a store (verbs and verdicts in the registry); both is a config error.
  `expiryMinutes` maps a kind to the minutes a claim lives without a heartbeat: `story` 240,
  `release-train` 30, `ship-intent` 20, other kinds the server's default (the release permit: `staleMinutes`); a value outside 1..1440 is warned about and
  ignored. An unreachable, unsupported or forbidden store means no claims, said once. Contract:
  `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/story-claims.md`.
  With a `claims` block every release also claims the `release-train` claim (key `<owner>/<repo>`)
  before it opens or adopts the train's pull request, and hands it on at the cut.
- **`workflows`** — the step runner keeps each run's history (every step and stop, the end) and
  sends it to DevStride itself with the machine's own key; the agent forwards nothing. On by
  default. `null` switches it off for the repository, `DEVSTRIDE_WORKFLOWS=0` for one machine:
  nothing is asked, kept or sent, and runs use the built-in workflow. A failed send waits beside
  the run's state, is said once and never stops the loop; the retired `workflows.provider` and
  `workflows.commands` are ignored. `workflows.conversation: false` (or
  `DEVSTRIDE_WORKFLOW_CONVERSATION=0` on one machine) keeps a run's conversation on the machine
  while its steps still report; it only narrows what the organization keeps. Contract:
  `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/workflow-reports.md`.
- **`release.coordination.peerWaitMinutes`** — when a release starts and a peer session says its
  work is nearly ready and heading for the release train, the release waits at most this long
  (fixed at the start, never extended) and carries it; nobody nearly ready means no wait. Contract:
  `${CLAUDE_PLUGIN_ROOT}/skills/release/references/ship-plan.md`.
- **`release.coordination.enabled`** — each session says what it is building, reviewing or landing
  (claim kind `ship-intent`: unit, target, stage and an estimate of when it is ready), so every other
  session and the owner can see it before it lands. Information only: it never blocks or delays
  anything, except the bounded wait `peerWaitMinutes` sets. Contract: `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/ship-intent.md`.
- **`release.autoStart.enabled`** — releases that start themselves: after a one-off lands on the
  train, an epic release merges onto it, or a release finishes, the session checks whether the
  train holds work beyond the source and, if it wins the `release-train` claim, runs `release`.
  Exactly one machine wins; a session that loses carries on with its own loop. Without `claims`
  it does nothing and `doctor` reports an error.
- **`release.backstop`** — a release when landed work has waited too long, never instead of the
  releases that start whenever work is ready: a check run on a schedule (`/devstride:release
  backstop`) starts one only when the oldest landing on the train is older than `maxWaitMinutes`
  (default 120, 15 to 1440), clearance shows no release in progress and no release hold applies;
  one machine per waiting work wins its claim. `mode` `off` (default), `shadow` (records what it would start in
  the claim store, changes nothing) or `live`, switched on only after the shadow records were
  checked. Needs `claims`. Contract: `${CLAUDE_PLUGIN_ROOT}/skills/release/references/backstop.md`.
- **`release.estimates.deployMinutes`** — minutes from the production merge to live (default 0),
  added to both ends of every estimate. Estimates need no switch: no clock time is given before
  work lands, and after it lands the quote is a range measured from the last 14 days of git history,
  recorded on the item and scored at the deploy. Contract:
  `${CLAUDE_PLUGIN_ROOT}/skills/release/references/estimates.md`.
- **`release.lightRelease.standingYes`** — the owner's standing yes for one kind of release: a
  light release (per `release.classifySkill`) whose tree is identical to the reviewed train, with
  every required check green, no open threads, every pre-ship check passed unwaived, the previous
  release's post-deploy check green and the release on final, merges and approves its deploy
  without asking. Anything else asks as before.
- **`release.fullRelease`** — the owner's written, dated standing yes for any release with those
  same gates green, at exactly its reviewed head: it merges without asking when every migration
  file it adds or changes (`migrationGlobs`) is approved by content (`approvedMigrations`, the
  file's blob id, added only on the owner's own yes). A new or edited migration still asks — before
  the work joins the release train or the base branch, unless
  `release.fullRelease.approveBeforeJoining` is `false`
  (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/migration-approval.md`).
  Contract for all three: `${CLAUDE_PLUGIN_ROOT}/skills/release/references/auto-start.md`.

## Lists a repository fills in for itself

```json
{
  "preShipChecks": [],
  "preCommitWiringChecks": [],
  "verify": { "skipDuringStoryBuilds": [] }
}
```

All three start empty, and empty is a real answer rather than a placeholder:

- **`preShipChecks`** — slow suites that must run at the ship boundary. Adding one is a considered
  decision about cost and coverage; setup cannot make it, and guessing produces either a gate that
  runs nothing or one that runs for half an hour uninvited.
- **`preCommitWiringChecks`** — repository-specific wiring assertions, named by that repository.
- **`verify.skipDuringStoryBuilds`** — slow *cloud* suites deferred during story builds. **An entry
  here is a promise that a matching CI job exists.** Listing a suite whose job does not exist makes
  the loop wait for a check that will never run, so this stays empty until someone adds both halves
  together.

## Plugin updates

```json
{
  "plugin": {
    "updateCheck": true,
    "autoUpdate": true,
    "pin": null
  }
}
```

The session-start version check (`hooks/version-check.sh`) reads this block from the repository
root and uses a six-hour cache, so resume/start checks do not add a network wait to every skill.
`updateCheck: true` checks; `autoUpdate: true` applies on disk only when the loaded install is
project/local-scoped to this repository, then verifies the official tag and installed files.
Shared user copies hand off to `/devstride:update`; managed copies stay with their administrator;
ambiguous copies hand off to Doctor. That automatic path runs only at session start. A direct
`/devstride:update` is separate user authority. After a verified change, run `/reload-plugins`,
confirm no DevStride load error, and restart only if reload is unavailable or fails. Optional
`minVersion` (three numbers, as a release is numbered): the release clearance refuses a claim or adoption from an older running
plugin (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/clearance.md`); absent, nothing is checked.
`pin` — a version this repository is deliberately holding at (an incident, a known-good
baseline): the check reports "pinned at X, newest is Y" once and never nags. Setting the
environment variable `DEVSTRIDE_PLUGIN_UPDATE_CHECK=0` disables the check regardless, for CI and
headless runs. Except: a pin older than 6.0.0 (those versions are ending) is told at every
prompt how to update, whatever `updateCheck` or that variable say. The recipe and the record it writes are in
`skills/doctor/references/version-currency.md`.

## Session job classes and the session's name

```json
{
  "session": {
    "autoTitle": true,
    "jobClassGate": true,
    "nameCommand": null,
    "titleCommand": null
  }
}
```

- **`nameCommand`** is a command whose stdout's first line is this session's display name, for the
  status line's Session segment. It runs from the repository root with
  `CLAUDE_CODE_SESSION_ID` exported, out of band and cached ~10s under `$TMPDIR`; any other output
  is ignored and a failing command shows nothing. When it is set the segment shows only its name,
  never the payload's `session_name` (for an unnamed session, a title Claude Code generated that
  nothing else uses); a changed payload name refreshes it at once. `null` (the default) shows only
  a name the payload carries. Set it when the repository has its own rule for naming sessions; the
  name is display only and never decides who holds anything.

- **`titleCommand`** names an unnamed session through Claude Code's own title (as `/rename` does),
  so every surface reading that name agrees. `hooks/session-title.py` runs it at each prompt and at
  a session's start, resume or fork, from the repository root, at most 3 seconds, with the prompt
  on stdin (8 KB; empty at a start) and `CLAUDE_CODE_SESSION_ID`, `SESSION_TITLE` (the custom
  title, empty when none), `SESSION_TITLE_OWNED=1` (that title is the one the hook last set on
  its own) and `SESSION_ITEM` with `SESSION_ITEM_TITLE` (the item the session leased a checkout or
  claimed a story for, and its title once the built-in reporter has read it; each absent when
  unknown) exported. Line 1 of stdout is the title; a line 2 `replace` says a person asked for it.
  It is applied only when there is no custom title, the custom title is the hook's own, or line 2
  is `replace`, so a `--name` or `/rename` name wins; a title set by `replace` is a person's from
  then on. Claude Code applies it only at a prompt, start, resume or fork, never mid-turn. A
  failure changes nothing and never blocks a prompt; keep the command local and quick. Remote
  Control (claude.ai/code, the Claude app) shows the session's title, so it follows; for a
  `claude remote-control` session, from Claude Code 2.1.329. `null`
  (the default) leaves the title to `autoTitle`. A Fleet rename (`session-presence.md`) is applied
  first, once.

- **`autoTitle`** (default `true`): with no `titleCommand`, the same hook names an unnamed session
  after the item it is on, `<item> <title words>` in 40 characters at most: the item it leased a
  checkout or claimed a story for, with its title once the built-in reporter has read it; else the
  item its branch names, unless another session keeps that item; else the one item a prompt names.
  It reads this machine's records and git only, never replaces a name a person gave, and does
  nothing outside a repository with this config. `false`: the plugin names no session on its own.

- **`jobClassGate`** turns on the plugin's `UserPromptSubmit` hook (`hooks/session-gate.sh`). The
  hook records the JOB CLASS of each top-level `/devstride:<skill>` command per session, under
  `<git-common-dir>/devstride/session/`, and blocks a command that would mix the two classes in
  one session, with a plain-language message saying what the session is already doing and how to
  proceed.
- **The two classes.** AUTHORING — `setup`, `plan`, `doctor`, `ci-audit`, `rebalance`,
  `rationalize-gantt`, `comprehend-plan`. EXECUTION — `build-item`, `run-workflow`, `pr`, `review`,
  `release`, `push`, `create-story`, `create-defect`, `insert-story`, `insert-defect`.
- **Why mixing costs.** Every turn re-sends the whole conversation, so the authoring half's
  context is paid for again on every execution turn after the switch, a multiplier that grows with
  the session.
- **`false` disables the gate.** A single command may pass `--same-session` to proceed in its
  session without turning the gate off for the rest.
- **The hook fails OPEN.** Whenever it cannot read or write its state — no git directory, an
  unwritable path, a malformed record — it allows the command rather than blocking a session on
  its own bookkeeping.
- **`build-item`'s loop over many stories is ONE job**, not a new one per story: the gate never
  blocks the loop as it walks a plan.

## Session models

```json
{
  "sessionModels": {
    "check": true,
    "planning": { "model": "fable", "effort": "high" },
    "runner": { "model": "opus", "effort": "high" }
  }
}
```

The model and effort the planning skills (`planning`) and the build runner (`runner`) expect their
session to run; every key is optional and these are the defaults. A skill only reports a
difference and asks once; `check: false` silences it. Contract:
`skills/plan/references/session-models.md`.

## Needs-you list

Optional, written by hand: `needsYou.label` (a tracker tag's name; absent → off, every skill stops
and asks as before), `needsYou.view` (the saved view's URL or name, quoted in reports) and
`needsYou.fallbackItem` (an item number for a notice that belongs to no item). Contract:
`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/needs-you.md`.

## Drill sessions

Optional, and only `/devstride:setup drills` writes it, after a yes:
`${CLAUDE_PLUGIN_ROOT}/skills/setup/references/drill-sessions.md`.

| Key | Shape | Absent means |
| --- | --- | --- |
| `drillSessions` | `null`, or `{ "tokenFile": "~/.devstride/drill-claude-token" }` | the repository starts no drill sessions: setup asks nothing, doctor reports `N/A` |

## Active Agents

Optional, and only `/devstride:setup agents` writes it, after a typed yes:
`${CLAUDE_PLUGIN_ROOT}/skills/setup/references/agents-mode.md`.

| Key | Shape | Absent means |
| --- | --- | --- |
| `activeAgents` | `null`, or `{ "boardId": <id> \| null, "tagName"?: "agent active", "tagColor"?: "green", "staleMinutes"?: 20, "rootLevel"?: <work type> \| null }` | nothing on any board, no claim, no tag: the plugin writes nothing to DevStride for this feature |
| `activeAgents.rootLevel` | a work type name, or `null` | the level directly above the release unit (`hierarchyRoles.releaseUnit`, else as the hierarchy resolves it): at every pickup the build loop puts the nearest item of this level above the picked-up item on the board, matched case-insensitively, and takes it off once nothing under it is left to build |

- **The board root is resolved, never asked**: a `--board-root` argument, then an item whose
  description carries `<p><strong>Active Agents root:</strong> this item</p>`, then the nearest
  `rootLevel` item, then the run's plan root, else nothing is placed.
- **The tag follows a claim, and the server writes it**: the build loop takes an `agent-root`
  claim on the plan through the session's own DevStride connection, the session reporter renews
  it, and DevStride tags the plan while one is live, with the tag and board the organization
  recorded (`/devstride:setup agents` records them):
  `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/active-agents.md`. A retired `commands` key
  is ignored, with a warning.

## Board placement

Optional, and only `/devstride:setup boards` (or a full run's questions) writes it, after a typed
yes: `${CLAUDE_PLUGIN_ROOT}/skills/setup/references/boards-mode.md`. There is no shipped default:
the boards are the organization's, so the rules are always an answer, never a template.

| Key | Shape | Absent means |
| --- | --- | --- |
| `boardPlacement` | `null`, or `{ "rules": [ … ], "homeSweep"?: false }` | nothing is placed, a one-off's board is asked, and personal rules are ignored |
| `boardPlacement.homeSweep` | `true` or `false` | `false`: only a finished plan coming off the Active Agents board goes to its work type's home board (the one board a repository rule places that type alone on); `true`: with an `activeAgents` block, once per plan-mode build-loop run every item of such a type on no board goes there too (`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/home-sweep.md`) |
| `boardPlacement.rules` | an ordered array of `{ "name"?: <text>, "match"?: { "workType"?: [<name>], "team"?: [<id>], "tag"?: [<name>], "customField"?: { "<field id>": [<value>] }, "under"?: [<item number>] }, "place": { "board": <board id> } \| { "cycleFolder": <board folder id> } \| { "none": true } }` | required when the block is set; an empty array places nothing |

- **First match wins**, and a contributor's personal rules (the file
  `board-placement.py personal-path` prints, written by `/devstride:setup boards personal`) are
  read before the repository's.
- **A perpetual board and a cycle are the same question with two answers**: `board` names one
  long-lived board; `cycleFolder` names a board folder, and the dated board directly in it whose
  dates cover the day the work starts is the one used. A team that mixes both writes both.
- **Work is placed when it starts** — by the build loop for the picked-up item and its release
  unit (`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/board-placement.md`), and at
  creation for a one-off. Planned and inserted items are still created with no board.
- **Never `activeAgents.boardId`**: that board holds plan roots, and the Active Agents step
  alone places them.

## Session presence

On by default. Read `${CLAUDE_PLUGIN_ROOT}/skills/setup/references/session-presence.md` before
writing or changing the block.

| Key | Shape | Absent means |
| --- | --- | --- |
| `presence` | `null`, or `{ "command"?: "…", "intervalMinutes"?: 5 }` | the built-in reporter: every session reports its live status to DevStride with the API key the machine's DevStride connection carries (or the credential of the organization the machine is enrolled in, /devstride:machine enroll; nothing runs with neither) |

- **`null` switches the repository off**, the built-in reporter and any command alike;
  `DEVSTRIDE_PRESENCE=0` in the environment switches a whole machine off. Nothing else does.
- **A command is the repository's own reporter and always wins**: the plugin's hooks run it for
  every session, at start, on prompts, at each finished turn, from a per-session keeper every
  `presence.intervalMinutes`, and at session end, with the event and the session's details in the
  environment. A blank `presence.command` runs nothing.
- **`presence.intervalMinutes`** defaults to 5 with a command and to 1 for the built-in reporter.
- It is separate from `activeAgents`, which marks plan roots during build-item runs only.

## Local environment

```json
{
  "localEnvironment": {
    "create": null,
    "recreate": null,
    "recreateMode": null,
    "instanceName": null,
    "seed": null,
    "migrate": null,
    "teardown": null,
    "instanceBoundTo": "none",
    "fetchOnSessionStart": false
  }
}
```

**`fetchOnSessionStart`** — `true` makes the session-start hook (`hooks/version-check.sh`) run a
bounded `git fetch --prune origin` for the repository root and print ONE line only when the
current branch is behind its upstream afterwards; `false` (the default) fetches nothing. The
fetch never blocks a session: it runs under a hard deadline (about ten seconds, no terminal
prompts), a timed-out process group is killed, and every failure stays silent. It narrows the
stale-checkout window for a fresh session; it does not replace the ground-truth step the loop
skills run at their own start (`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/ground-truth-at-start.md`),
because a session that has run for hours is exactly the one whose session-start fetch is old.
`setup` leaves it `false`; a repository turns it on by hand.

The shipped default says this repository has not described an isolated local environment:
`branch-hotfix` asks before touching a database, and `build-item` treats the current checkout as
the only environment. A repository whose tooling gives each checkout its own instance
fills the commands in and sets `instanceBoundTo` to what that tooling actually keys on —
`directory` (a second worktree gets its own database, tables and ports, and checking out another
branch inside it keeps them) or `branch`. Commands may carry `<name>` (the instance), `<base>` (the ref to
branch from) and `<branch>` (the new branch, in the repository's own naming convention — a
tool that defaults the branch to the instance name mints a nonconforming one) where the
tooling needs them. This block tells the loop what exists; it never makes one loop
concurrent. Several agents share a plan only through claims, each in its own leased checkout
(`build-item`'s "Parallel by claim"); a per-checkout instance isolates dev servers and app data,
and test containers only when the tooling gives each checkout its own.

**`recreate` exists because `migrate` and `seed` usually only go FORWARD.** Migrations do not
un-apply and a seed rewrites rows, not schema — so an instance living on development-branch schema
cannot be brought back to a production-branch base by running them. It stays schema-AHEAD of the
code it is now running, and a hotfix can then validate against a schema production does not have.
`recreate` is the tooling's way back: whatever genuinely returns an instance to `<base>`'s schema.
Two shapes qualify; pick whichever the tooling supports. An **in-place rebuild** — drop the schema,
re-run the checked-out code's migrations, then seed — is usually simplest and keeps the session in a
working directory. A **second instance** stood up from `<base>` also works, but check it can be
built at all: a tool that reuses an existing branch cannot take one already checked out somewhere,
which is the state `branch-hotfix` leaves behind. Either way the session must still be in a working
instance afterwards, never a torn-down directory or a detached HEAD: no config command can move the
caller.

**`recreateMode` says which shape `recreate` is** — `"inPlace"` or `"newInstance"` — because the
command text does not (a wrapper script is opaque, and each wrong guess fails differently: an
in-place command treated as second-instance leaves the session on the old database; the reverse
resets an instance in use). Required whenever `recreate` carries `<name>`; `branch-hotfix` stops
and asks when it is missing.

**`instanceName` exists for the in-place shape.** It is a command whose output is the name of the
instance THIS checkout belongs to — usually a line read out of a file the tooling writes when it
creates one. Without it, a `<name>` in an in-place `recreate` cannot be resolved: nothing else
identifies the current instance, and a guess from the directory name resets a different one. Leave
it `null` where `recreate` needs no `<name>`, or there are no instances (a stateless dev server);
`branch-hotfix` stops and asks rather than guessing.

## Deployment stage

```json
{
  "stage": {
    "resolve": null,
    "productionStages": []
  }
}
```

The shipped default says **this repository does not deploy per-environment infrastructure.** Most do
not; `null` is the honest answer, not a gap: nothing renders or asks about a stage, and `doctor`
reports the block as not applicable.

**`resolve` is a command whose stdout is the stage THIS checkout deploys to**, run from the
repository root — the same shape as `localEnvironment.instanceName`, and for the same reason: only
the repository knows where its own answer lives, so the plugin takes a command rather than
guessing at file paths or environment-variable names. It must print one line and exit non-zero (or
print nothing) when there is no stage; every consumer treats empty as "no stage" and never as an
error. Keep it cheap — it runs on a timer, not once.

**`productionStages` lists the stage names that are production**; no name is universal (`prod`,
`live`, the company name). It flags the dangerous answer and names where a production merge
deploys, so listing a stage here claims that deploying to it affects real users.

**Do not confuse the stage with `localEnvironment`.** They are different axes and the failure is
quiet, because both produce a per-checkout name:

| | `localEnvironment` | `stage` |
|---|---|---|
| What it names | The LOCAL instance — this checkout's database, tables, ports | The CLOUD stack this checkout deploys to |
| Normally scoped to | A worktree (`instanceBoundTo: "directory"`) | A machine or a person — several worktrees legitimately share one |
| Who owns the lifecycle | The loop: `create`, `recreate`, `teardown` | The repository's own deploy tooling; the loop only READS it |

The loop never creates, changes or tears down a stage; reading it is the whole contract. A stage is
infrastructure somebody else provisioned, and mutating one in passing would be the most dangerous
side effect in the repository.

## Status line

`setup` offers to write the repository a status line, copying the launcher
`${CLAUDE_PLUGIN_ROOT}/skills/setup/references/statusline-launcher.sh` to `.claude/statusline.sh`
and pointing `statusLine.command` at it in `.claude/settings.json`. **Whether the repository has one is
still not a config key** — the presence of the file and the setting is the whole state, and a key
that only restated them would be a third thing to keep in sync. The optional `statusLine` block
covers two other things: `hiddenSegments`, the segments this repository has confirmed do not apply,
and `autoUpdate`, whether the session-start hook may replace the committed script. Both are documented
in `${CLAUDE_PLUGIN_ROOT}/skills/setup/references/statusline-segments.md`.

It renders two lines of labelled segments (`statusline-segments.md`) and **omits any
segment with no value — label, value and separator together**, never a dangling `Checkout:`. Two of
those segments are the reason it ships here rather than being left to each repository:

- **Checkout** distinguishes the main checkout from a linked worktree, naming the REPO after `Repo:`
  and the WORKTREE after `Checkout:`. Under `epicIntegrationBranches` the loop puts work in
  worktrees, and "which checkout am I in" stops being obvious exactly when it starts to matter.
- **Stage** is `stage.resolve`, so it appears only in repositories that have one, and turns red
  for a `productionStages` name.

The committed script is a launcher: it runs the status line of the plugin version each session
has loaded, which reads the repository's config at runtime, so it is identical everywhere and no
release changes it. `setup` never overwrites a `.claude/statusline.sh` it did not write. Line 2
carries a `# ds-statusline-launcher: managed v<n>` marker, which lets the session-start hook
replace an older launcher, or a full copy from before the launcher, once (backup in the git
directory; see `statusline-segments.md`); **deleting that line is the supported way to take the
file over**, and nothing replaces it afterwards.

## Known cloud reviewers

An `automatedReviewers` entry is requested by the review flow **per its `how`**, and a
`requested_reviewer` bot is requested by node id — so an entry carrying only a display name is
malformed, and the failure is silent: the request creates nothing and the flow waits for a review
that was never asked for. Write complete entries or none.

GitHub's Copilot code reviewer:

```json
{
  "name": "Copilot",
  "how": "requested_reviewer",
  "bot": "copilot-pull-request-reviewer[bot]",
  "value": "copilot-pull-request-reviewer[bot]",
  "graphqlBotId": "BOT_kgDOCnlnWA"
}
```

Two traps worth carrying into the config rather than rediscovering:

- **One reviewer, several spellings.** The login that requests the review and the one the reviews
  endpoint reports is `copilot-pull-request-reviewer[bot]`; the inline-comments endpoint says
  `Copilot`; review threads say `copilot-pull-request-reviewer` with no suffix. Anything filtering
  comments by login therefore drops real findings and looks exactly like "the reviewer left none".
- **The review bot is not the coding agent.** They are different bots with different node ids, and
  requesting the coding agent is accepted while creating no review request at all.

**Optional scope — `baseBranches`.** A list of exact branch names (no globs, no `origin/`), matched
against the pull request's own base branch on GitHub (`baseRefName`), re-read on every review run so
a retargeted PR is re-scoped. Present, the reviewer is requested only on pull requests into one of
them — e.g. `["main"]` keeps a per-use cloud reviewer on production releases (and on hotfixes, when
`hotfixBaseBranch` is also `main`) while the local engines cover every other PR. Absent means every
pull request; a value that is not a list of names is treated as absent, so a typo costs money, never
coverage. `setup` never writes it: it trades review coverage for cost, so it
is the operator's decision. A PR the scope excludes announces the reviewer as not requested; the
review skill never counts that as a failed engine.

**Optional timing — `requestPolicy`.** `"every-round"` (the meaning when absent, or for any other
value) requests the reviewer when the pull request opens and again on every follow-up cycle.
`"final-head"` requests it once, when every other finding is settled, on the head about to release
CI — and once more only after a fix commit that answered one of its own findings (a verified P1 or
serious P2 keeps the no-cap safety rule). Contract:
`${CLAUDE_PLUGIN_ROOT}/skills/review/references/final-head-request.md`. `setup` never writes it: it
trades review coverage for cost, so it is the operator's decision.

Any other cloud reviewer must be described the same way — a name the user recognizes, a `how` the
review flow understands, and whatever identifier that `how` needs. If the user names a reviewer that
is not in this catalog, ask for those fields rather than inventing them.

## Review engine options

```json
{ "review": { "adaptiveReviewerWait": true } }
```

`adaptiveReviewerWait` — absent means `true`: `review` step 2 stops waiting on a registered
cloud reviewer once its wait exceeds that reviewer's learned p95 latency plus slack (bounded
below by `reviewerRegistrationWindowMinutes`, above by `pollTimeoutMinutes`, and the full
`pollTimeoutMinutes` while the machine's cache is cold — see
`${CLAUDE_PLUGIN_ROOT}/skills/review/references/reviewer-latency.md`). `false` pins the fixed
bound of earlier releases; the backoff cadence and the script still apply, and latency is still
learned so switching it on later starts warm. Like `profileOverrides`, `setup` never writes this
key — it is an operator hand-edit.

The role is model-agnostic; `review-engines.md` is authoritative for the contract any
CLI must meet and the engine catalogue. Codex is what setup offers when nothing else is chosen —
a verified template, never the only option:

```json
{
  "review": {
    "localReviewerName": "Codex",
    "localCommand": "codex exec --ephemeral --sandbox read-only -c model_reasoning_effort=\"<effort>\" -c mcp_servers.devstride.enabled=false <context>",
    "localAssistCommand": "codex exec --ephemeral --sandbox read-only -c model_reasoning_effort=\"<effort>\" -c mcp_servers.devstride.enabled=false <context>"
  }
}
```

`review` replaces `<context>` with `-` and sends a distilled prompt containing the exact
three-dot scope plus cumulative ledger; `ultracode-build` uses the assist command only for
ambiguous cross-module work, critical boundaries or stubborn diagnosis. `<effort>` is routed per
task; the template deliberately omits `--model`, leaving model choice to operator/managed policy.
Read-only sandboxing and the disabled DevStride MCP are load-bearing.

`localEffort` (an operator decision; setup never writes it) names the tier `<effort>` gets
per round kind instead of the route. An illustration, not a default:

```json
{ "review": { "localEffort": { "initial": "max", "followUp": "xhigh", "safety": "max" } } }
```

Per launch kind — first full round, follow-up, P1/serious-P2 fix check (absent → `initial`);
`<effort>` in the template is preferred. Contract: `delta-re-review.md` § Local effort per round.

Legacy base-mode `localCommand` remains supported: `<base>` receives the PR's actual base and a
missing placeholder gets ` --base <value>` appended. It can run cycle 1, but a blind follow-up
is skipped because it cannot receive prior dispositions. A template carrying both placeholders
uses base mode initially, then context mode. Details:
`${CLAUDE_PLUGIN_ROOT}/skills/review/references/delta-re-review.md`.

`localReReviewScope` — the legacy-named shared contextual-follow-up scope. Absent means delta unless
`rereview-scope.sh` decides full; `"full"` pins Claude/local/cloud to the whole diff. `setup` never writes it — an
operator hand-edit; it applies to every later cycle. Reasoning and the verified CLI facts:
`${CLAUDE_PLUGIN_ROOT}/skills/review/references/delta-re-review.md`.

## Mandatory review lenses

```json
{
  "review": {
    "mandatoryLenses": [
      {
        "name": "concurrency-and-rolling-deploy",
        "paths": ["backend/src/**/*transaction*", "backend/src/**/events/**", "backend/migrations/**"],
        "question": "For every changed hunk: what ordering or isolation assumption does it make; what happens under READ COMMITTED; what happens while old and new revisions run side by side during a rolling deploy; which claim in the change summary cannot be proven from test or command output?"
      }
    ]
  }
}
```

Absent or `[]` means no mandatory lens. Each entry names a lens, the ANCHORED path globs that
select it, and the question its finder must answer for every changed hunk. When a file in the
diff under review matches an entry, `risk-check` and the merge-boundary review each
add ONE focused finder for it, on the same footing as the forced security lens — the breadth
ceiling and the delivery profile never remove it — and the local review engine receives the
question as a hypothesis through `<context>`. Findings are verified like any other. `setup`
mentions the key and never writes entries: only the repository knows its own risk surface. The
example above is a shape, not a recommendation for any particular repository. Contract:
`${CLAUDE_PLUGIN_ROOT}/skills/ultracode-build/references/mandatory-lenses.md`.

## Documentation hooks

```json
{
  "docs": {
    "updateSkill": null,
    "releaseNotesSkill": null,
    "updateOnEpicRelease": false,
    "knowledgeBaseSyncSkill": null
  },
  "release": {
    "deployApproval": null,
    "deployVerification": null
  }
}
```

The plugin never updates documentation or writes release notes itself. `docs.updateSkill` and
`docs.releaseNotesSkill` name LOCAL skills in the consuming repository — scaffolded by `setup` from
its templates and owned by the repository from then on — and `null` means "no documentation system
here", which every docs phase reports as skipped. Core documentation is updated by default when a
skill is registered; **release notes are written only when the owner passes `--release-notes` to
the release skill**, and only after `release.deployVerification` (or the owner) confirms the deploy
is live. There is deliberately no "when a note is warranted" key: the loop does not interpret one.
`release.docsRepo` is the pre-1.0 shape and is migrated, not written. `docs.knowledgeBaseSyncSkill`
optionally names a local skill that syncs a knowledge base after documentation is published live.
The contract is `${CLAUDE_PLUGIN_ROOT}/skills/release/references/docs-hooks.md`.

## Post-deploy health check

```json
{
  "release": {
    "postDeployCheckSkill": null
  }
}
```

The plugin does not know what "healthy" means for a production system, so — as with
documentation — it holds one fact: the name of a LOCAL skill that checks production after a
deploy. `release` invokes it with `check` once the deploy is confirmed and the documentation published
(docs never wait on it), before release notes and, under the default scope, the clearance
hand-back (and once more with `close-out` after it, only when `check` printed `CLOSE-OUT OWED`); `PASS` continues, `FAIL` stops for a rollback decision, `NOT RUN` is reported as
degradation and asked about, and `null` reports **not configured**. `setup` does not write it; a
repository adds it by hand once such a skill exists. The contract is
`${CLAUDE_PLUGIN_ROOT}/skills/release/references/post-deploy-check.md`.

## Release safety hooks and the checkout pool

```json
{
  "release": { "classifySkill": null, "preMergeSkill": null },
  "pool": { "checkout": null, "checkin": null }
}
```

All four are `null`, and `setup` never writes them. `release.classifySkill` names a local skill
that says whether a release is light or full (`null` → every release is FULL);
`release.preMergeSkill` names one that says whether production needs anything before the merge
(`null` → the go-ahead says **pre-merge production check: not configured**). Contract:
`${CLAUDE_PLUGIN_ROOT}/skills/release/references/release-safety-hooks.md`. `pool.checkout` and
`pool.checkin` are the repository's own commands for leasing and returning a pool checkout
(`null` → the repository's own lease protocol applies when its conventions declare a pool; otherwise there is no pool and no lease). Set both or neither: one alone is a config error (a lease nothing
could return), and both steps refuse to run. Contract:
`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/checkout-pool-commands.md`.

## Lessons store

```json
{ "lessonsDoc": ".claude/ds-lessons.md" }
```

**Write the key and stop.** The store has a single writer — the review skill, at settle time — and
its absence is a valid state for every reader and for that writer, which creates it when it has a
first lesson worth keeping. There is no setup prerequisite, so a file created here would be a second
writer producing a store with nothing in it. The format is review's to own and document; setup only
says where the file goes.

## Cited by

- `setup` SKILL.md — Phase E, the config write ("read it before writing and copy verbatim").
- `doctor` SKILL.md — §4's config audit (the profile contradictions, and the `localEnvironment`
  reasoning behind the `recreate`/`migrate` warning).
- `plan/references/delivery-profiles.md` — the `profile` key setup writes.
- `setup/references/boards-mode.md`, `build-item/references/board-placement.md` — the
  `boardPlacement` block.
- `release/references/post-deploy-check.md` — `release.postDeployCheckSkill`'s default.
- `release/references/clearance.md` — `release.clearance` and `releaseTower`.
- `release/references/release-safety-hooks.md`, `build-item/references/checkout-pool-commands.md`
  — the classify, pre-merge and pool keys' defaults.
- `ultracode-build/references/mandatory-lenses.md` — `review.mandatoryLenses`' default and example.
- `review/references/delta-re-review.md` — the local command placeholders and `localReReviewScope`.
