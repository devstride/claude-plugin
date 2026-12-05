---
load: contract
---
# The move to DevStride — what `/devstride:update` did, in plain words

Read by `skills/update/SKILL.md` when the helper's result carries a `sourceMove` other than
`already` or `switch-off`.

**What a move is.** Claude Code's own `claude plugin marketplace add` points this machine's one
registration of the `devstride` catalog at DevStride's address, with Claude Code's background
updates for it turned on. Its declaration lives in one personal settings file: the person's own
when they declare the catalog or the install is machine-wide, else the checkout's
`.claude/settings.local.json`, which the clone's own exclude file makes git ignore. The person's
other settings on that entry are put back. It never removes a catalog, uninstalls, or edits a
committed file.

**Its results.** Each carries a `notice` with a `line`: say it in plain words, never pasted raw.

- `moved`: say how to go back, as the line does.
- the notice's `kind` is `ask`: nothing was left half-done; the next session start, or
  `/devstride:update` again, retries.
- its `kind` is `fix`: give the line's fix as the next step (an administrator, a pin, Claude Code's
  version or command, a settings file, an older copy elsewhere). Never suggest `/devstride:update`
  again for these: it meets the same hold. A pin older than any release DevStride's catalog holds
  (the result carries `retiredPin`) is the exception: its line says the version is ending and gives
  the steps, which remove the pin first and then run `/devstride:update`; give every step and both
  sets of commands exactly as written.

A held or failed move never stops the update itself.

## Cited by

- `skills/update/SKILL.md` — **Moving to DevStride**.
