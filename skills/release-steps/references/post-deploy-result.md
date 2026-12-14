---
load: contract
---
# Post the health result — the status the next release's merge waits on

`release-steps`' `post-deploy-result@1` step (the step `post-deploy-status`), right after the
health check under scopes `cut-to-deploy` and `merge-and-deploy`, and in the post-deploy-only
entry. The rule is `${CLAUDE_PLUGIN_ROOT}/skills/release/references/clearance.md` "Scope
`cut-to-deploy`" (what each health verdict posts) and
`${CLAUDE_PLUGIN_ROOT}/skills/release/references/post-deploy-check.md` "What `release` does with
it", cited, not copied.

1. **Config wins.** Load `.claude/ds-config.json`: `release.clearance` and its `scope`,
   `release.postDeployCheckSkill`. The payload's `scope` wins when set. No clearance block, or
   scope `release` → `NOT APPLICABLE`: no status is posted under the default scope. Except, there
   (the post-deploy-only entry), a health `FAIL`, or `NOT RUN` the `answer` declines →
   `NOT POSTED <verdict>`: the run stops for the owner's rollback decision; `NOT RUN` with an
   answer that neither accepts nor declines, or none → `NEEDS DECISION`, as in step 3.
   **Re-issued after this step stopped or asked** (`NOT POSTED`, `FAILURE POSTED`, `ERROR POSTED`
   or `NEEDS DECISION`): an `answer` asking to check again (the owner fixed the cause, or a later
   check passed) → `RECHECK`, read before any yes or no: the runner runs the health check again,
   then this step posts its new result. After a failed check (`FAILURE POSTED`, or `NOT POSTED
   FAIL`), an `answer` whose first word is `accept` or `accepted` is the owner accepting the
   failure and choosing not to roll back: the rest of it is the reason (none, or a reply that
   also asks for a rollback or revert → `NEEDS DECISION`, asking the owner to reply
   `accept: <reason>`). It counts only as the owner's own words answering this stop, in this
   session: never relayed from another session, never built from an earlier authorization, never
   written for them. Record ONE comment on the release pull request (`gh pr comment`; skip
   it when a comment carrying `<!-- devstride:post-deploy-accepted <sha> -->` is already there)
   with that marker, the owner's words exactly and the reason, then post `success` with "health
   check failed - owner accepted, no rollback: <reason>" (plus any failed side step, as for
   `PASS` in step 3) → `SUCCESS POSTED`, state `accepted`: the
   next release's gate reads success and its standing yes applies, with no override. Under the
   default scope (the post-deploy-only entry) the comment alone is recorded → `NOT APPLICABLE`.
   The owner's accept is the one answer that posts after a stop, and it replaces what stands on
   purpose. Any other answer (a rollback, a question) or none → the same verdict, posting nothing
   again: a later post-deploy-only result is never overwritten, and a rollback is decided outside
   the run.
2. **Inputs**, from this run's recorded verdicts and results (the runner's `status`, never
   memory): the merge commit (`production-merge`'s `sha`, else `merged-release`'s; the full SHA)
   and the health check's verdict line with its evidence. Here the check
   (`post-deploy-check-owed@1`) never stops the run, so every outcome reaches this step.
3. **What to post** with `"${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/post-deploy-status.sh"
   <sha> <state> "<description>"` (the description names the release, the machine and the session
   name, as `${CLAUDE_PLUGIN_ROOT}/skills/release-steps/references/post-deploy-pending.md` step 3
   builds it, then the result):
   - `PASS` → `success` → `SUCCESS POSTED`. Each `SIDE STEP FAILED: <name> — <what was done>`
     line in its evidence (`post-deploy-check.md`, "A side step that failed") is added to the
     description ("healthy; <name> failed: <what was done>"): the status stays success, so it never
     holds the next release, and the recap names each one as left to do.
   - `NOT CONFIGURED` → `success`, "no post-deploy check configured", so a pending status never
     holds the next release → `SUCCESS POSTED`.
   - `FAIL` → `failure`, then `FAILURE POSTED`: the run stops for the owner's decision, and its
     last evidence line says so: "Roll back, or reply `accept: <reason>` to keep this release
     without a rollback." Notes and the close-out never run on top of it (docs already
     did), and an
     unaccepted failure keeps holding the next release's merge.
   - `NOT RUN`, and the payload's `answer` starts with yes → `success`, "not run - owner
     accepted: <reason>" → `SUCCESS POSTED`; starts with no → `error` → `ERROR POSTED`, and the
     run stops; no answer, or neither → post nothing yet: `NEEDS DECISION <question>`, asking
     the owner to accept the unrun check, with its reason. The runner issues this step again
     with the answer.
   - A check verdict that cannot be read → `error` → `ERROR POSTED`, and the run stops.
   Safe to re-run: it posts from the recorded check verdict each time, except the `RECHECK` of
   step 1, which posts nothing.
4. **The script's line.** `SKIPPED` or `NOT GATED` → `NOT APPLICABLE`. `FAILED` or exit `1` → one
   more try; still failing → no verdict line, naming the error, and the run stops.
5. **Settle the owed item** once posted: the provider's `owed --done post-deploy-check --pr <n>` (never with
   a provider without `commands.owed`; the owed file is advisory, so this never fails). Under
   `FAIL` it is settled too: the check ran and its result is recorded.

**Scope `single-hop`:** the merge commit is `promote`'s `sha` and the comment goes on the release pull request (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/single-hop.md`).

## Verdict

`POST-DEPLOY STATUS: SUCCESS POSTED | FAILURE POSTED | ERROR POSTED | NEEDS DECISION <question> | NOT POSTED <verdict> | RECHECK | NOT APPLICABLE`

## Result

`state`: `success-posted`, `accepted`, `failure-posted`, `error-posted`, `needs-decision`,
`not-posted`, `recheck` or `not-applicable`.

## Cited by

- `${CLAUDE_PLUGIN_ROOT}/skills/release-steps/SKILL.md`
- `${CLAUDE_PLUGIN_ROOT}/skills/release-steps/references/resume-rules.md`
