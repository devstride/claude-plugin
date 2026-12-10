---
load: contract
---
# The published-data gate

Read by `merge-story` before every merge, on both paths, every profile. A repository lists in
`.claude/ds-config.json` `publishedData` the files its consumers read: each entry has a `name`,
its `paths` (a path ending in `/` is a folder and covers every file under it; any other path is
that one file; never a pattern), the `test` command that proves what consumers see, what that test
`proves`, and the DevStride user who is its `owner`. No `publishedData`: skip this page.

A change that touches a declared path lands only when its test passed on the exact commit that
lands and a notice to its owner is recorded on the item. It is a gate, never a judged comment:
consequence notices (`skills/build-item/references/consequence-notices.md`) stay as they are for
everything else.

1. **Run the gate** in the story's checkout, on `commit`:
   `python3 "${CLAUDE_PLUGIN_ROOT}/skills/build-item/scripts/published-data.py" gate` with
   `{"base": "origin/<workingBase>", "head": "<commit>"}`. It reads the declarations from the
   config, the changed files from git, runs each touched declaration's test in the top folder and
   keeps the result for this commit. `none` → go on. `failed` → `MERGE: BLOCKED published data
   <name>: its test failed`, naming the end of its output; the story is fixed and checked again.
   Exit 2 (the declarations unreadable, git failing) → `MERGE: BLOCKED published data not checked:
   <its line>`: never merge without the gate.
2. **`passed` → tell each owner**, one comment on the item per touched declaration, the owner
   @-mentioned (the `{ html }` form, resolved with `resolve_user`): what changed (the touched
   paths), what the test proves, that it passed on `commit`. Keep each comment's id.
3. **Record it**: the same script's `record` with the same request plus `notices`
   (`[{"name", "commentId", "owner"}]`, `owner` exactly as declared). It answers `clear` with the
   merge body lines, which go into the fast merge's commit body or the pull request's body. Exit 2
   names what is missing: `MERGE: BLOCKED published data not cleared: <its line>`. A comment that
   cannot be posted is the same block: never merge without the record.

A refreshed head (`MERGE: REFRESHED`) runs the gate again: a pass on an earlier commit never
counts. An owner who cannot be resolved is a block for a person, never a notice to someone else.

## Cited by

- `skills/merge-story/references/merge-paths.md` — item 7 of the merge order, on both paths.
- `skills/merge-story/SKILL.md` — step 5 (the gate before the consequence notices).
