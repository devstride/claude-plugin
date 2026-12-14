# DevStride for Claude Code

DevStride's agentic delivery loop, packaged as a Claude Code plugin. Plan a roadmap into
existence, then let the loop walk it story by story — branch, build, adversarially review,
merge, and release — against your own repository and your own DevStride organization, with as
many agents on one plan at once as your organization's stored limit allows.

> **Status: early.** The delivery-loop skills and the DevStride MCP connection are both
> bundled — installing the plugin is all the *configuration* the connection needs, though you still
> connect it once per machine with an API key. `/devstride:setup` then configures the plugin for your repository and proves the
> config by running it.

## How it works, and why

A coding agent can already write a good change. The hard part is everything around it: knowing
what to build next, keeping half-finished features away from users, making sure review findings
don't vanish, and not paying for the same CI run five times. This plugin handles that surrounding
work, on five ideas:

- **A plan an agent can walk.** Work is a tree of DevStride items joined by dependency links, so the
  next item is *worked out*, never chosen. The agent builds one item at a time and rewrites each
  item's description to match what actually shipped. The plan is a hypothesis; the tracker is the
  memory.
- **Release units keep half-built work off your shared branch.** Leaves collect on their release
  unit's own integration branch (usually an Epic's), where they may be unfinished. Only the complete
  unit reaches your base branch, in one fully reviewed pull request. That unit is both what you
  release and what you check for safety.
- **Fast mode moves the review gate; it never removes it.** Each leaf gets a bounded risk check, a
  focused verifier when its diff touches auth, migrations, irreversible state or a deployed
  contract, and green local checks. The full review and CI then run once, over the whole unit.
- **Review first, CI once.** Pull requests open as drafts. CI runs only after every reviewer has
  settled, once, on the code that was actually reviewed.
- **One word sets the rigor, and people keep the decisions that are theirs.** A delivery profile
  moves the coupled settings together above floors no profile removes. Production merges,
  billable infrastructure and ambiguous findings always come back to a person.

The full explanation, with the reason behind each choice, is
[The idea behind the loop](https://docs.devstride.com/developer-experience/agentic-skills/the-idea-behind-the-loop).

## Install

You need Claude Code 2.1.251 or newer (2.1.309 or newer on Windows), and Python 3.8 or newer. The
skills that build and ship work also need the repository on GitHub and the GitHub CLI signed in
(`gh auth login`); planning works without them.

**On Windows**, install these first, then open a new terminal:

- **Git for Windows** (git-scm.com). The plugin's hooks run in the Git Bash it brings. Without it
  Claude Code still works, but it says a hook "requires bash but Git Bash was not found", and the
  plugin's live status, a stop placed on the Fleet and the merge guard are off. Install it, then
  start Claude Code again.
- **Python 3 from python.org**, with its `py` launcher, not the Microsoft Store's.
- **The GitHub CLI** (`winget install GitHub.cli`), then `gh auth login`.
- Keep the repository in a local folder (such as `C:\src`), not one OneDrive syncs.
- **For unattended runs** (DevStride starting work on this computer with no session open): Claude
  Code's own installer, so claude.exe is in `%USERPROFILE%\.local\bin` (a copy installed with
  npm cannot be started that way), and Git for Windows.

