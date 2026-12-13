---
load: contract
---
# Session presence — every running session reports its live status

A fleet view built from work claims shows only sessions that hold a claim. A session reviewing,
fixing, waiting on tests or waiting for its person has no row, so the view undercounts exactly
when someone is watching it. Presence closes that gap: the plugin's hooks report every session,
whatever it is doing, inside a repository or not. The hook is `hooks/presence.py`; its docstring
is the contract in full.

## Two reporters, and which one runs

Decided per session by `skills/build-item/scripts/presence_settings.py`, in this order:

1. **Off.** `DEVSTRIDE_PRESENCE` set to `0` (or `false`, `off`, `no`) switches a whole machine off,
   a repository's own command included. `"presence": null` in `.claude/ds-config.json` switches a
   repository off. Nothing runs and nothing is written. **These are the only two switches.** (A
   config file that is there but cannot be read switches nothing on: off until it is mended.)
2. **The repository's own command**, when its block names one:
   `"presence": { "command": "<the repository's own command>", "intervalMinutes"?: 5 }`. It always
   wins over the built-in reporter, and what a report means, where it is stored and when it expires
   are then the repository's, behind its command. A blank `command` runs nothing.
3. **Otherwise the built-in reporter**, `hooks/presence-report.py`: no block, an empty block, a
   block with only `intervalMinutes`, a repository with no config file, or a session outside any
   repository. It sends each report to DevStride (the tool `report_session_presence`) with the API
   key the machine's DevStride connection carries, or the machine's own credential for the
   session's organization (The one key). **With neither nothing runs and no record is written**:
   every session start shows the person one line saying why the session is not on the Fleet.
   Separately, **every prompt a person types** (and the status line's Machine segment) names the one
   command to type while this machine is not enrolled in the session's organization (a key does not
   count) or is enrolled there for another member, or, on macOS, Windows or Linux run by systemd, its supervisor is not installed, running or connected
   (`skills/build-item/scripts/machine_health.py`: local files only). The person's own `unenroll` or
   `supervisor remove` never silences it; reporting switched off does, and it is silent in a session
   nobody is at, at a prompt nobody typed (a loop's), at a typed `/devstride:machine` line and where
   another line of the hook already spoke.

`intervalMinutes` (an integer, 1 to 60) is the keeper's beat: default 5 with a command, 1 for the
built-in reporter; one out of range reads as that default, and doctor warns.

## The one key

An agentic machine reports with one DevStride credential: the API key its DevStride connection
carries, or the credential of the organization the machine is enrolled in (below). The built-in reporter and the DevStride release clearance provider find it in one place,
`skills/build-item/scripts/devstride_connection.py`, in one order: the environment
(`DEVSTRIDE_API_KEY`, `DEVSTRIDE_API_SECRET`, `DEVSTRIDE_ORG_ID`); for the clearance provider only,
the file `release.clearance.credentialsFile` names; then the server named `devstride` in Claude
Code's configuration file (`$CLAUDE_CONFIG_DIR/.claude.json`, else `~/.claude.json`), first the
session's own project entry (the repository's main checkout, then the checkout, then the session's
directory), then the user-level entry. An entry counts only when its address is a DevStride API
host followed by `/mcp` and it holds literal values for the key, the secret and the organization
id; the three and the address are taken together from that one entry. The file is read only when
it is a regular file the user (or root) owns, not a link, at most 16 MiB, with no group or other
permission bits.

The key goes only to an `https://api(-<stage>).devstride.(com|dev)` host, redirects are refused,
every call is bounded, and no hook prints or logs a secret, puts one on a command line or adds one
to a child's environment. The plugin never asks for a key in the chat. A project `.mcp.json` is not
read, nor a `devstride` server kept under another name, nor Claude Code's own sign-in token.

