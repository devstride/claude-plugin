---
load: contract
---
# Promotion: one pull request per release

Under `release.clearance.scope` `single-hop`, which is what turns promotion on (`release.promotion`
holds its settings), a release has ONE reviewed pull request, into the release source.
Once it has merged, the release merges that merge commit into the production branch through the
repository's promotion workflow, which opens a pull request from it and merges it as the
repository's merging identity, instead of a second pull request a person reviews. Production gets
a merge commit holding exactly the files that were reviewed and tested. Under any other scope
nothing here applies, the block alone included. The Release workflow calls it from its `promote`
step (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/single-hop.md`).

## The call

`"${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/promote.sh" <commit> [--release <name>]
[--override-post-deploy]`, with the full commit id the release's pull request merged as.

| Last line | Exit | Meaning |
| --- | --- | --- |
| `PROMOTION: PROMOTED <production> holds <commit> through pull request #<n>, merge commit <sha>` | 0 | production holds the commit (already, or now); `<sha>` is what production deploys |
| `PROMOTION: REFUSED <reason> (<run url>)` | 1 | a check refused, or the merge was refused |
| `PROMOTION: RUNNING <run url>` | 2 | the run outlived the wait; read it again later |
| `PROMOTION: UNKNOWN <reason>` | 2 | the run could not be read or found |

It dispatches `release.promotion.workflow` on the release source and waits for that run. It is
safe to call again: production already holding the commit is PROMOTED with no run, naming the
promotion pull request that merged it, and a run already in progress for the commit is waited on,
never dispatched twice. A REFUSED reason is the workflow's own, word for word.
`--override-post-deploy` only on the owner's recorded words accepting the previous release's
failed post-deploy check, the same words that override it today.

`promote.sh production <commit>` answers whether production holds anything the commit lacks:
`PRODUCTION: CLEAR <tip>` (exit 0), `HOLDS <tip>` (3, already promoted), `AHEAD <tip> <newest>`
(1, a hotfix the release commit lacks) or `UNKNOWN <reason>` (2). Production holds nothing the
commit lacks when its files equal those of its merge base with the commit: it is an ancestor of
the commit, or holds beyond it only earlier promotions' merges, which change no file.

## What the workflow checks before it opens the pull request

The workflow runs `.github/scripts/promotion-checks.py`; each refusal names its reason:

1. **Source** — the run is on the release source, so an unchanged copy of the workflow dispatched
   on another branch refuses, and the repository releases single-hop with a `release.promotion`
   block. **Who may dispatch:** anyone with write access can start the workflow, so the run goes
   on only when the person who started it (or ran it again) has the admin or maintain role on the
   repository; the merging identity, an administrator, passes. Only the environment fence (below)
   stops a changed copy on another branch, which need not run this check at all, from reading the
   token.
2. **Ancestry** — the commit is on the release source's first-parent history (a commit the source
   itself moved to), and production holds nothing it lacks (the rule above), so the merge gives
   exactly the commit's files. A hotfix on production the release lacks is a refusal; it reaches
   the release source first.
3. **Tested** — the commit is the merge of a release's own pull request into the release source
   (a release-train snapshot's, or the sync of production into the source). Then
   `release.promotion.testedTreeScript` exits 0 (non-zero whenever it cannot prove the commit's
   files were tested: a lookup that always exits 0 proves nothing), or, unset: the merge holds
   exactly its head's files, and every check the production branch's rules require (but
   `release-tower`) finished on that head, at least one a success: its newest run, from the app the
   rule names, a success, or skipped in a workflow run that succeeded (never one skipped because a
   job it needs failed; one whose workflow run is still going waits); a bare status counts only
   where no run and no app exist, and beside a run, with no app named, a status of that name must
   pass too, as GitHub requires. Rules that require no check refuse.
4. **Development deploy** — `release.devDeployVerification` serves the commit, asked again for
   up to `release.promotion.devDeployWaitMinutes`; unset refuses. It runs on GitHub's runner here,
   with only the workflow's read-only token, so it may not lean on a person's own sign-in.
5. **Previous release** — under a gated `release.clearance.scope` only (the scopes whose
   releases post the status), the newest release on production (a promotion's merge, whose second
   parent is on the release source's first-parent history, or a commit carrying a
   `release/post-deploy` status) has that status at success. Failed, pending or never posted holds;
   the override passes a failed or never-posted one, never a pending one.

## How it merges

A second job checks source, ancestry, the development deploy and the previous release again on a
fresh checkout, then, with the token in the Actions secret `release.promotion.tokenSecret` names
(in the environment `release.promotion.environment` names, when set, which that job runs in):

1. points the promotion ref `promote/<first 12 characters of the commit>` at the commit and opens
   the pull request from it into production, or reuses the open one; its head must be the commit;
2. waits, up to 75 minutes, for every check production's rules require, `release-tower` included,
   to pass on that pull request after it opened (a run from before, a workflow run for another
   branch, such as the release source's own push of the same commit, or an older run of a workflow
   whose newest pull-request run has not reported the check yet, never counts: it waits); one failing
   refuses at once. A repository's CI that reuses a green run
   of the same files answers in seconds;
3. reads production again (a hotfix landed meanwhile refuses) and GitHub's merge state: clean
   merges plainly; behind (production holds earlier promotions' merges the commit lacks, which
   change no file) or blocked (the rules let only a bypass merge) merges as an administrator,
   but only when every rule on production is one it checks (update, deletion, force-push,
   creation, required checks, and a pull request rule needing no approval and no resolved
   conversations that allows a merge commit) and no classic branch protection requires reviews,
   checks, linear history or resolved conversations; any other rule refuses, named, since that merge would skip it; a conflict refuses;
4. merges with `gh pr merge --merge --match-head-commit <commit>`: a merge commit, only while the
   head is still the checked commit;
5. proves the merge commit holds exactly the commit's files (a difference is a refusal naming
   both, since production then differs from what was checked) and deletes the promotion ref.

