---
load: contract
---
# Release clearance — one cleared release at a time, across every machine and account

**Goal:** when releases are cut from several machines, people or agents, only one is in flight. A session asks for CLEARANCE before it touches anything a release touches
(the release train, the cut, the release pull request), keeps a heartbeat while it works, and hands
clearance back as soon as nothing the next release depends on is left: after the post-deploy check
and the source sync, before the rest of the close-out (docs publish once the deploy is confirmed). A second session is told
who holds it and waits; the next cleared release carries that session's work, so there is never a
reason for two.

Everything here is opt-in through `release.clearance`. **Absent or `null` → nothing is claimed or
shown, and `release` runs exactly as before.** Nothing ever blocks a hotfix.

## The config block

```json
{ "release": { "clearance": { "provider": "github" } },
  "releaseTower": { "overrideLabel": "release-tower-override", "hotfixPattern": "*/hotfix/**" } }
```

- **`{ "provider": "github" }` or `{ "provider": "devstride" }`** — a built-in provider below; both
  honour one contract (verbs, exit codes, verdict lines, local record, `status --json`). Optional:
  `"ref"` (github; default `refs/clearance/release`), `"credentialsFile"` (devstride), `"staleMinutes"`
  (default `20`), `"waitMinutes"` (default `180`, how long `claim --wait` polls),
  `"phaseBudgetMinutes"` (phase → minutes over the defaults `{ "pre-ship": 120, "deploy": 60,
  "close-out": 45 }`, and under scope `single-hop` also `"merging": 15, "dev-deploy": 60, "promote":
  135`, that scope's own phases (`promote` waits for the development deploy and production's checks); `0` or `null` switches a phase's alarm off, an unnamed phase has none — `review`
  and `train` wait on people and CI; a block that is not an object, or a value that is not a number,
  is ignored with a `status` warning, never an error that could stop a heartbeat or a hand-back).
