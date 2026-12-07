---
load: contract
---
# Every install on this machine — `/devstride:update all`

Read by `skills/update/SKILL.md` when its argument is `all`.

A machine with several checkouts has one project install per checkout, and only the one a session
runs updates at its start. Run exactly:

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/skills/update/scripts/update-plugin.py" apply-all
```

It updates each project install on this machine in its own checkout, one after another, and never
moves the machine's registration of the catalog. A repository with a workflow run touched in the
last day, in any of its checkouts, is skipped (`run-in-progress`): an install never changes under a
live run. Run it between sessions, or from a schedule of the person's own: a session open in
another checkout keeps the version it loaded until its next start or `/reload-plugins`.

Give one line per entry of `installs`: the checkout, then updated (from and to), current, or why
it was left: a pin, another channel (its `channelNotice` in full), a run in progress, an install
copy no longer on disk (`install-missing`), or a failure with its `code`. Never switch the
machine's channel yourself, nor run a `channelNotice`'s commands: another repository on this
machine may want the channel it has. An entry with `repairRequired` or `manualInspectionRequired`:
say so and give no command; the person runs `/devstride:update` in that checkout. A top-level
`failed` answer: say the update of every install did not run, with its `code`. It never moves a
machine-wide install: that one updates from the session that runs it.

## Cited by

- `skills/update/SKILL.md` — the `all` argument.
