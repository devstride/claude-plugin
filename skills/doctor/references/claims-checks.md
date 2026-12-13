---
load: contract
---
# Doctor checks for claims, the agent connection and the DevStride clearance provider

All read-only. Never print a credential or a holder; say only whether it is present.

## Ready for agents (§3)

Run `python3 "${CLAUDE_PLUGIN_ROOT}/hooks/presence-report.py" check` (no network, never a value)
and report its `AGENT CONNECTION:` line and its `PRESENCE:` line (a `Fix:` line sits between them
when the connection is not ready). Then run `python3 "${CLAUDE_PLUGIN_ROOT}/skills/machine/scripts/machine.py"
status` (no network, never a value) and report its lines: `MACHINE:`, then `ENROLLED: <slug> (owner
<username>)` per organization or `NOT ENROLLED`, and `WAITING:` for an enrollment still waiting.
`MACHINE FILES: cannot be read safely` → FAIL with its `Fix:` line, even beside a READY key.

- **This machine: enrolled, and kept connected.** Run `python3 "${CLAUDE_PLUGIN_ROOT}/skills/machine/scripts/machine.py"
  health` (no network; the rule behind the hook's reminder at every prompt) and `… supervisor status`.
  `MACHINE HEALTH: ok` → PASS, with each `CONNECTION:` state. Any other word → WARN, never PASS,
  even beside a READY key: its `SAYS:` line, Fix: its `FIX:` line. Linux with no systemd user manager has no supervisor, nor Windows that refused it (`ok` beside `SUPERVISOR: not installed`): its half is N/A. Any
  `PRESENCE: OFF (…)` but `no-key` → N/A: reporting is off. When this prompt's hook line says it started the supervisor's
  install, say "supervisor install started; the next prompt shows how it went"; when it started or
  found an enrollment, "enrollment started" (or "waiting"): "approve it in your browser", with its
  link and check code; once approved, where it can run, the supervisor installs by itself unless
  the person removed it or keeps a service file of their own. That report replaces this check's
  verdict and the not-enrolled `NOT READY` line's below: never name as a fix a command the hook has
  already started, and never start either yourself.
- **Run places.** Run `python3 "${CLAUDE_PLUGIN_ROOT}/skills/machine/scripts/machine.py" runs check`
  (no network) and print one line for each it prints. `RUN PLACES: none` → INFO, never a failure;
  `RUN PLACES: cannot be read safely (<reason>)` → WARN (no run can start), Fix: make the run-places
  file yours and closed to others (`chmod 600`), or remove it. Each `RUN PLACE: <dir>: ok` → PASS;
  `missing` or `not the top of a git checkout` → WARN, Fix: `/devstride:machine runs remove <dir>`.
  `UNATTENDED API KEY: refused (<reason>)` → WARN, Fix: make the file yours and closed to others
  (`chmod 600`), or remove it; `present` or `absent` → INFO, never the key.
- **`AGENT CONNECTION: READY (…)`** → PASS for the key alone (the machine is judged above), naming where the key was found by those fixed words
  only (the environment; the devstride connection, this project; the devstride connection, user
  level; an enrolled machine, with its organization and owner).
- **Whose key it is.** With a key, run `python3 "${CLAUDE_PLUGIN_ROOT}/hooks/presence-report.py"
  identity` (`KEY USER: <username>`) and call `whoami` over your own DevStride connection. Different
  members → FAIL: "this machine reports its sessions as <key user>, but you are signed in as <you>".
  Fix: replace the key with your own (`/devstride:setup connect`), or type
  `/devstride:machine unenroll`, then `/devstride:machine enroll` yourself. `KEY USER: unknown (…)` → WARN, as it reads.
- **`AGENT CONNECTION: NOT READY (this machine is not enrolled …)`** → WARN: "this machine is not
  enrolled, so its sessions are not on the Fleet". Fix: type `/devstride:machine enroll` yourself (a
  narrow key that can only report this member's sessions, hear their stops and read its own record).
- **`AGENT CONNECTION: NOT READY (this machine is enrolled …)`** → WARN, as it reads, with its `Fix:` line.
- **`AGENT CONNECTION: NOT READY (this machine's DevStride files cannot be read safely: …)`** →
  FAIL. Fix: the `Fix:` line `check` printed under it, relayed word for word (it suits the reason).
- **`AGENT CONNECTION: NOT READY (Claude Code's configuration file cannot be read safely: …)`** →
  FAIL. Fix: `chmod 600` on Claude Code's configuration file (`$CLAUDE_CONFIG_DIR/.claude.json`,
  else `~/.claude.json`) for `mode too open`; a link is replaced by the file itself; `not yours`
  and `too large` (over 16 MiB) are the person's to put right. Never the key-creation step: the
  key may already be there.
- **The `PRESENCE:` line** (`ON (…)` or `OFF (<reason>)`) is reported as it reads: `repo-null`
  and `machine-off` are someone's choice, never a gap; `command-blank` is a WARN (a `presence`
  block whose `command` is blank runs nothing), and so is `config-unreadable` (the config file
  cannot be read, so nothing is reported from this repository until it is mended).
- **`AGENT CONNECTION: NOT READY (DEVSTRIDE_BASE_URL …)`**, and any other `NOT READY (…)` → FAIL, with
  the `Fix:` line it prints.
- **Never print the stored entry**: `claude mcp get` shows a key-based entry's header values, so
  doctor never runs it and never advises it for one. A `devstride` server kept under another name,
  or only in a project `.mcp.json`, is not found: the fix is the same step.
- **Workflows** are checked in the same section:
  `${CLAUDE_PLUGIN_ROOT}/skills/doctor/references/workflows-checks.md`.

## `claims`

- **Absent or null** → "claims: not configured" (N/A, not a gap).
- **`provider: devstride`** → the agent's own DevStride connection must offer `claim_work`: list the
  connected DevStride server's tools (ToolSearch for `claim_work`) and never call one. Missing →
  FAIL: the server has no claims yet, or the key's user lacks `MANAGE_AGENT_CLAIMS`; `build-item`
  then runs without claims and says so once.
- **`commands`** → each command's first token resolves (§4's rule); never run one.
- **`expiryMinutes`** values outside 1..1440 are the validator's WARN: the default stands.

## `release.clearance` with `provider: devstride`

- **Status** → run `"${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/clearance-devstride.sh" status`
  once and report its first line. A clear or held answer passes; `UNKNOWN` FAILs naming the cause
  it prints.
- **Credentials** → present in the environment, in `release.clearance.credentialsFile`, or in the
  connection's own key, read from the connection (never an enrolled machine's, which
  the clearance provider does not read). A named file
  must exist and not be readable by group or others (`stat`: mode 600 or stricter); looser → FAIL,
  Fix: `chmod 600 <file>`. Report presence only.
