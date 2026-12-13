---
load: rationale
---
# Release-unit shaping — why the boundary rules are what they are

The rules live in the body's step 2; this file holds the reasoning, read when proposing the
release-unit breakdown or when a user asks why a boundary is wrong.

## Why vertical value slices

The release-unit item is a MECHANICAL release boundary, not just a conceptual one: the delivery
loop gives each release unit its own integration branch, batches its story merges onto it, and
when the last story lands cuts the branch → develop release PR through the full review loop
(automatically only when `epicIntegrationBranches.autoRelease` is enabled; otherwise it stops at
release-ready and an owner cuts it). So
when a release unit's leaves have all landed on its branch it SHIPS as one reviewed increment —
which is why it must deliver real, end-user-visible value ON ITS OWN (a develop merge of "nothing usable yet"
is a pointless release). Every release unit costs a full review: too many micro release units
create release overhead, a mega one becomes a long-lived branch drifting from develop.
Horizontal technical layers each ship nothing usable alone; a foundation that genuinely must
precede value belongs INSIDE the first value-delivering release unit that needs it, as its
early stories — and one that truly fans out to several release units is marked an explicit
internal enabler, a deliberate exception rather than the norm. Hence the shaping question: "if
we shipped only this release unit and stopped, what can the end consumer now do?" — "nothing
yet" means the boundary is wrong.

## Why edges between two release units run one way

A leaf landed on its release unit's integration branch satisfies dependents in that unit only;
across units a blocker counts once its unit has released, or once it is in a status that clears blockers
(`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/next-unblocked.md`). If a leaf of unit A
waits on a leaf of unit B while a leaf of B waits on a leaf of A, each release waits on the other
and neither ever ships. So cross-unit edges point one way — from the unit that ships first to the
one after it — and a leaf spliced next to landed work joins that work's unit.

## Why production-safety questions belong in planning

Where promotion of the release source to production is frequent (daily or on demand), there is
no soak period and no later tidy-up window: the moment a release unit merges to the development
branch it reaches real customers within hours. A leaf is free to be half-built on the
integration branch; the release unit is not when it leaves. That is why the three questions —
blast radius (who is exposed day one, and what gates it), billable/account-global/externally
visible infrastructure (an owner decision, not a footnote in a bill), and intra-release-unit
deploy ordering (a stack naming a handler a later leaf creates fails the deploy for everyone) —
are asked while SHAPING, and their answers land in the release-unit spec's Release-safety
section, where the delivery loop meets them at the release gate instead of rediscovering them.

## Why deferred work never parks under a value release unit

Deferred enhancements, tech debt, compat-shim removals and "harden later" items under a value
release unit stop it ever reaching zero remaining leaves, so its release can never cut — and
under frequent promotion that means the release unit never ships or someone hand-waves a
partial release. So the parking place is ONE plain container directly under the PLAN ROOT
(`${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/deferred-container.md`: titled by
`defects.deferredContainerTitle`, a bug or a follow-up alike), and it is deliberately NOT a release unit: anything the
loop can cut has to reach zero, and a bucket that fills as fast as it drains never will. The
same reasoning rules out the edge type. A `blocked_by` edge would splice parked work back into
the dependency chain — giving it an execution position, an `[N]` number and eventually a build
agent — which is the opposite of deferring it; a related-to edge records WHICH item it came
from without scheduling anything. That is also why the container's children are
never auto-selected: `build-item` walks the chain, and they are not on it.

Discovered SCOPE is the deliberate exception. A new story that the plan genuinely needs is not
deferred work — it belongs in the chain, so it splices in through `insert-story` and takes its
execution number like any other leaf. A leaf whose theme does not match its release unit is a
rehoming signal, not a naming problem.

## Cited by

- `skills/plan/SKILL.md` — step 2's pointer ("read it when proposing the breakdown, or when a
  user asks why a boundary is wrong") and step 5's one-way rule for edges between release units.
