---
load: contract
---
# Post-deploy health check — the contract between `release` and a repository's local check skill

The plugin does not know what "healthy" means for any production system — alarms, dead-letter
queues, error rates, a synthetic transaction, a dashboard — so, exactly as with documentation
(`${CLAUDE_PLUGIN_ROOT}/skills/release/references/docs-hooks.md`), it holds ONE fact: the name of
a LOCAL skill that knows. Everything about what is checked, with which credentials, and against
which thresholds lives in that skill. This file is the authority for the contract; `release`,
`doctor` and the config defaults cite it rather than restating it.

## Config key

```json
{
  "release": {
    "postDeployCheckSkill": null
  }
}
```

| Key | Meaning |
|---|---|
| `release.postDeployCheckSkill` | Name of the local skill (a directory under `.claude/skills/`) that checks production health after a deploy. `null` or absent: no check is registered; the release close-out reports **post-deploy health: not configured**. `setup` does not write it — a repository adds it by hand once such a skill exists. |

## When it runs

`release` invokes it with `check` once, **after the production deploy is confirmed** (`post-deploy-check`, after `confirm-deploy` —
the merge commit is known and `release.deployVerification` or the owner has confirmed the deploy)
and **before** the hand-back (`sync-production` to `tower-hand-back`; default scope only), the documentation update (`update-docs`) and the release notes (`write-release-notes`). A
health check before the deploy is confirmed measures the previous release; one after the docs are
published cannot stop them. Under the default clearance scope the release still holds its
clearance while `check` runs, so `check` does only what the next release depends on (health, and
anything it must publish first). Under `release.clearance.scope` `"cut-to-deploy"` (or `"merge-and-deploy"`, where the hand-back
comes at deploy-confirmed, before the sync) it runs right AFTER the hand-back, as the first owed item; its result is the `release/post-deploy` commit status
on the merge commit, and the next release cannot merge to production until that status is success
(`${CLAUDE_PLUGIN_ROOT}/skills/release/references/clearance.md`, § Scope `cut-to-deploy`).

## Invocation

The Skill tool, by the configured name, with arguments = the word `check` followed by a fenced
JSON payload:

```json
{
  "productionBranch": "<name>",
  "mergeCommit": "<sha>",
  "deployConfirmedAt": "<ISO-8601>"
}
```

## What the skill returns

Its FIRST line is exactly one of:

```text
POST-DEPLOY HEALTH: PASS
POST-DEPLOY HEALTH: FAIL
POST-DEPLOY HEALTH: NOT RUN
```

followed by evidence lines, each naming the command that produced it — an alarm state, a queue
depth, a probe result. The skill never narrates a verdict it did not measure: `NOT RUN` is for a
check that could not be performed (missing credentials, an unreachable endpoint), never a
substitute for `FAIL`.

## A side step that failed while production is healthy

A check may also do work that production's health does not depend on (publishing a test fixture,
refreshing a mirror). When only such a side step fails and production is healthy, the verdict is
`PASS`, and one evidence line per side step, kept right under the verdict (after any `CLOSE-OUT
OWED` line), names it: `SIDE STEP
FAILED: <name> — <what was done>`, where what was done is a retry's result or the item it was
filed as. The skill retries or files it itself; it never turns a side step's failure into `FAIL`
(a rollback cannot repair it) and never hides it. `release` posts success with the side step in
the status description, so it never holds the next release, and the recap names it as left to
do. Whatever later depends on that side step's output checks it there, as it would anyway.

## Work that waits until after the hand-back (optional `close-out` mode)

Work nothing else waits on — messages owed to customers once the release is live, removing local
resources the release prepared — does NOT run inside `check`: it would hold the clearance for it.
Instead, after its evidence, `check` prints one line `CLOSE-OUT OWED: <short list>`. `release`
records it as owed at the hand-back (`tower-hand-back`) and, once documentation (`update-docs`) has finished, invokes the
skill again with the word `close-out`, the same payload, and `"docs": "published" | "nothing to
change" | "skipped" | "failed"` added. It does that work once and returns `POST-DEPLOY CLOSE-OUT:
DONE` or `POST-DEPLOY CLOSE-OUT: PARTIAL` with the evidence and what is left; PARTIAL keeps the
item owed and is reported to the owner. A skill that prints no such line is never invoked with
`close-out`.

## What `release` does with it

| First line | `release` |
|---|---|
| `PASS` | Continue to the close-out (scopes `cut-to-deploy` and `merge-and-deploy`: post `success`, then the rest of the owed work). Carry the evidence, and any `CLOSE-OUT OWED` line, into the close-out. |
| `FAIL` | **STOP.** Surface the evidence and ask the owner for a rollback decision. Never continue to documentation, release notes or the close-out on your own — public text about a release that is being rolled back is the failure this gate exists to prevent. The owner may instead accept the failure without a rollback, in their own words with a reason (`accept: <reason>`): under the gated scopes (and in a post-deploy-only run) the status then turns success, naming the acceptance, and is recorded on the pull request (`post-deploy-result.md`), so the next release merges on its standing yes; until then the failure holds it. |
| `NOT RUN` | Report it as this-run degradation ("post-deploy health: not run — <reason>") and ask the owner whether to proceed. Not a pass, not a failure. |
| Key absent | No invocation. The close-out says **post-deploy health: not configured**. |

The four states are reported with the words above, never collapsed: **not run** and **not
configured** are different facts, and a `PASS` a human did not see the evidence for is a claim.

## Cited by

- `skills/post-deploy/SKILL.md` — the `post-deploy-check` step;
  `skills/release-steps/references/release-close-out.md` — `post-deploy-close-out`;
  `skills/release-steps/references/post-deploy-result.md` — the status each verdict posts.
- `skills/doctor/SKILL.md` — section 7 (documentation hooks and the post-deploy check).
- `skills/setup/references/config-defaults.md` — the key's default.
