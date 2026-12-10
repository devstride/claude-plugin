---
load: contract
---
# Follow-up review — one effective scope per contextual pass, never a blind rerun

Cycle accounting is at the end; the cumulative context every pass receives is defined once, in
`review-ledger.md`. This file owns the scope decision and the local-CLI launch forms.

## One scope decision for every stream

Everything is SHA-pinned and three-dot. If `review.localReReviewScope` is `"full"`, use `full`;
otherwise run `scripts/rereview-scope.sh --base <ref> --reviewed-head <sha>`, plus one
`--generated <path>` per `generated.paths` entry in config, using the prior cycle's common launch
anchor. Capture one anchor before each wave and freeze the head until all
streams settle; per-engine result SHAs never replace it. Never
use a capped pull-request file list or judgement that a patch “looks small.” The script decides:

| Decision | When |
|---|---|
| `none` | `HEAD == reviewed-head`; no follow-up is needed and no cycle is spent |
| `none` | a rebase left the patch the same, or the delta touches only base-merge files |
| `full: history-rewritten` | `reviewed-head` is not an ancestor of `HEAD` and the patch changed or cannot be compared |
| `full: new-file <path>` | the delta touches a file the preceding reviewed patch did not touch; delta renames match both source and destination |
| `full: delta <n> of <m> lines (> 50%)` | added + deleted delta lines exceed half the preceding reviewed patch's lines |
| `delta` | otherwise |

The effective range is `<base>...HEAD` for `full`, `<cycle-anchor>...HEAD` for `delta`, and no launch
for `none`. Pass that same scope and range to Claude, contextual local CLI, cloud context, and the
ledger; never call a full result a delta.

Generated files never force `full`; alone they are a `delta`. Files outside `<base>...HEAD`
(a base merge) are not scope. `--threshold` may change the fixed 50% boundary. The script returns one JSON line with scope,
reason, file/line/byte counts, new files, `runsCode`, threshold and both SHAs. Report its facts, for example
`cycle N scope: delta — 8 of 56 lines (14.3%), 2 of 14 files, 314 B`.

## Sizing an ordinary follow-up to the fix

A follow-up re-checks the fix, never the change again: it reads only the range above, and who reads
it follows what the fix touched. A **safety continuation** (the fix of a verified P1 or serious P2,
§ Cycle accounting) is never sized down: every configured engine, as before. Every other follow-up:

| The fix | Who checks it | Cycle |
|---|---|---|
| changes no code that runs: `runsCode` false (Markdown only), or by the main agent's reading only comments, documentation strings or a test's wording | the main agent alone, against the ledger | none spent; no engine launches |
| changes code that runs | ONE engine: the local CLI engine, when configured, if the fix touches auth, a migration, irreversible state, a deployed contract or a `review.mandatoryLenses` path; else Claude's contextual pass. A matched lens still adds its finder, and a cloud reviewer keeps its own request policy | one |

