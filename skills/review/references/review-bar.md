---
load: contract
---
# One review bar, the review budget, and the one list of what was decided

Every reviewer the loop runs (Claude's finders, a local CLI engine such as Codex, a cloud
reviewer, a person's thread) and every round of a review answers to ONE bar. A fix round, or a
held release, happens only for a finding at or above it. The owner reads one plain list per story
and per release of what was fixed, dismissed and handed on, and why. A team may also set a
budget: once it is spent with a serious problem still open, the loop stops and asks the owner
rather than opening cycle after cycle. This file is the authority; `review`, `risk-check` and
`review-story` cite it, and `python3 "${CLAUDE_PLUGIN_ROOT}/skills/review/scripts/review-bar.py"`
is the code every decision runs through.

## The bar

`review-bar.py triage` places each finding, whoever raised it:

| Bar | Which findings | What happens |
|---|---|---|
| `blocker` | a P1, or a finding both likely and material (a serious P2; a security finding is material) | fixed under every profile; holds the release while open; the only thing that opens a cycle past the target |
| `floor` | at or above the profile's `fixFloor` but not a blocker (`p1-security`: any security finding; `all-confirmed`: any real finding; `likely-important`: none beyond the blockers) | fixed now; holds while open; never opens a cycle past the target, and its fix's follow-up is sized to the fix (`delta-re-review.md`: the main agent alone when it changes no running code) |
| `below` | everything else real and in scope (under `likely-important`, an unlikely security finding too) | dismissed with its one-line reason, unless worth fixing (`capture-findings` step 1 says which, and where each goes); never a round, never a hold, and a fix made for it anyway is sized the same way |
| `out-of-scope` | real, but not this change's | captured when worth fixing, else dismissed; never a round |
| `refuted` | checked and not real | dropped |

**Every engine's findings reach the triage.** `triage` is given `engines`, one `{engine, result}`
per engine the cycle ran, with the result (`findings`, `no-findings`, `failed`) it gave
`review-gate.py round`, and every finding with its `engine`: one name, or, for a duplicate merged
into one id with every source kept, the list of engines that raised it, each counted in `byEngine`;
an `imported: true` finding (a caller's hand-off, such as the fast path's risk-check findings)
keeps its engine, which need not have run this cycle. It refuses when an engine that
returned findings has none in the request, a finding names an engine that did not run, a finding
has no disposition, or a finding at the bar is dismissed or captured instead of fixed
(below-bar treatment of a finding at the bar is a silent waiver). The one exception is
`accepted`: the owner, after a budget stop, accepted the finding by name as a tracked item; it
names that `item` and the owner's `reason`, and the list shows it as accepted by the owner. A refusal is the review's to
correct before the cycle ends; it never settles over one. At settlement it runs once more with
`final` true, which also refuses any finding still `open`. The answer's `holds` are what the
release waits on, `opensCycle` the findings that may open a cycle past the target, and
`neverHold` the ones that may do neither.

## The one list

`triage`'s `text` and `html` are the list: Fixed, Dismissed with the reason, Follow-ups (with
where each went) and Checked and not real, one line per finding with its engine. Where it goes:

- **A story on the fast path** (no pull request): `review-story` posts the `html` as one comment
  on the story's item (`add_comment` with `{ html }`) once its review settles. A re-run whose list
  is unchanged posts nothing.
- **A pull request** (a story's own, an epic release, a release): at step 8 `review` posts the
  last `final` triage's `text` as one pull-request comment headed `Review findings`, and the human
  recap repeats the counts.

## The budget

`review.budget` (`cycles`, `minutes`, either or both; absent or null: no budget) is the team's
limit on one review. Before opening any cycle after the first, `review` runs `review-bar.py
budget` with the budget, the cycles finished, the review's start time, now, and as `open` every
blocker still open or fixed but not yet confirmed by a later cycle (the last triage's
`opensCycle`), each with its latest evidence; `risk-check` does the same before it re-verifies a
fix, the finding it re-verifies included.

- `off` or `continue`: carry on as before.
- `stop`: say its message and STOP for a person: `review` with the release held (the pull request
  stays a draft, no merge), `risk-check` as `NEEDS DECISION` with the message as its question.
  The blocker stays open: a stop never marks it fixed, dismissed or resolved. Work resumes when
  new evidence arrives (a fix pushed, which the next cycle checks) or the owner decides: another
  route to fix it, more review, or a tracked follow-up the owner accepts by name.

The budget changes who decides, never whether a serious problem is fixed: no profile floor is
lowered, every required check still runs, and an accepted blocker is filed, never forgotten.

## Cited by

- `skills/review/SKILL.md` — the safety-continuation floor and step 5 (the budget), step 4 (the
  triage) and step 8 (the list).
- `skills/risk-check/SKILL.md` — step 5 (the budget).
- `skills/build-item/references/epic-release-steps.md` — the list on the epic release.
- `skills/risk-check/references/story-risk-check.md` — the universal fix floor, the budget.
- `skills/review-story/references/review-routes.md` — the fast path posts the list on the item.
