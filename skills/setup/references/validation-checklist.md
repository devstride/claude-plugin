---
load: contract
---
# Validation checklist — the checks, and what each failure means

The checks Phase G runs, and a failure-mode table: what the user sees, what usually causes it, and
the exact fix. A `FAIL` reported without its row is a `FAIL` the user has to go and diagnose alone,
which is the situation this whole phase exists to prevent.

## Outcomes

Four, and the distinction between the last three is the point:

| Outcome | Means |
|---|---|
| `PASS` | The check ran and the thing works |
| `FAIL` | The check ran and the thing is broken — a row below applies |
| `SKIPPED` | The user declined to run it. Their choice, recorded, not a failure |
| `UNVERIFIABLE` | The check could not run — offline, or a prerequisite absent. **Not a failure** |

**Run every check even after one fails**, and report all of them. Someone with three problems should
learn all three in one run.

**`loop-ready` requires zero `FAIL`.** Skips and unverifiables do not block it, provided the verdict
names them — a verdict that hides a skipped test suite is claiming more than it checked.

## The checks

0. **Config shape** — run `python3 "${CLAUDE_PLUGIN_ROOT}/skills/doctor/scripts/validate-config.py"
   .claude/ds-config.json`, which checks the file against the schema this installed release
   publishes (`schemas/ds-config.schema.json`, generated from the seam registry,
   `${CLAUDE_PLUGIN_ROOT}/skills/setup/references/seam-registry.md`). Report its lines verbatim.
   Any `ERROR` (a wrong type, a value outside its allowed set, both clearance shapes, a retired
   key) is a `FAIL`; a `WARN` (an unknown key, with its closest registered key) is a warning,
   never a failure; exit 2 (the file cannot be read or parsed) is a `FAIL`. It checks shape only —
   whether a command resolves or a branch exists is the checks below.
1. **Verify commands** — every `verify.typecheck` entry, and `verify.lint`. Exit 0 is the pass.
   `generated.toleratedTypeErrors` matches are not failures where `generated.paths` matches the file.
   `verify.test` is offered, never forced.
2. **Branch refs** — `baseBranch`, `release.releaseSource`, `release.productionBranch` and
   `hotfixBaseBranch` all resolve, and `protectedBranches` still contains base, production and
   release source. `baseBranch` or `release.releaseSource` equal to `release.productionBranch` →
   FAIL: the loop never merges into production, so every landing would be refused; create a
   development branch and map both to it.
2b. **GitHub toolchain** — an `origin` remote by name, on GitHub, with `gh` installed and
   authenticated for that host. Checked unconditionally: the delivery half cannot push, open a pull
   request or merge without them.
3. **Declared review engines** — the local CLI is invocable; the cloud reviewer's host is
   authenticated and the repository readable. Only what the config declares is checked. Each
   declared `review.localCommand` / `review.localAssistCommand` is also put through
   `${CLAUDE_PLUGIN_ROOT}/skills/setup/scripts/check-review-engine.sh`, whose lines are reported
   verbatim: a catalogued engine missing its read-only flag is a `FAIL` (the reviewer can write to
   the tree it reviews), an uncatalogued engine is `UNVERIFIABLE` and held to the contract only.
4. **Work-type roles** — every name in `hierarchyRoles` still resolves in the organization.
5. **Lessons store** — the `lessonsDoc` parent directory exists and is writable. **A missing file is
   the normal state**; the review skill creates it on the first lesson.
6. **CI ordering** — a warning when the draft hold simply does not engage; a **`FAIL`** when a
   draft-gated workflow's trigger cannot rerun it (a convention-only workflow — pattern D of
   `ci-cost-patterns.md` — is removed from the population first). In full: a **`FAIL`** when a
   draft-gated workflow's trigger cannot rerun it, because then CI can never settle.
7. **Documentation hooks** — only when `docs.updateSkill` / `docs.releaseNotesSkill` is set; `null`
   or absent is `N/A`. Each named `.claude/skills/<name>/SKILL.md` exists, and its `check` mode
   passes (read-only by contract). A legacy `release.docsRepo` block is a `FAIL` whenever present, with or without a `docs`
   block beside it. `release.deployApproval`, `release.deployVerification` and `release.devDeployVerification`, if set, each resolve but are not run.

