---
name: capture-findings
description: "Hand on unfixed findings as notes on planned items, spliced scope or one-offs built next."
---

**Human output.** Read `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/plain-language-output.md` once per top-level run; composed skills reuse it. Apply it to every message.

Read `${CLAUDE_PLUGIN_ROOT}/skills/release/references/step-skills.md` first: the rule every step skill follows.

Arguments: $ARGUMENTS — one JSON object, the `capture@1` payload
(`${CLAUDE_PLUGIN_ROOT}/schemas/step-contracts.json`): `item`, `oneOff`, and the results of the
build (`build`), the risk check (`riskCheck`) and the review (`review`): it hands on their
`newWork`, and puts their `deferrals` (each owned by an existing item) on their owners. The epic release calls it too, for its
release unit's review (`item` is the release unit; only `review` is given).

## Verdict

`FINDINGS: FILED [<items>] | NONE`

## Every finding ends one way

Fixed now; noted on the planned item whose own work fixes it; spliced as discovered scope; a
one-off the loop builds next; or dismissed with a one-line reason.
**Nothing is ever filed as deferred work**: a finding is never filed as deferred work, in the plan's
deferred container or on any item nobody builds.

## Steps

1. **What is handed on.** A finding worth fixing is a P1, a security finding, or one both likely
   and material (the bar of `review` step 4); any other is dismissed, never filed, and a finding a
   step already dismissed is never filed.
2. **Owned by an existing item** (a deferral): one comment on that item, never filed again.
3. **Discovered scope the plan itself needs → `/devstride:insert-story`** (`insert-defect` for a
   bug), spliced so selection reaches it; a fix to code only on the epic's branch is such scope. Never for a one-off (`oneOff` true): it has no chain.
4. **Anything else worth fixing → a new one-off** the loop builds next. Create it as
   `${CLAUDE_PLUGIN_ROOT}/skills/create-story/references/one-off-handoff.md` step 1 does (a Defect
   with `isBug: true` for a bug, else a Story; an honest spec with its evidence), never its step 2,
   and placed without asking: under the parent of the item the finding came from (for the epic
   release's review, under the release unit), on the board `boardPlacement` resolves (else none),
   assigned to the current user (`whoami`), with one related-to edge (`add_relationship`, its type
   read from the schema) to that item.
5. Report what went where: each finding and its new or existing item. Nothing to hand on → `NONE`.

Every item number written is the one `create_item` or the splicing skill returned, read back with
`get_item`; never composed.

## Result

After the verdict and its evidence, one fenced `json` block: `filed` (each item created or
commented on, with the finding it holds), `inserted` (each item spliced into the plan) and
`oneOffs` (each new one-off's number, in the order found: `build-item` builds them next).

**Step rules.** This step only; verdict first; safe to re-run (a finding whose item exists, related to its
source or spliced into its plan, is found, never filed twice); config wins; it starts no subagent and never decides what runs next.
