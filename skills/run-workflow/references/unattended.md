---
load: contract
---
# Running a workflow with nobody at the terminal

`${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py` starts one headless Claude Code
session for one item (or, for Release, for the repository), opens the workflow's entry command in it, watches it, and ends it. The step
runner still decides every step. What the session may do without asking is fixed when it starts,
from the workflow's `unattended` block and the launcher's own deny floor ("What the lists do and do
not prevent", below); anything else is refused at once, and the step that met it is handed back to a
person rather than left waiting at a prompt nobody can see. A run the machine's supervisor started
puts such a call to the session's person in DevStride instead ("A request put to a person", below).

```
python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py" run --workflow <id> --item <item> [--cwd <dir>] [--session-id <uuid>] [--plugin-dir <dir>] [--resume-session <uuid>] [--control-stdin [--route-prompts]] [--leased] [--key-connection-only | --sign-in-connection-only]
python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py" run --workflow release [--cwd <dir>] [--session-id <uuid>] [--plugin-dir <dir>]
python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/workflow.py" result      # {"session"|"runId"|"item": …}: the result a launch left
python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py" settle --session-id <uuid> --item <item> --cwd <dir> [--workflow <id>]
python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py" rules --workflow <id> [--cwd <dir>]
python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/unattended.py" probe [--only <control>,<control>]
```

`rules` prints, as one JSON object, the `allowedTools` and `deniedTools` a launch of the built-in
workflow in that folder would hand Claude Code; it starts nothing and needs no key.

It reads nothing from its input unless told to, so a scheduled job runs it unchanged. `run` needs
Claude Code 2.1.259 or later (the first that refuses every prompt with `--permission-prompts none`). The machine's
supervisor starts it for a run a person started from DevStride, with two more flags:

- `--resume-session <uuid>` carries that session on (Claude Code's `--resume`) instead of starting one;
  it must be the session `--session-id` names. When Claude Code cannot find it on this machine the
  session ends before it starts, and the `ended` line says `"resumeFailed": true`.
- `--control-stdin` reads the launcher's own input: one JSON object a line, each a control for the
  session (a person's answer to a permission request, below, and the two here, each naming an `id`
  its answer repeats; any other is read and ignored). When the input closes, the launcher ends its
  session as a terminate signal does, so it never outlives the program holding its input. The two:
  - `{"control": "interrupt", "id"}` interrupts the turn over the session's input. Only a success
    answer from Claude Code within 5 seconds counts: it is answered `interrupted`, and the session is
    held open for its person (afresh, if already waiting); a turn it ended has its own result (an
    error) skipped, once, and a message ends the hold. Any other result is read as always: a turn or
    spend limit ends the step even then, and a later result during the hold (a background task's turn)
    takes the turn-end rule. An error answer, no answer, or a turn that ends before its answer is
    `control-refused` and holds nothing. A held session that gets no message within 10 minutes ends,
    handing its step back with `Interrupted from DevStride, and no message followed`. With
    `--route-prompts`, every request the interrupted turn held is withdrawn (`permission-withdrawn`):
    an answer for it is not waiting, and it never ends the session after its 30 minutes.
  - `{"control": "message", "id", "text"}` sends the session `text` (trimmed; 1 to 4,000 characters,
    no control character but a newline or a tab) as a message from its person, and ends any hold.
    Answered `message-delivered` with `when`: `now` when no turn was running, else `end-of-turn`:
    Claude Code reads a message that arrives during a turn when that turn's work allows, and answers
    both in one result. The text is never printed.

  A control that cannot be carried out is answered `control-refused` with `reason`: `not-running`
  (no session has started its run yet, or it has ended), `not-supported` (Claude Code did not
  answer the interrupt), `turn-ended` (the turn ended before it answered), Claude Code's own error
  for an interrupt it refused, or `bad-message`.
- `--route-prompts` (only with `--control-stdin`) routes the session's permission prompts to the
  launcher instead of refusing them ("A request put to a person", below). Without it a launcher
  refuses every prompt, exactly as before. The supervisor files each request with the machine's own
  credential, whichever DevStride connection the session was given.
- `--key-connection-only` gives the session ONE DevStride connection: the key this folder resolves
  to, handed to Claude Code as the only server it loads (a private file, removed when the run ends),
  so a server a repository or settings file names is never used; no tool of the plugin's own
  signed-in connection is allowed, and that whole server is denied. Refused
  `organization-unconfirmed` when no key resolves, or it is not for the organization the starting
  program names. For a starting program that bound the run to one organization by that key.
- `--sign-in-connection-only` gives it the plugin's own signed-in connection alone: no tool of a
  server named `devstride` is allowed, and that whole server is denied. For a starting program that
  found no key and bound the run by the sign-in. Whose sign-in that is is confirmed before the item
  is named: the session's first message asks for one call of that connection's `whoami` (allowed
  whatever the block lists) and nothing else, saying the work follows in the next message, and the
  entry command follows only when that call, in that turn (what an earlier one recorded is removed
  first), named the organization `DEVSTRIDE_SUPERVISED_ORG_ID` names, as the person this machine is
  enrolled there by.
  Otherwise the session ends, no item text having reached it, and the `ended` line says
  `"organizationUnconfirmed": true`.

`settle` applies "How a session ends" to a session whose launcher is gone (its process died): nothing
when a person's stop is on record, otherwise each open run of the session with a step issued is handed
back with `The session's process ended with this step still open`. It prints the same `ended` line,
and writes that ending into the launch's result.

## The `unattended` block

A definition's optional top-level block. The step runner ignores it; the launcher reads it.

| Key | Required | Meaning |
|---|---|---|
| `allowedTools` | yes | 1 to 200 Claude Code allow rules, passed as written, plus the plugin folder's read rule (`Read(/${CLAUDE_PLUGIN_ROOT}/**)`), which the launcher always adds so a session never stops to ask to read its own step instructions. `${CLAUDE_PLUGIN_ROOT}` stands for the plugin folder: a rule naming it is given twice when the folder is a link, as given and resolved. A rule is 1 to 300 characters, never starts with `-`, and holds no control character. |
| `maxTurns` | yes | The turn limit, a whole number of at least 1. |
| `maxBudgetUsd` | yes | The spend limit in whole dollars, at least 1. |
| `maxMinutes` | yes | The time limit in minutes from the session's start, at least 1. |
| `model` | no | A model alias or id. |
| `effort` | no | `low`, `medium`, `high`, `xhigh` or `max`. |

Unknown keys are kept. The launcher's `check_block` is the rule; `scripts/check-workflows.py`, the
definition schema and DevStride's own validation hold the same one.

Which block governs: when the machine holds a full DevStride key, the launcher asks for the workflow
the organization uses for the item, exactly as a session does
(`${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/references/fetching-the-workflow.md`). A match that is
whole, passes its integrity check and does not need a newer plugin governs, and must carry its own
block: an organization's workflow is never run on the built-in's tools. Otherwise the built-in
definition's block governs, and `started` says why (`not-fetched`, `no-match`, `incomplete`,
`integrity` or `plugin-too-old`). When it could not ask (no key: a run signed in through the
browser), got no answer or got one it cannot use, the limits a starting program passed in `DEVSTRIDE_RUN_UNATTENDED` govern
instead: the organization's workflow DevStride matched when it issued the start, as JSON
`{workflowId, name, version, block}`, checked as a fetched block is (refused `bad-unattended-block`)
and never given to the session. A run with no item (Release) always runs on the built-in block,
`fallback` `no-item`.

Then the launcher looks for the run the session's entry command will carry on: the session's own
open run for the item, else the newest unfinished one another session left for it in this
repository on this machine, found exactly as the step runner's `resume` finds it and only read.
Such a run keeps the definition it pinned when it started, and that definition's block governs when
it is no looser than the one just chosen: each of its allow rules is one of that block's, and each
limit no higher (`source` `run`, its `runId`, `pinned` `governs`). So a run that started under a
stricter version keeps it after a looser one is published. A pinned block looser in anything never
widens what a later session may do, because a run's state holds whatever definition the step runner
was handed, and the block just chosen never widens it either: each limit is the lower of the two
and the allow rules are those both list (`pinned` `stricter-of-both`); with no pinned block the
block just chosen governs (`pinned` `no-block`), each with the run's `runId`.

The machine's own Claude Code settings still apply, as to any session a person starts there. A
repository's own commands, which no workflow can name, go in its `unattended.allowedTools` list in
`.claude/ds-config.json` (allow rules of the same shape as a block's, at most 200): every unattended
session gets them beside the workflow's rules and the launcher's own (the plugin's folder, its
scripts run by their own path, `sleep`, the read-only `get_work_type_hierarchy` and
`list_behaviors` under both connection names, a push notification). Unlike `.claude/settings.json` they
need no workspace trust and never allow anything in a session a person runs. The deny floor wins
over all of them; a faulty entry refuses the launch (`bad-unattended-block`, naming
`.claude/ds-config.json unattended.allowedTools[<n>]`). A Markdown file in the checkout's
`.claude/` (the lessons file) or under its `skills/` or `rules/` is written with
`skills/build-item/scripts/claude_store.py`, which writes nothing else there, in any letter case
(settings, the config, `hooks/`, agents, commands and scripts stay a person's), and refuses a
Markdown file whose opening block grants tools, hooks, a permission mode or servers.

The text appended to the session's system prompt says nobody is there, to start nothing beyond the
item, which rules it was given and how to keep to them (a script by its full path, one command at a
time, files read, searched and changed through Claude Code's own tools), and that a command the repository's configuration
names runs as written, left to its settings. It gets a folder of its own (`--add-dir`, removed at
the end) for a script's input files: a here-document is refused under every rule, `< <file>` from
that folder is not. Claude Code asks before any write inside `.git`, so a receipt or review ledger
is stored by `skills/build-item/scripts/git_store.py`.

## What it refuses to start

Exit 2, one line on standard error `unattended: <code>: <message>`, and nothing on standard output:

- `bad-request` — a flag missing or malformed, or an `--item` for a release;
- `nested` — the launcher (or its probe) was started inside a session that itself runs with nobody
  at the terminal, which never starts another;
- `no-workflow` — no entry for that workflow id (this version has two: `build`, opened with
  `/devstride:build-item <item>`, and `release`, opened with `/devstride:release backstop` for the
  repository, with no item);
- `no-claude`, `claude-too-old`;
- `cannot-report` — the session would not show its live status, the run's history is switched off,
  or the machine holds no key it could be sent with: a run nobody can see is never started;
- `no-unattended-block`, `bad-unattended-block` (naming the first faulty path, the repository's own
  list's included).

## What it prints

One JSON object a line, each with `event` and `at` (UTC):

- `started` — `result` (the launch's result file, on `ended` too), `sessionId`, `name` (`<item> <workflow name>`; `Release backstop` for a release), `pid`, `claudeCode`, `signIn` (a word,
  never a key), `workflow` (`id`, `name`, `version`, `source`, `fallback`; `runId` and `pinned` when a
  run is carried on), `allowedTools`, `deniedTools`, `limits`, `model`, `effort`, `cwd`;
- `denied` — `tool` and `subagent`; never the call's input;
- `handed-back` — `run`, `step`, `reason`;
- `interrupted`, `message-delivered` (with `when`) and `control-refused` (with `control` and
  `reason`) — the answer to a control on the input (`--control-stdin`), naming its `id`;
- with `--route-prompts`: `permission-request` (`requestId`, `tool`, `summary`, `summaryComplete`,
  `ruleLabel` or null; never a file's content), `permission-answered` (`requestId`, `answer`), `permission-not-waiting`
  (`requestId`: an answer for a request it does not hold), `permission-timed-out` (`requestId`) and
  `permission-withdrawn` (`requestId`: its turn was interrupted from DevStride, so it waits no more);
- `ended`, always last — `outcome` (`finished`, `waiting`, `stopped` or `failed`), `run`, `step`,
  `reason`, `turns` (the sum of each result's turns), `costUsd` (Claude Code's own estimate of the
  session's spend, which each result already carries as a running total), `minutes`, and
  `takeover`: the folder and `claude --resume <session id>`.

Exit 0 once `ended` is printed, whatever the outcome; 1 when the launcher itself failed. A release
session that leaves no unfinished run (its backstop check started no release, or the release it ran
finished) ends `finished`, with no `run` or `step`, and the first line of its last message as the
`reason`; the run's own history says which.

## The result a run leaves

Every launch leaves one JSON file, written first as `running` and again at every ending, a refusal
to start included: the one record of how a run ended. **Read
`${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/references/run-result.md` for its fields, what `next`
says and how to read it** (`workflow.py result`).

## How a session starts

Claude Code runs a session's start hooks before its first message, and prints nothing more until
that message arrives. So the launcher sends nothing until the session's live-status record shows a
report DevStride accepted (up to a minute): a session the Fleet could not show never receives the
item, and ends `failed` with `The session wrote no live-status record` or `DevStride did not accept
the session's live status, so it would not show on the Fleet`. Then it sends the entry command and
waits for the session's start line, which must name this copy of the plugin. The run's time limit
counts from before the session starts, so a slow start-up uses it up too.

## How a session ends

- **A refused call** (the session's or a subagent's), **a limit**, or **an error result**: the
  session is ended at once, and each step it left issued is handed back with the reason
  (`Refused with nobody to ask: <tool>: <program>`, naming only the program a refused command ran,
  never its arguments, which can carry a password; `Reached the turn limit (<n> turns) with nobody to
  ask`, and so on).
- **A turn that ends** with the run finished, stopped, parked at an approval gate or never opened:
  the input is closed and the session ends by itself.
- **A turn that ends with a step still issued**: when the session's live status says it left work
  running in the background, the session stays open for that work's result; otherwise the step is
  handed back with the first line of the session's last message, and its person is asked the whole
  message (up to 1,000 characters). When a person's message was sent during that turn, the launcher
  first waits up to 10 seconds for the session to start its next turn (a notice it prints between
  turns, such as a rate limit, starts none), and watches that turn as
  any other.
- **A terminate, interrupt or hang-up signal** to the launcher ends the session and hands the step
  back (a hang-up already ignored with `nohup` stays ignored).
- **A person's stop** from the Agent Fleet: nothing is handed back; the outcome is `stopped`.
- **An interrupt from DevStride** (`--control-stdin`) is not an ending: the session waits for its
  person's message, and ends only when none comes within 10 minutes, its step handed back.
- **A request nobody answered in 30 minutes** (`--route-prompts`): the session is ended and the step
  handed back with `Nobody answered a permission request in 30 minutes: <tool>: <program>`. A
  person's Deny ends nothing: the session is told and carries on.

`waiting` means a person picks it up: `claude --resume <session id>` in that folder reopens the same
session, or a new session running the workflow's entry command adopts the run. Either way the
runner answers with the stop and its reason, and `resume` issues the step again.

## A request put to a person

With `--route-prompts` the session starts with `--permission-prompts host --permission-prompt-tool
stdio`, and its appended rules say a call nothing allows is put to its person. A call nothing allows
then arrives as a `control_request` of subtype `can_use_tool` (a helper agent's too, naming its
`agent_id`). The launcher holds it in memory, makes a request id, and prints `permission-request`
with the tool's name, the one-line summary and the label of the rule "for the rest of this run" would
add, built by `${CLAUDE_PLUGIN_ROOT}/skills/machine/scripts/permission_requests.py`: for Bash the
command (all of it, so text a here-document writes goes too), after `outside the sandbox: ` when the
call asks to leave it and with the names of any other argument after it; for Write the file's path and
how many characters it writes, for Edit the path and how many characters it replaces with how many,
for NotebookEdit the path, the edit and the cell, for Read the path, for WebFetch the address, for
WebSearch the query, for any other tool its arguments and their values as JSON; never a file's
content. The text is kept as written except: a line break shown as `↵`, a tab as `⇥`, the ends
trimmed, a home folder written as `~`, at most 4,000 UTF-16 units (DevStride's count, never half a
character; only the first 8,000 characters are read), and `[withheld]` in place of the whole when
anything is shaped like a credential: the step runner's shapes, a password given inline (mysql
`-p<password>`, sshpass, docker login, redis-cli, ldapsearch `-w`, sqlcmd, zip or 7z `-P`, smbclient
`user%password`, openssl `-pass pass:`, `--pass`, `aws configure set`), a variable ending in PASSWORD,
PASSWD, PWD, SECRET or TOKEN, a cookie or authorization header, a chat webhook or bot address, or a
link whose query carries a signature, a token or a key. `summaryComplete` is true only when nothing
was cut or withheld, no argument went unshown, and the text holds no character not drawn as what it
is (a control or format character, white space but a space, tab or line break, a blank filler; each
is sent as a space); for a file tool the path is what is approved, as Claude Code's own rules for
those tools are paths. DevStride cleans the summary again and offers only Deny for a request that is
not whole. It shows every summary to the session's person; to anyone else allowed to stop agents only
a command, a path, an address or a query, and for any other tool just its name. The label is offered only when Claude Code itself suggested an allow
rule, shown in full (at most 200 characters); a change of permission mode or an added folder is never
offered. The
supervisor files it with DevStride, where the machine's owner can answer it.

The answer arrives on the input as `{"control": "permission-answer", "requestId", "answer"}`:

- `approve`: the call runs, with its input exactly as asked;
- `approve-for-run`: the same, plus the allow rules Claude Code suggested, each for the session only
  (kept in memory, gone when the session ends; never written to a settings file);
- `deny`: the call does not run, and the session is told a person denied it, not to retry it or
  reach the same thing another way, and to carry on or say plainly what could not be done; the step
  is not ended for it;
- `refuse` (only the supervisor sends it, when DevStride takes no requests from the machine): the
  step ends as a refused call always did.

Each request is answered once; an answer for a request it does not hold prints
`permission-not-waiting`. The wait counts toward the block's `maxMinutes`. A `refuse`, or a request
nobody answered in time, ends the launch as a refused call does, and its result says so (a person
allows the call or does the step).

Found by hand on Claude Code 2.1.340 (macOS) before this was built: a routed request is held until
answered (nothing ran during an 8-second hold), carries Claude Code's suggestions and the call's
`tool_use_id`, an allow carrying a rule for the session lets the next matching call run without
asking, and a deny leaves no `permission_denied` event, only the result's list, naming the same call
id, so the launcher skips it there. A helper agent's request is routed the same way, with its
`agent_id`, and its allow applied. A session with a person at its terminal is answered through the
hook instead (the session-presence reference, "A permission prompt answered in DevStride").

## The probe

`probe` proves each headless control on this machine's Claude Code with tiny real sessions in a
throwaway folder (the cheapest model, low effort, a 25-cent cap, no user settings, live status off):
`stream`, `second-message`, `refused-prompt`, `allowed-tool`, `turn-limit`, `budget-limit`,
`session-name`, `plugin-loaded`, `background-wake`, `end`, `interrupt`, `interrupt-signal`,
`prompt-route`, `prompt-hook`, `answer-schema`, `resume`, `cost-total` (whether a result's cost is
the session's running total) and `deny-rules` (a sample of each kind of rule on the deny floor,
tried for real in a throwaway repository whose allow rules would let it run, refused with the floor
and run without it, beside commands Build needs, which must still run). It prints one JSON document with
`works` (true, false or null) and a one-line `detail` for each; exit 0 when the five `run` needs
work (`stream`, `refused-prompt`, `allowed-tool`, `plugin-loaded`, `end`), 1 when one does not.
`run` never reads a saved probe result.

A supervised run needs `end` and `resume`, both found working on 2.1.332 above (the supervisor's use
of them is tested against a stand-in, not probed again). Where `resume` fails, starting the item again
fails `resume-failed` and the next start begins a new session.

What the probe found on Claude Code 2.1.332 (macOS, signed in through Claude Code's own sign-in):
every control works. A refused call arrives as a `permission_denied` event as well as in the
result's list; the turn and spend limits end the turn with `error_max_turns` and
`error_max_budget_usd`; a turn that leaves a command running in the background gets a second result
when it ends, with no new message, so the launcher adds no wake line; closing the input exits with
0 and a terminate signal with 143; an interrupt over the input is acknowledged and the session takes
another message, while after an interrupt signal it ends the turn but takes no further message.
The spend cap is checked between model calls, so a cheap turn can finish just past it.

On Claude Code 2.1.337 (macOS): a result's `total_cost_usd` is the session's running total and its
`num_turns` the turn's own (`cost-total`); every command `deny-rules` tries is refused with the floor
and the commands Build needs still run; a write into a checkout's `.claude/` folder is refused by
Claude Code itself even without the floor. A command is matched after the shell's quotes are read
(`'+main'` is refused as `+main`), but a shell wildcard in a path is not expanded first, and a rule
ending `:*` is read as Claude Code's older prefix form, so no rule may end that way.

On Claude Code 2.1.340 (macOS), driven by hand with a command that runs for a minute: an interrupt
over the input is acknowledged at once, the turn's result arrives straight after with
`error_during_execution` and `is_error` true, and the session takes another message; after an
interrupt signal the result is the same but the session takes no further message, so the launcher
interrupts only over the input. A message written during a turn is answered in that turn's one
result, with no second result. The probe's own `interrupt` and `interrupt-signal` prompts ask for a
`sleep`, which this version refuses, so their `works` can read true without a turn to interrupt.

## What the lists do and do not prevent

Every unattended session also gets the launcher's deny floor, passed to Claude Code as deny rules
(`--disallowedTools`), which win over every allow rule: the workflow's block, an organization's
workflow, and the repository's and the machine's own settings alike. Git takes any unique start of
a long option (`--mir` for `--mirror`; `rebase --ex` for `--exec`), so each rule ends at the
shortest start that is unique for its command. It refuses:

- **git around the rules**: any option before git's command (`git -c`, `git -C`, `git --exec-path`),
  which would step around every rule below;
- **a push that rewrites**: `--force` or `-f` anywhere, a `+` refspec (quoted or not), `--mirror`,
  `--all`, `--prune` and `--repo`;
- **a program git would run or a file it would write**: `--upload-pack`, `--receive-pack`,
  `--exec` and `--output` on any git command, `ls-remote -u` and `rebase -x`; and a skipped hook
  (`--no-verify`, `commit -n`);
- **a branch moved by force** (`branch -f`, `--force`, `-M`, `-C`), a remote added, changed or
  removed, and a branch's git setting given a second value, which git reads as the value to replace;
- **git settings that can hold a credential** (`http.*`, `credential.*`) and every listing of
  settings (`--list`, `-l`, `list`, `get`, `--get-regexp`, `--get-all`, `--get-urlmatch`), the
  settings file opened in an editor (`--edit`, `-e`, `edit`), and `git credential`: Claude Code lets a session read git settings without asking, whatever its list
  says, so only a deny rule keeps these from it;
- **the GitHub sign-in's token printed** (`gh auth token`, `gh auth status` with `--show-token`,
  or `-t` alone or after `-a`), and **a local file sent to GitHub** through `gh api` (`--input`, a field read
  from `=@<file>`);
- **a script outside the plugin's folders**: `python3`, `python`, `bash` or `sh` with a `/../` path,
  or a plugin script run by its own path through `/../` or from above the plugin's folder, a second unattended session (the launcher or its session module by name or by its own
  path, the unattended marker set or cleared, while a command that only names it runs; and the
  launcher refuses to start inside such a session, `nested`), the plugin's machine, update, drill
  token and maintainer `scripts/` tools, by name or by path, and `claude` itself;
- **an edit or write of Claude Code's settings**: the checkout's `.claude/` folder (where
  `.claude/ds-config.json` names the commands the plugin's hooks run) and the person's
  `~/.claude/`, and of the plugin's own files, unless the plugin is the one being built in that
  checkout.

The session's rules also ask it to hand git a commit or merge message as a file (`-F`), never with
`-m`: a message is free text, and words in it (`--no-verify`, `--exec`) would read as a refused
option, which ends the session.

What neither list prevents, so a person still decides where an unattended run may work: what the
allowed commands themselves do (a push to a branch the session may push, deleting a remote branch,
which Build does to its own story branch once it lands and Release to its release branch, a merge,
a commit of whatever the item's text asks for, and the repository's own checks, which run as its
configuration names them); short options run together (`-fu`, or `-qx` for a rebase's `-x`, which
is why Build allows no rebase command: its one rebase, a one-off moved off the train, is
`train_move.py`'s) after an allowed prefix; a script
named through a shell wildcard; a git setting named in capitals (`HTTP.extraheader`); a token
written into the origin's own address, which Build reads;
and anything the repository's or the machine's own settings allow beyond the floor. A protected
branch is the repository host's and the merge guard's to refuse. `probe --only deny-rules` tries a
sample of each kind for real (below); the launcher's own tests check that every rule is passed.

## Build's block

Build (version 6) allows file edits and writes, skills and subagents; reading the plugin's own
folder (`Read(/${CLAUDE_PLUGIN_ROOT}/**)`: two slashes make a rule's path absolute, and a session
may already read its working folder); the git commands the loop
uses, each by name (status, diff, log, show, the ref readers, branch, checkout, switch, add,
commit, merge, the object readers, `worktree list`, the user's name and e-mail, a
bare `pull` or `pull --ff-only`, or `pull --ff-only origin …`); a fetch from `origin` only (or a bare `fetch`, which reads the
branch's own remote); a push only to `origin` (`git push origin …`, with `-u` or `--set-upstream`
before it, a bare `git push` or `git push --force-with-lease`, which push to the branch's own
remote, or `git push --force-with-lease origin …`, a push again after a pre-push hook amended the
commit); the GitHub commands its pull-request path uses (its sign-in, the repository, listing,
reading, creating, editing, commenting on, marking ready, checking out and merging pull requests and
reading their checks, reading and re-running workflow runs, and `gh api`); the remotes and git settings read but
never changed (`git remote -v`, `get-url origin`, `show origin`, `config --get` of the user, the
origin's address and a branch's settings), except a branch's upstream set to `origin`; the plugin's
own scripts run with `python3`, `bash` or `sh` from its `skills/*/scripts/` and `hooks/` folders;
and the DevStride tools the loop calls, under both names the connection
goes by (the plugin's and a project's own), the read-only `whoami`, `resolve_user` (a published-data
owner's notice), `get_agent_skill` (a team library step), `record_as_built_change` and
`resolve_label` (a needs-you notice) among them, and `list_behaviors` and `create_behavior` (an
item's behaviors, read and, when there are none, written; never updated or deleted); with no
`hierarchyRoles` the loop's selection asks for the work-type hierarchy, which the launcher's own
list allows, as it allows `list_behaviors` to a workflow copied before the build read behaviors. No rule allows `grep`, `rg`
or `find` (none could keep them off other folders, a redirect or `rg --pre`): the session searches
with the Grep and Glob tools. Limits: 1000 turns,
$100 and 480 minutes, on `opus` at `high` effort (the loop's own default; a lighter model kept
reaching for commands outside its list). A repository whose own checks or commands go beyond that
list names them in its `unattended.allowedTools`, or in its organization's workflow.

## Release's block

Release (version 4) is what the release backstop's clock starts
(`${CLAUDE_PLUGIN_ROOT}/skills/release/references/backstop.md`, "Who runs it"). Every full release
definition opens through `/devstride:release`, so this one block governs whichever the repository's
`release.clearance.scope` picks. It allows Build version 3's list without `git rebase --onto` (a release
merges and never rebases), plus `git merge-tree` and the GitHub commands a release uses, each by
name: reading the repository and its sign-in; listing, reading, creating, editing, commenting on,
marking ready, merging, checking out, closing and reopening pull requests and reading their checks;
listing, reading, watching and re-running workflow runs, and starting a workflow; and `gh api`;
reading its own clearance record (`~/.cache/devstride/release-clearance/`); and the DevStride
lookups a notice and a deferred container's close need (`resolve_label`, `resolve_user`,
`get_work_type_hierarchy`, `archive_item`). Limits: 1500 turns, $150 and 600
minutes, on `opus` at `high` effort. A repository's own release commands (its release
classification, documentation and post-deploy hooks) go in its `unattended.allowedTools`; its
pre-ship and deploy checks run through the long-command runner, which every list allows. Whatever
none allows hands the release back to a person.