## Run rules (Phase G cites these; they are the check-execution contract)

- **Echo any command the user typed during the interview before running it the first time** — a
  detected command came from the repository's own scripts; a hand-entered one has never been
  seen by anything.
- **Ask before running anything whose name or flags suggest it writes** (`--fix`, `--write`,
  `format`, `fmt`, a regen), and note in the verdict when the tree changed during validation —
  the repository's own scripts are outside setup's write-boundary promise, and reporting `PASS`
  while having reformatted somebody's source is the unforgivable outcome.
- **Run every check even after one fails** — someone with three problems learns all three now.
- The verdict names a dirty working tree and an offline run whenever either is true.

## Failure modes

### Config shape

| Symptom | Likely cause | Fix |
|---|---|---|
| `WARN <key>: unknown key; did you mean <other>?` | a misspelled or misplaced key, which every skill silently ignores | rename it to the suggested key |
| `WARN <key>: unknown key` on a key the repository's own skills read | a repository-local key | add its prefix to `repoLocalKeys` |
| `ERROR <key>: expected …, found …` or `… is not one of …` | the value has the wrong shape | write the shape the registry names for that key |
| `CONFIG: cannot parse …` | the file is not valid JSON | fix the syntax the message points at |

### Verify commands

| Symptom | Likely cause | Fix |
|---|---|---|
| A typecheck or lint command exits non-zero, and the tree is clean | The script name drifted from `package.json` after a rename or a workspace move | Re-run `/devstride:setup` to re-detect, or edit the entry directly |
| The command is not found at all | The package manager is wrong for this repository, or the command needs `run` and does not have it | Check the composed command against `package.json`; every manager accepts `<pm> run <script>` |
| It fails only in a monorepo workspace | The `cd <workspace>` prefix points at a workspace that moved or was renamed | Re-detect; the workspace list comes from the workspace globs |
| It fails and the tree is **dirty** | Almost certainly the uncommitted change, not the config | Commit or stash, re-run validation, and only then suspect the config |
| Generated-file type errors fail the check | `generated.toleratedTypeErrors` or `generated.paths` does not match the real error text or path | Widen the pattern to the error as actually printed, or regenerate via `generated.regenCommand` |

### Branch refs

| Symptom | Likely cause | Fix |
|---|---|---|
| A branch ref does not resolve | The remote has not been fetched in this clone | `git fetch origin`, then re-run validation |
| It still does not resolve after a fetch | The branch was renamed or deleted upstream | Correct the key to the branch that exists — `baseBranch`, `release.productionBranch`, `hotfixBaseBranch` or `release.releaseSource` |
| A shipped `develop` or `master` fallback does not exist, but common alternatives do | No explicit branch roles were written for this repository | Run `/devstride:setup`; its branch detector proposes exact existing development and production candidates, or asks when several match |
| Both `main` and `production`, or both `staging` and `canary`, exist | A branch name alone cannot prove which ref fills the role | Choose the actual base and production branches during setup; candidate-list order is never a tie-breaker |
| It resolves but the loop later fails on checkout | The value carries a remote prefix (`origin/develop`) | Strip it; git and every forge call want the branch name |
| `protectedBranches` no longer contains base, production or release source | Hand-edited, or a branch role changed without it | Add them back. This list is what stops the loop force-pushing or deleting those branches — and the release source is the one that gets left out, because it is usually the base branch and looks already covered |
| No `origin` remote, or it is not GitHub | A fork checkout naming its remotes `upstream`/`fork`, or a non-GitHub forge | The delivery skills address `origin` literally and assume GitHub; rename the remote, or accept that only the planning half runs here |
| `gh` missing or unauthenticated | Never installed, or signed out | Install GitHub CLI and `gh auth login`. Without it there are no pull requests, no review threads and no merges |
| `gh` authenticated but read-only | A default or narrowly-scoped token, or an account with read access only | `gh auth refresh -s repo,read:org`. Authentication is not authorization — a read-only token passes every probe and then cannot push a branch or merge anything |
| A branch resolves locally but the loop fails on its first fetch | A stale remote-tracking ref for a branch deleted upstream, or a local-only branch | `git fetch --prune origin`, then correct the key to a branch that exists on the remote |

### Review engines

