---
load: contract
---
# Step skills — one seam each, runnable by name

A step skill runs exactly ONE seam (a hook `.claude/ds-config.json` registers). The orchestrators
(`release`, `build-item`, `pr`, and the hotfix's `hotfix-steps`) call it by name instead of carrying its logic,
and anyone can run it alone as `/devstride:<name>` — for example to re-run one that failed.

## The rule

- **One seam, nothing else.** A step never decides what runs next, never asks a flow question the
  orchestrator owns (a rollback, whether to continue), never starts a subagent; two steps of one
  run never run in parallel.
- **Verdict first.** The FIRST output line is the fixed verdict its `## Verdict` section spells
  (recorded as `stepVerdict` in `schemas/seam-registry.json`); each later line is evidence naming
  the command that produced it.
- **Config wins** over every default; arguments the caller passes (payload, member, mode) win over
  both. **Safe to re-run**: re-running after a failure is the supported recovery.
- **Unset or null seam:** the `NOT CONFIGURED` verdict (or the step's stated default); the caller
  continues. The generic default that applies instead goes on the evidence line below it, never on
  the verdict line: a verdict whose contract takes no detail (`LOCAL CHECKS: NOT CONFIGURED`) is
  refused as no verdict when anything follows it.
- **Named but missing** (no `.claude/skills/<name>/SKILL.md`, or a command that does not
  resolve): `NOT CONFIGURED` with the setting and its fix — except a safety step.
- **Safety steps** (`pre-ship`, `post-deploy`, `classify-release`, `pre-merge-check`): configured
  but missing, failing or answering with no verdict → the STRICTER path, never a pass and never
  "nothing needed". Each ends its answer with one fenced `json` block, `{"state": "<the verdict's
  value in lower case, spaces as hyphens>"}` (`light`, `full`, `pass`, `not-run`): a Release
  workflow step reads its `state` (the class a later check is given), and a caller reading only
  the first line ignores it. A passing `pre-ship train run` adds `ranAtTrain`, `--ran-at-train
  <names>@<sha>` (the passed `runAt: train` entries, the snapshot head) exactly as this release's
  `release run` takes it; `pre-ship` given `--only` with no names answers `NOTHING TO RUN`.
- **A release that already merged.** The Release workflow hands these steps the release's
  `shape` (the payload's `shape`; `pre-ship`'s `--shape`,
  `${CLAUDE_PLUGIN_ROOT}/skills/release-steps/references/resume-rules.md`): `MERGED`, and for
  `pre-ship train` also `ADOPTED`, → `NOT APPLICABLE` (`PRE-SHIP`, `PRE-MERGE`, `RELEASE CLASS`),
  the hook not invoked and nothing run, except under scope `single-hop`, where the release pull
  request is the train's: `ADOPTED` still runs `pre-ship train`, and `MERGED` means merged into the
  release source only, so the steps at the merge (`rerun-at-merge`, `pre-merge-recheck`) run again
  while the ones before it answer `NOT APPLICABLE`; a run the catch-up sent back once its pull
  request merged reads as `MERGED` (`resume-rules.md`, "A run the catch-up sent back"), but for
  the class before the pre-ship checks (`classify-at-pre-ship`), which classifies again at the head
  that merged. `pre-ship release run` given the class `not-applicable` (no reviewed class: a
  release adopted after its merge) runs as `full`. Any other shape, or none, changes nothing.
- **The tower heartbeat.** `pre-ship release run` without `--only` (the release's own pre-ship
  step) first sends the tower `heartbeat pre-ship`, only when this session holds the tower (its
  local clearance record shows it held, `resume-rules.md` "Heartbeats"); no record sends nothing.
  Exit 4 → `FAIL`: another session owns this release now.
- **An orchestrator never inlines a step's logic.** It reads the first line, decides, and carries
  the evidence into its recap unchanged.

## Several steps in one skill

A step skill may carry several steps of ONE workflow, one per invocation, chosen by the payload's
reserved `contract` key (never the step id). Each step has its own verdict line under `## Verdict`
and its own reference file, read in full only when that step runs. "One seam, nothing else" is read
per invocation. A payload naming a contract the skill does not carry gets no verdict line, only a
sentence saying which steps it carries; the runner then stops with `no-verdict`. A step may run a
seam step this file documents by name, one verb per call (the hotfix environment step runs
`local-environment`); it still starts no subagent and decides no flow.

## The Build workflow's steps

The steps `${CLAUDE_PLUGIN_ROOT}/workflows/build.json` runs (`claim-story`, `story-lifecycle`,
`branch-feature`, `risk-check`, `local-checks`, `review-story`, `merge-story`, `capture-findings`,
`sync-base`) keep the rule above with three differences. Each answers its contract in
`${CLAUDE_PLUGIN_ROOT}/schemas/step-contracts.json`, not a seam's `stepVerdict`: the verdict line
written exactly as listed, the evidence, then one fenced `json` block holding the contract's result
keys, its `proof` and any `links` (the https addresses the step holds). Its arguments are that
contract's payload. And a step that IS a check or a review runs the verifiers or review engines it
consists of (`risk-check`'s focused verifiers; `review-story` through `review` or `pr`;
`merge-story` through `review` for a red check or an open thread); it starts no other subagent. The
build step, `ultracode-build`, is an engine with floors of its own, not a step skill.

## The Plan and Rebalance workflows' steps

`plan-steps` carries every step of `${CLAUDE_PLUGIN_ROOT}/workflows/plan.json` and
`${CLAUDE_PLUGIN_ROOT}/workflows/rebalance.json` that `comprehend-plan` and `rationalize-gantt` do
not, one reference per mode, each with its contract's verdict. Two catalog flags amend the rule
above, and the runner passes both through unchanged:

- **`delegates: true`** (only `plan-draft@1`): the step may run ONE Workflow of drafting agents,
  which draft only and never call an MCP write tool. Every other step still starts no subagent.
- **`interactive: true`** (`plan-discovery@1`, `plan-draft-approval@1`, `rebalance-proposal@1`):
  the step may hold a multi-turn conversation with the person inside the step, asking product and
  shape questions, and reports waiting while it waits. It still never asks a flow question.

## The ten steps

| Step | Seam | Unset | Configured but broken |
|---|---|---|---|
| `update-docs` | `docs.updateSkill` | NOT CONFIGURED | FAILED |
| `sync-knowledge-base` | `docs.knowledgeBaseSyncSkill` | NOT CONFIGURED | FAILED, a `sync` re-run line; docs push stands |
| `write-release-notes` | `docs.releaseNotesSkill` | NOT CONFIGURED, never improvised | FAILED |
| `pre-ship` | `preShipChecks` | NOTHING TO RUN | FAIL, naming every failed entry |
| `post-deploy` | `release.postDeployCheckSkill` | NOT CONFIGURED | NOT RUN, owner asked |
| `local-environment` | `localEnvironment.*` | NOT CONFIGURED | FAILED |
| `lease-checkout` | `pool.checkout` | NOT CONFIGURED: the repository's own lease protocol applies when its conventions declare a pool; otherwise there is no pool and no lease | ERROR |
| `return-checkout` | `pool.checkin` | NOT CONFIGURED | ERROR |
| `classify-release` | `release.classifySkill` | FULL | FULL |
| `pre-merge-check` | `release.preMergeSkill` | NOT CONFIGURED, said at the go-ahead | NOT RUN, owner asked |

## Cited by

- Each of the ten `skills/<step>/SKILL.md` files — its opening pointer.
- `skills/release/SKILL.md`, `skills/hotfix-steps/references/hotfix-environment.md` — the step-skill floor and the
  environment section; `build-item` and `pr` call the steps by name.
- `skills/claim-story/SKILL.md`, `skills/story-lifecycle/SKILL.md`, `skills/branch-feature/SKILL.md`,
  `skills/risk-check/SKILL.md`, `skills/local-checks/SKILL.md`, `skills/review-story/SKILL.md`,
  `skills/merge-story/SKILL.md`, `skills/capture-findings/SKILL.md`, `skills/sync-base/SKILL.md` —
  each one's opening pointer (the Build workflow's steps).
