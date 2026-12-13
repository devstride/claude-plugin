---
load: rationale
---
# Runs started from DevStride

A person can start an item's workflow on one of their own enrolled machines from DevStride (the item's
Agent sessions tab, Start a run), with nobody at the terminal. This page is for the machine's owner.

## What has to be true

- The machine is enrolled and its supervisor is installed and running (`/devstride:machine supervisor
  install`).
- The organization switched machine commands on (Agents → Machines, Options).
- The machine's owner switched **Accepts unattended runs** on for it, and chose how many may run at once
  (Agents → Machines, the machine's Runs panel).
- The machine lists the item's repository: at least one directory is set aside for it (below).
- On Windows: Claude Code installed with its own installer, so claude.exe is on the search path or in
  `%USERPROFILE%\.local\bin` (a copy installed with npm is a `.cmd` file, whose command line is too
  short for a run), and Git for Windows. Without either, a start is refused at once as a launch that
  failed, and `/devstride:machine runs check` names what is missing (`RUNS:`). A run is started outside
  the job the supervisor runs in where Windows allows it, so it outlives the supervisor and its
  scheduled task as on Linux; where it does not, the run ends with the task.

## A run directory

A run directory is a checkout of a repository, set aside for runs started from DevStride. A run may change
anything in it: it switches branches, builds, commits and pushes, exactly as a session at a terminal does.
**Never set aside a checkout you work in yourself.** Make a fresh clone for it.

Type these in a Claude Code session you are at. The plugin's own hook makes the change the moment the line
is typed; an agent never can, and a session with nobody at it changes nothing.

- `/devstride:machine runs allow <directory>` sets a checkout aside, under the repository it is a checkout of
  (its remote named origin, else its only remote). It must be the top of a git checkout and yours. At most
  16 directories per repository and 50 repositories.
- `/devstride:machine runs remove <directory>` takes it off the list, and forgets any run that ended
  unfinished there. It is refused while a run is going there.
- `/devstride:machine runs list` shows each repository, its directories and what each is doing: free,
  running an item, or held by an unfinished run of an item.

The list stays on this machine (`run-places.json` in the plugin's folder). DevStride learns only the
repository names, which the supervisor sends after every change, and each organization only those its runs
could use: a repository with a directory whose DevStride connection can only work in that organization
(below).

When a repository's own configuration names a checkout pool (`pool.checkout` and `pool.checkin`), each run
leases its directory through it, as the session it starts, naming the directory by its own folder name; a
busy directory is skipped. There, set aside the pool's own checkouts, not a fresh clone the pool does not
know. Without a pool, a directory holds one run at a time.

## Signing in

A run signs in to Claude as Claude Code on this machine does. To bill runs to an Anthropic API key
instead, put the key, alone on one line, in a file named `unattended-api-key` in the plugin's folder
(`$XDG_CONFIG_HOME/devstride-plugin`, else `~/.config/devstride-plugin`), closed to everyone but you:

```bash
umask 077 && pbpaste > ~/.config/devstride-plugin/unattended-api-key
```

No command takes the key: a typed key would land in a session's transcript. The supervisor reads the file
only when it is yours and closed to others, puts the key in each run's environment and nowhere else, and
never logs it. `/devstride:machine runs list` says whether a key file is present, never the key.

## The organization a run works in

A run works only in the organization its command came from. Before it starts, the supervisor checks the
DevStride connection the run will have in that directory: a key for that organization, or, with no
key, a browser sign-in whose person belongs to no other organization on a machine account that holds exactly one enrollment
(with two enrollments nothing says whose sign-in the run would use). Otherwise the run is refused
("cannot confirm this run would work in this organization"): give the checkout a DevStride connection
with a key for that organization (`/devstride:setup connect`). **A run a key confirmed gets that
key's connection and no other**: the supervisor starts it with `--key-connection-only`, so it loads no
other DevStride server (the plugin's own signed-in one, or one a repository file names), whose person
may belong to another organization. A run the sign-in confirmed is started with
`--sign-in-connection-only` and can call no server named `devstride`; its first turn is one identity
call, and the item is named only once that sign-in named the run's organization as the person who
enrolled this machine there (otherwise the run ends "organization unconfirmed", with no item text
sent, and a carried-on run hands its checkout back to the pool until it is started again). Such a
run, which holds no key to read the organization's workflow with, runs within the limits DevStride
sent with its start. A run whose own connection later names another organization is ended and its
step handed back. An unfinished run is carried on only for its own organization, and a stop, a message
or an answer for a run's session is carried out only when it comes from that organization.

## A call the run may not make

A run is started with its permission prompts routed to the supervisor. A tool call its list does not allow
waits for a person instead of ending the step: the supervisor files it with DevStride (the tool's name, a
one-line summary of the call up to 4,000 characters, which for a shell command is the command itself,
here-document text included, and for a file tool its path, never its content; and the rule "for the
rest of this run" would add), and the machine's owner answers it on Agents → Fleet (Approve, Approve for
the rest of this run, or Deny), where anyone allowed to stop agents may also Deny it. A request whose
summary had to be cut or withheld, because it was too long or held something shaped like a credential,
can only be denied there. Anyone but the owner sees another tool's arguments only as its name. The
answer reaches the run within seconds. A Deny leaves the
run working without that action; nobody answering in 30 minutes ends the step and hands it back, as a
refused call did before. Where machine commands are off for the organization, nothing is filed and the
call is refused as before. A request still open when its run ends is closed. What is sent, and how an
answer is applied: `${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/references/unattended.md` ("A request put
to a person").

## Stop, and when things end

- **Stop** on the run's row on Agents → Fleet ends it within seconds: the supervisor writes the stop on this
  machine, signals the run (on Windows, closes its input, which the run takes as the same signal), and
  ends anything of it still running 20 seconds later. Nothing is handed back;
  the run stays open for the person to let continue.
- A run that stops to wait on a person keeps its directory and session. Starting the item again carries it
  on there, in the same session.
- A run whose process dies, or whose supervisor restarts, has its step handed back as waiting on a person.
  The supervisor never starts or restarts a run by itself.
- A directory left by a run that did not finish stays held by that run. If you would rather not carry it
  on, free it with `/devstride:machine runs remove <directory>`, then `runs allow <directory>` again. With a
  checkout pool, the supervisor hands the checkout back as that run within seconds; if the pool refuses,
  `runs list` says so: tidy the checkout and type both again.
- A plugin update waits for the last run to end, and takes no new one meanwhile.

## Logs

Each run's launcher writes to
`${XDG_CACHE_HOME:-~/.cache}/devstride-plugin/supervisor/runs/<session id>.<n>.log`, beside its run record.
Logs older than 14 days are removed.
