---
load: contract
---
# Checks that run on a draft — read once, acted on in cycle 1

The draft hold keeps CI back until the ready flip, but a repository may deliberately run a few
checks on drafts straight away, because a failure there needs a person or a fix that review
cannot supply: a dependency licence check, a secret scan, a static security scan. Without this
read a failure on one of them is first seen at step 7, after review, which can be hours later and,
on a release, at its last step.

**When.** Only under the draft hold (`review.openPullRequestsAsDraft`, `readyForReviewReleasesCi`
and `ciHeldUntilReviewSettled` all true): in an ungated repository every check already runs on the
draft and step 7 settles them. Then once, on the PR path while the pull request is still a draft, in
cycle 1's step 3, after the round is recorded: the engines have run for minutes by then, so these
quick checks have usually reported. A held draft that gets no review cycle (a release-train pull
request whose every unit carries its review receipt, a release pull request at its reviewed tree)
is not read early: step 7's settle reads its checks. Never at another time, never waited on, never
polled: a check still running is left to step 7's settle, which reads every check on the final
head. LOCAL-ONLY and LOCAL-FULL have no pull request and skip it.

**How.** `python3 "${CLAUDE_PLUGIN_ROOT}/skills/review/scripts/draft-checks.py" <pr>` prints one
`DRAFT CHECKS:` line (its header lists every outcome). `CLEAN` (a cancelled check it names is
not completed, and step 7 reads it again), `NONE`, `NOT A DRAFT` and `UNREADABLE` change nothing; record the line in the ledger. `FAILED` names each failed check with
its title and link: read its log before deciding what it is (`gh run view <run> --log-failed` for a
GitHub Actions run; a commit status's description and link otherwise).

**Each failed check is a finding of cycle 1**, triaged in step 4 like any other:

- **A licence check** (a dependency whose licence the repository's policy does not allow or does
  not know): only the owner can accept a licence. It is the **ask** bucket, asked now, while
  review carries on; an unattended run raises it through
  `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/needs-you.md`. Removing or replacing
  the dependency instead is a fix, made in this cycle.
- **A secret scan**: a P1 security finding, fixed now (the secret comes out of the change). It
  was pushed, so tell the person who owns that credential to rotate it: that is theirs, never this
  run's.
- **A static security scan**: a security finding; verify it, then fix, capture or dismiss it with
  a posted rationale by step 4's bar: security is material, so a likely one is fixed in this
  cycle; an unlikely one is fixed where the profile's `fixFloor` reaches it, else captured as
  worth fixing.
- **Any other check that runs on drafts**: a finding like a red CI run: a flaky or infrastructure
  failure is rerun as invariant I4 bounds it, a real one is reproduced and fixed.

A fix pushed for one of these runs that check again on the new head; step 7's settle, not another
read here, decides it is green.
