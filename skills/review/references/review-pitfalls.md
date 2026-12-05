---
load: contract
---
# Review pitfalls — rules learned from real review runs

Four short sections, each read from the step it serves. Every rule here was learned from a review
that went wrong quietly.

## When rounds do not converge

Rounds that keep producing findings of undiminished severity are not converging. Two signals,
strongest first: a fix creates new findings of the same severity (for example, an optimisation
added to silence one P1 that introduces two more); or severity is not decaying across rounds, when
findings should move from what the code does to what its tests and docs claim. Both are usually
visible within the first few rounds. Another round does not answer them: stop at the review
ledger's human gate and raise re-scoping there, naming the part that generates most findings.
Cutting scope is a person's decision, never one the loop takes alone, and whatever remains after a
cut is reviewed again as the review ledger requires.

A deferral is only honest if it goes through the loop's own deferral route (the tracked item), and
into the operator's docs when the change affects operators. It has to be true at commit time, not
intended.

## Judging what a test proves

When you delete or invert a fix to watch its test go red, switch the runner's
stop-at-first-failure setting off for that run (for example Vitest's `--bail 0`), because a
stop-at-first-failure run understates what broke. Then confirm every intended test actually ran.

A scripted stub whose fallback could hide an unintended call must refuse inputs it was not told
about: exact-match dispatch against a named registry, an error on anything else, and a list of
what ran so a test can assert positively which path was taken. One that falls through answers
questions it was never asked, and tests stay green while covering nothing. A stateful fake (an
in-memory cache answering a miss) is fine. Every "was not called" assertion needs a positive
assertion beside it; a negative alone is satisfied by any early exit.

Keep decisions as pure functions over plain values with real-value tests, and keep the I/O step
small enough that its test proves the boundary: what was written where, in what order, and
teardown.

## Reading a cloud reviewer's output

One cloud reviewer's "Previously missed (N)" heading can be a real escalation, a stale repeat of
something already fixed, or a first report on code that has not changed. Before classifying it,
read the quoted snippet against the current head and the review history, never the claim alone.

The visible comment count says nothing about the suppressed block: a count of 1 can sit over
several suppressed findings.

A stale code comment on a security-sensitive gate is a real finding, not a nit: comments are read
as the design.

A pull request author's personal automatic-review setting, or a repository setting, can request the
reviewer whatever the loop's config says. The timeline names the requester; a request within
seconds of a pull request opening or being marked ready points to such a setting.

## Running a local engine process

To stop an engine, end the job or process tree your own launch started, rooted at the id it
returned (a returned id can be a wrapper's, on Windows especially). Never stop one by a host-wide
match on its command line: that can end another session's review.

Output piped through a filter may be held back, often until the engine exits, depending on the
filter, and filtering loses the prose summary. So an empty log is not proof of a hang, and
a live process is not proof of progress: use the job's own deadline or progress signal.

## Cited by

- `skills/review/references/review-ledger.md` — reviewed-head rule: rounds that do not converge.
- `skills/ultracode-build/references/review-fanout.md` — verifying a finding that rests on a test.
- `skills/review/references/github-review-api.md` — reading the review body.
- `skills/review/references/delta-re-review.md` — checking on or stopping a launched local engine.