The main agent's check is still recorded on the ledger (`cycle N / main agent / <sha> / no running
code`), and a finding it verifies is triaged like any other: a P1 or serious P2 then opens a safety
continuation. One engine by design is not a degraded roster: the other engine's earlier result
stands for the head it read.

## Cumulative context is mandatory

Every follow-up Claude task and every local-CLI launch receives the compact ledger rendered per
`${CLAUDE_PLUGIN_ROOT}/skills/review/references/review-ledger.md` ("What every later pass
receives"), distilled by the orchestrator — raw reviewer output is never pasted. A finding with a
terminal disposition is not re-raised without new evidence. A cloud re-request follows the update of
the one `<!-- devstride:review-context -->` comment; record the SHA of the returned review — a
request alone proves no head was reviewed.

## Local-CLI launch forms

The following facts were verified on Codex CLI 0.147.0 and should be re-checked when its syntax
changes:

1. `codex exec review --base <sha>` reviews `<sha>...HEAD`.
2. `review --base` and `review --commit` reject a custom prompt.
3. Prompt-only `codex exec -` follows an explicit instruction to inspect
   `git diff <sha>...HEAD`; it can therefore receive both the scope and the ledger.
4. `--commit` reviews one commit, while a fix delta commonly contains several.
5. `codex review --base <branch> -` is refused by the parser — "the argument '--base <BRANCH>'
   cannot be used with '[PROMPT]'" — so a `codex review --base` template is base-only BY
   CONSTRUCTION: no stdin context is ever passed and the cumulative ledger is not carried.
6. That same shape refuses `--sandbox`; its read-only flag is `-c sandbox_mode=read-only`.

Three configuration shapes are catalogued:

- **`codex review --base` template** — e.g. `codex review --base <base> -c sandbox_mode=read-only`.
  Substitute `<base>` as for the legacy template. A contextual follow-up under it runs BASE-ONLY
  and carries no ledger; the review reports that it ran base-only, treats the follow-up as
  degraded exactly like the legacy shape, and points to `/devstride:setup review`. Do not try to
  append `-` or a prompt: the parser rejects the launch outright, which reads as an engine
  failure rather than a configuration one.
- **Context-capable template** — `review.localCommand` contains `<context>`. On every contextual
  launch, remove any `review --base <base>` pair, replace `<context>` with `-`, and feed a prompt
  from a file (`< prompt`) whose first instruction gives the exact three-dot range, followed by the cumulative ledger.
  This works for `delta` and `full` scope. Substitute `<effort>` per § Local effort per round (the task route from
  `delivery-profiles.md` when the key is absent) before launch.
- **Legacy base-only template** — substitute `<base>` (or append ` --base <value>` when the old
  template has no placeholder) for the initial launch, with stdin from `/dev/null`. Do not run a contextless follow-up. Use
  the contextual Claude effective-scope validation in its place, report the local follow-up as degraded,
  and point to `/devstride:setup review`.

A `<context>` template without `<base>` is valid only when it is a prompt-first command that
accepts stdin on every launch; setup probes that form. For one that carries both placeholders,
the initial base-mode launch removes `<context>` rather than substituting `-` and runs with
`</dev/null`, so it cannot wait on stdin. A CLI that rejects its configured contextual form is this-run degradation.
Read `${CLAUDE_PLUGIN_ROOT}/skills/review/references/review-pitfalls.md` ("Running a local engine
process") when you check whether a launched engine is alive, or stop one.

**A switched-off server Codex refuses.** Before every launch, test each
`-c mcp_servers.<name>.enabled=false` the command carries (a bare `false`): run the command's own
executable with `features list` (it only reads configuration) and the command's `-c mcp_servers.…`
settings, leaving out every such switch-off, output discarded (`>/dev/null 2>&1`). That passes, and
fails with this one switch-off added → drop it from the launch. Codex refuses to start on a
switched-off server its config file does not define (`invalid transport`), so the setting cannot
work there. Any other outcome keeps it.

## Local effort per round — `review.localEffort`

Absent → `<effort>` is the route. Present, it sets the tier per launch kind, so a follow-up that
reads only the fixes and the ledger does not pay the first round's tier again:
**`safety`** — any launch verifying a verified P1 / serious-P2 fix (absent → `initial`);
**`initial`** — cycle 1 and any other full-diff launch; **`followUp`** — any other contextual
follow-up. The first that applies, in that order, wins; an absent field falls back to the route.
The ledger line records the tier and its field
(`cycle 2 / Codex / <sha> / delta / xhigh (localEffort.followUp)`). Values pass verbatim, and
replace a legacy literal tier in the template exactly as the route would.

## Cycle accounting

`targetAdversarialCycles` normally allows two useful cycles across Claude, local CLI, cloud, rebase,
pre-ship and code-changing CI repair rechecks; no event resets the count (one exception: a release-train late-arrival restart,
`${CLAUDE_PLUGIN_ROOT}/skills/release/references/release-branch.md` §1 step 4a). The first wave spends
cycle 1; each concurrent contextual wave spends one more; `none` spends nothing. At the normal
target, lower findings get their `fixFloor` disposition, affected checks and one main-agent ledger
inspection. Within the target, a follow-up is sized to its fix (§ Sizing an ordinary follow-up):
one that changes no running code spends no cycle. A verified P1/serious P2 instead requires another contextual cycle after its fix; repeat
with no numeric cap until a pass finds none — these safety continuations also override
`maxLocalReviewRounds`. While one remains, no patch change, no progress or unavailable required
review is a human gate. A clean cycle may finish early. This prevents routine ping-pong without
capping release safety.

## Cited by

- `skills/review/SKILL.md` — effective follow-up scope, normal target and safety continuation.
- `skills/setup/references/config-defaults.md` — local command placeholders and scope override.
