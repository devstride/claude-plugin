---
name: update
description: Update the exact DevStride plugin installation that loaded this command to the latest published version, verify the installed copy, and explain when to reload. Use only when the user directly invokes /devstride:update or explicitly asks to update the DevStride plugin now.
user-invocable: true
disable-model-invocation: true
allowed-tools: Read(/${CLAUDE_PLUGIN_ROOT}/**)
---

**Human output.** Read `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/plain-language-output.md` once per top-level run; composed skills reuse it. Apply it to every message.

This is a standalone user-authorized update, never a build-loop step. It may change the active
user/project/local install. It may not change config, override a pin, guess between installs,
remove/re-add a marketplace, or change an administrator-managed install. The one exception is the
move to DevStride below, only while DevStride has switched it on: `claude plugin marketplace add`
from DevStride's address, its declaration kept in one personal settings file, never a removal.

Argument: $ARGUMENTS — empty updates the install this session runs. `all` updates every project
install on this machine instead: read `${CLAUDE_PLUGIN_ROOT}/skills/update/references/update-all.md`
and follow it in place of the rest of this file.

Run exactly:

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/skills/update/scripts/update-plugin.py" apply --root "${CLAUDE_PLUGIN_ROOT}" --allow-source-move
```

The helper bypasses background-check caches and switches, finds the exact loaded copy, verifies the
release (a GitHub tag, or the checksum DevStride's catalog gives its zip) and installed files, and
checks disk again. Never substitute guessed commands or treat an exit code as proof.

**Moving to DevStride.** While DevStride has switched the move on, the helper first moves this
machine's registration of the catalog to DevStride on the person's authority, then updates from it.
For a `sourceMove` other than `already` or `switch-off`, read
`${CLAUDE_PLUGIN_ROOT}/skills/update/references/source-move.md` before saying it.

Translate its one JSON result; never paste it raw:

- `updated`/`current` plus `safeToReload: true`: four short lines — **Running**, **Installed**,
  **Install**, **Result**. Explain user scope as shared on this machine; project/local as this repo
  only. Keep the exact id and scope in parentheses.
- `blocked`: explain the safety stop. Never bypass a pin, administrator boundary, duplicate, or
  missing repository binding. For a user-scope copy beside this repository's project copy, recommend
  keeping the project one (the recommended scope) and removing the other with
  `claude plugin uninstall <id> --scope user --keep-data`; other repositories then need their own.
  For `marketplace-shallow-lock`: once no `git` or `claude plugin` process works in that marketplace
  folder, the user removes the named file and reruns `/devstride:update`. A `pinNotice`: give it
  in full, every step and command as written. A `repository-channel` hold: give its
  `channelNotice` in full; never switch the machine's channel yourself.
- `current`, code `ahead-of-channel`: this copy is newer than the machine's channel serves; kept.
- `failed`: say which stage failed and that success is unproved. If `manualInspectionRequired`,
  give no mutation command: Claude cannot prove which copy is safe to change. If
  `repairRequired`, **do not reload or invoke another DevStride skill**; separately ask permission
  to preserve data and reinstall, run `repairCommands` only on yes, then rerun the helper.
  Otherwise give only `retryCommand` when present.

Only for `updated`/`current` with both `safeToReload` and `reloadRequired` true, finish:
**Run `/reload-plugins` before another DevStride command and confirm it reports no DevStride load
error. If reload is unavailable or fails, restart Claude Code.** Stop after this handoff.

It runs as written from 3.5.1; older copies need the README's two-command bootstrap once.
