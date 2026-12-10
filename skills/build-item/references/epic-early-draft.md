---
load: contract
---
# The epic's early draft pull request

**Goal:** with `epicIntegrationBranches.earlyDraftPullRequest` true, a release unit has ONE draft
release pull request from its first story landing to its release, so the team can watch it grow,
and the release takes that draft over instead of cutting a second. Off (the default) → nothing here
runs and nothing is said.

## At every landing onto the integration branch

After a story's merge onto its release unit's integration branch (the completion step,
`story-lifecycle`):

1. **Prepare what is safe to repeat**, each only where it is configured, each a line of `prep`, and
   none ever stopping the loop (a failure is its line):
   - the release class so far: `classify-release`, its `releaseSource` the release target and its
     `head` the integration branch;
   - the documentation drafted: `update-docs update` with the `epic-release` payload and `live:
     false`, only when `docs.updateOnEpicRelease` is true;
   - migration approvals owed: each migration already landed that has no approval entry, named so
     people see it early (nothing is committed onto the shared branch here; the release's own
     Migrations first step asks and records them as always).
2. **Decide**: `python3 "${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/epic-draft.py" decide` with
   the config, the unit (`number`, `title`), its branch, its release target (`routing.py
   release-target`) and whether it is on the remote (`targetExists`: `git ls-remote --exit-code
   --heads origin <target>`), `gh pr list --head <branch> --state open --json
   number,isDraft,baseRefName,body`, the unit's landed stories oldest first (`number`, `title`, the merge `sha`), the count still to
   land and the `prep` lines from step 1.
3. **Act on its `action`**: `open` → `gh pr create --draft --base <target> --head <branch> --title
   <title> --body-file <body>`; `update` → `gh pr edit <n> --body-file <body>` (and `--base
   <retarget>` when set); `leave` → nothing, the release has it; `wait` → nothing this time; `needs-draft-hold` → say `reason` once per session, open nothing; exit 2 → say
   its line, open nothing. Request no reviewer, link nothing and never mark it ready: marking it
   ready is what starts CI, and that happens once, at the release.

A pull request that cannot be opened or edited is said and left; the release cuts its own as
before.

## At the release

`epic-release-steps.md`'s cut first writes the release's own title and body onto the draft (`gh pr
edit <n> --title <title> --body-file <body>`: everything the cut gives a pull request it opens, the
epic and its stories, the profile, the verification plan and the aggregate risk-check ledger), then
names it to `/devstride:pr` as the pull request already open (its re-entry), which runs the one full
review, the pre-ship checks and the ready flip that releases CI, exactly as for one it opened.

## Cited by

- `skills/story-lifecycle/references/complete.md` — after a landing onto an integration branch.
- `skills/build-item/references/epic-release-steps.md` — the cut takes the draft over.
- `skills/build-item/scripts/epic-draft.py` — the decision and the body.