It never pushes to production, never forces anything, and never uses the workflow's own token:
a pull request that token opens runs no checks, and a merge it makes starts no workflow, so
production would never deploy.

## What a person sets up once

`/devstride:setup ci` writes the workflow and its checker from `skills/setup/references/ci-templates/`
(and the `release-tower` check, which admits the promotion pull request under scope `single-hop`:
its branch `promote/<12 characters>` and its head the commit those name). The rest is the
owner's, because it decides who merges into production:

1. The Actions secret `release.promotion.tokenSecret` names (`PROMOTION_TOKEN` by default),
   holding the token of the identity that merges: one whose merge production's rules let through,
   an administrator where a ruleset restricts updates or requires an up-to-date branch. A token
   that can read check runs (a fine-grained one cannot).
2. **The fence, recommended:** `release.promotion.environment` names a GitHub environment whose
   deployment branches admit the release source alone, holding that secret as an environment
   secret, with no repository or organization secret of the same name. The merging job runs in it,
   so only a run on the release source reads the token. Without it the token is a repository or
   organization secret, which every branch's workflows can read: anyone who can push a workflow
   to a branch can then merge into production as that identity.
3. Production requires a pull request (a ruleset's `pull_request` rule), so nothing pushes it.
4. Every ruleset on production that restricts updates, or requires an up-to-date branch, names an
   administrator (`OrganizationAdmin`, or the repository admin role) as a bypass for pull requests
   only, never `always`, which would let the identity push or force-push production directly:
   after the first promotion, production holds a merge commit the next release commit lacks, so
   the next promotion pull request reads behind. Nothing else is bypassed: its checks still run.
5. No classic branch protection on production requires reviews, status checks, linear history or
   resolved conversations (use a ruleset): an administrator's merge would pass them unchecked.
6. Production's pull request rule requires no approval, code-owner review, last-push approval,
   required reviewers or resolved conversations, and allows a merge commit: the administrator's
   merge refuses rather than skip any of them.
7. Production's rules require at least one named check (`release-tower` counts): with none, the
   promotion has nothing to wait for on its pull request and refuses. With `release-tower` alone,
   `release.promotion.testedTreeScript` is set too: the tested check reads every other one.
8. The workflow is on the default branch, or has run before: GitHub dispatches it only then.
9. Whoever dispatches promotions (the release session's `gh` identity) has the admin or maintain
   role on the repository: the run goes on for no one else.

`promote.sh doctor` checks each of these and prints `PROMOTION READY:` or `PROMOTION GAP:` lines
(with no environment set, a `PROMOTION WARNING:` line instead of the fence's, never a gap), then
`PROMOTION DOCTOR: READY | GAPS <n>`; it changes nothing.

**Bootstrap:** land the workflow and its checker on the default branch first (where that is
production, with the last release made the earlier way, before the scope becomes `single-hop`):
until then no promotion can be dispatched.
**When the default branch is the production branch**, the `release-tower` check runs production's
own copy of its config and checker, so until production holds scope `single-hop` and the checker's
`promote/` rule (the first promotion brings both), it refuses the first promotion pull request;
`doctor` warns of it. The way through, once: the owner adds the override label
(`releaseTower.overrideLabel`) to that open promotion pull request, then the promotion is
dispatched again; its `open` check reuses the pull request.
