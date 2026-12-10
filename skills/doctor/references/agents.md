---
load: contract
---
# doctor `agents` — the Active Agents block, read-only

**Doctor writes nothing here**, in DevStride or anywhere else: only `list_boards`, `get_board`,
`search_items`, `list_comments`, `get_organization_metadata`, `get_work_type_hierarchy`,
`list_views`, `get_view_columns`, `get_active_agents_settings`, `python3 "${CLAUDE_PLUGIN_ROOT}/skills/setup/scripts/active-agents.py"`
(`validate`, `classify`), `board-placement.py` (`home`) and `deferred-container.py` (`match`, `settle`). The block and what it needs:
`${CLAUDE_PLUGIN_ROOT}/skills/setup/references/agents-mode.md`. Each finding's severity is the
`severity` `classify` gives it.

- **Board placement, whatever the block says** — `boardPlacement` is checked on every run of
  this section: `${CLAUDE_PLUGIN_ROOT}/skills/doctor/references/boards.md`.
- **No block** (absent or null) → still look for the board: `list_boards` (every page) into
  `classify` with `configured: false` and `boards` (id, label, archived). `not-adopted` → INFO
  "Active Agents board found but not adopted; run `/devstride:setup agents`". `no-board` → INFO
  "no Active Agents board; `/devstride:setup agents` creates one". Neither is a FAIL, and nothing
  else below is checked.
- **The block is valid** — `validate`; each `ERROR` line is a FAIL.
- **`boardId` null** → FAIL: the board is not adopted, so the build loop places no root.
- **The snapshot** — build `classify`'s input: the board (`get_board`: exists, archived); its
  items with their work types (`search_items`, every page), and for each item that is not a leaf
  its `remaining` value leaves (`hierarchyRoles.leaf` descendants neither Done nor landed, the
  deferred container counting in neither; without git, a leaf counts as landed by its status or
  landed comment); the leaf types (`hierarchyRoles.leaf`, else the hierarchy's childless levels)
  and the plan-root types (every other type) with each one's tag group; `rootLevel` as the block
  sets it; the tag (by `tagName`) and every tag group's list (`get_organization_metadata`,
  `include: "all"`); the items carrying the tag, with whether each is Done (`search_items` on the
  tag); the board table views (`list_views`, location `board`), the adopted one with its columns
  (`get_view_columns`: identifier and visible; a layout it does not save is an empty list); the
  organization's recorded board and tag (`get_active_agents_settings`, read only) as `settings`,
  with the block's `boardId`.
  - `board` — missing or archived; `tag` — missing; `tag-allowed` — a plan-root type whose tag
    group lacks the tag. Fix for these three: `/devstride:setup agents`.
  - `root-level` — `rootLevel` names no work type above the leaves (matched case-insensitively,
    so an organization's own spelling works when written that way). Fix: the block, by hand.
  - `settings-unrecorded` — the organization has no tag recorded, so the server tags no plan;
    `settings-differ` (WARN) — it records another board or tag. Fix: `/devstride:setup agents`
    as an admin.
  - `done-on-board` — a plan root on the board with nothing left to build: the numbers. Fix, by
    the owner: move it back by hand, or run `/devstride:build-item <root> --board-root <root>`
    (its terminal exit takes that root off, back to the board it came from or its work type's
    home board, but the run may first
    carry landed work on to its release). Report only: doctor never runs or offers that run.
    Each such root's **Closing** decision (build-item's `deferred-container.md`), read only:
    `closable` and the numbers that would close, or what keeps it open.
  - `leaf-on-board` — leaf items (Stories, Defects) on the board: the count, then the first five
    numbers. `tag-on-done` — the tag on a Done item: the numbers. Fix: those items, by hand.
  - `tag-group` — a plan-root type with no tag group: INFO, skipped by setup.
  - `view` — INFO, never a FAIL (the owner may have changed the columns on purpose): no shared
    Active Agents table view (fix: `/devstride:setup agents`), more than one (the duplicates are
    for the owner to remove), or a starting column the view does not show.
- **A leftover `commands` key** → WARN: it is ignored; `/devstride:setup agents` removes it.
- **`boardPlacement.homeSweep` true** → for each work type with a home board
  (`board-placement.py home`), the count of its items on no board (`search_items`, `hasNoBoard`),
  read only: what the next build-loop run will move.
- **The DevStride connection lacks `list_views` or `get_view_columns`** → the `view` check is
  UNVERIFIABLE, said so; the rest still runs.

## Cited by

- `skills/doctor/SKILL.md` §8
- `skills/doctor/references/boards.md`
- `skills/setup/references/agents-mode.md` (the scan)
