---
load: contract
---
# The home sweep — unplaced work goes to its work type's home board

Only when `.claude/ds-config.json` sets `boardPlacement.homeSweep` to `true`; once per build-loop
run, at the first pickup. A work type's home board is the one long-lived board a repository rule
places that type alone on (`python3 "${CLAUDE_PLUGIN_ROOT}/skills/setup/scripts/board-placement.py" home`,
repository rules only). An item on any board is never moved: that board is a person's choice.

1. `get_organization_metadata`: the work types that are not archived.
2. `home` with `{"workTypes": [<their names>]}`; the types whose home is not null.
3. For each such type, `search_items` with `itemType: "workitem"`, `workTypeId: [<id>]`,
   `hasNoBoard: true`, `fields: ["number", "boardId"]` and `limit: 100`, every page, at most 20
   pages; past that, one line naming the type, and the rest wait for the next run.
4. For each item: `get_item` with its `boardId` and `permissions`; now on a board (someone placed
   it meanwhile), or `canUpdate` false → skip it, counted; else `move_to_board` it to the home board.

One line in the progress table: moved, skipped, failed, per home board. Every call fails open: a
refusal or an error is counted and the loop goes on; the sweep never blocks a story.

## Cited by

- `skills/build-item/references/active-agents.md`