The step by step is [Set up an agent on Windows](https://docs.devstride.com/major-modules/agents/set-up-an-agent-on-windows); when something does
not work, [Troubleshooting agents on Windows](https://docs.devstride.com/major-modules/agents/troubleshooting-agents-on-windows).

The two commands below work as they are in PowerShell, Command Prompt and Git Bash.

From the root of each repository you use it in:

```bash
claude plugin marketplace add https://api.devstride.com/v1/claude-plugin/marketplace.json
claude plugin install devstride@devstride --scope project
```

The plugin comes from DevStride's own catalog, so a network that filters traffic must allow
`api.devstride.com` (the catalog, the DevStride connection and live status), the `media` host
of the same domain (the plugin download the catalog redirects to), `app.devstride.com` (sign-in and the page that
approves a computer), `docs.devstride.com` and the live connection a computer's supervisor holds
(`wss://<id>.execute-api.<region>.amazonaws.com/<stage>`), beside the hosts Claude Code and GitHub need. With
single sign-on, also allow the sign-in page DevStride sends the browser to and your company's
identity provider. A
proxy that inspects encrypted traffic needs its root certificate where the plugin's Python looks:
on Windows and Linux the operating system's certificate store; on macOS Python does not read the
Keychain, so set `SSL_CERT_FILE` to a certificate file that includes the proxy's root.

**Then turn on automatic updates for it**, so Claude Code keeps the plugin current by itself: in
Claude Code run `/plugin`, open Marketplaces, choose `devstride` and enable auto-update, or add
`"autoUpdate": true` beside its `source` in the `devstride` entry the first command wrote to your
`~/.claude/settings.json`.

Installed from the public GitHub repository (`devstride/claude-plugin`) before? That copy is being
retired. The plugin moves your machine to DevStride's catalog by itself at a session start, or when
you run `/devstride:update`, and tells you when it has.

**Install at project scope — strongly recommended.** It binds the copy to that repository and its
linked git worktrees:

- **The repository decides when it moves.** `plugin.autoUpdate` in its `.claude/ds-config.json`
  only ever updates a copy bound to that repository. A machine-wide copy is shared: an update run
  from any repository moves it for all of them, and `plugin.pin` — which holds this plugin's own
  updaters in the repository that sets it — cannot stop another repository's update. Neither
  setting governs Claude Code's own `claude plugin update` or marketplace auto-update.
- **One copy per repository.** A machine-wide copy *beside* a project copy is two installs that both
  apply, and `/devstride:update` stops rather than guess which to change.
- **It is the team rollout.** A project install writes `enabledPlugins` into the repository's
  committed `.claude/settings.json`, which enables the plugin for everyone who clones it (see
  *Rolling it out to a team* below). To install for yourself alone in a repository that has not
  adopted DevStride, use `--scope local`, recorded in your personal
  `.claude/settings.local.json` instead of the committed file.

A machine-wide install (`--scope user`, the CLI's default) still works. If you have one beside a
project install, keep the project copy and remove the other with
`claude plugin uninstall devstride@devstride --scope user --keep-data` (`ds@devstride` if that is the
id `claude plugin list` shows) — other repositories on the machine then need their own project
install.

<details>
<summary>The shorter <code>ds</code> spelling</summary>

The marketplace carries a second entry, `ds`, pointing at the same plugin:

```bash
claude plugin install ds@devstride --scope project
```

**It is the same plugin** — same skills, same version, one manifest. `devstride` is the canonical
entry; `ds` exists only so the install line is shorter to type.

**It does not shorten the commands.** Measured on an actual alias install: the skill namespace comes
from the plugin manifest's name, not from the marketplace entry you installed through, so skills
still invoke as `/devstride:plan`, `/devstride:build-item` and so on either way. If you were hoping
for `/ds:plan`, this is not that — and giving you that would mean a second plugin manifest, which
this project does not do.

**Install one or the other, never both.** Nothing stops you, but the two entries install as separate
plugins from the same source: you get two copies of the tree on disk and every skill twice in the
picker.

**And remember which one you installed.** Every command that names a plugin needs the id you
actually installed under, so a `ds` install updates with:

```bash
claude plugin marketplace update devstride
claude plugin update ds@devstride --scope <scope>   # the scope claude plugin list shows
```

Running the `devstride@devstride` form against an alias install reports the plugin as not installed —
which reads like something broke, when in fact you are simply on the other id. `claude plugin list`
tells you which you have. From plugin 3.5.1, a direct `/devstride:update` resolves the installed
alias and scope for you.

</details>

<details>
<summary>Rolling it out to a team</summary>

You can declare the marketplace and enable the plugin for a whole repository by committing
`.claude/settings.json`:

```json
{
  "extraKnownMarketplaces": {
    "devstride": {
      "source": { "source": "url", "url": "https://api.devstride.com/v1/claude-plugin/marketplace.json" },
      "autoUpdate": true
    }
  },
  "enabledPlugins": { "devstride@devstride": true }
}
```

`"autoUpdate": true` lets Claude Code keep the plugin current by itself for everyone who clones the
repository. If your committed file still names the GitHub repository (`"source": "github"`), change
that entry to the one above and commit it: fresh clones, CI runs and Claude Code on the web read
this file, and would otherwise keep installing GitHub's retired copy. `/devstride:doctor` reports
such an entry with the exact replacement; it never edits the file for you.

**This registers and enables the plugin — it does not install it.** Each person still runs
`claude plugin install devstride@devstride --scope project` once, in the repository. Worth saying out loud in your
onboarding docs, because the failure is silent: the skills simply are not there, with nothing
explaining why.

Two more things to know before a team relies on this. If your repository's `.gitignore` excludes
`.claude/`, the settings file needs an explicit exception or it will never be committed. And an
installed plugin stays on its version until someone updates it, so teammates who install at
different times can be running different versions — see
[Versioning & updates](#versioning--updates).

</details>

## Connect to DevStride

The plugin bundles the DevStride MCP server's address, so there is nothing to configure — but there
**is** one step, done once per machine: connect it with an API key. That one connection serves the
skills' DevStride tools and [live status on the Fleet](#live-status-on-the-fleet) alike, and it is
what makes a machine **ready for agents**.

1. In DevStride, create a key (the standard roles can; with a custom role that cannot, ask an
   administrator for the permission to create API keys). The simplest way is **Settings → AI &
   Agents → Connect AI → Claude Code** (the API key option): it creates the key and shows a
   ready-made one-line command that works in any shell, PowerShell included. Or create one under
   **Profile Settings → API Keys**.
2. In your own terminal, run that one-line command and then the last line below. Or, in bash or
   zsh, with the key, the secret and the organization id in the three variables:

   ```bash
   claude mcp add --transport http --scope user devstride https://api.devstride.com/mcp \
     --header "X-DevStride-Api-Key: $DEVSTRIDE_API_KEY" \
     --header "X-DevStride-Api-Secret: $DEVSTRIDE_API_SECRET" \
     --header "X-DevStride-Organization-Id: $DEVSTRIDE_ORG_ID"
   claude mcp logout plugin:devstride:devstride
   ```

3. Restart Claude Code. `/devstride:setup connect` checks the result and, on your yes, proves it
   with one throwaway report; `/devstride:doctor` warns about a machine without a key.
4. **Enroll this computer and keep it connected.** Type `/devstride:setup` (or
   `/devstride:machine enroll`). It does two things: it **registers the computer with the Fleet**
   (a link and a six-character check code; approve it in your browser within 10 minutes, and the
   computer shows on **Agents → Fleet** under you), and, once you approve, it **installs the
   supervisor**, a small background service that calls home to DevStride every minute so the
   computer shows as connected even with no session open (macOS; Linux where systemd runs it;
   Windows while you are signed in, with no administrator rights).
   Until both are done, every prompt you type, and the status line, names the one command that
   finishes it; `/devstride:doctor` reports either one missing as a warning.

Only those three headers are required. `X-DevStride-Organization-Slug` is optional — supplying it
just saves the server one round trip resolving the slug on startup. The command stores the key in
Claude Code's own user configuration, the single place the skills' tools and the plugin's session
reporter both read it from. Installing the plugin never asks for a credential, and nothing it runs
prints one; the only key it ever stores is the narrow machine key `/devstride:machine enroll` sets up
(see [Live status on the Fleet](#live-status-on-the-fleet)).

**Do this before running any skill.** Until a connection is live the server contributes *no tools
at all* — DevStride rejects unauthenticated requests, including the tool listing — and nothing
prompts you. A skill will simply report that it cannot find DevStride tools. That is the
not-connected symptom; it is not a misconfiguration. (An *authorization* error is different, and
means a key is wrong or a sign-in expired.)

> **Connecting grants read _and write_ access** to the key's organization, at the same level you
> have in the DevStride app — creating, updating and deleting items included. There is no sandbox
> or dry-run mode, and no narrower scope to grant: the skills write to live data by design.

**Keep exactly one DevStride connection live.** Your server is `devstride`; the bundled one is
`plugin:devstride:devstride`, and it always carries the `plugin:` prefix. They coexist safely
**only while the bundled one is signed out**, which is what the `logout` line above does: two
authenticated DevStride servers expose identically-named tools, the skills call tools by bare
name, and that is how work intended for one organization lands in another.

Prefer the command over hand-writing a project `.mcp.json`: project-scoped servers need interactive
approval before they connect, which an unattended environment cannot give, and the session reporter
does not read one. Keep the credentials in environment variables as shown and never paste the key
or secret into a file you commit.

**Switching organization.** A key belongs to one organization; there is no in-session switch. To
move to another, `claude mcp remove devstride` and add it again with that organization's key.

<details>
<summary>Using the skills with a browser sign-in</summary>

To try the skills by hand before creating a key, sign in to the bundled server instead:

```
/mcp
```

Connect the server listed as **`plugin:devstride:devstride`**. That opens your browser, you sign in
to DevStride and pick an organization, and the skills have their tools. Read the consent screen
before accepting: it grants the same read and write access.

A connection that only signs in through the browser carries no API key. Every prompt says the
machine is not enrolled until you type `/devstride:setup` or `/devstride:machine enroll` once, which
puts its sessions on the Fleet and then keeps the machine connected in the background (step 4 above;
see [Live status on the Fleet](#live-status-on-the-fleet)). Nothing else a script runs outside the model
reaches DevStride; for that, connect a key as above.
To switch organization on this path, run `claude mcp logout plugin:devstride:devstride` and
connect again.

</details>

<details>
<summary>Pointing at a non-production DevStride</summary>

Define your own server at that address with the command above and keep the bundled one signed out;
the bundled server is production-only by design. It cannot be removed on its own — disabling it
means disabling the plugin, and that takes the skills with it.

</details>

<details>
<summary>Trimming the tool catalog</summary>

By default the server advertises its full tool catalog, which is a meaningful share of your context
budget in every session. Adding the header `X-DevStride-Toolset: core` advertises only the everyday
groups instead, cutting that roughly by a third.

The bundled configuration does **not** set it, deliberately: `core` un-lists groups the delivery
skills use, including pull requests and analytics. Unlisted tools remain callable by name, so the
skills are expected to keep working — but that is a trade to make knowingly. Add the header on your
own server if you want the smaller catalog.

</details>

## Live status on the Fleet

Once a machine is connected with a key, every Claude Code session on it shows on your
organization's Agent Fleet as it happens, with nothing to configure: it appears when it starts,
reads Working, Waiting on a person (a question, plan approval or permission prompt is open) or Idle (its turn ended) as it goes, and reads Stopped when it ends or its machine goes
quiet. It works wherever the plugin is loaded, inside a git repository or not, and whether or not
the session runs a DevStride skill.

A session with no name of its own takes the number of the item it is working on, with the item's
title once it has picked the item up (for example `I20100 Attachment storage`), so its row on the
Fleet and your terminal's title say what it is
building. A name you gave it is kept. This happens only inside a repository that has a
`.claude/ds-config.json`; `"session": {"autoTitle": false}` there switches it off, and a
repository's own `session.titleCommand` still decides the name where one is set.

- **What is sent** is a short fixed list: the session's id and name, the machine's name and the id
  it made for itself (and its machine record, when it is enrolled), the branch, the checkout
  folder's base name, an item number (the one the branch names, else the one the session is working
  on), the plugin version and the catalog it is registered from now (one fixed word: github,
  devstride or other; left out when that cannot be read), the event (start, beat or end), the
  report interval, timestamps and, on an end, why the session ended. A start or a beat also carries
  the session's state; that it runs with nobody at it, only when it does; the time of a rename
  request from the Fleet the session has already taken; and this computer's check budget when it
  has one: its limits, how many heavy checks are running or waiting, the expected wait for a new
  one, and what this session is waiting for, which can name the session holding a check slot, that
  session's checkout folder base name and item, and since when. **Never** a prompt, a reply, a command line, a tool's output, a file's content, a
  path outside the checkout or the machine's address.
- **What a session did** is sent too, while your organization keeps agent conversations (the
  **Agent conversations** setting under Settings → AI & Agents → Agents, on by default; the same
  setting says for how many days). Each report then carries what the session did since the last
  one, so an agent on the
  Fleet shows its activity whether or not it runs a workflow: each tool call that finished, each
  message its person sent (the fact and the time, never the message) and each turn that ended. A
  tool call is its tool's name and at most 160 characters built by fixed rules: for a shell command
  the description the agent gave it, never the command; for a file read or edited its path inside
  the checkout, or its name alone outside it; a skill's name; a helper agent's description; a
  fetched address's host; and for every other tool, an MCP server's included, the name alone.
  Credentials and e-mail addresses are withheld on the machine and again by DevStride. While the
  setting is off, DevStride stores nothing a session reports and shows none of what it stored
  before; that is not deleted at once, it goes when the days it was kept for run out. A running
  session learns of the switch at its next status report: until then it still notes what it does
  on its machine, and that one report still carries those notes, which DevStride discards. The
  plugin then deletes the session's notes file and notes nothing more. Notes go only to the
  organization that said it keeps them: a session that moves to another organization's checkout
  has them deleted unsent.
- **Who sees it.** Any member's sessions are reported; the Fleet is readable by the people your
  organization lets read it (its Owner and Admins by default), so a member's sessions are visible
  to their administrators.
- **A person can stop a session.** On the Fleet, the session's own person (if they can see the
  Fleet) or anyone your organization lets stop agents can press Stop on its row. Its machine hears
  it within about 15 seconds while the session works (a minute while it waits on its person or sits idle); the
  session then refuses every further tool call and prompt and says who stopped it, when and why,
  and a session with nobody at it (`claude -p`, the SDK) is ended. **Allow to continue** lets it
  go on. A session with nobody at it is tagged **Unattended** on its row.
- **Turning it off.** `"presence": null` in a repository's `.claude/ds-config.json` switches that
  repository off; `DEVSTRIDE_PRESENCE=0` in the environment switches a whole machine off. Either
  switches the stop check off with it.
- **It never gets in the way.** With an older DevStride or no network it stays silent and never
  slows a turn. A repository that names its own `presence.command` keeps using that instead.
- **Enroll the machine, whichever way you connect.** Until this computer is enrolled in your
  organization (a key alone does not enroll it) and its supervisor is running (on Linux, where systemd runs it)
  and connected, every prompt you type and the status line name the one command to type. Type
  `/devstride:setup` (or `/devstride:doctor`, or `/devstride:machine enroll`): the plugin shows a link
  and a six-character code, you approve it in your browser, and from then on the machine shows as one
  machine, under you and your organization (its key can only report your own sessions, hear whether
  a person stopped them and read its own record). Right after the approval it installs the
  supervisor, which keeps the machine connected with no session open. The agent never sees a
  secret. Removing either yourself is respected (nothing puts it back by itself), but the reminder
  stays until you switch reporting off. `/devstride:machine status` says where it is enrolled; remove it any time on
  **Agents → Fleet**, or with `/devstride:machine unenroll`. A machine enrolled in several
  organizations reports each session to the one the session works in.
- **On Windows, for administrators.** The supervisor runs as the signed-in person, never as a
  service, and nothing needs administrator rights or a password. It is a scheduled task named
  `DevStridePluginSupervisor-<user>` that starts at that person's sign-in with their own rights
  (least privilege, hidden, no stored password; Windows checks every five minutes that it is still
  running), whose command line is `<python folder>\pythonw.exe
  "%APPDATA%\devstride-plugin\supervisor-launcher.py" start`. Where Windows refuses a scheduled
  task, it is the value `DevStridePluginSupervisor` under
  `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`, with the same command line. A security
  product that flags new scheduled tasks can allow that name and command line.
  `/devstride:machine supervisor remove` removes the task, the value and the launcher. A computer
  that is signed out, shut down or asleep shows Offline and takes no commands until its person signs
  in again. Through a proxy, the supervisor sees `HTTPS_PROXY` only as a Windows user environment
  variable or in the Windows proxy setting, never from the `env` block of Claude Code's settings;
  it signs in to a proxy with a user name and password in that address, not with the Windows
  sign-in. More: [DevStride agents on Windows: for IT administrators](https://docs.devstride.com/major-modules/agents/agents-on-windows-for-it-administrators).

The contract is `skills/setup/references/session-presence.md`.

**Run history.** While a workflow runs (a story's build, a plan, a release, a hotfix), the step
runner keeps a history of it and sends it to DevStride itself, with the machine's own DevStride
key: each step handed out, answered or waiting, each stop, resume, rewind and takeover, and how the
run ended, with a one-line verdict, a few lines of evidence (counts, commands, a short commit id)
and the links it already holds, and the repository's name as `host/owner/name`. The agent forwards
nothing. The history itself **never** carries session text, a prompt or a file's content; anything shaped
like a credential is withheld. DevStride keeps it as an add-only record you can read and export on
the run's page. **The run's conversation** goes beside it only when DevStride answers that the
organization keeps agent conversations (an organization setting, on by default): from a Claude
Code session's own record, what was asked during the run, the model's replies and each tool it
called with that tool's input (for a file it writes or edits, that input is the file's text).
Never a tool's output, the model's thinking or a helper agent's conversation, and never what the
session says once the run has ended; credentials and e-mail addresses are removed on this machine
before it is kept or sent, and again by DevStride.
`"workflows": null` in a repository's `.claude/ds-config.json` switches it off for that
repository; `DEVSTRIDE_WORKFLOWS=0` switches a whole machine off; both switch the conversation off too.
To keep only the conversation on your own machines while steps still report, set
`"workflows": { "conversation": false }` in the repository, or `DEVSTRIDE_WORKFLOW_CONVERSATION=0`
on the machine; it can only narrow what your organization keeps, and the run's page then says the
conversation is kept on the machine. Where DevStride cannot be reached
the history waits in a file beside the run's state and is sent later; the run is never stopped or
slowed, and you are told once. If part of a run's history is lost for good (DevStride holds all
it keeps for one run, the waiting file filled up or could not be written, or a part went missing),
you are told once, `/devstride:doctor` warns with the count of events not kept, and the run's page
in DevStride says what was lost. The contract is
`skills/build-item/references/workflow-reports.md`.

## Configure it for your repo

The skills read one file in **your** repository — `.claude/ds-config.json` — for everything
repo-specific: branch names, how to type-check and test, which review engines exist, release
settings. Every key has a deterministic shipped fallback, but delivery can use it only when the
named branch or command actually exists. The file is how you adapt the loop to your repository, and
**where it disagrees with a fallback, the file wins**. The plugin never ships anyone's config.

Prefer `/devstride:setup`: it enumerates branches that actually exist on `origin`, recognizes common
development names such as `develop`, `staging`, `canary` and `test`, recognizes production names
such as `main`, `master`, `production` and `prod`, and asks instead of guessing when several match.
It writes explicit branch roles, so the static no-config fallbacks are not silently aimed at refs
this repository does not have.

The example below illustrates a repository that promotes `staging` to `production`. Use your
repository's real branch names rather than copying those two values:

```json
{
  "baseBranch": "staging",
  "hotfixBaseBranch": "production",
  "protectedBranches": ["staging", "production"],
  "release": {
    "releaseSource": "staging",
    "productionBranch": "production"
  },
  "conventionsDoc": "AGENTS.md",

  "verify": {
    "typecheck": ["pnpm check:ts"],
    "test": "pnpm test",
    "testSingle": "pnpm test -- <path/to/test.spec.ts>",
    "lint": "pnpm lint"
  },

  "review": {
    "localCommand": null,
    "localAssistCommand": null,
    "automatedReviewers": [],
    "openPullRequestsAsDraft": true
  },
  "plugin": {
    "updateCheck": true,
    "autoUpdate": true,
    "pin": null
  }
}
```

| Key | What it controls |
|---|---|
| `baseBranch` | The branch work merges into and branches are cut from. |
| `hotfixBaseBranch` | The production-safe branch an urgent fix starts from. |
| `protectedBranches` | Branches never rebased, force-pushed, or deleted. Exact names or patterns (`release/*`). |
| `release.releaseSource` | The branch promoted during a production release, normally the same as `baseBranch`. |
| `release.productionBranch` | The production release target. |
| `release.releaseBranchPattern` | Optional. Cut each release as its own protected branch (e.g. `release/<YY-MM-DD>[-n]`) so the source keeps receiving merges while the release is reviewed. Absent: the release pull request's head is `release.releaseSource`. |
| `release.releaseBranchFixExclusions` | Optional. Paths a fix on a release branch may not touch (deploy configuration, migrations): such a fix goes through the source and the release is re-cut. |
| `releaseTrain.branch` | Optional. A long-lived branch one-off work batches on; with `release.mergeTrainBeforeCut` it ships with every release through its own reviewed pull request. Absent: one-offs go to `baseBranch`. |
| `releaseTrain.fastMerges` | Optional. A one-off on the train merges there after its local risk check and gate, without a pull request of its own; the train's pull request is its full review. Absent: a pull request into the train. |
| `release.mergeTrainBeforeCut` | Optional. Each release first merges the release train into the source through its own reviewed pull request. Without it a configured train is bypassed, so one-offs go to `baseBranch`. |
| `conventionsDoc` | Your coding-standards file. The build skill reads it and obeys it — this is how the loop writes code that looks like yours. |
| `verify.typecheck` | Type checks; unchanged-tree receipts prevent identical reruns. |
| `verify.test` | Your test suite. Green is a gate, not a suggestion. |
| `verify.testSingle` | How to run one test file, for the tight build loop. |
| `verify.lint` | Linter, run when the diff touches the paths it covers. |
| `review.localCommand` | A local CLI for PR/release merge-boundary review. Context-first templates receive the cumulative ledger; `<effort>` is routed by risk. |
| `review.localAssistCommand` | Optional read-only support for ambiguous cross-module work, critical boundaries, or stubborn diagnosis; never a routine story call. |
| `review.automatedReviewers` | Cloud reviewers to request on each pull request. `[]` means none; nothing is requested or waited on. An entry's optional `requestPolicy: "final-head"` asks it once, at the final reviewed head, instead of every round. |
| `review.openPullRequestsAsDraft` | Open pull requests as drafts so review and pre-ship checks settle before CI runs once. With PR workflows, disabling the hold makes the optimized loop not ready. |
| `review.adaptiveReviewerWait` | Absent means on: the wait for a cloud reviewer is bounded by that reviewer's learned latency (p95 + slack) instead of the full timeout. `false` pins the fixed bound. |
| `review.localReReviewScope` | Legacy-named shared follow-up scope. Absent means computed delta/full; `"full"` pins every stream to the whole diff. |
| `profileOverrides.verificationGrouping` | `"per-finding"` restores one verifier per finding at HIGH-RISK; the default `"per-file"` verifies findings one agent per file-group, auth-boundary findings always singly. |
| `docs.updateSkill` | Name of a local skill in your repo (`.claude/skills/<name>/`) that updates your documentation for a shipped delta. `null` means no documentation system; the release skill's docs pass reports itself skipped. |
| `docs.releaseNotesSkill` | Name of a local skill that writes and publishes a release note. Used only when you pass `--release-notes` to the release skill — notes are never written unasked. |
| `plugin.autoUpdate` | Setup writes `true`: session start may update only a repository-bound project/local install. Shared user installs hand off to `/devstride:update`; managed installs stay with their administrator. After verified changes, reload the plugin (restart only if reload fails). |

The full contract — every key, its shape and default — is in the
[configuration reference](https://docs.devstride.com/developer-experience/agentic-skills/configuration-reference).
The plugin also ships that contract as a JSON Schema, `schemas/ds-config.schema.json`, generated
from one registry of every key and hook (`skills/setup/references/seam-registry.md` is its readable
table). Point your editor at it for completion and inline errors by adding a top-level `"$schema"`
naming the release you run: `https://raw.githubusercontent.com/devstride/claude-plugin/devstride--v<version>/schemas/ds-config.schema.json`.
`/devstride:doctor` and `/devstride:setup` check the file against it: a wrong shape (a list where a
command belongs, both forms of `release.clearance`, a retired key) is a failure, and an unknown key
is a warning that names the key you probably meant. Keys your own repository's tools read go in
`repoLocalKeys`, a list of key prefixes the check leaves alone. An editor still flags keys listed
under `repoLocalKeys` as unknown, because the published schema cannot read your list; doctor
honours it.

**CI cost.** The loop runs CI once per pull request, on the final reviewed diff — the draft hold
guarantees it. What the hold does not cover is the rest of the bill: superseded runs, a
production-branch push re-testing the tree the base branch just tested, a release pull request
re-run every time something merges beneath it. `/devstride:ci-audit` measures all of it;
`/devstride:setup ci` applies the workflow mechanics that remove it (as reviewed diffs); the loop
reports executed runs per workflow per pull request by default (`ci.expectedRunsPerPullRequest`),
and cutting releases from a release branch (`release.releaseBranchPattern`) stops merges into the
source from re-running the release's CI.

**Documentation and release notes.** The plugin never edits your documentation itself. `setup` asks
where your docs live, how they are updated, and how release notes are pushed, then scaffolds two
local skills in your repository that hold those answers; the config only names them. A production
release updates core documentation by default — after the merge is confirmed and the deploy verified,
never before (suppress with `no docs`) — and writes a release note **only** when you pass
`--release-notes` (`true`, or `draft` to review it first) — and only after the
production merge is confirmed and the deploy verified live. Nothing in the loop decides on its own
that a release "deserves" a note.

**Plain-English questions and recaps.** Every skill translates agent and tool output into the
simplest accurate words before showing it. Questions lead with the real decision and consequence;
technical commands and identifiers remain as evidence. Each built item says what changed, what was
checked and what happens next; every merge or release lists what landed and whether it is live; and
doctor explains each finding, why it matters, what it fixed and the final result. The shared rule is
loaded once per top-level run so composed skills do not repeatedly spend context on it.

> **Or run `/devstride:setup` and let it write this for you.** It inspects your repository, maps your
> DevStride work types onto the loop's roles, asks only about what it could not work out, writes the
> file, and then executes it — running your verify commands, resolving your branches, probing your
> declared review engines — so you find out it is right while you are still here to fix it. Re-run it
> whenever the repository changes shape: it proposes only what changed and merges, preserving hand
> edits and anything it does not recognize.
>
> The block above stays useful either way, as a minimal working file to start from.

### Release clearance: one release at a time across machines

When releases are cut from more than one machine, or by more than one person or agent, set
`"release": { "clearance": { "provider": "github" } }`. The release skill then claims clearance
before it touches the release train or cuts a release branch, waits and tells you who holds it
when another session is releasing, keeps a heartbeat so a crashed session cannot hold the runway
forever, flags a live release whose phase has run past its time budget as stuck, can adopt a
release a dead or stopped session left half-done (with your yes), and hands clearance back as soon
as production is healthy and the branches are settled, before the rest of its close-out (the
documentation publishes as soon as the deploy is confirmed, without waiting for the health check). The clearance is a custom git ref in your repository, moved
only by compare-and-swap pushes, kept alive by a keeper tied to the claiming agent, and needing
nothing but git and `gh`; the status line shows the release in flight. A hotfix is never
held. For a hard floor, `/devstride:setup ci` offers a `release-tower` GitHub check that passes only
a hotfix or the oldest open release pull request — make it required on your production branch and
even an administrator cannot land a second release beside the first. Details: the release skill's
`references/clearance.md`.

## Choose a delivery profile

One word sets how much rigor the loop spends per unit of work — how finely a plan is sliced, how
deep each spec goes, how wide merge review fans out, how many contextual review cycles run,
and which gates a story passes before it merges:

| Profile | For | Shape |
|---|---|---|
| `prototype` | A small team validating an idea; no production users yet | One story per user-visible slice; light specs; bounded story risk screen; touched tests; no per-story PR; full review when the release unit auto-releases |
| `standard` | A working product that wants finer stories | Stories of an hour or two; capped specs; targeted story checks; contained review with configured engines once at the merge boundary; full suite at release |
| `extended` (default) | A working product built as fewer, larger stories | Stories of about a release-unit-day; uncapped specs; wider build-time reading and merge review; every safety knob as `standard` |

`/devstride:setup` asks which of the three and writes `"profile"` into `.claude/ds-config.json` (the former `enterprise` is retired since 3.12.0: its rigor is `profileOverrides` on `extended`, and a config still naming it is read as `standard`, said out loud); a plan can
carry its own choice as a `Delivery profile:` line in its root item's description; an explicit
profile word in a skill's arguments wins over both. With no profile anywhere the loop runs
`extended`; it ran `standard` through 3.48.0, and `"profile": "standard"` keeps that finer grain
(the upgrade note is in [CHANGELOG.md](CHANGELOG.md)). Each plan summary reports its shape against
soft targets — stories per epic and epics per capability: `prototype` 2–4 and 2–4, `standard` 3–8
and 3–7, `extended` 2–5 and 3–7 — reported, never enforced. Floors hold under every profile: each story
gets a risk screen and green local gate; authentication, migrations and deployed contracts get
focused verification immediately; the initial full adversarial pass runs at the direct/release-unit
merge boundary; P1/serious-P2 fixes are re-reviewed until clear; and CI waits for that final head. The full contract is
`skills/plan/references/delivery-profiles.md`.

`epicIntegrationBranches.autoRelease` takes `true`, `false`, or `"ask"` — with `"ask"`, a release
unit that reaches zero remaining items stops for a yes before its release pull request is cut and
merged, so no release unit that should stay open (a parking lot, a long-lived theme) is ever
released by accident.

Picked too heavy a profile and watching the loop take far too long? `/devstride:rebalance <root>
<profile>` re-slices the not-started part of a live plan in place.

## One job per session

Every turn re-sends the whole conversation, so a session's cost is its turns times its context.
An **authoring** job (`setup`, `plan`, `ci-audit`, `rebalance`, `rationalize-gantt`,
`comprehend-plan`) and an **execution** job (`build-item`, `run-workflow`, `pr`, `review`, `release`, `push`,
`create-story`, `create-defect`, `insert-story`, `insert-defect`) each carry their own context; run
both in one session and everything after the switch pays for both. The plugin's prompt-time hook
blocks the second kind with a one-line reason; the cure is a new session (`/clear`, then the same command — `/clear` ends the session, giving up anything it holds, such as a checkout lease). `doctor` and `update` are neutral and never block either kind. It
is not one *skill* per session: `build-item` walking a plan story after story is one job. To
continue anyway, add `--same-session` to the command; to turn the gate off for a repository, set
`"session": {"jobClassGate": false}` in `.claude/ds-config.json`. The hook fails open — it never
blocks by accident.

## Review findings and deferred work

A finding from a build, a risk check or a review is either worth fixing or not worth tracking, so
it ends one of five ways: fixed now; noted on an already-planned item whose own work fixes it;
spliced into the plan as discovered scope; filed as a one-off the loop builds next, when it is
worth fixing but outside the change's area; or dismissed with a one-line reason in the pull request
or merge commit. A finding is never parked for later.

Work a person deliberately postpones goes into ONE container titled **Deferred** (configurable as
`defects.deferredContainerTitle`) directly under the plan root: a bug as a Defect
(`/devstride:create-defect deferred <item>`), anything else — an idea, tech debt, a dated
after-deploy step — as a Story (`/devstride:create-story deferred <item>`), each related to the
item it came from. A container created under the old default title, **Deferred defects**, is still
found, as is any title listed in `defects.deferredContainerLegacyTitles`; a closed container is
reopened rather than duplicated. Its items are never spliced into the plan's execution order and
never selected or auto-released by the loop; `rationalize-gantt` dates them after the plan's last
story, and when a plan finishes its closing report lists what is **Still open in Deferred**. Build
one deliberately by naming it: `/devstride:build-item <number>`.

## Active Agents board

Optional: to see which plans your agents are building, run `/devstride:setup agents` (as an
organization admin, the first time). It shows exactly what it will create,
waits for a typed yes, then creates or adopts an **Active Agents** board, a green **agent active**
tag allowed on every plan-root type, and a shared table view (Item, Status, Progress, Priority,
Pull Requests, Tags; an existing view of that name is adopted, never duplicated); running it again
changes nothing. It also records that board and tag with your organization, so DevStride itself
keeps the tag right. From then on, every time `build-item` picks up an item, the plan it belongs to is
on that board: the nearest item above it at the level `activeAgents.rootLevel` names (by default
the level above your release unit), never a story, and never a question. When nothing under that
plan is left to build, it goes back to the board it came from (or, if it came from none, to the
board your placement rules give its work type). While a session works under a plan, the build loop
holds a claim on it and the plan carries the **agent active** tag; the tag comes off when the last
session stops. A member whose role cannot take agent claims still has the plan placed, but not
tagged. `/devstride:doctor` and a plain `/devstride:setup` look for the board even
without the block and tell you when it exists but is not adopted; doctor reports drift without
writing anything. No block, no writes.

## Which board work goes on

Optional: tell the loop where each kind of item belongs, once. `/devstride:setup boards` (a full
`/devstride:setup` asks too) reads your work types and boards and asks where a story, a defect
and a release unit go when work on them starts. A team on a perpetual kanban answers with one
board. A team that works in cycles answers with a board folder, and the loop uses the board in
it whose dates cover that day: epics on the increment's board and stories on the sprint's, for
example. A mix of both is fine. Work that lives somewhere else, by team, tag, a custom field's
value or the part of the map it sits under, is one more rule ahead of the rest: the answer is an
ordered list in `boardPlacement.rules`, first match wins. `/devstride:setup boards personal`
keeps one contributor's exceptions in a file of their own, outside the repository, read before
the team's.

Work is placed when it starts, not when it is planned: `build-item` puts each item it picks up,
and its release unit, on their board, and a one-off is created on its board. An item a person
put on some other board stays there, nothing is ever taken off a board, and nothing but a plan
goes on the Active Agents board. `/devstride:doctor agents` checks the rules without writing
anything: a board or folder that is gone, a cycle with no board for today, a kind of item no
rule answers for. No block, nothing placed.

## Needs-you list

Optional: an agent running with nobody watching used to stop and wait whenever it reached a
judgement call. Name a tag in `needsYou.label` and it writes the call on the item instead,
mentioning the plan's owner, with a recommendation and lettered options, tags the item, and moves
on to other work. Reply in that thread with a letter and the next run takes that option if it still stands; anything
else in a reply is ignored, because the tracker cannot prove who wrote it. Every option is something
the agent was already allowed to do. Whatever needs your own yes (a production merge, a migration
approval, a waived check, anything destructive) is listed as a notice only: no reply can start it,
and it still waits for you in a session. A saved view of the tag (`needsYou.view`) is your one
list, and `needsYou.fallbackItem` holds notices that belong to no item. No `needsYou.label`, no
change.

## Your first plan

With the plugin installed, DevStride connected, and a config file in place:

```
/devstride:plan I1234
```

Pass the item you want to plan under — a Module, Capability, or Epic in your DevStride
organization. This is an interactive discovery loop, not a document generator: it asks about scope,
sequencing and trade-offs, and creates nothing until you have signed off on the shape. At that
sign-off it also asks when the plan starts and how long one story is assumed to take (the day
after today and one day, unless you say otherwise); `start 2026-12-01` and `item-days 2` after
the item number answer both up front.

Then execute what you planned, one item at a time:

```
/loop /devstride:build-item
```

Each pass selects the next unblocked item, marks it in progress, branches, builds, reviews, merges,
and updates the item — then picks up the next one. Run `/devstride:build-item` without `/loop` to do
exactly one.

## Skills

Skills are namespaced by the plugin, so they invoke as `/devstride:<name>`.

**Planning** — shape and maintain a roadmap in DevStride:

| Skill | What it does |
|---|---|
| `plan` | Drives a roadmap into existence under a parent item through an interactive discovery loop |
| `comprehend-plan` | Recursively reads a plan — descriptions and comment threads, every level — before any edit |
| `insert-story` / `insert-defect` | Splices new work into a live plan's dependency chain, dated and ordered |
| `rationalize-gantt` | Backfills dates and rationalizes the dependency graph so the timeline reads as a clean cascade |
| `rebalance` | Re-slices a live plan's not-started leaves to a different delivery profile — merging or splitting stories, preserving every absorbed spec, archiving originals with a pointer; runs the Rebalance workflow (`workflows/rebalance.json`) through the step runner |
| `plan-steps` | Runs one step of the Plan or Rebalance workflow (`workflows/plan.json`, `workflows/rebalance.json`), one reference per step; `plan` and `rebalance` start it through the step runner, and a step can be re-run by name |

**Delivery** — walk the plan one item at a time:

| Skill | What it does |
|---|---|
| `build-item` | The orchestrator: select a story, run the Build workflow's steps through the step runner (claim → start → branch → build → risk check → local checks → review → merge → complete → capture findings → sync), then the next story |
| `run-workflow` | Runs a workflow one step at a time with the step runner; `build-item` runs the Build workflow this way: see [The step runner](#the-step-runner) |
| `research` | Walks a plan's tasks with no code repository, branch or pull request: takes the next free task, runs the workflow DevStride gives it (such as the "Research and report" starter) and hands the task to review, stopping when the next task waits on something a person still has to approve. Needs no repository or configuration file (inside a git repository the workflow's own steps may commit there); never chosen by `build-item` |
| `ultracode-build` | The build engine for one scoped item: understand it, build it with fast feedback, and hand back the evidence; the risk check and the local gate follow as steps of their own |
| `review` | Runs every configured reviewer, settles findings, then releases CI — re-reviewing from the latest common cycle anchor and continuing P1/serious-P2 fixes until clear |
| `pr` | Opens a pull request and runs the review-and-settle loop |
| `push` | Stages, commits, type-checks, and pushes following the repo's commit conventions |
| `branch-feature` | Cuts a working branch from the working base (`base: <branch>`) |
| `branch-hotfix` | Runs the Hotfix workflow (`workflows/hotfix.json`) through the step runner: cuts the hotfix branch from the production branch, resets the local environment, then fixes, reviews, merges and confirms the deploy on your yes; never waits for a release |
| `create-story` / `create-defect` | Creates a one-off item outside any plan and delivers it end to end; `create-story deferred <item>` / `create-defect deferred <item>` instead parks work or a bug a person postpones in the plan's deferred container |
| `release` | Promotes the release branch to production with a full gated review, run as the Release workflow through the step runner one step at a time; with `release.clearance` set, claims one-release-at-a-time clearance first and hands it back last; updates docs through your local docs skill by default, and writes release notes only on `--release-notes`, after the deploy is confirmed |
| `setup` | Inspects your repo, maps your work types onto the loop's roles, writes `.claude/ds-config.json`, then proves it by running it — including that the configured local review engine actually runs read-only; `setup agents` sets up the Active Agents board, tag and view after a typed yes; `setup drills` checks the sign-in token for a repository's throwaway drill sessions and tells you the one command that makes it |
| `doctor` | Checks git, `gh`, the plugin, DevStride, config, CI gates, docs, the Active Agents board and personal status-line settings; after the shared replacement is committed and verified, it can separately remove only the personal `statusLine` key you approve while preserving every other setting and script |
| `update` | Updates the exact loaded copy, verifies its official tag and files, then stops for a checked plugin reload (restart is the fallback) |
| `ci-audit` | Measures what CI actually costs: executed runs per workflow per pull request (the design is one each), post-merge push minutes, release pull requests re-run by a moving base — and names the offenders. Read-only |

**Steps (run one hook by itself)** — each runs exactly one hook your config names and prints a
fixed verdict first. `release`, `build-item`, `pr` and the hotfix's steps call them; run one by name to
re-run a step that failed. Unset, each says `NOT CONFIGURED` (or its stated default) instead of
failing; the four safety steps (`pre-ship`, `post-deploy`, `classify-release`, `pre-merge-check`)
take the stricter path when their hook is missing or cannot answer. Shared rule:
`skills/release/references/step-skills.md`.

| Skill | What it does |
|---|---|
| `update-docs` | Runs `docs.updateSkill` once (`update` or `check`): published, staged, not configured or failed |
| `sync-knowledge-base` | Runs `docs.knowledgeBaseSyncSkill` after documentation was published live; a failure never undoes the docs |
| `write-release-notes` | Runs `docs.releaseNotesSkill` in `publish` or `draft` mode, only when the owner asked; never improvises a note |
| `pre-ship` | Selects or runs the `preShipChecks` entries for a pull request or a release |
| `post-deploy` | Runs `release.postDeployCheckSkill` (`check` or `close-out`) and passes its verdict through; an unreadable answer is NOT RUN |
| `local-environment` | Runs one `localEnvironment` command (`create`, `recreate`, `migrate`, `seed`, `teardown`, `name`) with its placeholders filled; never guesses an instance name |
| `lease-checkout` / `return-checkout` | Lease and return a pool checkout through `pool.checkout` / `pool.checkin`; busy means ask, never make a copy |
| `classify-release` | Asks `release.classifySkill` whether a release is light or full; anything but a clear answer is FULL |
| `pre-merge-check` | Asks `release.preMergeSkill` whether production needs anything before the merge: clear, hold, not run or not configured |

**Build steps (one step of the Build loop each)** — the steps `workflows/build.json` lists, each
answering with the verdict line and result block its contract in `schemas/step-contracts.json`
names. `build-item` runs them in order through the step runner; run one by name to re-run a step
after a fix.

| Skill | What it does |
|---|---|
| `claim-story` | Claims the story so no other agent builds it; a story someone else holds ends the run, naming them |
| `story-lifecycle` | Starts the story (moves it to In Progress) and completes it when it lands: status, dates, the link to its code, the as-built note, the claim released |
| `risk-check` | The bounded risk check of the built change, with focused verifiers where it touches a critical boundary |
| `local-checks` | The profile's complete local gate, once, on the final tree, with its receipt |
| `behaviors-covered` | Reports which of the item's behaviors no test in the repository names; it only reports, and never stops the build |
| `review-story` | The fast local review or the full pull-request review, whichever the route needs |
| `merge-story` | Lands exactly the commit that was checked and reviewed onto the working base, never production |
| `capture-findings` | Hands on the findings a change did not fix: a note on the planned item that fixes each, scope spliced into the plan, or a one-off the loop builds next |
| `sync-base` | Returns the checkout to the working base and proves the tree clean |

**Hotfix steps** — `hotfix-steps` runs every step of the Hotfix workflow (`workflows/hotfix.json`),
one reference per step, plus the production deploy's approval and confirmation, which other
workflows reuse. `branch-hotfix` runs that workflow through the step runner.

**Release steps** — `release-steps` runs every step of the Release workflow the existing seam steps
do not, one reference per step: the train and tower claims, merging the release train, the cut,
the review, the owner's go-ahead, the merge, the deploy and the close-out. The six release
definitions (`workflows/release*.json`: one full release per clearance scope and the three
partial entries) are generated from `scripts/release-workflow-source.json` by
`scripts/build-release-workflows.py`. `skills/release-steps/references/resume-rules.md` says once
what every step does for an adopted or merged release and when it heartbeats. `release` runs the
definition its clearance scope picks through the step runner, one step at a time.

### The step runner

`skills/run-workflow/scripts/workflow.py` walks a workflow definition one step at a time, and
`schemas/step-contracts.json` is the catalog of what each kind of step must answer with and what
proof it must leave. The runner is one plain Python 3 file (standard library only; its only network
calls send the run's history to DevStride, and `"workflows": null` switches that off): a
person, Codex or the plugin's own loop asks it `next`, runs the step it names, hands the step's
answer back with `done`, and asks `status` to see where the run is. It gives the same answers after
a restart or a cleared conversation, because the run's position lives in a small owner-only file
under your cache folder, not in the conversation.

It decides and records; it never acts. It refuses a step list that drops, weakens or reorders a
required step (a merge needs a review, green local checks and a risk check before it, and no step
may repeat what a required step provides after a step that requires it, since nothing would check
that second one), and it will not say "go on to the merge" while the risk check, the local checks
or the review are stale: the risk check is bound to the story as it stood when it ran (any later
commit that changes the story screens it again, for that change only, against the base branch on
the remote, with the earlier screens' open findings kept and those since resolved dropped;
refreshing the base does not), the checks to the exact tree they ran on and the
review to the exact patch it read, byte for byte, white space included. Before it hands out the merge it reads the branch's
commit once, checks both against that commit and hands the merge exactly that commit; a merge
reported as landed must name it, and a run stopped at its merge is not carried on until the
driver has checked whether it landed: exactly the checked commit is recorded, and a landing the
check cannot prove (such as one after a release fast-forwarded the base) waits for a person, who
records it only when no later work on the story landed with it. A step already handed out is handed back unchanged if asked
again, because it may already have acted. The catalog's Build contracts are thirteen: the twelve
Build steps and one for a repository's own step.

**The Build loop runs through it.** `build-item` starts a run of the shipped
`workflows/build.json` for each story and does what the runner says, so a loop stopped by a
question, a red check or a cleared conversation resumes at the step it stopped on (a new
conversation picks the run up only in the same repository, and carries it on in its own checkout
once that checkout is on the story branch), and the merge
is never handed out without the risk check, the local checks and the review before it.
`/devstride:run-workflow build` runs the same list by hand, given the context `build-item` would
otherwise resolve. A workflow that names a step skill this plugin does not have is refused
(`skill-missing`). Driving a run is in `skills/run-workflow/references/workflow-runner.md`, what a
definition may hold and the proof each step leaves in `skills/run-workflow/references/workflow-contracts.md`,
and `workflow-fixtures.json` beside the script holds its canonical cases. A review whose result and proof
name different paths is refused.

**Your organization's workflow runs instead, when it has one.** At the start of each run, a
session connected to DevStride asks once which workflow the organization published for the item
(`get_workflow_for_item`) and runs that one; with nothing published, no connection or an older
server it runs the built-in workflow silently. A workflow it cannot safely run (incomplete, a
changed hash, a newer plugin needed, or a step list the runner refuses) falls back to the built-in
one with one plain line, unless your organization marked it Required: then the run stops before
it changes anything and says why, including when DevStride cannot be reached. The chosen workflow is pinned for the whole run, so a later publish
changes only the next run. A custom step may name a skill file in your own repository; it is read
from the commit the checkout is on, never from an uncommitted edit, capped at 64 KB and never
executed. The same switch that turns the run history off turns this off. The procedure is
`skills/run-workflow/references/fetching-the-workflow.md`.

**Running one with nobody at the terminal.** `skills/run-workflow/scripts/unattended.py run
--workflow build --item <item>` starts one headless session for the item and opens its workflow
there. What the session may do without asking, and its turn, spend and time limits, come from the
workflow's `unattended` block (Build has one); anything else is refused at once and the step is
handed back to a person with the reason, so the run never waits at a prompt nobody can see. The
session shows on the Fleet tagged Unattended, and the launcher prints one line a person or a job
can read, ending with the command that picks the session up (`claude --resume <id>`). It refuses to
start a run DevStride could not see. `unattended.py probe` checks each headless control on this
machine's Claude Code. The contract is `skills/run-workflow/references/unattended.md`.

**What a run that ended leaves behind.** Every unattended launch leaves one result file on the
machine, however it ended: finished, waiting on a person, stopped, failed, or killed with no ending
at all. `skills/run-workflow/scripts/workflow.py result` (with `{"session": …}`, `{"runId": …}` or
`{"item": …}` on standard input) prints it as JSON: the outcome and a plain reason, the run and
item, the last step it finished with that step's verdict, the step still open and whether it was
handed back to a person, each claim the session took (held, released or expired) and the folder's
lease, and `next`: `none`, `resume`, `rerun-step` with the step, or `needs-person`, each with its
reason. A launch that was killed reads `interrupted`, naming the step that was issued and never
answered and that running it again is safe. A program that starts runs can read this result instead of
the launcher's output or the run's saved state, and the machine's supervisor settles a run started
from DevStride from the same file. The fields are in `skills/run-workflow/references/run-result.md`.

### Agents that do not run these skills

Codex, a script or a person can follow the same routing without Claude. `skills/build-item/scripts/routing.py`
is the loop's rule for where an item lands and what its branches are called, as one dependency-free
Python 3 file: JSON in on stdin, JSON out. `target` answers "which branch does this item land on"
(its epic's integration branch, the release train, or the base branch), `branch-name` names the
feature branch, `match` applies the branch-pattern rule, and `excluded` lists changed files that may
not ride the release train; `release-target` and `epic-base` say where a release unit's release
pull request goes and what a new integration branch is cut from, honouring a plan root's
`Release scope: plan` line. Pass `oneOff: true` for an item delivered outside a plan, and `roles`
when your config has no `hierarchyRoles`. `routing-fixtures.json` beside it holds the canonical examples; if your
repository implements the rule itself, run those examples against your implementation in its tests.

`skills/build-item/scripts/item-status.py decide` is the same kind of file for status: given the
item, the workspace's statuses and where the work landed, it answers which status the item moves to
as its build starts (In Progress) and lands (the merged status on an epic branch or the release
train, Done on the base branch) and which comment to post. It makes no DevStride call itself; the
caller applies the answer. `item-status-fixtures.json` holds its examples.

`skills/build-item/scripts/review-gate.py check` is the landing gate for a one-off on the release
train: it answers whether the change is a small fix, or was given a full local review
(`/devstride:review local-full <base>`, recorded with `review-gate.py record`) at this commit, or at
an earlier one whose patch (generated files left out) is unchanged, and gives the text for the merge
commit. Exit 2 means: do not merge yet; its one line names
the review to run. `review-gate-fixtures.json` holds its examples.

```bash
jq -n --slurpfile c .claude/ds-config.json '{config: $c[0], heads: ["develop"], prefix: "jane", date: "26-10-02",
  chain: [{number: "I201", title: "A story", workType: "Story"}, {number: "I200", title: "Release trains", workType: "Epic"}]}' \
  | python3 skills/build-item/scripts/routing.py target
```

## Versioning & updates

2.5.0 loads roughly a quarter less skill text per invocation than 2.4.0 — every body sits
under a committed token budget, with rationale moved to per-skill references loaded only at
the step that needs them; the full before/after table is in the CHANGELOG.

Current version: **7.18.1** — see [CHANGELOG.md](CHANGELOG.md) for what changed, and
[RELEASING.md](RELEASING.md) for how releases are cut.

The public repository, `devstride/claude-plugin`, is a published copy written only by the release
pipeline: the plugin is developed in the plugin directory of its source repository, and each
production release of that source that changed plugin files publishes a new version there, tagged
`devstride--v<version>`. Pull requests opened there are closed automatically and never merged, so
please report a problem or ask for a change in its issues, which stay open.

**Getting a new release.** Claude's marketplace auto-update is off by default for a manually added
marketplace. Separately, Setup defaults `plugin.autoUpdate` on only for a project/local install
bound to that repository; it never gives one repo authority over a shared user or managed copy.

*Once, to stop thinking about it:* open `/plugin`, select the devstride marketplace, and choose
**Enable auto-update**. Claude Code then refreshes the marketplace and its installed plugins for you.

*From version 3.5.1 onward:* invoke `/devstride:update` (on 3.1.0–3.5.0 it can stop with
`plugin-root-missing` on current Claude Code — use the two commands below once). It finds the exact copy that loaded the
command, verifies the official tag and installed files, and updates that copy. When reload is
needed, run `/reload-plugins` and confirm it reports no DevStride load error; restart if reload is
unavailable or fails. Do not invoke another DevStride command first.

*On 3.5.0 or older, or when the skill is unavailable:* use two commands, and
**both** are needed —

```bash
claude plugin marketplace update devstride   # refresh the catalog
claude plugin update devstride@devstride --scope <scope>   # the scope claude plugin list shows
```

Then run `/reload-plugins` and confirm it reports no DevStride load error; restart Claude Code if
reload is unavailable or fails. Two things to watch:

- The update command needs a **fully-qualified** id — `devstride@devstride`, or `ds@devstride` if you
  installed through the [short alias](#install). `claude plugin list` shows which you have, and using
  the wrong one reports the plugin as not installed rather than doing nothing visible; the bare plugin name
  reports "not found".
- It acts on the **user** scope by default, so pass the scope `claude plugin list` shows: `project` for
  the recommended install, `user` for an older machine-wide one (likewise `local` or `managed`) —
  otherwise it reports the plugin isn't installed and changes nothing.

If an update reports `marketplace-shallow-lock`, a stopped download left a lock in Claude Code's
marketplace copy: once no `git` or `claude plugin` process is working there, remove the named file
and run `/devstride:update` again.

Running only the first command is a common mistake — it refreshes marketplace metadata and reports
success while leaving your installed copy exactly where it was.

**Compatibility.** An existing skill name (`/devstride:<name>`) and an existing
`.claude/ds-config.json` key keep working, and keep meaning the same thing, until a **MAJOR** bump.
New skills, new config keys, and changed skill behavior arrive in MINOR bumps; wording fixes in
PATCH.

**Pinning.** To hold one repository on a release, set `plugin.pin` in its `.claude/ds-config.json`:
this plugin's own updaters then leave that repository's copy alone (Claude Code's marketplace
auto-update does not read it). Pinning the marketplace itself holds *every* repository on the
machine: add DevStride's catalog of that one release in place of the main one —
`https://api.devstride.com/v1/claude-plugin/releases/<version>/marketplace.json`, for any release
from 6.0.0 on. Claude Code's automatic updates then keep that release.

A pin older than 6.0.0 has no catalog of its own: those versions are deprecated and will be
discontinued fully very soon. While a repository pins one, the plugin tells the person at every
prompt, with the steps to remove the pin (for Mac or Linux, and for Windows) and run
`/devstride:update`, even where the update check is switched off.

> **`marketplace remove` also uninstalls every plugin that came from it, in every repository and
> scope.** Re-adding the marketplace does *not* bring them back. Note each DevStride row
> `claude plugin list --json` shows first, then reinstall each one from its own repository with its
> own scope (a project reinstall writes that repository's committed `.claude/settings.json`) — skip one
> and that repository is left with no skills, and nothing says why.

```bash
claude plugin list --json                 # note every DevStride row: id, scope, projectPath
claude plugin marketplace remove devstride
claude plugin marketplace add https://api.devstride.com/v1/claude-plugin/releases/<version>/marketplace.json
claude plugin install <id> --scope <scope>   # once per row: its id and scope, from its projectPath
```

To unpin, run the same commands with the main catalog,
`https://api.devstride.com/v1/claude-plugin/marketplace.json`, as the source. If `marketplace add`
is refused because your settings name another source, change the `url` of the `devstride` entry in
`~/.claude/settings.json` to the new address first, then run it again. Reload the plugin
afterwards; restart only if reload fails.

### The plugin tells you when it is behind

From 1.2.0 the plugin checks at every session start, using a six-hour release cache so most starts
make no network request. It is silent when current or offline (except that with no Python 3 it says what to install, and
on Windows it tells the model which shell to run the plugin's commands with), reads the version *this session* is
running, and always finishes under a deadline. Per-repository config may disable checks, update a
project/local copy bound to that repo, or pin a version. A shared user copy hands off to
`/devstride:update`; a managed copy stays with its administrator; an ambiguous copy hands off to
Doctor. Claude marketplace auto-update remains the automatic option for user-scope installs.
`DEVSTRIDE_PLUGIN_UPDATE_CHECK=0` disables the check for CI/headless runs. When Claude asks whether
to update, you can answer update now, not now (a later session asks again) or skip this version: no
session on that computer, in any repository, asks about a skipped version (or an older one) or
gives the plain reminder to run `/devstride:update` for it until a newer one is published. The
status line still shows that a newer version exists, notices about the install itself still
appear, a session left
running an older copy than the one installed is still told to reload, and a repository with
`plugin.autoUpdate` on is not offered the skip and keeps updating itself where it can. Doctor reports the last result. Repository automatic updates remain session-start-only; direct `/devstride:update` is
separate user authority and stops before newly loaded behavior can enter an active delivery loop.

## License

MIT — see [LICENSE](./LICENSE).