**An enrolled machine.** A person types `/devstride:machine enroll` once per organization. In a
session a person is at, the presence hook makes the machine's id and a 32-byte secret (owner-only
files) and shows the approval link (the API host with `api` made `app`, `/oauth/enroll-machine`;
only the secret's SHA-256 is in it) and a six-character check code. A detached process opens the
browser, asks DevStride every 5 seconds for 10 minutes, keeps the credential (its secret is the
machine's own) and, on macOS, Windows or Linux run by systemd, installs the supervisor right after the approval (one line
for both, the next hook event's), unless the person removed it or keeps a service file of their own. The agent calls no tool and holds no secret. A typed
`/devstride:setup` or `/devstride:doctor` also starts the enrollment where the session's organization
has none and none waits (an expired one restarts at the next), or, once enrolled, `supervisor install`
(on those systems) where none is or the plugin's own is not running or not checking in; never over a
service file of the person's own, never again after the person's own `unenroll` or `supervisor remove`
(the reminder stays), for another person's enrollment, with reporting off, while the machine is
enrolled and the session's organization is not yet known, or while a machine file cannot be read
safely; only a person's typed line, never the agent or an unattended session.
`status` says where it is enrolled; `unenroll`, or Agents → Fleet, removes it. Files, 0600
in 0700 folders, in `$XDG_CONFIG_HOME/devstride-plugin/` (else `~/.config/…`, `%APPDATA%\…` on
Windows): `machine.json`, `machines/<organization id>.json`, `enroll.pending.json` while one waits;
an older `session-reporter.json` is copied once and removed at the next enroll or unenroll.

**Which organization a session reports to:** a supervisor's `DEVSTRIDE_SUPERVISED_ORG_ID`, only
when enrolled there; a key's own organization, with the machine's credential there in its place;
a single enrollment whose owner is in no other organization; else what the session's own `whoami`
named (the first DevStride skill asks once; kept in `session-org/`). A
machine not enrolled there, or another person's session, is told to enroll. A credential answered `wrong-machine`, or no longer known, moves to `<file>.refused`: at once on a 401, after 15 minutes of the gateway's bare refusal (outages
give it too). DevStride refuses a machine key on every route but the report, the stop check and
its own record, so the release clearance provider never reads it.

**The supervisor** keeps an enrolled computer connected with no session open:
`/devstride:machine supervisor install` (typed; the hook starts it) writes a per-user LaunchAgent
(macOS), systemd user unit (Linux) or, on Windows, a scheduled task of the person's own (where
Windows refuses one, a start-at-sign-in entry; no administrator rights either way) that runs
`skills/machine/scripts/supervisor.py` through a launcher kept in the configuration folder, which
starts the copy the machine's sessions last loaded. Per enrollment it checks in with the machine's
key (`POST …/agent-machines/<id>/check-in`, every minute) and, where the organization switched
machine commands on, holds a WebSocket to the address the check-in hands out, with a one-time
ticket and a ping every 10 seconds. A refused key closes the socket, retried every 30 minutes. `supervisor status` reads
`${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/supervisor/status.json` (owner-only, no ticket or key,
like its 1 MB log); `supervisor remove` undoes the install.

## The session's item

A session names its item through its branch once it has cut one. Before that, the item it is on
is kept on this machine by `skills/build-item/scripts/session_item.py`: the build loop's
`lease-checkout` step records the one item its purpose names, and `claim-story` the story it
claimed; `return-checkout` and the completion step forget it, and so does the session's end when the
built-in reporter reports it (otherwise the record goes at the 7-day prune). The
presence hook reports it as the item while the branch names none, in a repository only. The
built-in reporter reads the item's title once (one `get_item` call; a key that may not read items,
an enrolled machine's, leaves the bare number), and `hooks/session-title.py` hands both to the
repository's `session.titleCommand` as `SESSION_ITEM` and `SESSION_ITEM_TITLE`, so a repository
can name a session after the item it is on; with no such command the hook names it after that item
itself (`session.autoTitle`). The record is
`${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/session-item/<session>.json`, owner-only.

## What the built-in reporter sends

`event`, `sessionId`, `state`, `machine`, `machineUid` (the machine's own id), `machineId` (its record,
only with a machine credential), `label` (the session's own name), `branch`, `checkout`
(the folder's base name, never a path; none outside a repository), `item`, `pluginVersion`,
`pluginSource` (`github`, `devstride` or `other`),
`intervalMinutes`, `reportedAt`, `activeAt`, `busySince`, `renameApplied` and, on an end, `endReason`:
the values of the variables below, cleaned (control characters become spaces; cut to 500 characters for the
branch and checkout, 200 for the machine and label, 64 for the item, version and end reason), and `activity`
(below). **Never a prompt, a reply, a command line, a tool's output, a file's content, a path outside the
checkout or the machine's address.** Reports go to the organization the key
belongs to. Any member's agent reports its own sessions; who may read the fleet view is the
organization's to grant, so a member's sessions are visible to its administrators.

The server answers `recorded`, `ended`, `stale` (an older report than the one stored) or
`not-owner` (the session's row belongs to another user); all four are ordinary. **It fails open,
quietly:** one attempt, 15 seconds at most, never on a turn's clock, never a word printed. A server
with no such tool, or one that refuses the key (HTTP 401 or 403), quiets the session's reports for
30 minutes; an unreachable or failing server (a timeout, HTTP 429 or 5xx), or a refusal that sets
a machine credential aside, for 2 minutes, so a session shows again soon after the machine is
enrolled again; the next good answer clears it. An end that falls inside a quiet window
is not sent: the row lapses by silence.

**What the session did.** A `recorded` answer carries `recordActivity: true` only while the organization
keeps agent conversations. The reporter switches noting on: the presence hook
appends a line to `${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/session-activity/<session>.jsonl`
(owner-only, no network call) for each tool call that finished, each message the person sent and each
turn that ended, and the next report carries the newest 60 as `activity`. An entry is `at`, `kind`
(`tool`, `prompt`, `turn-end`) and, for a tool, its name and at most 160 characters of `text`: Bash,
Agent and Task give the call's own `description` (never the command or prompt); Read, Edit, Write and
NotebookEdit the file's path inside the checkout, its name alone outside it; Skill the skill's name;
WebFetch the address's host; every other tool none. Identical entries in a row become one with a
`count`. Credentials and e-mail addresses are withheld before sending and again by DevStride. Notes go
once a report is recorded; an answer without `recordActivity: true`, a `not-owner` answer, another
organization's key and an end switch noting off and remove them. A repository's own command sends none.

**A rename asked for on the Agent Fleet** comes back on a `recorded` answer as `rename`. The
reporter keeps it (`<session>.request.json` beside the title hook's records, owner-only) and
`hooks/session-title.py` sets it as the session's title at the next prompt, start, resume or fork,
as `/rename` would, once, over any title and before any `session.titleCommand`. Once it is set,
reports send its time as `renameApplied`; a `recorded` answer without one, or an end, drops it.

## Connecting this machine

The body of `/devstride:setup connect`: the one step, done once per machine, that makes the
DevStride connection key-based for a person who wants a full key, and otherwise points to the
machine's enrollment.

It needs no repository: run it from any directory, with none of setup's repository checks.

1. First call `whoami` over your own DevStride connection, when it works, so both checks below judge
   this session's own organization and member. Run `python3 "${CLAUDE_PLUGIN_ROOT}/hooks/presence-report.py" check` and read its first line
   (and the `Fix:` line under a `NOT READY`). With a `READY` and no `PRESENCE: OFF`, setup's full run included, also run
   `python3 "${CLAUDE_PLUGIN_ROOT}/skills/machine/scripts/machine.py" health`: a word but `ok` is a
   warning, never ready, with its `SAYS:` and `FIX:` lines (and each `ENROLLED:` line it prints), unless this prompt's hook line says it
   started or found the enrollment or the supervisor's install: then say that, as step 3 does, and
   name no command.
2. `AGENT CONNECTION: READY (enrolled machine, …)` → say the machine reports as an enrolled
   machine, and go on to step 3's full-key step only if the person still wants a key. Any other
   `AGENT CONNECTION: READY (…)` → say where the key was found, in those fixed words only, and
   stop, offering the proof (step 4). One exception: `READY (key from the environment)` while
   `claude mcp list` shows no connected `devstride` server means live status works but the skills
   have no DevStride tools: give step 3's command, which builds the connection from those same
   variables.
   `AGENT CONNECTION: NOT READY (DEVSTRIDE_BASE_URL …)` → the key is there and its address is
   wrong: give the `Fix:` line it printed, then run `check` again. Never the key-creation step.
3. `AGENT CONNECTION: NOT READY (Claude Code's configuration file cannot be read safely: …)` →
   the key may already be there: give that file's fix (`chmod 600` for `mode too open`; a link
   replaced by the file itself), then run `check` again. `NOT READY (this machine's DevStride files
   …)` or `NOT READY (this machine is enrolled …)` → give the `Fix:` line it printed. Any other
   `NOT READY (…)` → say in plain words that this machine is connected by browser sign-in only (or
   not at all), and: "enrollment started: approve it in your browser" with the link and check code
   when this prompt's hook line says it started one, "enrollment waiting: approve it in your
   browser" the same way when it says one is waiting (never start another), else that typing
   `/devstride:machine enroll` puts it on the Fleet; once approved, on macOS, Windows or Linux run by systemd, its supervisor installs by itself. For a full key, give the
   one step, for the person to do **in their own terminal**: create a key in DevStride under
   Profile Settings, API Keys (a role that cannot is told to ask an administrator for the
   permission to create API keys); with the key, the secret and the organization id held in the
   three variables, run

   ```bash
   claude mcp add --transport http --scope user devstride https://api.devstride.com/mcp \
     --header "X-DevStride-Api-Key: $DEVSTRIDE_API_KEY" \
     --header "X-DevStride-Api-Secret: $DEVSTRIDE_API_SECRET" \
     --header "X-DevStride-Organization-Id: $DEVSTRIDE_ORG_ID"
   ```

   then `claude mcp logout plugin:devstride:devstride`, and restart Claude Code. The command writes
   the key into Claude Code's own user configuration, the single place the agent's tools and the
   reporter both read it from. The sign-out matters: two live DevStride connections expose the
   same tool names, and a call can reach the wrong organization.
4. When the person says it is done, run `check` again. **Only after a typed yes**, run
   `python3 "${CLAUDE_PLUGIN_ROOT}/hooks/presence-report.py" prove` (it sends a start and an end for
   a throwaway session) and report its one `PROOF:` line.

**Setup never asks for a key, a secret or an organization id in the chat, never runs that command
itself or through the `!` prefix (its output would join the conversation), never prints the stored
entry, and writes no file of its own.**

## When a report is sent

| When | `PRESENCE_EVENT` | `PRESENCE_STATE` |
| --- | --- | --- |
| Session start (new, resumed, after `/clear`; not after a compaction) | `start` | `starting` |
| A prompt, with no report yet in this session, or after an `end` | `start` | `working` |
| A prompt, a minute or more after the last report, or from another checkout | `beat` | `working` |
| A tool call starting or ending, or an MCP prompt answered, in `starting`, `waiting` or `idle` (a turn with no prompt), unless a question or prompt waits | `beat` | `working` |
| A question or plan approval from the main conversation (`AskUserQuestion`, `ExitPlanMode`), or a permission or elicitation prompt unanswered for about 6 seconds | `beat` | `waiting` |
| A finished turn that asked nothing; nothing after an `end` | `beat` | `idle` |
| A finished turn that left its own background work running (a test run, a background helper; not a teammate) | `beat` | `working` |
| The idle prompt, about 60 seconds after a finished turn, unless background work runs, the turn ended on an API error, or a question or permission prompt is still open (still `waiting`) | `beat` | `idle` |
| An interrupted turn (Esc), which fires no hook: the keeper reads it from the end of the transcript while `working` or `waiting` (an Esc on a question or permission prompt) | `beat` | `idle` |
| The keeper, when the last report is `intervalMinutes` old, a held change is 30 seconds old, or the session was renamed | `beat` | the latest |
| Session end (`PRESENCE_END_REASON`: `clear`, `logout`, …) | `end` | `ended` |
| The keeper finds the session's process gone (killed, crashed) | `end` (reason `gone`) | `ended` |
| The keeper ends an unattended session a person stopped on the Fleet (below) | `end` (reason `stopped`) | `ended` |

A state change within 30 seconds of the last report is held and carried by the next report.
Reports for one session run one at a time; each is numbered when queued, and one overtaken by a
newer report is dropped, so a late `end` never follows a resumed session's `start`. The keeper,
one detached process per session, wakes every 5 seconds and checks every 10, keeps a long turn visible and exits
once the session ends, its record goes, reporting is switched off, the connection loses its key or
the session loads another plugin version, whose next hook event starts its own. A session that
moves to a place where reporting is off keeps reporting under the one it came from, and so does a
session its repository's command reports when it moves to a place that names no command (the
built-in reporter never takes it over); one outside a repository that walks into one beats from it.

## A stop asked for on the Agent Fleet

A person can stop one session, or every session of the organization, on Agents → Fleet. The
keeper asks DevStride whether its session was stopped (the tool `sync_session_stop`, through
`hooks/presence-report.py stop-sync`: 10 seconds at most a call) at its first wake, then every 15
seconds while the session starts or works and every 60 while it waits or idles (every 15 while a stop is
kept). It asks with
either reporter, wherever the machine's DevStride connection carries a key or the machine has a
credential for the session's organization; with neither, or with presence switched off (no
keeper runs), a stop cannot reach the session. A server with no such
tool, or an HTTP 401 or 403 from the address, is left alone for 30 minutes; a refusal that comes
back as the tool's own error is asked again at the next check. No refusal of a stop check sets a
machine credential aside: the presence report decides that.

- **What is kept.** A stop the server names is kept in
  `${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/stop/<session>.json` (owner-only: the stop's id,
  who asked, when, why and its scope), and the server is told at once that this machine heard it
  (`acknowledged`). A report's `recorded` answer may carry the stop as well. **Only a definite
  answer changes the record:** `stop: null` removes it; an error, a timeout or an unreachable
  server changes nothing, so nothing is ever blocked by a stop this machine has not heard.
- **What it stops.** While the record is there, `hooks/stop-gate.py` (first on every tool call and
  every prompt; it reads that one file and uses no network) refuses every tool call, a helper
  agent's included, and ends the turn, and refuses every prompt, each with the one line
  `skills/build-item/scripts/session_stop.py` writes: "Stopped from DevStride by <name> at <this
  machine's time>: <the reason, or no reason given>. This session runs no more tools or workflow
  steps until a person allows it to continue on Agents → Fleet." The step runner refuses `start`,
  `next`, `done`, `wait` and `resume` for the session with the same line (`stopped-by-director`,
  exit 2, the run left as it was); `status` still answers. A command the session had already
  started runs to its end. A record that is there but cannot be read counts as a stop; any other
  failure in the gate lets the session through.
- **A session with no person at it is ended.** A session is unattended when it was started with
  `-p` or `--print`, by an SDK (`CLAUDE_CODE_ENTRYPOINT` starts with `sdk`) or with
  `DEVSTRIDE_UNATTENDED=1`: nobody would read a refusal there. Once the server knows the stop was
  heard, the keeper asks that session's process to end (SIGTERM; on Windows `taskkill /T /F`),
  only while the process still has the start time recorded for it, so a reused process id is never
  signalled, and reports `end` with the reason `stopped`. A session with a person at it is never
  signalled.
- **Going on.** A person allows the session to continue on Agents → Fleet: the keeper's next check
  removes the record, leaving a one-time note the gate adds to the next prompt,
  and `resume` carries a workflow run on where it stopped. A record removed by hand comes back
  while the stop is open. A session the stop ended has no keeper, so when started again its start
  runs the check at once, waiting at most 3 seconds, before its first prompt reaches the gate; a slower
  answer still lands, for the start after.
- **Faster on a connected machine.** Where the supervisor runs and machine commands are on, a stop
  or rename also arrives as a command signed for that machine alone and is kept in about a second;
  the checks above still hear a stop that never arrives that way.

## A permission prompt answered in DevStride

On a machine whose supervisor is running, a permission prompt left at a terminal also waits in
DevStride, where the session's person can Approve it, Approve it for the rest of the run, or Deny it.
`hooks/permission-request.py` runs whenever Claude Code is about to ask for permission. It exits at
once, with no output and no network call, unless the prompt is the main conversation's (a helper
agent's is answered at the terminal, as before), the session's live-status record exists and does not
say nobody is at it, and the supervisor's status file (`supervisor/status.json`, fresher than two
minutes, its process alive) shows the machine enrolled in the session's organization with machine
commands on. Then:

- **It waits for the prompt to go unanswered.** Up to 15 seconds, until the live-status record says
  the session is waiting on its person (Claude Code says so a few seconds after a prompt opens). A
  prompt answered sooner never leaves the machine.
- **It files the request** with the machine's credential: the tool's name, the one-line summary
  (for a shell command the command itself, up to 4,000 characters), whether that summary is the whole
  of the call, and the rule's label, built as the unattended reference says ("A request put to a
  person"); never a file's content or the transcript. A request that is not whole (cut, or withheld
  because something in it is shaped like a credential) can only be denied in DevStride, which says so;
  it can still be approved at the terminal. Anyone but the session's person sees a tool other than a
  command, file, address or query tool by its name only. It finds the call in the session's transcript
  first, and files nothing when it cannot, since it could then never see the terminal answer.
