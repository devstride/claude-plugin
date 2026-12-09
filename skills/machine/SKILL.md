---
name: machine
description: Enroll this computer in a DevStride organization so its sessions show on the Agent Fleet under the right person, see where it is enrolled, or remove it; install, check or remove the supervisor that keeps it connected with no session open; choose the repositories whose release backstop it runs; set checkouts aside for runs started from DevStride. Use only when the user directly types /devstride:machine enroll, status, unenroll, supervisor, backstop or runs.
user-invocable: true
disable-model-invocation: true
allowed-tools: Read(/${CLAUDE_PLUGIN_ROOT}/**)
---

**Human output.** Read `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/plain-language-output.md` once per top-level run; composed skills reuse it. Apply it to every message.

Enrolled once per organization, a computer's sessions show as one machine under its person
(removable on Agents → Fleet). The contract is in
`${CLAUDE_PLUGIN_ROOT}/skills/setup/references/session-presence.md` ("The one key", its paragraph on an enrolled machine).

- `enroll`: the plugin's own hook has already started it the moment the line was typed (or, with words after it, refused it). It made
  this computer's secret, opened the approval page in the browser and showed the person a link and
  a six-character check code. The approval happens in the browser, within 10 minutes; the hook
  tells the person when it is done, and on macOS and on Linux run by systemd the supervisor installs right after it
  (unless the person removed it, or keeps a service file of their own).
- A person's typed `/devstride:setup` or `/devstride:doctor` makes the hook start the enrollment where
  this computer is not enrolled in the session's organization, else `supervisor install` where none is
  or the plugin's own is not running or not checking in; never again after the person's own `unenroll` or `supervisor
  remove`, over a service file of theirs, with reporting off,
  for another person's enrollment, while the machine is enrolled and the session's organization
  is not yet known, or while a machine file cannot be read safely.
- `unenroll [--organization <slug>]`: the hook has already started removing this computer; with
  more than one enrollment it needs the slug and has said so.
- Until the computer is enrolled and, on macOS and on Linux run by systemd, its supervisor connected, every prompt a
  person types names the one command to type (and the status line shows it); an `unenroll` or
  `supervisor remove` never silences it, reporting switched off does.
- `status [--check]`: says where this computer is enrolled, and an enrollment still waiting.
  `--check` also asks DevStride once per organization whether it still knows this computer.
- `supervisor install` / `supervisor remove`: the hook has already started it; the outcome shows at
  the next prompt. Install keeps this computer connected to DevStride whenever it is on (macOS and
  Linux; not Windows yet), so Agents → Fleet shows Connected, Checking in or Offline; a live
  connection only where the organization switched machine commands on. A Mac nobody is logged in to
  shows Offline; on Linux the person runs `loginctl enable-linger <user>` to stay connected logged out.
- `supervisor status`: run `machine.py supervisor status` (the path below) and show its lines in
  plain words; nothing else.
- `runs allow <directory>` / `runs remove <directory>`: the hook has already made the change (or refused
  it in one line) the moment the line was typed; a session with nobody at it changes nothing. They set a
  checkout aside for runs a person starts from DevStride on this machine, with nobody at the terminal.
- `runs list`: run `machine.py runs list` (the path below) and show its lines in plain words; nothing
  else. What runs are, the optional API key file and what Stop does:
  `${CLAUDE_PLUGIN_ROOT}/skills/machine/references/unattended-runs.md`.
- `backstop add|remove|list`: run `python3 "${CLAUDE_PLUGIN_ROOT}/skills/machine/scripts/backstop-schedule.py"`
  with that word, once, in the repository, and show its lines in plain words. What it turns on:
  `${CLAUDE_PLUGIN_ROOT}/skills/release/references/backstop.md`, "Who runs it".

For every other form, run exactly this once (add `--check` only when the person typed it), and show its
lines to the person in plain words:

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/skills/machine/scripts/machine.py" status
```

No hook line about `enroll`, `unenroll` or `supervisor install|remove` → the person runs `machine.py` with that
word in their own terminal (print the command, path filled in). No hook line about `runs allow|remove` → say the
person types the line again in a session they are at. Do nothing else. Never run `machine.py enroll`, `unenroll`,
`supervisor install|remove`, and never change the run places yourself, never call a DevStride tool
for this, and never ask for, read or repeat a key or a secret: none is ever shown to you.