| Symptom | Likely cause | Fix |
|---|---|---|
| A declared local CLI does not respond | Not installed, or installed as a shell alias a non-interactive shell never loads | Install it so it is on `PATH`, or set `review.localCommand` to `null` — the roster degrades to the built-in adversarial pass, which is a legal configuration |
| `MISSING READ-ONLY FLAG` | A hand-written or pre-3.0 command without the engine's sandbox flag. The engine's own default then applies, which may be full write access — a reviewer that can edit the tree it is reviewing | Add the exact flag for that engine: `codex exec` → `--sandbox read-only`; `codex review` → `-c sandbox_mode=read-only` (it refuses `--sandbox`); `codex exec review` → `-c sandbox_mode=read-only`, or `-s read-only` before the subcommand. Or take the catalogued template from `review-engines.md` |
| `SANDBOX DISABLED` | The command carries a bypass flag (`--dangerously-bypass-approvals-and-sandbox`, `--full-auto`, or `sandbox_mode=danger-full-access`) | Remove it. Nothing about a review needs it, and the flag is unambiguous wherever it appears — the reviewer can write to the tree it reviews |
| `SANDBOX WIDENED` | A sandbox flag is present but set above read-only (`--sandbox workspace-write`) | Set it to `read-only`. Write access is not what makes a reviewer better; it is what lets one leave files behind in the tree under review |
| `gh auth status` fails | Signed out, or authenticated against a different host than the repository's | `gh auth login` for the right host. If auth comes from `GH_TOKEN`/`GITHUB_TOKEN`, `gh auth refresh` cannot help — reissue the token |
| Repository read fails while auth succeeds | The token's scopes are short, or it has no access to this repository | `gh auth refresh -s repo,read:org` (add `workflow` if the loop will edit workflow files) |
| A cloud review never arrives on a real pull request, though this check passed | **This check cannot catch that** — see below | Confirm the reviewer is enabled for the repository and the account is entitled to it |

**What the cloud-reviewer check does not prove.** Authentication and read access are preconditions,
not proof that a review request will register. The request mutation reports success even when it
creates nothing, so the only real evidence is a `review_requested` event on an actual pull request
timeline. A `PASS` here means *nothing is obviously in the way*.

### Work-type roles

| Symptom | Likely cause | Fix |
|---|---|---|
| A name in `hierarchyRoles` no longer resolves | The work type was renamed or archived in the organization | Re-run the role-mapping phase and confirm against the current hierarchy |
| It resolves but the loop treats everything as a one-off | `releaseUnit` names a type that exists but is not the container above the leaves | Re-map. The release unit is the level whose completion cuts a release |
| The check is `UNVERIFIABLE` | The DevStride server is not connected — the signed-out symptom is *absent tools*, not an error | Run `/devstride:setup connect`, then re-run validation |

### Lessons store

| Symptom | Likely cause | Fix |
|---|---|---|
| The parent directory is missing or not writable | `lessonsDoc` points somewhere that does not exist | Point it at a directory that does, or create it. The review skill needs to write there eventually |
| The file itself is missing | **Not a failure.** The store is created on the first lesson worth keeping | Nothing to do |

### CI ordering (warning only)

| Symptom | Likely cause | Fix |
|---|---|---|
| Drafts are configured but no workflow is draft-gated | The repository never adopted the review-then-CI ordering | Gate the jobs on the draft condition, or set the three `review` CI-ordering keys `false`. `/devstride:doctor` diagnoses this in detail |
| A pull-request workflow has no `concurrency` block, or a production-branch push re-tests a tree the base just tested | The repository never adopted the CI-cost mechanics | `/devstride:setup ci` applies them as reviewed diffs; `/devstride:ci-audit` shows the minutes involved |
| Production pushes are never skipped even though the tree-identical step IS there | The job's checkout is shallow, so the merge commit's second parent is absent and the merge-promotion comparison cannot run. The skip still fires while the base tip has not moved, via the fallback path, and stops as soon as it does — **present but inert** (`ci.productionTreeSkip`) | Put the parent in the checkout: `fetch-depth: 2` (or `0`), or a deepening fetch in the step; `/devstride:setup ci` offers that diff. Pattern C in `ci-cost-patterns.md` is the authority on the condition and has the full snippet |
| Workflows are gated but marking ready starts no run | `ready_for_review` is missing from `on.pull_request.types` — the defaults do not include it | Add it. Note that declaring `types` **replaces** the defaults, so the list also needs `opened`, `synchronize` and `reopened` |
| CI never re-runs after a review-fix push | An explicit `types` list has `ready_for_review` but dropped `synchronize` | Add the missing events. All four are needed: the flip starts the run, `synchronize` covers the fix push, `reopened` is the fallback, and `opened` covers a standalone review on a non-draft pull request — which skips the flip and settles against CI that, without it, was never created |
| The draft-convention check itself is reported as an ambiguous or ungated workflow | It was judged against the four-events rule instead of being removed from the population first | Nothing to fix in the workflow: a convention-only workflow (the pattern D shape — `opened` plus optionally `converted_to_draft` / `ready_for_review`, one run-only job) is exempt by shape. See `ci-cost-patterns.md` pattern D |

