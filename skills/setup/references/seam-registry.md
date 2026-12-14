---
load: contract
---
# The seam registry — every hook the plugin calls, and every other config key

Generated from `schemas/seam-registry.json` by `scripts/build-config-schema.py --write`;
never edit it by hand. The same registry generates `schemas/ds-config.schema.json`, which
`${CLAUDE_PLUGIN_ROOT}/skills/doctor/scripts/validate-config.py` checks a repository's
`.claude/ds-config.json` against. Schema version: 7.18.0.

A key written `a[].b` is the field `b` of each entry in the array `a`. `since` is the first
release that carries the key, `pre-registry` for every key older than the registry, and
`unreleased` until the next release names it. Keys under a `repoLocalKeys` prefix, keys
starting with `_` and `$schema` are never reported as unknown.

## Hooks

| Key | Shape | Value | Modes | Payload | Verdict | Called by | When unset | Contract | Since |
|---|---|---|---|---|---|---|---|---|---|
| `docs.updateSkill` | skill | string or null | update, check | the delta payload as a fenced JSON block (docs-hooks.md, The delta payload) | check: PASS or FAIL with the fix; update: the pages changed and where they went | update-docs, build-item 8, doctor 7, setup G, release-steps release-docs | no documentation system registered; every docs phase reports itself skipped | `skills/release/references/docs-hooks.md` | pre-registry |
| `docs.releaseNotesSkill` | skill | string or null | publish, draft, check | the delta payload, live: true for publish | check: PASS or FAIL with the fix; publish and draft: where the note is | write-release-notes, doctor 7, setup G, release-steps release-notes | release notes cannot be requested; --release-notes reports itself unavailable | `skills/release/references/docs-hooks.md` | pre-registry |
| `docs.knowledgeBaseSyncSkill` | skill | string or null | sync, check | sync: {docsOutcome, live} as a fenced JSON block (a re-run names `sync` too); check: none (the skill checks its own preconditions) | KNOWLEDGE BASE SYNC: DONE \| CURRENT \| FAILED (plus evidence); FAILED never reverts the documentation push | sync-knowledge-base, doctor 7, release-steps release-kb-sync | no knowledge base registered: the step reports NOT CONFIGURED and the release continues | `skills/release/references/docs-hooks.md` | 3.20.0 |
| `release.postDeployCheckSkill` | skill | string or null | check, close-out | check followed by {productionBranch, mergeCommit, deployConfirmedAt} | POST-DEPLOY HEALTH: PASS \| FAIL \| NOT RUN (plus CLOSE-OUT OWED); close-out: POST-DEPLOY CLOSE-OUT: DONE \| PARTIAL | post-deploy, doctor 7, release post-deploy-check, release-steps release-close-out | the close-out reports the health check as not configured | `skills/release/references/post-deploy-check.md` | pre-registry |
| `release.classifySkill` | skill | string or null | classify | classify followed by {productionBranch, releaseSource, head} | RELEASE CLASS: LIGHT \| FULL, then a one-line reason | classify-release, doctor 7, release classify-release | RELEASE CLASS: FULL — a release is never light by default | `skills/release/references/release-safety-hooks.md` | 3.20.0 |
| `release.preMergeSkill` | skill | string or null | check | check followed by {productionBranch, releaseSource, head, pullRequest} | PRE-MERGE: CLEAR \| HOLD \| NOT RUN (plus evidence; HOLD states the action first) | pre-merge-check, doctor 7, release pre-merge-check | the go-ahead summary and the recap say: pre-merge production check: not configured | `skills/release/references/release-safety-hooks.md` | 3.20.0 |
| `release.deployApproval` | command | string or null | — | RELEASE_COMMIT in the environment | exit 0 approved and read back; 2 not waiting yet; any other exit STOPS | doctor 7, hotfix-steps deploy-approval, release-steps owner-go-ahead, release approve-deploy | the deploy runs without an approval step | `skills/release/references/docs-hooks.md` | pre-registry |
| `release.deployVerification` | command | string or null | — | RELEASE_COMMIT in the environment | exit 0 only when production serves RELEASE_COMMIT | doctor 7, hotfix-steps deploy-confirm, release confirm-deploy | the owner confirms the deploy by hand | `skills/release/references/docs-hooks.md` | pre-registry |
| `release.devDeployVerification` | command | string or null | — | RELEASE_COMMIT in the environment (the head the release merges from the source) | exit 0 deployed to the development environment; 2 not deployed yet; 1 the development deploy failed | release-steps dev-deploy-wait | the release does not wait for a development deploy | `skills/release/SKILL.md` | 3.22.0 |
| `release.clearance` | provider-or-commands | object or null | claim, status, heartbeat, release, adopt, owed, identity | each verb's own arguments appended (--wait, --short, <phase> --branch <b> --pr <n>, --force, --yes) | the verdict is stdout's first line; exit codes 0-5 per the provider contract | branch-hotfix rules, doctor 7, release-steps tower-claim, release-steps tower-hand-back | no clearance: release runs as before and nothing is claimed | `skills/release/references/clearance.md` | pre-registry |
| `claims` | provider-or-commands | object or null | claim, heartbeat, release, get, list | <kind> <key>, then the verb's options (claim: --purpose, --phase, --expiry, --takeover, --payload; heartbeat: --phase, --payload; release: --outcome; list: --kind); the holder in CLAIM_HOLDER, never on argv | stdout's first line (WON, LOST, OK, NOT HOLDER, ABSENT, FORBIDDEN, UNREACHABLE, ERROR), then the claim JSON; exit 0 won or ok, 2 lost, 4 not the holder, 1 anything else | build-item 0, claim-story, story-lifecycle, doctor 7 | no claims: build-item selects and builds exactly as before and claims nothing | `skills/build-item/references/story-claims.md` | 3.21.0 |
| `presence.command` | command | string | — | PRESENCE_EVENT (start, beat or end), PRESENCE_STATE, PRESENCE_SESSION_ID, PRESENCE_MACHINE, PRESENCE_CHECKOUT, PRESENCE_BRANCH, PRESENCE_ITEM, PRESENCE_PLUGIN_VERSION, PRESENCE_INTERVAL_MINUTES, PRESENCE_END_REASON, PRESENCE_AT (epoch milliseconds the report was queued), PRESENCE_ACTIVE_AT (epoch milliseconds of the session's last activity), PRESENCE_BUSY_SINCE (epoch milliseconds since the session has been inside one tool call or waiting on its own background work; empty when neither), PRESENCE_MACHINE_UID (this computer's own id) and PRESENCE_MACHINE_ID (its enrolled machine record in the session's organization; empty when not enrolled there), PRESENCE_UNATTENDED (1 when nobody is at the session, else empty), CLAUDE_CODE_SESSION_ID and CLAUDE_PID exported; run from the repository root through the shell. A command named here always wins over the built-in reporter | none read: the exit code is kept in the session's local record; more than 20 seconds is killed; nothing ever blocks a turn | hooks/presence.py | no command is named (no block, an empty block, or one with only intervalMinutes): the built-in reporter sends each report to DevStride with the API key the machine's DevStride connection carries, or the credential of the organization the machine is enrolled in (/devstride:machine enroll), and nothing runs with neither; a blank command, or presence set to null, runs nothing | `skills/setup/references/session-presence.md` | 3.42.0 |
| `mergeGuard.command` | command | string or null | check, banner | the mode (check or banner) appended; the hook payload on stdin (PreToolUse for check, SessionStart for banner); run from the repository root through the shell | check: runs only after every plugin rule allowed the command, once, and only for the session's own repository (the project it started in; another repository a line reaches never runs its command), and has 10 seconds; a PreToolUse deny JSON printed with exit 0 refuses it, anything else allows. banner: started beside the plugin's own reads, and each line it printed by its 20-second mark follows the plugin's banner. Everything stays inside the guard's one 25-second deadline; a failure or a timeout adds nothing and never blocks | hooks/merge-guard.py | only the plugin's own rules and banner run | `skills/setup/references/merge-guard.md` | 5.8.0 |
| `verify.typecheck` | command | string[] | — | none; run from the repository root, in array order | exit 0 passes; an error outside generated.paths fails | local-checks, push rules, setup G | push asks for a command; fast story merges stay off | `skills/build-item/references/verification-receipts.md` | pre-registry |
| `verify.typecheckCombined` | command | string or null | — | none | exit 0 passes | push rules | the verify.typecheck array is used; this legacy single command is read only when that array is absent | `skills/build-item/references/verification-receipts.md` | pre-registry |
| `verify.test` | command | string or null | — | none | exit 0 is green; red is a stop | local-checks, build-item 8, setup G | no full-suite gate; fast story merges stay off | `skills/build-item/references/verification-receipts.md` | pre-registry |
| `verify.testSingle` | command | string or null | — | <path/to/test> replaced with the file to run | exit 0 is green | ultracode-build 2, doctor 6 | the story gate widens to verify.test | `skills/build-item/references/verification-receipts.md` | pre-registry |
| `verify.lint` | command | string or null | — | none | exit 0 is green | local-checks, setup G | no lint step | `skills/build-item/references/verification-receipts.md` | pre-registry |
| `preShipChecks[].command` | command | **Required.** string | — | none; selected by the entry's when, pathGlobs and runAt (a releaseOnly entry with runAt train is selected at the release-train step, and at the release's pre-ship-release step unless it passed at the train on the same snapshot) | exit 0 is green; red blocks the pull request, the train merge or the release | pre-ship, pr 2b, release train-pre-ship, release pre-ship-release | no pre-ship checks: an explicit no-op | `skills/pr/references/pre-ship-hold.md` | pre-registry |
| `localEnvironment.create` | command | string or null | — | <name>, <base>, <branch> placeholders | exit 0 made the instance | local-environment, hotfix-steps hotfix-environment, build-item 0 | no isolated instances: the current checkout is the only environment | `skills/setup/references/config-defaults.md` | pre-registry |
| `localEnvironment.recreate` | command | string or null | — | <name> per recreateMode, <base> | exit 0 returned the instance to <base>'s schema | local-environment, hotfix-steps hotfix-environment | the hotfix environment step names the missing command and offers the manual path | `skills/setup/references/config-defaults.md` | pre-registry |
| `localEnvironment.instanceName` | command | string or null | — | none | stdout is the name of this checkout's instance | local-environment, hotfix-steps hotfix-environment | an in-place recreate with <name> stops and asks | `skills/setup/references/config-defaults.md` | pre-registry |
| `localEnvironment.seed` | command | string or null | — | <name> | exit 0 seeded the instance | local-environment, hotfix-steps hotfix-environment | nothing is seeded | `skills/setup/references/config-defaults.md` | pre-registry |
| `localEnvironment.migrate` | command | string or null | — | <name> | exit 0 migrated the instance forward | local-environment, hotfix-steps hotfix-environment | nothing is migrated | `skills/setup/references/config-defaults.md` | pre-registry |
| `localEnvironment.teardown` | command | string or null | — | <name> | exit 0 removed the instance | local-environment, hotfix-steps hotfix-environment | instances are left for the owner to remove | `skills/setup/references/config-defaults.md` | pre-registry |
| `pool.checkout` | command | string or null | — | <member> and <purpose> placeholders | exit 0 held; exit 2 not held (busy or in use); any other exit is an error; the first stdout line is quoted | lease-checkout, build-item floors | the repository's own lease protocol applies when its conventions declare a pool; otherwise there is no pool and no lease | `skills/build-item/references/checkout-pool-commands.md` | 3.20.0 |
| `pool.checkin` | command | string or null | — | <member> placeholder | exit 0 returned; any other exit is a refusal, quoted and never retried blindly | return-checkout, build-item floors | nothing is handed back | `skills/build-item/references/checkout-pool-commands.md` | 3.20.0 |
| `launcher.beforeClaim` | command | string or null | — | one JSON object on stdin: event before-claim, item, title, root, releaseUnit, mode, machine, session, checkout | the last LAUNCHER: ALLOW or LAUNCHER: HOLD <rule> line; exit 0 with neither allows; a non-zero exit, a timeout or a command that cannot start holds | build-item step 0 | nothing runs and every ticket is claimed as before | `skills/build-item/references/launcher-hooks.md` | 6.12.0 |
| `launcher.afterLanding` | command | string or null | — | one JSON object on stdin: event after-landing, item, title, target, mergeCommit, outcome, machine, session, checkout | exit 0 notified, recorded once per item and merge commit; anything else is reported and never stops the loop | build-item step 7 | nothing is told | `skills/build-item/references/launcher-hooks.md` | 6.12.0 |
| `stage.resolve` | command | string or null | — | none; run from the repository root | stdout's one line is the stage; empty means no stage; non-zero with output, or several lines, is a fault | doctor 4, setup E3, hotfix-steps hotfix-stage | no per-environment infrastructure: no stage renders and doctor reports N/A | `skills/setup/references/config-defaults.md` | pre-registry |
| `session.nameCommand` | command | string or null | — | none; run from the repository root with CLAUDE_CODE_SESSION_ID exported (the status-line payload's session id) | stdout's first line is this session's display name; any other output is ignored; a failing command or empty output means no name | setup statusline, doctor 4 | the Session segment shows only a name the status-line payload carries (a custom name or title) | `skills/setup/references/statusline-segments.md` | 3.48.0 |
| `session.titleCommand` | command | string or null | — | the prompt on stdin, cut to 8 KB (empty at session start); CLAUDE_CODE_SESSION_ID, SESSION_TITLE (the session's custom title, empty when none; a generated title never counts) SESSION_TITLE_OWNED=1 when that title is the one the hook last set on its own, and SESSION_ITEM (the item the session leased a checkout or claimed a story for) with SESSION_ITEM_TITLE (its title, once the built-in reporter has read it), each absent when unknown, exported; run through the shell from the repository root at a prompt and at session start, resume and fork, at most 3 seconds | stdout's line 1 is the title (cleaned, 64 characters at most) and an optional line 2 `replace` says a person asked for it; applied only when the session has no custom title, its custom title is the hook's own, or line 2 is `replace`; a failing command, a timeout or empty output sets nothing | hooks/session-title.py, doctor 4 | the plugin names an unnamed session after the item it is on (session.autoTitle, on by default): the item it leased a checkout or claimed a story for, else its branch's unless another session keeps that one, else the one a prompt names; a name a person gave is kept (a Fleet rename still applies) | `skills/setup/references/config-defaults.md` | 3.55.0 |
| `review.localCommand` | command | string or null | — | <context> replaced with - and the prompt on stdin; <effort>; legacy <base> | findings on stdout; a failed run is this-run degradation | review 1, review 5, doctor 6, setup G | no local CLI engine on the roster | `skills/setup/references/review-engines.md` | pre-registry |
| `review.localAssistCommand` | command | string or null | — | <context> and <effort>, as review.localCommand | advisory findings on stdout | ultracode-build 1, risk-check, doctor 6, setup G | no read-only support call | `skills/setup/references/review-engines.md` | pre-registry |
| `generated.regenCommand` | command | string or null | — | none | exit 0 regenerated the build output | push rules, ultracode-build 2 | generated files cannot be regenerated by the loop | `skills/push/SKILL.md` | pre-registry |

## Settings

| Key | Type | Allowed | Default | Meaning | Since |
|---|---|---|---|---|---|
| `profile` | string | prototype, standard, extended | extended | the delivery profile; contract: skills/plan/references/delivery-profiles.md | pre-registry |
| `profileOverrides` | object | — | — | pins one knob under the profile; operator hand-edit, never written by setup | pre-registry |
| `profileOverrides.grain` | string | — | — | overrides the profile's grain knob | pre-registry |
| `profileOverrides.specDepth` | string | — | — | overrides the profile's specDepth knob | pre-registry |
| `profileOverrides.understandReaders` | integer | — | — | overrides the profile's understandReaders knob | pre-registry |
| `profileOverrides.reviewBreadthCeiling` | string | — | — | overrides the profile's reviewBreadthCeiling knob | pre-registry |
| `profileOverrides.verificationDefault` | string | — | — | overrides the profile's verificationDefault knob | pre-registry |
| `profileOverrides.verificationGrouping` | string | — | — | overrides the profile's verificationGrouping knob | pre-registry |
| `profileOverrides.fixFloor` | string | — | — | overrides the profile's fixFloor knob | pre-registry |
| `profileOverrides.localCliEngine` | any | — | — | overrides the profile's localCliEngine knob | pre-registry |
| `profileOverrides.maxLocalReviewRounds` | integer | — | — | overrides the profile's maxLocalReviewRounds knob | pre-registry |
| `profileOverrides.storyVerify` | any | — | — | overrides the profile's storyVerify knob | pre-registry |
| `profileOverrides.perStoryPullRequest` | any | — | — | overrides the profile's perStoryPullRequest knob | pre-registry |
| `profileOverrides.releaseCiOrdering` | any | — | — | overrides the profile's releaseCiOrdering knob | pre-registry |
| `profileOverrides.reviewerRegistrationWindowMinutes` | number | — | — | overrides the profile's reviewerRegistrationWindowMinutes knob | pre-registry |
| `profileOverrides.pollTimeoutMinutes` | number | — | — | overrides the profile's pollTimeoutMinutes knob | pre-registry |
| `profileOverrides.autoRelease` | any | — | — | overrides the profile's autoRelease knob | pre-registry |
| `baseBranch` | string | — | develop | the branch work merges into and branches are cut from | pre-registry |
| `hotfixBaseBranch` | string | — | master | the production-safe branch a hotfix starts from | pre-registry |
| `protectedBranches` | string[] | — | — | branches never rebased, force-pushed or deleted; exact names or patterns | pre-registry |
| `integrationBranch` | string, null | — | `null` | one integration branch for all work; null derives one per release unit | pre-registry |
| `conventionsDoc` | string, null | — | — | the coding-standards file the build engine obeys | pre-registry |
| `lessonsDoc` | string | — | .claude/ds-lessons.md | the lessons store the review skill writes | pre-registry |
| `itemTagFormat` | string | — | [I#####] | the item tag commit messages carry | pre-registry |
| `repoLocalKeys` | string[] | — | — | dotted prefixes of keys the repository's own local skills read; keys at or under one are never reported as unknown | 3.19.0 |
| `branchNaming` | object | — | — | how branches are named | pre-registry |
| `branchNaming.pattern` | string | — | <prefix>/<MM-DD-YY>/<slug> | the branch name pattern | pre-registry |
| `branchNaming.prefixSource` | string | — | — | prose the branch skills follow to choose the prefix | pre-registry |
| `branchNaming.dateFormat` | string | — | MM-DD-YY | the date token's format | pre-registry |
| `epicIntegrationBranches` | object | — | — | per-release-unit integration branches | pre-registry |
| `epicIntegrationBranches.enabled` | boolean | — | `true` | turns integration branches on | pre-registry |
| `epicIntegrationBranches.pattern` | string | — | — | the integration branch name pattern | pre-registry |
| `epicIntegrationBranches.slugRule` | string | — | — | prose rule for the epic slug | pre-registry |
| `epicIntegrationBranches.example` | string | — | — | descriptive only: a sample integration branch name; nothing reads it | pre-registry |
| `epicIntegrationBranches.releaseTarget` | string | — | baseBranch | where a finished release unit lands; baseBranch means the base branch itself | pre-registry |
| `epicIntegrationBranches.fastStoryMerges` | object | — | — | story merges onto the integration branch without a pull request | pre-registry |
| `epicIntegrationBranches.fastStoryMerges.enabled` | boolean | — | — | decided per repository by setup | pre-registry |
| `epicIntegrationBranches.fastStoryMerges.requireLocalVerifyGreen` | boolean | — | `true` | the local gate must be green | pre-registry |
| `epicIntegrationBranches.fastStoryMerges.epicReleaseIsFirstCloudPass` | boolean | — | `true` | the release pull request is the first cloud review | pre-registry |
| `epicIntegrationBranches.fastStoryMerges.localEngines` | any | — | — | descriptive only: the expected local review roster for a fast story merge; the skills resolve behaviour from the active settings | pre-registry |
| `epicIntegrationBranches.autoRelease` | boolean, string | `true`, `false`, ask | `false` | true, false or "ask": whether a finished release unit's pull request merges unasked | pre-registry |
| `epicIntegrationBranches.earlyDraftPullRequest` | boolean | — | `false` | open a release unit's draft release pull request at its first story landing and keep it up to date at each later one, so the release takes over that draft; only where opening a draft starts no CI | 6.8.0 |
| `epicIntegrationBranches.deleteBranchAfterRelease` | boolean | — | `true` | delete the integration branch after its release | pre-registry |
| `epicIntegrationBranches.mergedStatusName` | string, null | — | Review | the status a landed story moves to, by name | pre-registry |
| `planIntegrationBranches` | object | — | — | the plan integration branch a plan marked Release scope: plan releases its epics onto | 3.30.0 |
| `planIntegrationBranches.pattern` | string | — | — | the plan integration branch name pattern (<prefix>, the date token, <plan-number>, <plan-title-slug>); unset, no plan can release as one unit | 3.30.0 |
| `planIntegrationBranches.example` | string | — | — | descriptive only: a sample plan integration branch name; nothing reads it | 3.30.0 |
| `defects` | object | — | — | where work a person postpones is parked | pre-registry |
| `defects.deferredContainerTitle` | string | — | Deferred | the title of the plan root's one deferred container | pre-registry |
| `defects.deferredContainerLegacyTitles` | string[] | — | Deferred defects | earlier container titles still matched; only adds to the built-in Deferred defects | 3.24.0 |
| `defects.rollingFollowUp` | any | — | — | **Deprecated (warn):** ignored: a finding is never filed for later any more, it is fixed, noted on the planned item that fixes it, built next as a one-off or dismissed; remove it | 6.12.0 |
| `defects.followUpPlacement` | any | — | — | **Deprecated (warn):** ignored: there are no follow-up items any more, a finding is fixed, noted on the planned item that fixes it, built next as a one-off or dismissed; remove it | 6.12.0 |
| `commitConventions` | object | — | — | commit message formats | pre-registry |
| `commitConventions.messageFormat` | string | — | — | the commit message format | pre-registry |
| `commitConventions.reviewFixFormat` | string | — | — | the review-fix commit format | pre-registry |
| `commitConventions.epicMergeFormat` | string | — | — | the story merge subject on an integration branch | pre-registry |
| `prBodyTemplate` | object | — | — | pull-request body sections | pre-registry |
| `prBodyTemplate.sections` | object[] | — | — | the body sections, in order | pre-registry |
| `prBodyTemplate.sections[].heading` | string | — | — | **Required.** the section heading | pre-registry |
| `prBodyTemplate.sections[].guidance` | string | — | — | **Required.** how to fill the section | pre-registry |
| `prBodyTemplate.noAiAttribution` | boolean | — | `true` | keeps AI attribution out of pull-request bodies | pre-registry |
| `ci` | object | — | — | CI facts the loop reads | pre-registry |
| `ci.workflowGlobs` | string[] | — | — | the workflow files the CI checks read | pre-registry |
| `ci.draftGateCondition` | string | — | github.event.pull_request.draft == false | the expression every pull-request job gates on | pre-registry |
| `ci.gateJobName` | string, null | — | `null` | the job proving the ready-flip released CI | pre-registry |
| `ci.expectedRunsPerPullRequest` | integer | >= 0 | `1` | executed runs per workflow per pull request | pre-registry |
| `ci.freezeBaseWhileReleasePrReady` | any | — | — | **Deprecated (warn):** ignored since 3.8.0 whatever its value; remove it | pre-registry |
| `preShipChecks` | object[] | — | — | slow suites run locally at the ship boundary | pre-registry |
| `preShipChecks[].name` | string | — | — | the check's name | pre-registry |
| `preShipChecks[].when` | string | perPr, releaseOnly, always | — | **Required.** when the check runs; an entry without it is never selected by pr or release | pre-registry |
| `preShipChecks[].pathGlobs` | string[] | — | — | the paths that select the check | pre-registry |
| `preShipChecks[].timeoutNote` | string | — | — | surfaced before the check runs | pre-registry |
| `preShipChecks[].onlyWhenTouched` | boolean | — | — | a releaseOnly check runs only when the release touches its pathGlobs | pre-registry |
| `preShipChecks[].rerunAtMerge` | boolean | — | — | under release.clearance.scope merge-and-deploy, a releaseOnly check that passed before the tower claim runs again (pre-ship release run --only) at every re-claim and just before the merge, for a check whose result can lapse while the release waits (a sign-in); only valid with when releaseOnly, never with runAt | 3.61.0 |
| `preShipChecks[].runAt` | string | train | — | a releaseOnly check with runAt train runs on the release-train snapshot before the train merges (outside release clearance under release.clearance.scope cut-to-deploy), and is not repeated at the release's pre-ship-release step when it passed there on the same snapshot; only valid with when releaseOnly, never with onlyWhenTouched | 3.28.0 |
| `preCommitWiringChecks` | array | — | — | repository-specific wiring assertions | pre-registry |
| `verify` | object | — | — | the verification commands | pre-registry |
| `verify.testDir` | string | — | — | where tests live | pre-registry |
| `verify.skipDuringStoryBuilds` | object[] | — | — | slow cloud suites deferred during story builds; each needs a matching CI job | pre-registry |
| `verify.skipDuringStoryBuilds[].name` | string | — | — | **Required.** the suite's display name | pre-registry |
| `verify.skipDuringStoryBuilds[].alwaysRunWhenBase` | string[] | — | — | branch roles (baseBranch, productionBranch) where the suite always applies, paths irrelevant | pre-registry |
| `verify.skipDuringStoryBuilds[].manualTriggerLabel` | string | — | — | the label that requests the suite by hand; the workflow reacts only to it | pre-registry |
| `verify.skipDuringStoryBuilds[].runWhenChangedPaths` | string[] | — | — | globs matched against the complete final diff, both sides of renames | pre-registry |
| `verify.skipDuringStoryBuilds[].ciChecksByBase` | object | — | — | **Required.** required check names per branch role; a role with no mapping requires nothing there | pre-registry |
| `verify.skipDuringStoryBuilds[].ciChecksByBase.baseBranch` | string[] | — | — | check names required on pull requests into the base branch | pre-registry |
| `verify.skipDuringStoryBuilds[].ciChecksByBase.productionBranch` | string[] | — | — | check names required on pull requests into the production branch | pre-registry |
| `generated` | object | — | — | generated build output | pre-registry |
| `generated.paths` | string[] | — | — | paths of generated files | pre-registry |
| `generated.toleratedTypeErrors` | array | — | — | type errors tolerated in generated files | pre-registry |
| `hierarchyRoles` | object, null | — | — | which work types are leaves and release units; null reads as absent | pre-registry |
| `hierarchyRoles.leaf` | string[] | — | — | the one-day leaf work types | pre-registry |
| `hierarchyRoles.releaseUnit` | string | — | — | the release-unit work type | pre-registry |
| `review` | object | — | — | review engines and the CI hold | pre-registry |
| `review.localReviewerName` | string | — | — | the name local findings are attributed to | pre-registry |
| `review.localEffort` | object | — | — | the <effort> tier per round kind | pre-registry |
| `review.localEffort.initial` | string | — | — | the first full round's tier | pre-registry |
| `review.localEffort.followUp` | string | — | — | an ordinary follow-up's tier | pre-registry |
| `review.localEffort.safety` | string | — | — | a P1 or serious-P2 fix check's tier | pre-registry |
| `review.localReReviewScope` | string | — | — | "full" pins every follow-up to the whole diff | pre-registry |
| `review.automatedReviewers` | object[] | — | — | cloud reviewers requested on pull requests | pre-registry |
| `review.automatedReviewers[].name` | string | — | — | **Required.** the reviewer's display name | pre-registry |
| `review.automatedReviewers[].how` | string | requested_reviewer | — | **Required.** how the reviewer is requested; requested_reviewer (a bot through GraphQL by its node id) is the one mechanism the review flow implements | pre-registry |
| `review.automatedReviewers[].bot` | string | — | — | **Required.** the reviewer's bot login | pre-registry |
| `review.automatedReviewers[].value` | string | — | — | **Required.** the identifier the request uses | pre-registry |
| `review.automatedReviewers[].graphqlBotId` | string | — | — | **Required.** the bot's GraphQL node id | pre-registry |
| `review.automatedReviewers[].baseBranches` | string[] | — | — | exact base branches the reviewer is requested on | pre-registry |
| `review.automatedReviewers[].requestPolicy` | string | — | — | every-round (also any other value) or final-head | pre-registry |
| `review.openPullRequestsAsDraft` | boolean | — | — | open pull requests as drafts | pre-registry |
| `review.readyForReviewReleasesCi` | boolean | — | — | marking a draft ready starts CI | pre-registry |
| `review.ciHeldUntilReviewSettled` | boolean | — | — | CI waits for review to settle | pre-registry |
| `review.pollTimeoutMinutes` | number | > 0 | — | the upper bound on waiting for a registered cloud reviewer | pre-registry |
| `review.adaptiveReviewerWait` | boolean | — | `true` | bound the wait by learned reviewer latency | pre-registry |
| `review.resolveAddressedThreads` | boolean | — | — | resolve each addressed review thread | pre-registry |
| `review.notifyWhenSettled` | boolean | — | — | notify when a standalone review settles | pre-registry |
| `review.mandatoryLenses` | object[] | — | — | path-selected review lenses | pre-registry |
| `review.mandatoryLenses[].name` | string | — | — | **Required.** the lens name | pre-registry |
| `review.mandatoryLenses[].paths` | string[] | — | — | **Required.** anchored globs that select the lens | pre-registry |
| `review.mandatoryLenses[].question` | string | — | — | **Required.** the question the lens's finder answers | pre-registry |
| `review.mandatoryLenses[].stage` | string | story, release, both | both | where the lens runs: the story's own checks, the release pull request's review, or both; a lens is never skipped where the other stage is not sure to run it; contract: skills/ultracode-build/references/mandatory-lenses.md | 6.12.0 |
| `review.budget` | object, null | — | — | the team's review budget: once it is spent with a serious finding still open, the review stops and asks the owner, the release held; null or absent: no budget; contract: skills/review/references/review-bar.md | 6.12.0 |
| `review.budget.cycles` | integer | >= 1 | — | the review cycles a run may spend before a still-open serious finding goes to the owner | 6.12.0 |
| `review.budget.minutes` | integer | >= 1 | — | the minutes a review may spend before a still-open serious finding goes to the owner | 6.12.0 |
| `release` | object | — | — | production release settings | pre-registry |
| `release.productionBranch` | string | — | master | the production release target | pre-registry |
| `release.holdTimeZone` | string | — | UTC | the IANA time zone a release hold's date is read in ("America/Chicago") | 3.36.0 |
| `release.holdChecks` | object | each value any | — | named checks a hold line can wait on ("Release hold: until check <name> passes", or a Start hold): each name maps to {command, passLine, timeoutSeconds?}; the check passes when the command exits 0 and its last line of output is passLine, and anything else holds | 6.8.0 |
| `release.releaseSource` | string | — | develop | the branch promoted in a release | pre-registry |
| `release.promotion` | object | — | — | the promotion workflow's settings, used under release.clearance.scope single-hop (which is what turns promotion on): a commit already on the release source is merged into the production branch through the repository's promotion workflow and a pull request it opens and merges, instead of a second reviewed pull request; absent: no promotion workflow, and scope single-hop is a config error; contract: skills/release/references/promotion.md | 7.18.0 |
| `release.promotion.workflow` | string | — | promote-production.yaml | the promotion workflow's file under .github/workflows, which the release dispatches on the release source | 7.18.0 |
| `release.promotion.tokenSecret` | string | — | PROMOTION_TOKEN | the Actions secret (a repository or organization secret, or with release.promotion.environment that environment's secret) holding the token the promotion workflow opens and merges its pull request into the production branch with: the token of an identity whose merge the production branch's rules let through (an administrator); never the workflow's own token, whose merge starts no deploy | 7.18.0 |
| `release.promotion.environment` | string, null | — | `null` | the GitHub environment the promotion workflow's merging job runs in: it holds the token (release.promotion.tokenSecret) as an environment secret and admits only the release source, so a changed copy of the workflow on another branch cannot read the token; null: the token is a repository or organization secret, which a workflow pushed to any branch can read, and doctor warns | 7.18.0 |
| `release.promotion.devDeployWaitMinutes` | integer | >= 0, <= 80 | `45` | how long the promotion workflow waits for the development environment to serve the release commit (release.devDeployVerification) before it refuses; at most 80, inside the workflow's 90-minute check job | 7.18.0 |
| `release.promotion.testedTreeScript` | string, null | — | `null` | a shell command, run with RELEASE_COMMIT, that exits 0 when the release commit's files were tested; checked once the commit is known as the merge of a release-train snapshot's (or the production sync's) pull request into the release source; null: that merge must hold its head's files, with every check the production branch requires finished on that head (skipped only in a workflow run that succeeded) and at least one a success | 7.18.0 |
| `release.autoDeployOnMerge` | string, null | — | — | one plain-English sentence on what merging to production does | pre-registry |
| `release.releaseBranchPattern` | string | — | — | cut each release as its own protected branch | pre-registry |
| `release.releaseBranchFixExclusions` | string[] | — | — | paths a fix on a release branch may not touch | pre-registry |
| `release.migrationRenumber` | object, null | — | — | allow a migration renumber forced by merging the source into the train snapshot; null reads as absent | 3.22.0 |
| `release.migrationRenumber.sqlGlobs` | string[] | — | — | migration files a renumber may delete and re-add under a new name | 3.22.0 |
| `release.migrationRenumber.metaGlobs` | string[] | — | — | migration metadata files a renumber may change | 3.22.0 |
| `release.syncWorkflow` | string | — | — | the workflow syncing production into the source | pre-registry |
| `release.mergeTrainBeforeCut` | boolean | — | `false` | merge the release train into the source before each cut | pre-registry |
| `release.autoStart` | object | — | — | releases that start themselves under a one-winner release-train claim; contract: skills/release/references/auto-start.md | 3.29.0 |
| `release.autoStart.enabled` | boolean | — | `false` | a train landing or a finished release starts the next release; needs a claims block | 3.29.0 |
| `release.coordination` | object | — | — | sessions say what they are about to ship (claim kind ship-intent), so every other session and the owner can see it; contract: skills/build-item/references/ship-intent.md | 3.65.0 |
| `release.coordination.enabled` | boolean | — | `true` | declare what this session is building, reviewing or landing; needs a claims block, without one nothing is declared | 3.65.0 |
| `release.coordination.peerWaitMinutes` | integer | >= 0, <= 120 | `15` | the most a starting release waits for work a peer session says is nearly ready and heading for the release train, fixed when the release starts and never extended; 0: never wait; contract: skills/release/references/ship-plan.md | 3.67.0 |
| `release.backstop` | object | — | — | start a release when work on the release train has waited too long and nothing is releasing it; contract: skills/release/references/backstop.md | 3.45.0 |
| `release.backstop.mode` | string | off, shadow, live | off | off: no check; shadow: record what the backstop would start and change nothing; live: start the release (only after shadow results were checked); needs a claims block | 3.45.0 |
| `release.backstop.maxWaitMinutes` | integer | >= 15, <= 1440 | `120` | how long the oldest landing on the train may wait, by its committer time, before the backstop starts a release; at most a day, the longest a claim can live | 3.45.0 |
| `release.estimates` | object | — | — | honest estimates of when landed work will be live: a measured range after landing, never a clock time before; contract: skills/release/references/estimates.md | 3.46.0 |
| `release.estimates.deployMinutes` | integer | >= 0, <= 1440 | `0` | minutes from the production merge to live, added to both ends of every estimate range and to a score read from git | 3.46.0 |
| `release.lightRelease` | object | — | — | rules for a light release (one the classify skill calls LIGHT) | 3.29.0 |
| `release.lightRelease.standingYes` | boolean | — | `false` | the owner's standing yes: a light release identical to its reviewed train merges and deploys without an in-the-moment yes; contract: skills/release/references/auto-start.md | 3.29.0 |
| `release.fullRelease` | object | — | — | the owner's written standing yes for releases of any class with every gate green; contract: skills/release/references/auto-start.md | 3.37.0 |
| `release.fullRelease.standingYes` | boolean | — | `false` | a release with every gate green, at its reviewed head, and every migration it carries approved by content, merges and deploys without an in-the-moment yes | 3.37.0 |
| `release.fullRelease.ownerDecision` | string | — | — | YYYY-MM-DD: the day the owner wrote the yes, quoted on every merge it makes; absent or invalid: the route asks | 3.37.0 |
| `release.fullRelease.migrationGlobs` | string[] | — | — | the migration files (branch-patterns.md globs); each one a release adds or changes needs an approval; absent or empty: the route asks | 3.37.0 |
| `release.fullRelease.approveBeforeJoining` | boolean | — | `true` | ask the owner about a new or changed migration before the work joins the release train or the base branch, read from the base branch's committed config; the release's own check still asks about anything unapproved it carries; needs standingYes and migrationGlobs; contract: skills/release/references/migration-approval.md | 3.66.0 |
| `release.fullRelease.approvedMigrations` | array | — | — | the owner's migration approvals by content: {blob, path, item, approved}, each added on the owner's own yes | 3.37.0 |
| `release.productionReview` | object | — | — | review-once economy for the production pull request | pre-registry |
| `release.productionReview.reviewIdenticalTree` | boolean | — | — | false skips re-reviewing a tree already reviewed | pre-registry |
| `release.productionReview.highRiskPaths` | string[] | — | — | high-risk paths: never a small train fix; the one pass on an identical tree when highRiskEngine is set | pre-registry |
| `release.productionReview.highRiskEngine` | string | — | — | the engine for one pass over highRiskPaths on an identical tree; absent: no pass | pre-registry |
| `release.clearance.provider` | string | github, devstride | — | **Required.** the built-in provider: github (a custom git ref) or devstride (a DevStride claim) | pre-registry |
| `release.clearance.ref` | string | — | refs/clearance/release | the custom ref holding the clearance | pre-registry |
| `release.clearance.staleMinutes` | number | — | `20` | heartbeat age that makes a clearance stale | pre-registry |
| `release.clearance.waitMinutes` | number | — | `180` | how long claim --wait polls | pre-registry |
| `release.clearance.phaseBudgetMinutes` | any | — | — | phase to minutes; a bad value is ignored with a status warning | pre-registry |
| `release.clearance.scope` | string | release, cut-to-deploy, merge-and-deploy, single-hop | release | how long a release holds clearance: release (claim before the train, hand back after the post-deploy check), cut-to-deploy (claim at the cut, hand back once the deploy is confirmed; the check then runs as owed work and gates the next release's merge) or merge-and-deploy (cut-to-deploy, but the tower is claimed only for the merge and the deploy: no cut while another release pull request is open into production, the release cut on top of the one ahead's merge, its pre-ship, dev-deploy and pre-merge checks run outside the tower with a check stamp verified at the claim and just before the merge, and the tower handed back at deploy-confirmed; since 3.61.0) or single-hop (one pull request per release: the release pull request is the train's, into the release source, merged under the tower; once the staging deploy serves its merge commit and the owner's yes or the standing yes is given, the promotion workflow, release.promotion, opens a pull request from that same commit into the production branch and merges it as a merge commit holding exactly its files, with no reviewed pull request into production; the tower handed back at deploy-confirmed) | 3.27.0 |
| `release.clearance.credentialsFile` | string | — | — | a KEY=VALUE file holding the DevStride API credentials for the devstride provider; must not be readable by group or others; needed only where neither the environment nor the machine's DevStride connection carries the key | 3.21.0 |
| `release.clearance.stuckAlert` | object, null | — | — | opt in to a stuck-release alarm: while this machine holds the clearance, its keeper opens (or comments on) one GitHub issue titled for the repository, once per phase that runs past its budget; absent or null, nothing is raised | 6.1.0 |
| `release.clearance.stuckAlert.label` | string | — | — | **Required.** the label the stuck-release issue carries and is found by | 6.1.0 |
| `release.clearance.commands` | object | — | — | **Required.** a provider the repository supplies | pre-registry |
| `release.clearance.commands.claim` | string | — | — | **Required.** the claim command | pre-registry |
| `release.clearance.commands.status` | string | — | — | **Required.** the status command | pre-registry |
| `release.clearance.commands.heartbeat` | string | — | — | **Required.** the heartbeat command | pre-registry |
| `release.clearance.commands.release` | string | — | — | **Required.** the release command | pre-registry |
| `release.clearance.commands.adopt` | string | — | — | **Required.** the adopt command | pre-registry |
| `release.clearance.commands.owed` | string | — | — | the optional owed command | pre-registry |
| `release.clearance.commands.identity` | string | — | — | the optional identity command: this session's holder, alone, for a program to read; absent, the built-in identity answers with the same rule | 4.16.0 |
| `claims.provider` | string | devstride | — | **Required.** the built-in provider: the agent's own DevStride MCP connection | 3.21.0 |
| `claims.expiryMinutes` | object | each value integer, 1..1440, else warned and the default stands | — | kind to minutes a claim lives without a heartbeat; an unset story takes 240, release-train 30, ship-intent 20, any other kind the server's default; the release permit's own claim expires at release.clearance.staleMinutes, not here | 3.21.0 |
| `claims.commands` | object | — | — | **Required.** a claims store the repository supplies | 3.21.0 |
| `claims.commands.claim` | string | — | — | **Required.** the claim command | 3.21.0 |
| `claims.commands.heartbeat` | string | — | — | **Required.** the heartbeat command | 3.21.0 |
| `claims.commands.release` | string | — | — | **Required.** the release command | 3.21.0 |
| `claims.commands.get` | string | — | — | the optional get command | 3.21.0 |
| `claims.commands.list` | string | — | — | the optional list command | 3.21.0 |
| `workflows` | object, null | — | — | the master switch for what a workflow run tells DevStride (`workflows.conversation` narrows the conversation alone). On (the key absent, or an object): before a run starts the agent asks DevStride which workflow applies to the item (`get_workflow_for_item`), and the step runner keeps the run's history, one event for each thing that happens, and sends it itself with the machine's own DevStride key, so the agent forwards nothing. null switches both off for the repository, and the machine variable DEVSTRIDE_WORKFLOWS=0 for one machine: nothing is asked, kept or sent, and every run uses the built-in workflow. Sending never stops a step: history DevStride cannot take yet waits in a file beside the run's state and goes later | 4.1.0 |
| `workflows.provider` | any | — | — | **Deprecated (warn):** ignored: the step runner sends a run's history itself, with the machine's own DevStride key; remove it | 4.1.0 |
| `workflows.commands` | any | — | — | **Deprecated (warn):** ignored: no report command is run any more, the step runner sends a run's history itself; remove it | 4.1.0 |
| `workflows.conversation` | boolean | — | `true` | the repository's own switch for a run's conversation alone. false keeps what was asked, the model's replies and its tool calls on the machine while the run's steps still report; the machine variable DEVSTRIDE_WORKFLOW_CONVERSATION=0 does the same for every repository on one machine. It only narrows: true or absent, the conversation is sent only when DevStride answers that the organization keeps agent conversations | 7.10.0 |
| `workflowRunners` | object | each value any | — | the commands and other agents a workflow's own steps (custom@1) may be run by, each a name mapped to `kind` (command or agent), `command` (the text run in the checkout's top folder, the step's payload as JSON on its input; its last `STEP: PASS`, `FAIL` or `HOLD` line decides, a non-zero exit fails), `timeoutSeconds` (1 to 3600, default 600) and an optional `summary`. A workflow names a runner, never a command: a name not listed here, or listed with the other kind, is refused when the run starts. Absent: no step runs a command or an agent | 6.9.0 |
| `agentModels` | object | — | — | the model and effort each kind of step agent runs on, for every workflow run in the repository: `routine` (the steps that follow a set procedure) and `judgement` (the late steps that weigh evidence or write for a person). Absent: the step agents' own defaults (a smaller model for routine steps, the session's own for judgement). The runner hands the choice to the driver on each step it starts an agent for, and records the model and effort each step's `done` reports | 6.9.0 |
| `agentModels.routine` | object | each value any | — | the routine step agent's `model` (a model name the agent tool accepts, such as sonnet or haiku) and `effort` (low, medium, high, xhigh or max); either may be left out | 6.9.0 |
| `agentModels.judgement` | object | each value any | — | the judgement step agent's `model` and `effort`, as for routine | 6.9.0 |
| `consequenceNotices` | object | — | — | the notice build-item posts on an item whose change could add billable infrastructure, remove something callers use, remove someone's access or break a published interface; absent means on, with the four default categories, notifying the item's author | 3.41.0 |
| `consequenceNotices.enabled` | boolean | — | `true` | false posts no notice and repeats none | 3.41.0 |
| `consequenceNotices.notify` | string[] | — |  | DevStride users (name, username or email) mentioned on every notice beside the item's author | 3.41.0 |
| `consequenceNotices.categories` | object[] | — |  | the repository's own categories, added to the four defaults | 3.41.0 |
| `consequenceNotices.categories[].id` | string | — | — | **Required.** lower-case words joined by hyphens, unique, never a default's id | 3.41.0 |
| `consequenceNotices.categories[].title` | string | — | — | **Required.** the notice's heading for a finding, one line of at most 80 characters | 3.41.0 |
| `consequenceNotices.categories[].means` | string | — | — | **Required.** what counts, in plain words; the agent judges the diff against it | 3.41.0 |
| `publishedData` | object[] | — |  | the files this repository's consumers read (an API's schema, a site's data). A change touching one lands only once its test passed on the commit that lands and a notice to its owner is recorded on the item (merge-story's published-data gate); absent or empty: no gate | 6.12.0 |
| `publishedData[].name` | string | — | — | **Required.** the declaration's name, unique, 1 to 80 letters, digits, spaces, dots, hyphens or underscores | 6.12.0 |
| `publishedData[].paths` | string[] | — | — | **Required.** repository-relative paths: one ending in / is a folder and covers every file under it, any other is that one file; never a pattern | 6.12.0 |
| `publishedData[].test` | string | — | — | **Required.** the command, run in the repository's top folder, that proves what consumers see; exit 0 passes | 6.12.0 |
| `publishedData[].proves` | string | — | — | **Required.** what the test proves, in plain words, for the notice the owner reads | 6.12.0 |
| `publishedData[].owner` | string | — | — | **Required.** the DevStride user (name, username or email) notified on the item before the change lands | 6.12.0 |
| `activeAgents` | object, null | — | — | the Active Agents board and tag; absent or null means the plugin writes nothing to DevStride for this feature (doctor and setup still look for the board, read-only) | 3.25.0 |
| `activeAgents.boardId` | string, null | — | `null` | the board plan roots are placed on; null until /devstride:setup agents adopts or creates it, and build-item places no root meanwhile | 3.25.0 |
| `activeAgents.tagName` | string | — | agent active | the tag that marks a root an agent is working under, allowed on every plan-root type | 3.25.0 |
| `activeAgents.tagColor` | string | gray-medium-dark, red, pink, orange, yellow, lime, green, teal, blue, blue-medium, purple | green | the tag's colour | 3.25.0 |
| `activeAgents.staleMinutes` | integer | >= 1 | `20` | minutes a plan claim lives after each pickup; each renewal by the session reporter then sets the reporter's own expiry from its reporting interval, and once the claim lapses the server takes the tag off | 3.25.0 |
| `activeAgents.rootLevel` | string, null | — | `null` | the work type whose nearest item above a picked-up item is its plan on the board (matched case-insensitively); null means the level directly above the release unit | 3.56.0 |
| `activeAgents.commands` | any | — | — | **Deprecated (warn):** ignored: the build loop claims the plan through the session's own DevStride connection and the server sets the tag; remove it | 3.25.0 |
| `boardPlacement` | object, null | — | — | where each kind of item goes when work on it starts; absent or null means nothing is placed, a one-off's board is asked, and personal rules are ignored (/devstride:setup boards writes it) | 3.62.0 |
| `boardPlacement.rules` | array | — | — | **Required.** ordered rules, first match wins: { name?, match?: { workType?, team?, tag?, customField?, under? }, place: { board } \| { cycleFolder } \| { none: true } }; a contributor's personal rules file is read before them | 3.62.0 |
| `boardPlacement.homeSweep` | boolean | — | `false` | true (with an activeAgents block): once per plan-mode build-loop run, every item of a work type with a home board (a rule placing that type alone on one board) that sits on no board is moved to it; false or absent: only a finished plan coming off the Active Agents board goes home | 6.0.0 |
| `presence` | object, null | — | — | how every session reports its live status (session start, prompts, tool uses and finished turns, throttled; a keeper every intervalMinutes; session end). Absent, empty or without a command: the built-in reporter sends each report to DevStride with the API key the machine's DevStride connection carries (or the credential of the organization the machine is enrolled in, /devstride:machine enroll; nothing runs with neither). With a command: the repository's own command runs instead and decides what a report means. null: off for this repository, the built-in reporter and any command alike; a blank command also runs nothing. DEVSTRIDE_PRESENCE=0 in the environment switches a whole machine off | 3.42.0 |
| `presence.intervalMinutes` | integer | 1..60, else warned and the default stands | — | minutes between the keeper's beats while the session's process lives; default 5 when the block names a command, 1 for the built-in reporter; a value outside 1 to 60 is ignored with a warning and reads as that default | 3.42.0 |
| `machineBudget` | object, null | — | — | this machine's capacity budget, obeyed by every session on it (skills/build-item/scripts/machine_budget.py, skills/build-item/references/machine-budget.md): heavy checks wait for a slot, a build loop waits before starting work while the machine has too many agent sessions or too little free memory, and the budget and any waiting reason show on the Agent Fleet. A machine's own machine-budget.json in the plugin's configuration folder, with the same keys, wins key by key and is a budget on its own. Absent or null, with no such file: nothing waits and nothing is reported | 6.12.0 |
| `machineBudget.heavyChecks` | integer | >= 1, <= 1000 | — | heavy checks (the local gate's commands) that run at once on this machine, across every repository and session; the next waits in arrival order and says who holds the slot. Absent: no slot limit | 6.12.0 |
| `machineBudget.maxSessions` | integer | >= 1, <= 1000 | — | live agent sessions on this machine that may start work: the oldest are admitted, a newer build loop waits at its start until one ends. Counted from the session reporter's records, so with session reporting off it holds nothing back. Absent: no session limit | 6.12.0 |
| `machineBudget.minFreeMemoryMB` | integer | >= 0 | — | free memory in MB below which new work (a heavy check, a build loop's start) waits; read on macOS and Linux, never holding anything back where it cannot be read. Absent: no floor | 6.12.0 |
| `mergeGuard` | object, null | — | — | the merge guard (hooks/merge-guard.py): before a shell command runs, it refuses pushes and merges into the base and production branches by hand, force-pushes and deletions of protected branches, and gh pr merge, ready, create and api calls that break the release rules; at session start it says where the branch lands. It runs in a repository with a .claude/ds-config.json, judging each command by the configuration of the repository it runs in; the base and production rules hold on their defaults, a rule whose key has no default and is unset is off, and it fails open. null switches it off, as enabled false does | 5.8.0 |
| `mergeGuard.enabled` | boolean | — | `true` | false switches the merge guard off for this repository: no check and no banner. DEVSTRIDE_MERGE_GUARD=0 in the environment switches a whole machine off, DEVSTRIDE_MERGE_GUARD_BANNER=0 only the banner | 5.8.0 |
| `mergeGuard.ignoredRepositories` | string[] | — | — | owner/repo names, matched without regard to case against the repository GitHub reports for a pull request, whose gh pr merge and gh pr ready the guard does not judge (they have their own branches and rules) | 5.8.0 |
| `mergeGuard.trainAdvisoryChecks` | string[] | — | — | check names that are advice on a pull request into the release train: a failure of one never holds gh pr ready there (the release-tower check never holds it anywhere). Into the base or production branch they still hold it | 5.8.0 |
| `release.docsRepo` | any | — | — | **Deprecated (error):** retired pre-1.0 shape the release skill never acts on; run /devstride:setup docs to migrate it into the docs block | pre-registry |
| `releaseTrain` | object, null | — | — | one long-lived branch one-off work batches on; null reads as absent | pre-registry |
| `releaseTrain.branch` | string | — | — | the train's branch | pre-registry |
| `releaseTrain.fastMerges` | boolean | — | `false` | a one-off merges onto the train without its own pull request | pre-registry |
| `releaseTrain.smallFixes` | object, null | — | — | limits under which a fast one-off is a small fix and skips its own local review pass; null reads as absent | 3.23.0 |
| `releaseTrain.smallFixes.maxFiles` | integer | >= 1 | — | **Required.** at most this many changed files | 3.23.0 |
| `releaseTrain.smallFixes.maxChangedLines` | integer | >= 1 | — | **Required.** at most this many changed lines, added plus removed | 3.23.0 |
| `releaseTrain.lateArrivals` | string | restart, offer | offer | restart: a one-off landing during the train's review restarts that review over the whole snapshot; offer: it joins only on the owner's word | 3.23.0 |
| `releaseTrain.reviewEveryLanding` | boolean | — | `false` | true: every train one-off, small or not, lands only with a settled LOCAL-FULL review receipt (sized to the change), and the train's pull request reviews only what no receipt covers | 3.61.0 |
| `supportTrain` | object, null | — | — | the old name of releaseTrain, still read when releaseTrain is absent (doctor notes it; both together is an error) | 3.22.0 |
| `supportTrain.branch` | string | — | — | the old name of releaseTrain.branch | 3.22.0 |
| `supportTrain.fastMerges` | boolean | — | — | the old name of releaseTrain.fastMerges | 3.22.0 |
| `supportTrain.smallFixes` | object, null | — | — | limits under which a fast one-off is a small fix and skips its own local review pass; null reads as absent (the old name, read when releaseTrain is absent) | 3.23.0 |
| `supportTrain.smallFixes.maxFiles` | integer | >= 1 | — | **Required.** at most this many changed files (the old name, read when releaseTrain is absent) | 3.23.0 |
| `supportTrain.smallFixes.maxChangedLines` | integer | >= 1 | — | **Required.** at most this many changed lines, added plus removed (the old name, read when releaseTrain is absent) | 3.23.0 |
| `supportTrain.lateArrivals` | string | restart, offer | offer | restart: a one-off landing during the train's review restarts that review over the whole snapshot; offer: it joins only on the owner's word (the old name, read when releaseTrain is absent) | 3.23.0 |
| `releaseTower` | object | — | — | the release-tower check's settings | pre-registry |
| `releaseTower.overrideLabel` | string | — | release-tower-override | the label passing an owner-approved pull request | pre-registry |
| `releaseTower.hotfixPattern` | string | — | */hotfix/** | heads never held | pre-registry |
| `docs` | object | — | — | documentation hooks | pre-registry |
| `docs.updateOnEpicRelease` | boolean | — | `false` | update docs after each epic release | pre-registry |
| `plugin` | object | — | — | plugin update behaviour | pre-registry |
| `plugin.updateCheck` | boolean | — | `true` | check for a newer release at session start | pre-registry |
| `plugin.autoUpdate` | boolean | — | `true` | update a repository-bound install at session start | pre-registry |
| `plugin.pin` | string, null | — | `null` | a version this repository holds at; DevStride's catalog holds only the versions published to it, and none is backfilled: a pin on one it does not hold (released before the catalog, or one whose publish failed) cannot be taken from it, so change the pin to a version it holds | pre-registry |
| `plugin.channel` | string | latest, stable | — | the release channel this repository takes: latest (every release as it is published) or stable (the newest release published at least a week before); absent, the machine's DEVSTRIDE_PLUGIN_CHANNEL decides, else whatever the machine follows. A checkout asking for another channel than the machine follows is held by the plugin's update and told the one command that switches the machine | 6.10.0 |
| `plugin.minVersion` | string | — | — | the oldest plugin release this repository's releases may run: a release clearance claim or adoption from an older running plugin is refused; absent, nothing is checked | 6.1.0 |
| `session` | object, null | — | — | session job classes and the session's display name; null reads as absent | pre-registry |
| `session.autoTitle` | boolean | — | `true` | with no session.titleCommand, name an unnamed session after the item it is on; false: the plugin names no session on its own | 7.16.0 |
| `session.jobClassGate` | boolean | — | `true` | block mixing authoring and execution in one session | pre-registry |
| `sessionModels` | object | — | — | the model and effort a session is expected to run, per role; contract: skills/plan/references/session-models.md | 3.51.0 |
| `sessionModels.check` | boolean | — | `true` | compare the session with the expected model and effort when a planning or build skill starts; false switches it off | 3.51.0 |
| `sessionModels.planning` | object | — | — | what the planning skills expect | 3.51.0 |
| `sessionModels.planning.model` | string | — | fable | a model alias (optionally with [1m]) or a full claude-… id | 3.51.0 |
| `sessionModels.planning.effort` | string | low, medium, high, xhigh, max | high | the effort level | 3.51.0 |
| `sessionModels.runner` | object | — | — | what the build runner (build-item, ultracode-build) expects | 3.51.0 |
| `sessionModels.runner.model` | string | — | opus | a model alias (optionally with [1m]) or a full claude-… id | 3.51.0 |
| `sessionModels.runner.effort` | string | low, medium, high, xhigh, max | high | the effort level | 3.51.0 |
| `needsYou` | object | — | — | the Needs-you list: where an unattended run queues a question only the owner can answer; contract: skills/build-item/references/needs-you.md | 3.52.0 |
| `needsYou.label` | string | — | — | the tracker tag that marks an item with an open question; absent means the feature is off and every skill stops and asks as before | 3.52.0 |
| `needsYou.view` | string | — | — | the saved view that shows the tagged items, a URL or a name; only ever quoted to people | 3.52.0 |
| `needsYou.fallbackItem` | string | — | — | the item number a question that belongs to no item (a release, a machine problem) is queued on | 3.52.0 |
| `drillSessions` | object, null | — | — | throwaway test sessions this repository starts on purpose (drills that check its agent tracking, for example): each runs in a Claude Code folder of its own, so none appears in the person's Claude Code, signed in with a long-lived token the person makes once per machine; absent or null means none, and setup and doctor say nothing about it; contract: skills/setup/references/drill-sessions.md | 4.4.0 |
| `drillSessions.tokenFile` | string | — | — | the file that holds that token, owner-only: an absolute or ~ path outside every repository; written only by the person's own `drill-token.py make`, never by an agent | 4.4.0 |
| `localEnvironment` | object, null | — | — | this repository's isolated local instances; null reads as absent | pre-registry |
| `localEnvironment.recreateMode` | string, null | inPlace, newInstance, `null` | `null` | which shape recreate is | pre-registry |
| `pool` | object, null | — | — | the repository's checkout-pool commands, set both or neither (one alone is an error); null reads as absent; contract: skills/build-item/references/checkout-pool-commands.md | 3.20.0 |
| `launcher` | object, null | — | — | an outside launcher's two commands, run before the build loop claims a ticket and after one lands; the commands come only from this file; null reads as absent; contract: skills/build-item/references/launcher-hooks.md | 6.12.0 |
| `launcher.timeoutSeconds` | integer | >= 1, <= 540 | `60` | how long either launcher command may run before it is stopped (a stopped before-claim command holds the ticket) | 6.12.0 |
| `localEnvironment.instanceBoundTo` | string | none, directory, branch | none | what the tooling keys an instance on | pre-registry |
| `localEnvironment.fetchOnSessionStart` | boolean | — | `false` | a bounded fetch at session start | pre-registry |
| `stage` | object | — | — | the cloud stage this checkout deploys to | pre-registry |
| `stage.productionStages` | string[] | — | — | stage names that are production | pre-registry |
| `statusLine` | object | — | — | the shipped status line's settings | pre-registry |
| `statusLine.hiddenSegments` | string[] | — | — | segments confirmed not to apply | pre-registry |
| `statusLine.autoUpdate` | boolean | — | `true` | the session-start hook may replace the committed launcher | pre-registry |
| `unattended` | object | — | — | what every session the plugin starts with nobody at the terminal may also run | 7.2.0 |
| `unattended.allowedTools` | string[] | — | — | the repository's own allow rules (its own commands and tools, in Claude Code's allow-rule shape) for every session the plugin starts with nobody at the terminal, beside the workflow's; the launcher's deny floor still wins over them | 7.2.0 |

## Cited by

- `doctor` SKILL.md — §4, the config shape check (runs the validator).
- `skills/setup/references/validation-checklist.md` — check 0, config shape.
