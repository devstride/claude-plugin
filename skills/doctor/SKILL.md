---
name: doctor
description: Diagnose delivery-loop prerequisites read-only — environment, plugin, DevStride, config, CI, merge gates, docs and the Active Agents board — then offer only approved safe repairs.
allowed-tools: Read(/${CLAUDE_PLUGIN_ROOT}/**)
---

**Human output.** Read `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/plain-language-output.md` once per top-level run; composed skills reuse it. Apply it to every message.

Diagnose whether this checkout can run the delivery loop; give exact repairs. Optional section:
`env`, `plugin`, `devstride`, `config`, `ci`, `gates`, `docs`, or `agents`: $ARGUMENTS
With a repo root, run §4's status-line check on every invocation regardless of section; otherwise N/A.

**Two-phase contract:**

- **Phase 1 is READ-ONLY.** Inspect and report every requested check before fixing anything. Do not
  commit, checkout, write-fetch, push, create branches, change config, install/update, edit
  workflows, or call a DevStride write tool. Every "Fix:" below is text to print. The hook's
  enrollment or supervisor install is never yours.
- **Phase 2 starts only after the complete report and an explicit yes.** First read
  `${CLAUDE_PLUGIN_ROOT}/skills/doctor/references/repairs.md`; its eligibility tiers are fixed.
  Write only under this repo's `.claude/`, except the separately confirmed personal-status-line
  cleanup in `repairs.md`; never repair workflows, git state, DevStride records, or stages.

## How to report

**Human recap.** Walk every requested section after failures. For each result say **PASS**,
**WARN**, **FAIL**, or **N/A**, then `Found:` in plain words. A failure adds `Why it matters:` and `Fix:`
with the exact command or edit. After any repair add `Changed:` and `Result:`. Never pass an unrun
check. End `ready`, `ready-with-warnings` (name them), or `not-ready` (name blockers), plus one
next action. For each failure symptom, read
`${CLAUDE_PLUGIN_ROOT}/skills/doctor/references/silent-failures.md` (also the rationale for §4–§6).

## 1. Environment (`env`)

- **git** — `git --version`; confirm a repo (`git rev-parse --is-inside-work-tree`).
  Not a repo → the rest is N/A; say so, stop the section.
- **An `origin` remote** — `git remote get-url origin`, checked **by name**. Other remotes but no `origin` → name them.
- **gh present** — `gh --version`. Missing → no delivery half. Fix:
  install GitHub CLI (cli.github.com).
- **gh authenticated** — `gh auth status`. Fix: `gh auth login`.
- **gh scopes, for the ACTIVE account** (`gh auth status`
  can list several). Minimum `repo` + `read:org`, plus `workflow` if the loop edits workflow
  files. Fix: `gh auth refresh -s repo,read:org` — **with `workflow` in the SAME list when that
  is the missing scope**. Auth from `GH_TOKEN`/`GITHUB_TOKEN` → say so: `refresh` cannot touch
  an environment token; unset it or reissue with the scopes.
- **Forge** — non-GitHub `origin`: delivery assumes GitHub; planning works.

## 2. Plugin install (`plugin`)

- **Installed and enabled** — parse `claude plugin list --json`; report its disk version. Also name
  the running version (disk and runtime differ until reload/restart).
- **Marketplace registered** — and where from, here and in committed settings: `version-currency.md`
  ("Plugin source", "Committed catalog").
- **Version currency** — run
  `${CLAUDE_PLUGIN_ROOT}/skills/doctor/references/version-currency.md`: use its strict shared tag
  helper (not Releases) and report installed/newest. If behind, record `/devstride:update`
  as the first next action (Doctor never runs it; a held move's own fix instead, "Plugin source") and continue with every remaining section. If the
  skill is unavailable, print exact id/scope bootstrap commands, then reload and check for errors.
- **Machine** — the four checks in `${CLAUDE_PLUGIN_ROOT}/skills/doctor/references/machine-checks.md`.
- **User cache** — saved library skills (WARN for one failing its fingerprint) and learned reviewer
  latency (INFO): `${CLAUDE_PLUGIN_ROOT}/skills/doctor/references/skill-cache.md`.
- **Session-start check** — read the per-repository record
  `${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/repo-<first-12-hex sha1 of repo root>.json`; derive
  the root with `git rev-parse --show-toplevel` and use the schema in `version-currency.md`. On one
  line report `checkedAt`, `running`, `newest`, `mode`, `result`, `install`, `statusLine`. Absent:
  say never run here (pre-1.2.0 plugin, disabled hooks, or
  `DEVSTRIDE_PLUGIN_UPDATE_CHECK=0`). Modes and who each copy hands off to: `version-currency.md`.
  A verified disk change needs plugin reload (else restart).
- **Repo declaration** — `.claude/settings.json` enables but does not install. Print
  `version-currency.md`'s install line for this repository's rows (its `enabledPlugins` id). Always run both
  `git ls-files --error-unmatch .claude/settings.json` (tracked?) and
  `git check-ignore -v .claude/settings.json` (ignored?); untracked reaches nobody.

## 3. DevStride connection (`devstride`)

- **A server exists and is CONNECTED** — `claude mcp list`. The bundled one is
  `plugin:devstride:devstride`; a plain `devstride` is yours or your project's.
- **Ready for agents** — the connection, `PRESENCE`, machine and supervisor lines, each judged as
  `claims-checks.md` says (`${CLAUDE_PLUGIN_ROOT}/skills/doctor/references/workflows-checks.md` too).
- **Not connected** (missing tools, not an auth error) → Fix: `/devstride:setup connect`.
- **More than one connected** — FAIL: calls can reach either organization. OAuth:
  `claude mcp logout <name>`; API-key headers: `claude mcp remove <name>`; never `claude mcp get` (it prints the key).
- **Never call a DevStride tool to test this**, except the one `whoami` the key-owner comparison in
  `claims-checks.md` makes.

## 4. Config file (`config`)

- **Present and parses** — read `.claude/ds-config.json`. Absence is legal: report shipped defaults,
  but do not call ready until the effective branches pass below.
- **Config shape** — present → run `python3
  "${CLAUDE_PLUGIN_ROOT}/skills/doctor/scripts/validate-config.py" .claude/ds-config.json` (the
  schema of this installed release) and report its lines in its own words: `ERROR` is a FAIL,
  `WARN` a warning; exit 2 (unreadable, unparsable) is a FAIL. An unknown key is never a typo
  accusation and its `did you mean` a possibility, not a verdict; keys the repository's own skills
  read belong under `repoLocalKeys`. What a key means:
  `${CLAUDE_PLUGIN_ROOT}/skills/setup/references/seam-registry.md`.
- **Branch roles resolve.** Even for `doctor config`, find the repo/origin and run read-only
  `git ls-remote --heads origin` (never fetch). If unavailable, use normalized local and
  `refs/remotes/origin/*` names, label them possibly stale, and never PASS an unconfirmed branch.

  Resolve all four effective values, including inline fallbacks when their keys are absent:

  | Role | Config key | Inline fallback |
  |---|---|---|
  | normal work base | `baseBranch` | `develop` |
  | release source | `release.releaseSource` | `develop` |
  | production | `release.productionBranch` | `master` |
  | hotfix base | `hotfixBaseBranch` | `master` |

  Require every value on `origin`; require effective base, release source, and production in
  `protectedBranches`. `release.releaseBranchPattern` set and no `protectedBranches` entry matching
  the names it produces (anchored:
  `${CLAUDE_PLUGIN_ROOT}/skills/release/references/branch-patterns.md`) → WARN (unprotected);
  `releaseTrain.branch` absent on `origin` → INFO; `supportTrain` only → NOTE; both → ERROR. Explicit names win; for missing fallback only, match whole remote-head
  names: production = `main`, `master`, `production`, `prod`; development = `develop`,
  `development`, `staging`, `stage`, `canary`, `test`, `testing`, `qa`; `trunk` is production.

  - One development + one production candidate: print the four-key mapping (base/release source on
    development; production/hotfix on production).
  - Multiple candidates for either role: list them as ambiguous; never pick first.
  - One production candidate or `trunk` plus topic branches only, or base/release source equal
    to production: FAIL; create a development branch for them (no merge enters production).
  - Development only: suggest base/release source only; never infer production from staging,
    canary, test, or QA.

  A missing effective branch FAILs. For an absent-key fallback include the candidate mapping; for
  an explicit name identify its key and never replace it heuristically. Print suggested JSON; Phase
  2 may offer `/devstride:setup`, or the user can edit all four keys, then rerun `doctor config`.
  If shipped fallbacks exist, PASS and report them.
- **Delivery profile — the effective one, and its source.** Read `profile`; report one line:
  `profile: <name> — from .claude/ds-config.json`, or
  `profile: extended — key absent, shipped default (fewer, larger stories; set "profile":
  "standard" to keep the previous default)`. Per the resolution order in
  `${CLAUDE_PLUGIN_ROOT}/skills/plan/references/delivery-profiles.md`, say that a plan root's
  marker or a skill argument outranks the file at run time; never call a DevStride tool for it. Any other value is a FAIL: skills read it as unknown, fall
  back to `standard` and say so. Fix: set one of the three names, or run `/devstride:setup`.
  **Then the contradictions.** Compare `epicIntegrationBranches.autoRelease` and
  `review.pollTimeoutMinutes` with the profile's values in the `| Key | prototype | standard |
  extended |` table at the top of
  `${CLAUDE_PLUGIN_ROOT}/skills/setup/references/config-defaults.md` — **read that table only, not
  the whole file** — and `epicIntegrationBranches.fastStoryMerges.enabled` against `prototype`
  only, and only when `verify.typecheck` is set. `autoRelease` may also be `"ask"`: never a
  type error, and a contradiction only where it differs from the profile's.
  A present key that differs is **informational, not a FAIL** — the
  explicit key wins by contract — but say which key, which value, and what the profile would
  have written. A present `review.localCommand` under
  `prototype` is NOT a contradiction — it names the engine without scheduling it.
  `profileOverrides`: an unknown knob is the validator's WARNING; nothing else.
- **`localEnvironment`** — report the block. Absent → the shipped default is in force (every
  command `null`, `instanceBoundTo: none`): `branch-hotfix` asks before touching a database.
  Present → report `instanceBoundTo` and each command's resolution per the rule below.
  WARNINGS: `instanceBoundTo: directory` with a `null` `create` (claims isolated instances,
  gives no way to make one); and under `directory`, a null **or absent** `recreate` beside a
  non-null `migrate` (`branch-hotfix` then has no backward path; why: `config-defaults.md`). **Never warn under
  `branch` binding** — no backward transition happens there.
- **`stage`** — absent, or `resolve: null` → **N/A, not a failure** (no per-environment
  infrastructure). Present → run `resolve` ONCE from the
  repository root and report what it printed; empty output is "no stage bound here", never an
  error. A non-zero exit WITH output, or output spanning several lines, is a FAIL. Report
  `productionStages`, and WARN when the resolved stage is in it: this checkout points at
  production. **Never infer a stage from the branch name, and never report
  `localEnvironment.instanceName` as one**.
- **Status line / personal settings** — run
  `${CLAUDE_PLUGIN_ROOT}/skills/doctor/scripts/statusline-override.py` as
  `inspect --local <repo-root>` and `inspect --user <repo-root>`. Read shared settings too;
  user settings use `CLAUDE_CONFIG_DIR`, else `~/.claude`. Never print a personal command.
  Precedence is managed > CLI > local > shared project > user. Resolve accessible
  `disableAllHooks`; effective `true` FAILs and blocks cleanup. Known managed/CLI disables also
  block cleanup but remain report-only. Local masking and invalid personal JSON FAIL; after shared
  works, a user fallback is INFO.

  Require the canonical shared pair regular, unignored, committed in `HEAD`, clean in index/tree,
  passing "The proof" in Details, with `refreshInterval` (else WARN). A full-copy marker WARNs;
  none is INFO, owner-managed. No shared/personal setting is N/A; one shared half FAILs. Phase 2 repairs shared first,
  then asks separately per personal key. After removal restart, rerun `doctor config`, inspect
  `/status`, report rendered segments. Only structural `stage` absence becomes a question; never
  ask about transient blanks. Details:
  `${CLAUDE_PLUGIN_ROOT}/skills/setup/references/statusline-segments.md`.
- **Commands resolve** — for each configured command (`verify.*` — `verify.typecheck` is an
  **array**: iterate it — `review.localCommand`, `review.localAssistCommand`,
  `generated.regenCommand`, `preShipChecks[].command`, each non-null `localEnvironment.*` command,
  `stage.resolve`, `session.nameCommand`/`titleCommand`, `pool.checkout`/`checkin`): split on `&&` and `;`,
  take the first token of **each** segment, skip shell builtins. A
  single-word command that does not resolve: report "not on PATH (may be an alias)", not a flat
  FAIL.
- **`conventionsDoc` exists** — set → the file must be present.
- **`consequenceNotices`, `sessionModels`** — report the lines of `python3
  "${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/consequence-notices.py" doctor` (`ERROR` FAILs)
  and `python3 "${CLAUDE_PLUGIN_ROOT}/hooks/session-runtime.py" models-report` (`WARN` warns); a
  `notify` name `resolve_user` cannot find WARNs.
- **`needsYou`** — `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/needs-you.md` "Doctor".
- **`drillSessions`** — `${CLAUDE_PLUGIN_ROOT}/skills/setup/references/drill-sessions.md` "Doctor".

## 5. The CI draft gate (`ci`)

**Applicability comes from workflows plus all three draft-hold flags** —
`review.openPullRequestsAsDraft`, `readyForReviewReleasesCi`,
`ciHeldUntilReviewSettled`. No PR workflows + all false is N/A. PR workflows + all false is a
**FAIL**: the loop cannot keep cloud CI behind review; fix `/devstride:setup ci`. **Mixed values
are also a config FAIL** — runtime takes the strictest safe behavior, but the guarantee is not
legible until all three and the workflows agree.

Scope the audit to workflows with an `on: pull_request` trigger. A workflow triggered only by
`pull_request_review` or `pull_request_review_comment` is PR-related but must run on drafts —
exempt it; do not advise gating it. Likewise a **convention-only workflow** (pattern D of
`${CLAUDE_PLUGIN_ROOT}/skills/setup/references/ci-cost-patterns.md`, in its `opened`-only and
`opened` + `converted_to_draft` + `ready_for_review` forms) is a policy notice, not a CI gate:
remove it from the population before the four-events, concurrency and draft-gate checks; list it
under INFO as present.

Two separate checks, and **the first is the one everyone misses**:

- **`on.pull_request.types` must carry all four of `opened`, `synchronize`, `reopened`,
  `ready_for_review`** — GitHub's defaults omit `ready_for_review`, an explicit list REPLACES
  the defaults, and `opened` is required. FAIL with: declare all four. `converted_to_draft` is optional —
  suggest it when `concurrency` is present. The full evidence:
  `${CLAUDE_PLUGIN_ROOT}/skills/setup/references/detector-evidence.md` §A5.
- **Jobs gated on the draft condition** — match against `ci.draftGateCondition` (the config names
  the expression; default `github.event.pull_request.draft == false`) and accept equivalent forms
  such as `if: ${{ !github.event.pull_request.draft }}`. **A job is also gated if ANY job it
  `needs` is gated** — never require the whole closure. The exception is a job that opts out of
  GitHub's default dependency condition with `if: always()` or similar — it runs regardless, so it
  is genuinely ungated. Ungated → repeated CI cost, no run-once.
- **`ci.gateJobName`** — if set, confirm a job with that **display name** (`name:`) or key exists;
  the loop uses it to prove the flip released CI. Unset → note the fallback (detect a new run).
- **The CI-cost mechanics** (`${CLAUDE_PLUGIN_ROOT}/skills/setup/references/ci-cost-patterns.md`),
  each a WARNING when missing, never a FAIL (CI is correct without them, just dearer):
  - a top-level `concurrency:` block with `cancel-in-progress: true` on every pull-request
    workflow (a superseded run is cancelled instead of finished);
  - on workflows that also run on `push` to the production branch, a tree-identical skip
    against the base branch (a promotion merge has the tree the base just tested). **Judge it
    on whether it CAN FIRE, not on whether the step exists** — pattern C holds the condition:
    the merge-promotion path reads `HEAD^2`, which must be in the checkout (depth 0 or 2+, or
    a deepening fetch); otherwise it is *present but inert* — the same WARNING, naming what is
    missing. A step in a job with NO checkout is a harsher finding: it fails the gate job and
    everything that `needs` it on every production push (why: `silent-failures.md`);
  - a draft-convention check that fails a non-draft pull request opened by a person (INFO, not a
    warning — it is a courtesy to humans, not a gate).
  Fix for all three: `/devstride:setup ci`, which shows each change as a diff.
- **Run-once in practice — only on `doctor ci --audit`.** Run the last seven days through the
  `ci-audit` method; report `Σ executed PR runs ÷ Σ distinct workflows that executed per pull request`
  — `1.0` is the design; above it, name the pull requests, workflows, causes. Otherwise one INFO
  line: `run-once not measured here; run /devstride:ci-audit`.

## 6. Merge gates (`gates`)

**Find out whether anything actually checks the code before it merges.**

- **When fast merges apply.** They apply when the resolved working base is an **epic integration
  branch** and `epicIntegrationBranches.fastStoryMerges.enabled` is on (the default). Such an item
  gets no pull request and no CI of its own, so its local suites are the only gate *it* receives —
  the cloud engines and CI are deferred to the release pull request, not removed.
- **The effective profile's story gate and epic gate must be runnable.** Read `storyVerify` and
  its release-boundary width from
  `${CLAUDE_PLUGIN_ROOT}/skills/plan/references/delivery-profiles.md`. Type-check/touched-suite
  story gates need `verify.typecheck` and, where available, `verify.testSingle`; the epic's full
  gate needs `verify.test` unless an exact matching CI job owns it. Name the missing command and which boundary would otherwise be unchecked.
- **Give the fix that matches their config**: check `integrationBranch` FIRST — an explicit
  value overrides `epicIntegrationBranches.enabled` entirely, so with one set, flipping the flag
  changes nothing. Say which case applies: set the verify commands, or clear
  `integrationBranch` **and** disable epic branches.
- **Review roster** — report `review.localCommand`, optional `review.localAssistCommand`, and
  `review.automatedReviewers` with each `baseBranches` (absent: every PR; empty:
  warn) and `requestPolicy` (absent: every round). An empty configured roster is legal: the built-in merge-boundary pass remains. Hold every
  engine to the contract in
  `${CLAUDE_PLUGIN_ROOT}/skills/setup/references/review-engines.md` — **never fault one for being
  unrecognised**; apply a catalogued engine's extras (Codex: a literal effort tier is an
  optimization warning). **Run
  `"${CLAUDE_PLUGIN_ROOT}/skills/setup/scripts/check-review-engine.sh"`** and report every line it
  prints verbatim as that command's `Found:`. A catalogued engine whose command lacks its
  read-only flag is a **FAIL** — Why it matters: the reviewer can write to the tree it reviews;
  Fix: the script's `Fix:` line, verbatim. An `UNVERIFIABLE` line (uncatalogued engine, held to
  the contract only) is reported as itself, never a FAIL. A legacy base-only command may omit
  placeholders (` --base <value>` is appended), but WARN that contextual follow-ups will be
  skipped. `/devstride:setup review` migrates — a tradeoff, not an upgrade (`silent-failures.md`).
- **`review.mandatoryLenses`** — absent or `[]` → N/A. Each entry needs `name`, `paths` (a
  non-empty array) and `question`; anything else → FAIL naming the entry (the skills ignore it
  aloud). WARN a glob with no `/`, or a bare `*`/`**`: it matches every file, so the lens runs on
  every diff. Contract: `${CLAUDE_PLUGIN_ROOT}/skills/ultracode-build/references/mandatory-lenses.md`.
- **`preShipChecks`** — if any entry exists, confirm its command resolves (same segment-splitting as
  §4); these run at the ship boundary and nothing in CI covers them.

## 7. Hooks (`docs`, `release`)

**Loop over every `shape: "skill"` hook in `${CLAUDE_PLUGIN_ROOT}/schemas/seam-registry.json`**
(LOCAL skills: `docs.updateSkill`, `docs.releaseNotesSkill`, `release.postDeployCheckSkill` …),
each against its registry `contract`:

- **Unset → N/A**, not a failure; quote its registry `unset` text.
- **Set → `.claude/skills/<name>/SKILL.md` exists**; missing → FAIL (a dangling hook; the docs
  skills' fix is `/devstride:setup docs`). Also `git check-ignore` the path (a gitignored skill
  exists on one machine only).
- **Its `check` self-test passes** — the docs skills and `docs.knowledgeBaseSyncSkill` only (a
  release hook's `check` is the real production check, never run here); read-only by contract.
  Translate its verdict and fix into **Found / Why it matters / Fix**, keeping exact
  command/path evidence. A docs skill with no `check` mode → FAIL naming the template to rebuild
  from.
- **A legacy `release.docsRepo` block**, with or without a `docs` block beside it → FAIL: the
  release skill never acts on it. Fix: `/devstride:setup docs` (migrates and removes it).
- **`release.deployApproval`, `release.deployVerification`, `release.devDeployVerification`** — each set → its first token
  resolves (§4's rule), never run; unset is no gap.
- **`release.clearance`** — null → N/A. §4's validator lines (run it here if §4 did not) FAIL.
  `github`/`devstride` → run `status` once (read-only), report the line; `UNKNOWN` FAILs
  naming the cause; `devstride` also checks its credentials
  (`${CLAUDE_PLUGIN_ROOT}/skills/doctor/references/claims-checks.md`). Scope `single-hop` → run
  `"${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/promote.sh" doctor`; a `GAP` FAILs. No
  `.github/workflows/release-tower.yaml` → INFO (`/devstride:setup ci`). Contract:
  `${CLAUDE_PLUGIN_ROOT}/skills/release/references/clearance.md`.
- **`claims`** — absent or null → N/A: "claims: not configured". Set → shape as above; check the
  provider per that file. Never call `claim_work` here.
- **Say the release-notes default** — notes only on `--release-notes`; never decide a release
  "deserves" one.

## 8. Active Agents (`agents`)

Read-only: `${CLAUDE_PLUGIN_ROOT}/skills/doctor/references/agents.md`, `boardPlacement` too; no
block → board scan, INFO.

## Closing — the report, then the offer

Print the verdict, then ordered fixes, separating commands from manual edits.

Only then follow `references/repairs.md`: one numbered offer list, **one batch question**, ordered
repairs, and rerun each Phase 1 check. Name failures not offered. Leave writes unstaged/uncommitted
and say so. Non-interactive invocation prints the list and repairs nothing.

IMPORTANT:
- **Never emit a command you have not confirmed exists**; check flags with `--help` first.
- **Never repair during Phase 1, and never repair what `repairs.md` does not list.** The
  classification is the safety property; never widen it in the moment.