- **It waits for the first of:** an answer record the supervisor wrote for this session and request
  (`${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/permission/<session>.<request>.json`, owner-only,
  taken and removed at once; one another user could write, or naming another request, is ignored),
  printed as the hook's decision; the call's result in the transcript, or the hook being ended, which
  means the terminal answered (closed as answered at the terminal); the session's process gone
  (closed as session ended); thirty minutes (closed as timed out, nothing printed: the prompt stays).
  At two minutes it files the same request again, which is when DevStride notifies the person.

The prompt stays open and answerable at the terminal the whole time, and an answer there always
stands. Found by hand on Claude Code 2.1.340 (macOS) before this was built: a Deny at the terminal
ends the hook at once with a terminate signal; an Approve there runs the call while the hook keeps
waiting until it is ended later, so the hook closes the request as soon as the call's result is in
the transcript; an allow, an allow with a rule for the session, and a deny the hook prints are
applied and close the prompt. Claude Code gives the hook 1,900 seconds, more than its longest run (15
seconds' wait, a filing, 30 minutes and a close, each call at most 15 seconds).

One side effect is Claude Code's own and reaches every machine with the plugin, the supervisor running
or not: Claude Code keeps its prompt before removing a critical path (such as `rm -rf ~`) on while any
permission-request hook is registered, whatever the hook answers. So a person who runs with permissions
bypassed and had turned that prompt off with `CLAUDE_CODE_EVEN_MORE_DANGEROUSLY_SKIP_PERMISSIONS=1`
sees it again. Nothing else changes where the hook exits at once: the prompt and its answer are Claude
Code's as before.

The supervisor writes the answer record when the answer arrives (a signed `answer-permission-request`
command for this machine), waits up to 5 seconds for the hook to take it, and otherwise removes it and
tells DevStride nothing was waiting. A session a run started from DevStride is answered through its
launcher instead. Codex sessions are not handled.

## What a repository's command receives

Run from the repository root through the shell, at most 20 seconds, never on the hook's own
clock (the hook spawns it and returns). The built-in reporter is given the same variables (and no
arguments), from the repository root or the session's directory. Exported: `PRESENCE_EVENT`, `PRESENCE_STATE`,
`PRESENCE_SESSION_ID`, `PRESENCE_MACHINE` (the claim machine name),
`PRESENCE_CHECKOUT` (the checkout's root; empty outside a repository, as the branch and item then are), `PRESENCE_BRANCH`, `PRESENCE_ITEM` (an item number the branch name carries as its own
segment, such as `I20100` in `jane/03-14-26/I20100-attachment-storage`; else the item the session
leased a checkout or claimed a story for ("The session's item", above); else empty),
`PRESENCE_PLUGIN_VERSION` (the sender's), `PRESENCE_PLUGIN_SOURCE`, `PRESENCE_INTERVAL_MINUTES`, `PRESENCE_END_REASON` (on `end` only),
`PRESENCE_AT` (when queued, in epoch milliseconds, rising with each report, so an
older one can be dropped), `PRESENCE_ACTIVE_AT` (the last hook event or interrupt, epoch milliseconds, but never
`end`, a turn ended on an API error or an idle prompt, unless the session has no other; may be empty), `PRESENCE_BUSY_SINCE` (epoch milliseconds, digits only:
the earliest start of a tool call still open, or when a finished turn left background work running;
empty when neither, and on `end`), `PRESENCE_MACHINE_UID`, `PRESENCE_MACHINE_ID`, `PRESENCE_UNATTENDED` (`1` when nobody is at the session: started with `-p`, by an SDK,
or with `DEVSTRIDE_UNATTENDED=1`, read again at each start, so a session reopened at a terminal sends it empty; a
repository's reporter sends it as `unattended: true`, else null, so the Agent Fleet tags the row Unattended), and
`CLAUDE_CODE_SESSION_ID` and `CLAUDE_PID`, so the repository can resolve the session's own
name. Its exit code is kept in the session's local record; nothing reads it as a verdict.

## Rules a repository's implementation should keep

- **Display only.** Presence never decides who acts; claims do. It may renew or release claims
  its own session holds.
- **Expire on the server.** A report not renewed within a few intervals means the session is gone:
  a machine that sleeps or loses power sends no `end`.
- **Alive is not active.** A hung turn still beats. Activity is stamped before and after each tool
  call (a refused call closes when its batch ends), so `working` with an old `PRESENCE_ACTIVE_AT` and no `PRESENCE_BUSY_SINCE` is hung (or
  stopped by a usage limit, which stamps nothing); `working` with a `PRESENCE_BUSY_SINCE` is inside
  one long step or waiting on its own background work, and deserves a longer allowance, not none.
  `waiting` (it asked its person something) and `idle` (its turn ended, nothing asked) are never
  hung. An interrupt fires no hook, not even the idle
  prompt: the keeper reads Claude Code's interrupt entry at the end of the transcript and reports
  `idle` (a transcript it cannot read changes nothing; a local command typed within ten seconds
  of the interrupt hides it until the idle prompt 60 seconds after that command). A background
  helper still running after the interrupt reports `working` again at its next tool call. One
  blind spot: no hook marks a permission approval, so an approved command that runs long reads
  `waiting` until it ends.
- **Fail fast and quietly.** A slow or failing command costs that one report, never a turn.
- **Quote every variable.** A branch name can hold shell syntax: pass `"$PRESENCE_BRANCH"`
  quoted, or read the variables from the environment in code.

## Cited by

- `skills/setup/references/config-defaults.md` — the Session presence section.
- `schemas/seam-registry.json` — `presence.command`'s contract.
- `hooks/presence.py` and `hooks/presence-report.py` — their docstrings.
- `hooks/stop-gate.py` and `skills/build-item/scripts/session_stop.py` — their docstrings (a stop
  asked for on the Agent Fleet).
- `hooks/permission-request.py` — its docstring (a permission prompt answered in DevStride).
- `skills/setup/SKILL.md` — the `connect` mode; `skills/doctor/SKILL.md` §3 and
  `skills/doctor/references/claims-checks.md` — "Ready for agents".
- `README.md` — "Connect to DevStride" and "Live status on the Fleet".