- **`{ "commands": { "claim": "…", "status": "…", "heartbeat": "…", "release": "…", "adopt": "…" } }`**
  — a provider the repository supplies (a shell command per verb, run from the repository root;
  the verb's own arguments are appended). It honours the same contract. `owed` and `identity` are
  optional; with no `identity`, `"${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/clearance-github.sh"
  identity` answers, by the same holder rule. A block with BOTH keys is a
  config error (`doctor` and `setup validate` report it); so is a `provider` other than `github` or
  `devstride`.
- **`"scope"`** — `"release"` (default), `"cut-to-deploy"` (§ Scope `cut-to-deploy`),
  `"merge-and-deploy"` (§ Scope `merge-and-deploy`) or `"single-hop"` (one pull request per release,
  then promotion: `${CLAUDE_PLUGIN_ROOT}/skills/release/references/single-hop.md`), in either shape;
  any other value is a config error.
- **`releaseTower`** — read by the `release-tower` check and the built-in `status`: `overrideLabel`
  passes a pull request an owner approved by hand; `hotfixPattern` names hotfix heads (the
  branch-patterns rule, `${CLAUDE_PLUGIN_ROOT}/skills/release/references/branch-patterns.md`).
  Absent → those defaults.

## The provider contract — six commands (and `identity`), five exit codes

Every provider prints its verdict as the FIRST line of stdout and exits as follows. The skill
reads the exit code and quotes the line (never `identity`'s, which only a program reads); it never
parses further.

| Command | Exit 0 | Other exits |
| --- | --- | --- |
| `claim [--wait [--ignore-stuck]] [--purpose <text>] [--branch <b>] [--pr <n>]` | `CLEARED <holder> <takenAt>` (`--branch`/`--pr` are written into the record the claim creates or renews) | `2` BUSY: `BUSY held by <user> on <machine> since <takenAt>, phase <phase>, heartbeat <age> — <branch> #<pr>` (plus `— STUCK …` when it is) · `3` STALE with a pull request still open, or merged but never closed out: `STALE … pull request #<n> still open — adopt or wait` · `5` STUCK (`--wait` only, ended at the first poll that finds the holder stuck): `STUCK <the BUSY line>` · `1` error, a killed call included (never proceed uncleared) |
| `status [--short] [--json]` | the clearance line (or `CLEAR`), then `On final: #<n> <head>` for the oldest open release pull request into the production branch, `Waiting: #<n> <head>` for each later one, `Hotfix landed: #<n> <head> <mergedAt>` for each hotfix merged into production since `takenAt`, `Close-out owed: <release> #<pr> — <items> (handed back <age> by <user> on <machine>, session …)` for each entry in this machine's owed file | `1` the store could not be read: `UNKNOWN (…)` — never shown as clear |
| `heartbeat <phase> [--branch <b>] [--pr <n>]` | `HEARTBEAT <phase> <at>` | `4` NOT HOLDER: another session owns the clearance now — STOP |
| `release [--force] [--owed <item>]… [--step-aside]` | `RELEASED <branch>`, or `CLEAR (nothing to release)`; with `--owed`, a second line `Close-out owed: <items>`; with `--step-aside`, `RELEASED <branch> (stepped aside)` | `4` NOT HOLDER (`--force` releases anyway, prints the record first, and is the owner's command) · `1` `--step-aside` with `--owed` or `--force` |
| `adopt --yes [--original-stopped]` | `ADOPTED <branch> #<pr>` then `Resume: branch …, pull request …, phase …` | `2` not stale (nothing to adopt), or STUCK and still alive without `--original-stopped` · `4` nothing held |
| `owed [--done <item>]… [--clear] [--release <name>] [--pr <n>]` | `OWED <release> #<pr> — <items> (…)` per entry, or `NONE` | never fails: the file is local and advisory |
| `identity [--checkout]` | this session's holder, alone (the one verb that prints it, for a program to read: its line is never quoted or shown; needs no `gh` or network, nor git without `--checkout`); with `--checkout`, the build loop's holder: the session's ids plus `@<checkout>`, the top folder of the git checkout it runs in | `1` `ERROR: no identity` when no source below exists |

- **`claim --wait`** polls every 60 s up to `waitMinutes`, printing the BUSY line each poll on
  stderr, and exits 0 the moment it wins. A STALE result ends the wait with exit 3: the skill asks
  the owner. **It runs in the background with a long timeout**: a call a tool kills yields no
  verdict, and no verdict is `1`. Progress lines (polls, a generated token, a takeover note) go to
  stderr; stdout's first line is the verdict.
- **`status --short`** prints one token line for the status line — `release/26-10-17 · alice · ci`,
  with `· STALE` past the stale threshold and `· STUCK` past the phase budget — or, when clear,
  `close-out owed · <release> · <items>` while this machine owes close-out work, else nothing.
  `--json` prints `{ state: clear|held|unknown, stale, stuck, phaseMinutes, phaseBudgetMinutes,
  record, onFinal, waiting, hotfixesLanded, closeOutOwed, warnings, staleMinutes, derived }`
  (`derived` is true only when the open release pull requests were listed: the queue and the
  backstop read anything else as unreadable, never clear); a provider may add
  `record.pluginVersion`, the plugin version the holder claimed with.
- **Stale** = heartbeat older than `staleMinutes`. A stale clearance with no pull request, or one
  CLOSED unmerged, is taken over by the next `claim` (one atomic change on the stale record, so two
  takers cannot both win). One whose pull request is OPEN, or MERGED but never closed out (its
  session died before its close-out ended, so production may be unsynced), is never
  taken silently: it is ADOPTED (`adopt --yes`, after the owner's yes) and the release resumes on
  the adopted-release-branch path (at close-out, for a merged one). A pull-request state that
  cannot be read is an error (`1`), never a `3`.
- **Stuck = alive but not moving.** A `heartbeat` that CHANGES the phase stamps `phaseStartedAt` (a
  claim at `takenAt`; an adoption restarts it; the keeper never touches it). Past its phase's
  budget the clearance is STUCK: `status` and every BUSY line append `— STUCK in <phase> for <n>
  min (budget <b> min), session <holder> on <machine>`. STUCK alarms; it never takes over. **A
  STUCK clearance still alive is adopted only on the owner's yes AND their word that the original
  session has stopped** (`adopt --yes --original-stopped`): the provider cannot prove it, and two
  live sessions closing out one release do everything twice.
- **Liveness is the keeper's job.** `claim` and `adopt` start a detached keeper that re-stamps the
  heartbeat every `staleMinutes/3` while the agent process that claimed is alive and the local
  record still names this holder; `release` stops it. A long wait stays fresh; a crashed agent
  goes stale on schedule. The skill's `heartbeat <phase>` calls record progress and
  prove ownership; they do not keep the clearance alive. With no owning process found the provider
  says so, and the skill heartbeats at least every `staleMinutes` itself.
- **A stuck alarm, opt-in.** With `release.clearance.stuckAlert.label` set, the keeper raises a
  STUCK clearance it holds once per stuck phase (its takenAt, phase and phaseStartedAt): it comments
  on the open issue titled `RELEASE TOWER STUCK — <owner/name>` under that label, or opens one,
  naming the phase against its budget, the holder's user, machine and session, the branch and
  pull request, and `adopt --yes --original-stopped`. It makes the label first when the repository
  lacks it. Nothing is taken over; a failed send is tried at the next tick. Absent, nothing is raised.
- **A minimum plugin, opt-in.** With `plugin.minVersion` set, `claim` and `adopt` from a running
  plugin older than it print `ERROR: REFUSED plugin <running> is below this repository's minimum
  <min> …` and exit `1` before any write; a value that is not `x.y.z` checks nothing and says so,
  and an unreadable running version checks nothing. A plugin from before this setting ignores it.
- **Holder identity** — one identity means one thing across the clearance commands:
  `CLEARANCE_HOLDER_TOKEN` (the older `DEVSTRIDE_LEASE_TOKEN` is read when it is unset); else `codex:$CODEX_THREAD_ID` and/or
  `claude:$CLAUDE_CODE_SESSION_ID` joined with `+`; else `token:<random>`, printed once (stderr)
  for a plain terminal to export as `CLEARANCE_HOLDER_TOKEN`. The build loop's claims add `@<checkout>` to the
  session's ids (`identity --checkout`), so loops side by side in one session never share a holder; a
  token is used as it is. `identity` prints it (exit `1` for the
  random fallback), so other skills use this one rule: they ask `identity`, never read the
  environment for it. `user` is `gh api user`'s login; `machine` is
  the claim machine name (`claim_record.py`). A claim or adoption by the session that already holds it renews the heartbeat.
- **Session name (display only).** `claim`, a renewing claim and `adopt` store `session` beside
  `holder`: `CLEARANCE_SESSION_NAME` (empty reads as unset), else the claim session name
  (`claim_record.py`), cleaned and at most 64 characters; a session with no name drops the previous
  one. Heartbeats keep it; `status --json` and the human line (`… on <machine> (session <name>)`)
  show it; `--short` does not. Never used to decide who holds the clearance; records without it
  read as before. **The DevStride provider never sends it in the payload** — the server reserves
  the key `session` and refuses the call — but as the claim's own `sessionName`, read back from
  there; the server decides what a nameless renewal keeps.
- **The local record.** On `claim` and `adopt` the provider writes
  `${XDG_CACHE_HOME:-$HOME/.cache}/devstride/release-clearance/<owner>__<repo>.json` — `{ repo,
  holder, user, machine, session, branch, pr, takenAt, keeperPid }`, mode 0600, the real holder under either
  provider — updates `branch`/`pr` on each heartbeat, and removes it on `release` and on any `NOT
  HOLDER`, so a session that lost the clearance is not still vouched for. A hook answers "does THIS session hold clearance for THIS repository?" from
  that file alone, with no network; it is an observation, not proof against the store. The path
  and shape are part of this contract.
- **Close-out owed.** Work that runs after the hand-back is recorded by `release --owed <item>`
  (repeatable) in `<record path minus .json>.owed.json` — `{ entries: [{ repo, release, pr,
  holder, user, machine, releasedAt, owed }] }`, 0600, one entry per release, keyed by release name
  AND pull request — beside the record, never in it (the record means "this session holds
  clearance"). `owed --done <item>` settles an item of this session's newest entry (else the
  newest; or the one `--release`/`--pr` name; the last item removes it), `--clear` drops one
  whole; any session on the machine may do so.
  **A repository provider without `commands.owed` gets plain `release` (never `--owed`) and no
  `owed` calls**; the recap names the owed work instead.
- **Hotfix facts are DERIVED** from GitHub's merged pull requests, never recorded; the record holds
  only clearance state (holder, user, machine, purpose, phase, phaseStartedAt, branch, pr, takenAt,
  heartbeatAt).

## The github provider: `"${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/clearance-github.sh"`

Needs a checkout whose `origin` can push, `gh` signed in (pull-request facts, the user name) and
python3. Both providers read the keys above from the nearest `.claude/ds-config.json`; one that
cannot be parsed is an error, never a fallback (that would claim a different ref).

The clearance is the custom git ref `refs/clearance/release`, pointing at an annotated tag object
whose message is the record as JSON. **Every move of the ref is a compare-and-swap**: `git push
--force-with-lease=<ref>:<expected>`, where a claim expects the ref absent and a heartbeat, an
adoption or a stale takeover expects exactly the object it read. The server rejects every stale
expectation, so there is no look-then-act, not even on the stale path; a holder's own command whose
push the keeper's stamp beat retries on the stamped object (only a record naming someone else is
NOT HOLDER). The push runs no repository
hook (`--no-verify`), and the tag points at a blob of its own, so a checkout behind production
still claims. A record that is not
valid JSON with a holder and a time is UNREADABLE, taken over by nobody but the owner's `release
--force`. The ref is neither a branch nor a tag: no workflow, no list, no ruleset pattern matches
it. **One caveat:** a ruleset that restricts ALL ref creation blocks it — the push is refused with
the server's own words, and `doctor` reports it. Raw `git push` can move the ref: the commands are a speed
bump, the check below is the floor.

## The devstride provider: `${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/clearance-devstride.sh`

One DevStride claim (the MCP server's claim tools over HTTP): kind `release-tower`, key
`owner/name`, expiry `staleMinutes` (a dead keeper's claim lapses on schedule); the server decides
every race. The record rides in the payload over the claim's own columns (takenAt, phase,
phaseStartedAt, machine, purpose), so a claim another tool took reads as held, never unreadable;
the holder as the server's digest (lines show its first 12 characters), never the holder. A read or
a claim write that could not reach DevStride (unreachable, or a 429 or 5xx from its gateway) is
tried again after 5, 15 and 45 seconds; an error DevStride itself answers with, and a refusal, are
not. Credentials `DEVSTRIDE_API_KEY`, `DEVSTRIDE_API_SECRET`,
`DEVSTRIDE_ORG_ID`, optionally `DEVSTRIDE_ORG_SLUG` and `DEVSTRIDE_BASE_URL` (an
`api[-x].devstride.com|dev` host): the environment first, then the `KEY=VALUE` file
`credentialsFile` names (from the repository root, `~/` expanded; **a file open to group or other
is refused: `chmod 600`**), then the key the machine's DevStride connection itself carries, so
`credentialsFile` is needed only where that connection is not key-based. Nothing prints the key, the secret or the holder. A server without the
claim tools, or a key lacking `MANAGE_AGENT_CLAIMS`, is exit `1` saying so; `status --short` prints
nothing on any failure. `gh` still serves pull-request facts.

## Where the release skill calls it

Only when `release.clearance` is set; scope `cut-to-deploy` moves `tower-claim`, gates `go-ahead`
and hands back after `confirm-deploy`, and `merge-and-deploy` claims only at the `go-ahead` phase's
`tower-claim` and hands back at `hand-back-after-deploy` (below). **`tower-claim`** `claim --wait --purpose release` before anything else (with a `claims` block, after the `release-train` claim only: `auto-start.md`'s lock order),
in the background with a long timeout: `0` continue (say who was waiting when stderr said so); `3`
ask the owner once — adopt `<branch>` / `#<n>`, or keep waiting — and on adopt run `adopt --yes`
and enter the adopted path (the train phase skips the train, `cut-branch` skips the cut,
`release-review` reviews the open pull request; a merged one resumes at `confirm-deploy` and the
close-out); `5` tell the owner ONCE (a
push notification where there is one) the line's phase, minutes, machine and session, then `claim
--wait --ignore-stuck`; on their yes AND word that session stopped, `adopt --yes
--original-stopped` and the adopted path; `1` STOP as a release blocker. **`heartbeat <phase>` at
the START of each phase** (under `merge-and-deploy`, only from the `go-ahead` phase's `tower-claim` on), before its first mutation — `train` before the train phase merges anything, `cut
--branch <b>` before `cut-branch` pushes, `pr --pr <n>` after `open-release-pr` opens it, `review` before
`release-review`, `pre-ship` before `pre-ship-release`, `final` as `go-ahead` presents READY and waits
for the yes (the owner-wait measure reads it), `merging` on the owner's yes BEFORE the merge,
`deploy` before `approve-deploy`, `close-out` before `update-docs` and `sync-production` — so a lost clearance (exit 4)
stops the release before it touches anything. **`go-ahead`** appends `status` to the recap: a `Hotfix landed` line goes to `release-branch.md` §4 first; a
`Waiting` line names who is next; on the yes, the release pull request must be the one `On final`,
else STOP (the GitHub check is a snapshot; this is the order at the moment of merge).
**Hand-back (`tower-hand-back`):** `release` once the post-deploy check passed (including anything the next
release needs it to publish), production is synced into the source, the release branch deleted
and the train level (`release-branch.md` §5 steps 1–3; docs ran before the check, and what they left owed is
owed too) — BEFORE the check's
close-out and release notes, each passed as `--owed <item>` and settled by `owed --done <item>`,
run by the same session one after another. A failed check, or a close-out that stops early, KEEPS
clearance for the retry, and the recap says so. **`branch-hotfix` and the hotfix path never
claim**, and a hotfix pull request into the production branch merges with no clearance step.

## Scope `cut-to-deploy`

`release.clearance.scope` (default `"release"`: everything above, unchanged) set to
`"cut-to-deploy"` holds clearance only from the cut until the deploy is confirmed, so the next
release reviews and tests while this one deploys. The provider contract does not move; only where
the release skill calls it does.

- **`tower-claim` moves.** The train phase runs uncleared, with no `heartbeat train`. `claim --wait --purpose
  release` runs just before `cut-branch`, with the exits handled as above; the first heartbeat is `cut
  --branch <b>`. `release-shape` adopts an open release pull request only when `status` shows the
  tower clear; a stale one only at the claim, on the owner's yes (exit `3`); a live holder's
  stays theirs: run the train phase, wait at the claim and, once cleared, re-read the release's shape
  before cutting; with a `claims` block also re-level the train by `release-branch.md` §1 step 7's rule
  under the train claim it still holds, since the release it waited on may have synced fixes and skipped its own leveling. With a `claims` block the
  `release-train` claim is taken before any of this (`auto-start.md`'s lock order). The train pull request body (`train-pr`) carries
  `<!-- devstride:release-train-holder <digest> on <machine> -->` (`<digest>`: the first 12 hex
  characters of the SHA-256 of `identity`'s answer; the holder itself is never written). An open
  train pull request whose marker names another holder is never adopted silently: STOP, name it,
  adopt only on the owner's yes. Its own marker is adopted as before. With a `claims` block the
  `release-train` claim comes first and decides which markers are adoptable (`auto-start.md`).
- **`go-ahead` is gated on the previous release** (the `previous-release-gate` and
  `previous-release-recheck` steps). Before the recap, and again on the yes
  before merging: `"${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/previous-release-gate.sh" --wait`.
  `0` continue; `2` (still pending after its 45-minute wait) STOP, naming that release and
  `/devstride:release post-deploy only`; `1` STOP: "Production merge refused: release <name>
  (#<n>) failed its post-deploy check." — the owner may override in words, recorded as a comment
  on this pull request; `3` ask the owner once (the first release under this scope, or one from
  before it); `4` (unreadable, a config error too) ask the owner. It never blocks the cut, the review or a hotfix.
- **Hand back at deploy-confirmed.** `production-merge`, `approve-deploy` and `confirm-deploy`
  confirm the merge and the deploy, and stop there. The close-out then runs its branch work (`heartbeat close-out`, the sync, the release branch
  deleted, the train level), posts `post-deploy-status.sh <merge sha> pending "<release> by
  <machine> / <session name>: post-deploy check running"` (a session NAME, never the holder), and
  runs `release --owed post-deploy-check` with the other `--owed` items. The documentation runs first (docs never
  wait on the check), then the post-deploy check: `post-deploy check`, its result posted as `release/post-deploy`, then `owed --done
  post-deploy-check`. `PASS` posts `success` (a failed side step only named in its description,
  `post-deploy-check.md`). `FAIL` posts `failure`, then STOP for the rollback
  decision; release notes never run (docs already did). The owner's `accept: <reason>` instead
  (no rollback) records their words on the pull request and posts `success` naming the acceptance
  (`post-deploy-result.md`), so the next release merges on its standing yes with no override; a
  failure nobody accepted keeps holding it. `NOT RUN` asks the owner: a yes posts
  `success` with "not run — owner accepted: <reason>", a no posts `error` and stops. `NOT
  CONFIGURED` (no `release.postDeployCheckSkill`) posts `success` with "no post-deploy check
  configured", so the pending status never holds the next release (this scope and
  `merge-and-deploy`).
- **`post-deploy only`** — for a session that died after the hand-back: on the newest release
  merge, run `confirm-deploy`, the `check` and the status post, then stop. Any session may; it
  claims nothing.
- `post-deploy-status.sh` and `previous-release-gate.sh` print `SKIPPED` / `NOT GATED` and do
  nothing under the default scope, so a repository that never sets the key sees no new status.

## Scope `merge-and-deploy`

`"merge-and-deploy"` keeps everything `cut-to-deploy` keeps — the train runs uncleared, the holder
markers, the post-deploy check right after the documentation, the previous-release gate — and holds the
tower ONLY for the merge into production and the deploy. Where `cut-to-deploy` waits at the tower
claim before it cuts (and re-reads the release's shape and re-levels the train once cleared), this scope
waits at the queue below and does both once the queue says `CLEAR`. **There is no heartbeat before
the `go-ahead` phase's `tower-claim`** (nothing is held: one would answer exit 4, a STOP), so `train`, `cut`, `pr`,
`review` and `pre-ship` are never heartbeated here; the first is `final`. Releases line up in a queue that is
strictly first cut, first merged: while one release deploys, the next is already cut on top of its
merge result, checked and CI-tested, so it can merge the moment the one ahead is confirmed healthy.
It needs `release.releaseBranchPattern`: production is brought into the release branch (§4), and
without one there is none (doctor ERRORs; the release STOPs at `release-shape` naming the key).

- **The queue, before the cut.** `python3
  "${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/tower-queue.py" check` (`--waited-minutes <m>`, the
  minutes this release has waited in the queue so far). `WAIT` → do not cut: poll every 60 s,
  heartbeat the train claim while it is held (`auto-start.md`), and after `waitMinutes` STOP naming
  the pull request ahead. `ASK` (exit 3, once this release has waited `staleMinutes` behind another
  release pull request) → tell the owner ONCE (a `PushNotification` where there is one) which pull
  request it waits behind and that, if that release's session has stopped, they may say adopt; then
  keep polling as for `WAIT`, never asking again. A release waiting outside the tower holds nothing
  that heartbeats, so this notice is how a release orphaned while it waited is found in minutes
  rather than after `waitMinutes`. `CLEAR` → cut. No release is cut while another release pull
  request is open into production, so the release ahead has always MERGED (or closed) before the
  next is cut, and releases merge in the order they were cut, one at a time. The cut itself runs
  under the `release-train` claim, held until `open-release-pr` has opened the release pull request
  (`auto-start.md`), so two releases never cut at once; without a `claims` block the queue's read is
  the only order, and release-branch.md §2's rule (a second open release pull request STOPS) is the
  backstop.
- **Prepared on top of what is ahead.** Right after the cut, `release_checks.py contains --head
  <release branch head>`: `BEHIND` (the release ahead merged, or a hotfix landed, and the release
  source does not hold it yet) → `release-branch.md` §4 merges production into the release branch
  now (`production-in-branch`), before `open-release-pr` opens the pull request, so the review sees the combined change and needs no
  follow-up; `CONTAINS` → nothing to bring in. Then `open-release-pr` opens the draft pull request (with the
  holder marker below), the train is re-levelled by `release-branch.md` §1 step 7's rule (the
  release ahead's own leveling is skipped while this run holds the train claim), and the train
  claim is handed on.
- **The `checks` phase, after the pull request opens** (`checks-tip` to `checks-stamp`), at the release branch head (on a detached
  checkout at that head): FIRST `python3 "${CLAUDE_PLUGIN_ROOT}/skills/release/scripts/release_checks.py"
  tip`, kept as `PRODUCTION TIP <m>`; then `classify-release` (`head: <that head>`); `pre-ship
  release run <class>` (with `--ran-at-train` evidence as usual); the dev deploy wait
  (`release.devDeployVerification`, every release, and **`RELEASE_COMMIT` is always the cut
  `<sourceHead>`**, the develop commit the release branch was cut from, on every round: the release
  source's deploy never carries a release branch's own commits until the sync, so a later round
  passes the first round's exit through rather than waiting on a commit that source will never
  deploy); and `pre-merge-check` at that head. `PRE-SHIP: FAIL` or `HOLD` → STOP (the open pull
  request keeps later releases queued behind it; the owner decides). Then `release_checks.py stamp
  --head <that head> --class <class> --master <m>`: `CHECKS STAMP …` → keep it and the checks phase's verdict
  lines; `CHANGED master` (production moved while the checks ran) → bring production in again
  (`contains`, §4) and run the checks phase again, since those results describe a production that is gone.
- **`release-review`.** The pre-ship hold is declared exactly as under every other scope (`release-pr.md`).
  At 7.1b, when the settled head's tree equals the stamp's tree, `pre-ship-release` reports the checks
  phase's `PRE-SHIP` line ("passed at <sha>") and `discharge-hold` discharges the hold at once. When it
  differs (fix commits, a §4 merge of production because the release ahead was reverted or a hotfix
  landed): the checks phase at the settled head first, then `discharge-hold`'s `PRE-SHIP RESUME`, so the
  ready flip always follows pre-ship on the final tree and CI runs once. Nothing is held before the
  `go-ahead` phase, so nothing steps aside.
- **`go-ahead` waits outside the tower.** It arrives holding nothing. `previous-release-gate.sh` runs
  WITHOUT `--wait`, one read every 60 s, at most its 45 minutes, while it reads `2` (pending: the
  release ahead is still deploying or checking its health, the normal case for a release prepared
  on top of it, so this wait sends no notice). Still `2` after those 45 minutes → STOP, naming that
  release and `/devstride:release post-deploy only`; `1` → the failure STOP of § Scope
  `cut-to-deploy`; `3`/`4` → ask. Once it reads `0`: a standing-yes `ASK`, or this pull request not
  `On final` → the unattended-stop notice (`auto-start.md`), then wait for the owner's words. An
  in-the-moment yes given while the gate is pending is kept and acted on once it reads `0`; no yes
  lifts a pending gate. With a yes (the owner's, or `MERGE` from the standing yes): the queue
  (`--own-pr`: only an older release pull request is ahead; `WAIT` → back to waiting, one read every
  60 s, the yes kept; `ASK` → as before the cut, tell the owner once and keep waiting), `claim --wait --branch <release branch> --pr <n>` (BUSY while the release ahead
  is still merging or deploying: this one is next, so it waits there), `heartbeat final`, **the
  previous-release gate once more** (one read: `0` → go on; `2` → `release --step-aside` and back
  to waiting on the gate; `1` → the failure STOP, overridable only in the owner's words recorded on
  the pull request; `3`/`4` → ask), `release_checks.py verify --stamp '<line>' --head
  <reviewedHead>`, `pre-merge-check` again, `pre-ship release run <class> --only <names>` for every
  `rerunAtMerge` entry, `standing-yes.py` again (or apply the in-the-moment yes), `verify` once
  more (production may have moved while those ran), then `heartbeat merging` and the merge.
- **Rebuilt when what is ahead changes.** The stamp names production's tip, so `verify` at the
  merge proves the tree CI tested is the tree that merges. `CHANGED` or `BEHIND` — the release
  ahead was reverted or rolled back, a hotfix landed, or anything else moved production since the
  checks — → `release --step-aside`, back to `release-review`: §4 brings production in, `review` follows up
  over that merge, the checks phase runs again, and CI runs again on the new head before this release may merge;
  any yes is void. `ERROR` → step aside, then STOP. A release ahead that is pulled from the queue
  before it merges (its pull request closed) changes nothing behind it: nothing is cut on top of a
  release until it has merged.
- **Hand back at deploy-confirmed, then the owed work.** On the merge `post-pending-status` posts
  `post-deploy-status.sh <merge sha> pending "<release> by <machine> / <session name>: deploying"`
  (so the next release's gate reads pending, never no status, from the merge on); then
  `approve-deploy` and `confirm-deploy` approve and confirm the deploy, and
  `hand-back-after-deploy` hands the tower back right there: `release --owed post-deploy-check
  --owed sync` with the other `--owed` items. The documentation runs first (the owner's choice: docs
  never wait on the check, so the release behind also waits on them), then the post-deploy check
  (its result posted as `release/post-deploy`, then `owed --done post-deploy-check`), before the
  sync, so the release behind never waits on the sync's own pull request. `sync` is
  `release-branch.md` §5 steps 1–3 (production synced into the source, the release branch deleted,
  the train level), with `heartbeat` calls skipped (nothing is held) and `owed --done sync` at the
  end; the release behind does not need it, since it brings production in itself. `FAIL` posts
  `failure` and STOPs for the rollback decision (or the owner's acceptance) as under
  `cut-to-deploy`; the sync and everything after it wait for that decision.
- **A stepped-aside release holds nothing.** `release --step-aside` releases with outcome
  `stepped-aside`, removes the local record and stops the keeper exactly like `release`, and owes
  nothing, so it vouches for nothing. Every step after a re-claim starts with its `heartbeat`:
  exit 4 still STOPs.
- **Adoption.** The release pull request body carries `<!-- devstride:release-holder <digest> on
  <machine> -->` (the train marker's digest rule), written when `open-release-pr` opens it, never after the
  ready flip. An open release pull request whose marker names another holder is never adopted
  silently, even with the tower clear (that release is preparing or waiting outside it): this
  release waits at the queue behind it (the queue's `ASK` tells the owner), and adopts it only on
  the owner's yes and their word that its session stopped.
- **An older holder.** A `go-ahead`-phase `tower-claim` that is BUSY reads `status --json`: a
  `record.pluginVersion` older than this plugin, with this release's pull request `On final`, sends
  ONE `PushNotification` naming that session and the fix (`release` in it, or the owner's `release
  --force`). The STUCK alarm on `final` is the floor.

## Scope `single-hop`

One pull request per release, then promotion (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/single-hop.md`). The tower is claimed right before the release
pull request merges into the release source (`claim --wait --branch <snapshot> --pr <n>`, then
`heartbeat merging`), held through the staging deploy wait (`dev-deploy`), the go-ahead (`final`)
and the promotion (`promote`), and handed back once the deploy is confirmed, with no sync or branch
deletion owed. The previous-release gate (`post_deploy_gate.py gate`) reads production's
first-parent history for the previous release's status, and `post-deploy-status.sh` posts on
production's merge commit of the release commit. No queue runs: the train claim admits one release run and the tower one merge.

## The floor: the `release-tower` check

`/devstride:setup ci` offers, when `release.clearance` is set, the template
`${CLAUDE_PLUGIN_ROOT}/skills/setup/references/ci-templates/release-tower.yaml` with its checker
`release-tower-check.mjs` (written to `.github/workflows/release-tower.yaml` and
`.github/scripts/release-tower-check.mjs`; GitHub only, Node 22, no dependencies). It runs
`pull_request_target` on the production branch; GitHub runs that event from the repository's
DEFAULT branch (since 2025-12-08), so a pull request cannot edit its own gate (the head is never
checked out), and the check runs once the files reach the default branch. It passes a
hotfix head, the OLDEST open release pull request, and a pull request carrying
`releaseTower.overrideLabel`; a later release pull request is held with `<head> (#n) is on final;
this release waits`; any other head gets the retarget line. Whenever a release pull request opens,
reopens, closes or is retargeted onto production, the newest run of every OTHER open release pull
request is re-run, so the queue re-settles without a push. One retargeted AWAY from production
fires no event there: run `gh workflow run release-tower.yaml`, or wait — the go-ahead checks `On final`
at the moment of merge regardless. **Making it REQUIRED on the production
branch's ruleset is the owner's change**, after it has posted green on one real release pull
request — then no ordinary merge lands a second release beside the first (GitHub does not
re-check an administrator's bypass merge). Under `merge-and-deploy` it does not cover the release
ahead's deploy: that pull request has merged, so the next is the oldest OPEN one and reads green
while the one ahead deploys. There the order is the `go-ahead` phase's `tower-claim` and the previous-release gate;
give the production deploy workflow a concurrency group (one run at a time, never cancelled) so a
hand merge cannot deploy beside it.

## Cited by

- `skills/release/SKILL.md` — the clearance floor; the `release-steps` references for
  `tower-claim`, `go-ahead`, `tower-hand-back` and `release-recap`;
  `references/merge-and-deploy.md` — the `go-ahead` recap.
- `skills/setup/SKILL.md` and `references/ci-cost-patterns.md` §E — the `setup ci` template.
- `skills/doctor/SKILL.md` — the config audit of `release.clearance` and `releaseTower`.
- `skills/setup/references/statusline-segments.md` — the `release` segment.
- `skills/branch-hotfix/SKILL.md` — a hotfix never claims.
- `skills/release/scripts/post-deploy-status.sh`, `previous-release-gate.sh` — scopes `cut-to-deploy`
  and `merge-and-deploy`, `single-hop`; `release_checks.py`, `tower-queue.py` — scope `merge-and-deploy`.
