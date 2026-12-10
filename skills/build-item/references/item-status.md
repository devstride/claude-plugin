---
load: contract
---
# Item status — the one rule for status moves at start and landing

`python3 "${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/item-status.py" decide` decides an item's
status move and comment as its build starts (`story-lifecycle`'s start step) and lands (its
complete step, a train merge, an epic or plan merge). Its docstring is the contract; `item-status-fixtures.json` beside
it holds the canonical cases. Any other tool that moves item status for the loop (a repository's
own CLI, a script) runs this file, never a copy.

0. `start` only, with `boardPlacement` set in `.claude/ds-config.json`: first apply
   `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/board-placement.md` in full, so step 1
   reads the board the item starts on. Unset → nothing: skip to step 1.
1. Read the item (`statusId`; its board's `statusCollectionId` via `get_board`, else its team's)
   and `get_workspace_context` (`statuses`, `statusCollections`).
2. Pipe one JSON request into `decide`:
   - `event`: `start`, `landed`, or `no-change` (investigated, nothing needed changing: Done, with
     `noChange` `{conclusion, evidence?, checks?}` as the comment's record);
   - `item`: `{number, statusId, statusCollectionId?}` (no board and no team → omit: the default);
   - `workspace`: `{statuses, statusCollections}` as read;
   - `target` (landed only): `{kind, branch, sha?, pullRequest?, releaseUnit?, releaseTarget?}`, where
     `kind` is `routing.py target`'s kind (an `explicit` branch that is the epic's: `epic`). Only
     `base` is Done; every other kind lands (merged status and the landed comment);
   - `mergedStatusName`: `epicIntegrationBranches.mergedStatusName` as configured; leave it out when absent.
3. Exit 0: `statusId` present → `update_item` to it and read the item back; absent → leave the
   status. `comment` present → `add_comment` it, whatever the status did. Show `message`.
   Exit 2 or 1 → move nothing, post nothing, and report its `item-status:` line.
4. After exit 0 on a `landed` event whose target kind is `train` or `base`, once the merge is
   pushed: quote when it will be live and record the quote on the item
   (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/estimates.md`, Quoting at landing).

`item-status.py` never moves an item out of a done-type status (the landed comment still posts) and never posts
progress comments.

## Cited by

- `skills/story-lifecycle/references/start.md` and `complete.md` — the start and landed moves.
- `skills/build-item/references/next-unblocked.md` — the merged status of a landed leaf.
- `skills/build-item/references/board-placement.md` — step 0's placement.
- `skills/release/references/estimates.md` — step 4's quote at landing.