**Never edit a workflow to fix any of these — outside `setup ci`,** which edits only the
pull-request workflows, only the four CI-cost mechanics, only on an explicit yes per diff. This
skill's write boundary is otherwise
`.claude/ds-config.json` plus the local documentation skills it scaffolds in Phase E2
(`.claude/skills/<name>/SKILL.md`, never overwriting a file that exists) — and that boundary does not
bend for a helpful one-line change to somebody's CI. Validation itself writes nothing.

### Documentation hooks

| Symptom | Likely cause | Fix |
|---|---|---|
| A hook names a skill whose `SKILL.md` is missing | The skill was never scaffolded here, or lives in a gitignored path and never reached this clone | `/devstride:setup docs` re-scaffolds it; then `git check-ignore` the path — `.claude/skills/` must be committed |
| The skill's `check` mode fails | The documentation checkout is missing, dirty, on the wrong branch, or its remote is unreachable; a directory moved; a service is down | The skill prints the specific fact and its fix — follow it. The skill is the repository's own file; edit its "where documentation lives" section if the location genuinely changed |
| The skill has no `check` mode | Hand-written before the contract, or the mode was removed | Rebuild it from `${CLAUDE_PLUGIN_ROOT}/skills/setup/references/docs-skill-templates/`, keeping the repository's own sections |
| `release.docsRepo` is present (with or without a `docs` block) | The config predates 1.0 | Run `/devstride:setup docs`: it scaffolds the local skills from the block's values, writes `docs.*`, and removes `docsRepo` |
| Release notes were requested and nothing happened | `docs.releaseNotesSkill` is `null` — the owner said this repository does not publish notes | Nothing to do, or run `/devstride:setup docs` to register one |

### Release clearance

| Symptom | Cause | Fix |
|---|---|---|
| `release.clearance` has both `provider` and `commands` | two providers named | keep one: `{ "provider": "github" }`, or the five `commands` |
| `provider` is not `github` | no such built-in provider | `"github"`, or supply `commands` |
| `commands` lacks `claim`, `status`, `heartbeat`, `release` or `adopt` | an incomplete provider | add the missing verb (contract: `release/references/clearance.md`) |
| the provider's `status` prints `UNKNOWN …` or exits 1 | the remote cannot be asked: `gh` signed out, no `origin`, no network | `gh auth login`; check `git ls-remote origin` |
| `status` names a record as UNREADABLE | the ref holds something that is not a clearance record | the owner runs the provider's `release --force` |

Read-only: `status` never claims. A green `status` proves the ref can be read, not that a claim
would be allowed (a ruleset restricting ref creation shows only on the first claim).

## The closing step — what must be committed

Said last, after the verdict, on every full run.
Setup changes no git state, and the first build refuses
a tree with changes. Of the files this run and the plugin install wrote (the config, `.claude/settings.json`, the
status line, the E2 skills), name each one `git status --porcelain --untracked-files=all` shows as changed or new, never
another pending edit; none → say nothing. Otherwise say, in order: commit them on a branch, open a pull request into `baseBranch`, merge it, and only
then run the first `/devstride:build-item`. Teammates get the plugin's settings from that merge.


## Cited by

- `skills/setup/SKILL.md` — the Phase G pointer ("Read … when you run this phase"), which maps
  every failure to a row here rather than improvising one.
