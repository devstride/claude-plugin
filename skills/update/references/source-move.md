---
load: contract
---
# The move to DevStride — what `/devstride:update` did, in plain words

Read by `skills/update/SKILL.md` when the helper's result carries a `sourceMove` other than
`already` or `switch-off`.

**What a move is.** One declaration of the `devstride` catalog naming DevStride's address, in one
settings file. When the person's own Claude Code settings declare the catalog (or the install is a
user install), those settings decide: their entry is changed and the catalog is added again from
DevStride's address with `claude plugin marketplace add` (if that fails, their old entry is put back).
Otherwise the repository's git-ignored `.claude/settings.local.json` gets the declaration, and
Claude Code reads it at the next session start. A move never removes a catalog, never uninstalls,
and never edits a committed file.

**Its results.** `moved` (registered from DevStride now) or `declared` (written; Claude Code reads it
at the next start); `failed` (say it, and that the next session start tries again); or `held` with
a reason, said in plain words:

- `managed-install`: ask the administrator to point the catalog at the DevStride address it names.
- `repository-pinned`: the pin holds; name the one-version address it gives.
- `claude-code-too-old`: update Claude Code to the version named, then start a new session.
- `settings-unsafe`: the file named cannot be written, and why.
- `older-install-elsewhere`: update the plugin in the repository named first.
- `other-checkout`, `install-unknown`, `marketplace-other`: run `/devstride:doctor`.

A held or failed move never stops the update itself.

## Cited by

- `skills/update/SKILL.md` — **Moving to DevStride**.
