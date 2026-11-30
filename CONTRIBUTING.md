# Contributing

Thanks for looking. Reports of what a skill did, and what you expected instead, are how these
skills improve.

## Where skill changes land

**This repository is a published copy of the plugin directory in its source repository, written
only by the release pipeline.** Skill text is changed in that source; each production release of
the source that changed plugin files publishes a new version here, tagged `devstride--v<version>`,
and every consumer receives it through that versioned release.

- **Issues stay open and are welcome**: describe the behaviour you hit and which skill produced it.
  Bug reports and ideas both go there.
- **Pull requests opened here are closed automatically and never merged**, with a note pointing
  to the issues. The change is made in the source and arrives here with the next published
  version, so an issue that describes it is the way in.
- Read [RELEASING.md](RELEASING.md) before proposing a change that alters what a skill *does*: skill
  names and `.claude/ds-config.json` keys are a published contract, and breaking one costs a MAJOR
  version.
- Keep skills repo-agnostic. Everything repo-specific belongs in the consuming repo's
  `.claude/ds-config.json`, which always wins over the defaults shipped here. A change that only
  makes sense for one repository belongs in that repository, as a local skill — the split this
  plugin exists to demonstrate.

## Conventions the skills must keep

These held the port together and still hold the plugin together:

- Skill directories use the bare verb name (`plan`, `build-item`, …). The plugin namespace supplies
  the `devstride:` prefix, so skills surface as `/devstride:plan`.
- Each `SKILL.md`'s frontmatter `name` must equal its directory name.
- Cross-skill invocations use bare names; slash-command examples use the namespaced
  `/devstride:<name>` form.
- Reference docs belong to the skill that owns them (`skills/<name>/references/`) and are addressed
  as `${CLAUDE_PLUGIN_ROOT}/skills/<name>/references/<file>.md`. **Relative `../` paths are
  forbidden** — they do not survive the plugin cache copy.
- Skills read the *consuming* repo's `.claude/ds-config.json` and fall back to inline defaults.
  Never ship a particular repo's config, and never hardcode one repo's branch names, deploy
  provider, or infrastructure as though it were universal. This is the single easiest rule to
  break by accident, and it breaks quietly — a sentence that reads as a plain statement of fact
  ("CI is the sharded backend suite", "the list is empty today") is one repo's configuration
  asserted as universal truth.
- Nothing internal to the upstream project ships: no private tracker numbers, no internal branch
  names, no incident write-ups, no repo-local operational tooling.

**Historical note, kept because the failure mode recurs.** While skills were developed elsewhere
and ported in, a re-port that copied changed files wholesale silently reverted every
generalization in them and re-published one project's internals. The lesson generalizes past
porting: whenever skill text moves between repos in any direction, move the *diff*, not the file,
and re-run the sanitization grep before committing — a clobbered generalization is
indistinguishable from an ordinary diff.

## Editing skills without losing rules

These four disciplines were learned the expensive way — each names a failure that has actually
happened to this text, and each fails silently, which is why they are written down rather than
assumed.

**Cut the WHY before the WHAT.** Keeping a rationale while dropping the imperative it explained is
*the* signature compression failure: the paragraph still reads sensibly, so nothing looks wrong,
but the instruction is gone. When tightening a skill, never let a surviving justification stand in
for the rule it was justifying.

**A rationale that travels without its mechanism becomes false.** A sentence explaining *why* a step
matters is usually true only in the sequence it was written for. Move the step somewhere else and
the explanation can survive intact while quietly becoming wrong — technically fluent, factually
untrue, and invisible to any grep.

**Walk the config keys, one by one.** "The file wins over the defaults" is not self-executing.
An absent JSON key does not error — the agent simply reads nothing and improvises. The first half
of the walk is now mechanical: every key lives in `schemas/seam-registry.json`, and
`scripts/check-config-keys.py` fails when a skill, a reference or the README cites a key the
registry does not hold (a token that only looks like a key goes in `scripts/config-key-scan.ignore`,
with its reason). So a new or renamed key is a registry edit first, then
`python3 scripts/build-config-schema.py --write` to regenerate the schema and the key table, both of
which `scripts/check-source.sh` checks. The second half is still yours: after any change that touches
configuration, check that every key in a real config still has an instruction honouring it.

**Presence is not fidelity, and fidelity is not correctness.** Grepping for a rule proves only that
the words are there. It cannot tell you the rule is still *true* after the change around it. And
when checking a refactor, derive what to look for from the **diff**, not from memory of what
mattered — memory reproduces what you already thought about.

## Conventions the skills must keep — body vs reference

**Engineering economy is a product rule, not optional style.** Planning and implementation paths
must use the canonical contract in
`skills/ultracode-build/references/engineering-economy.md`: challenge materially slower or more
complex routes, search the repository/dependencies/standard library first, evaluate mature open
source for non-trivial commodity capability, keep confirmed reuse DRY, and reject speculative
abstraction under YAGNI. Keep that contract in one owner file and point consumers to it; do not
paste variants into every skill.

- **Split rule.** A `SKILL.md` body carries every imperative, every config-key-honouring
  instruction, every step number another skill cites, and every scoped needle the invariants
  file pins to it. Rationale, worked examples, incident evidence and "observed live" anecdotes
  live in `skills/<owner>/references/<topic>.md`. Test for a paragraph: delete it and ask
  whether an agent would now do something different — if yes it is a rule and stays.
- **Branch references — the one exception.** The imperatives of a branch only some runs take (a
  step gated on a configured option, such as a cloud reviewer in scope, or on a state most runs
  never reach, such as an epic's last story landing) may live in a branch reference, so the runs
  that never take the branch never load it. Four conditions, all required: the body keeps the
  branch's heading and step number, its GATE (the condition, the config keys it reads, and what
  happens when it does not fire) and every scoped needle pinned to that gate; the pointer sits at
  the gate in the form **Read `${CLAUDE_PLUGIN_ROOT}/skills/<owner>/references/<topic>.md` in full
  before acting on <branch>**; the reference is `load: contract`; and every scoped needle that moved
  is re-pinned to the reference, never deleted (T8). A step every run takes never qualifies.
- **Pointer form.** Exactly one sentence, placed in the step it serves, path in the form the
  cache copy survives: **Read `${CLAUDE_PLUGIN_ROOT}/skills/<owner>/references/<topic>.md` when
  <step or condition>.** Two kinds are legal and both count as firing: a runtime pointer ("Read
  … when you declare a PRE-SHIP HOLD") and a maintenance pointer ("Read … before changing this
  rule") for pure rationale no runtime step needs. A reference must be REACHABLE from a root an agent reads — its own pointer, or a citation
  from a reachable reference — or the invariants file's dead-reference check fails it.
- **Load mode.** Every flat reference opens with a `load:` frontmatter field, the first thing an
  agent reading it sees, and `measure-cost.sh --check` fails without one. `contract`: the citing
  skill copies its strings literally (config keys and defaults, table rows, formats, exact commands,
  pattern letters) — cite the section the step needs and read that section in full, never a
  summary. `rationale`: consulted for one question; a digest may stand in. `digest`: a stand-in of
  400 words or fewer beside a large rationale or mixed file, named by the owner's `digest:` field,
  answering the question the citing step actually asks and keeping the owner's section anchors so
  the reader knows which full section to open. `tooling`: read by scripts and maintainers, never
  at runtime — nothing at runtime should cite it. Of the nine references at or above 8 KB, seven
  are contracts and one is tooling; the size of a file says nothing about how it must be read.
- **Naming and placement.** kebab-case, one topic per file, named for what the reader is looking
  for (`progress-table.md`, `detector-evidence.md`), never `notes.md`/`misc.md`; flat under the
  owning skill's `references/`; addressed only by the `${CLAUDE_PLUGIN_ROOT}` path, never a
  relative `../`; a second skill that needs the same fact cites the owner's file rather than
  restating it. Every reference ends with a `## Cited by` list naming each pointer.
- **Load budget.** Every body and reference has a committed row in
  `scripts/cost-budgets.json`, and `scripts/measure-cost.sh --check` — in the RELEASING.md
  step-0 checklist — fails the release on any row or representative composed path over budget.
  Body rows are also bounded by hard code-level ceilings: **8,000 tokens normally**; the four
  bodies already above it when introduced have frozen named ceilings and only move down. Reference
  and path rows prevent a body "saving" that merely moves the same mandatory context elsewhere.

### Moving prose out of a body

(a) derive candidates from the file, paragraph by paragraph, with the delete-test above; (b) for
each moved paragraph, leave the imperative it explained in the body, in its own sentence; (c)
re-read the moved paragraph in its new home for statements only true in the sequence it left,
and fix them there; (d) write the pointer at the step; (e) walk every config key the body cites
(``grep -o '`[A-Za-z]\+\(\.[A-Za-z]\+\)\+`' skills/<name>/SKILL.md | sort -u`` before and after —
the after-set must contain the before-set, or the removal is named in the PR; the dotted grep
misses TOP-LEVEL keys, so also check the body's backticked single words against the top-level
names in `skills/setup/references/config-defaults.md`); (f) run the
needle check under bash and the footprint measurement, and paste both outputs into the PR.

## Check that an edit did not grow a body past its budget

Every skill body and reference has a token budget in `scripts/cost-budgets.json`; the same file
lists representative composed load paths. `bash scripts/measure-cost.sh --check` fails the moment
any row/path exceeds its ratchet or a body exceeds its hard ceiling. **Run it whenever you edit
skill text.** The method is the `_method` field of `scripts/cost-budgets.json`, explained at the
top of `scripts/measure-cost.sh` — deliberately simple enough to cross-check with `wc -c`.

The budgets are a **ratchet**: lower one freely; raise one only in the same commit as the text
that needs it, and say so in the commit message. Moving rationale into a reference can make the
runtime path clearer, but is not free: reference and composed-path budgets still count it. A rule
costs what it costs; explanation is what the budget is for. `bash scripts/validate.sh` runs this
together with every other pre-release check.

## Check that an edit did not drop a rule

`skills/review/references/delivery-loop-invariants.md` catalogues every hard-won fact these skills
encode — each one a rule that cost a real incident — and carries a runnable check for whether any of
them has gone missing.

**Run it whenever you edit skill text.** Compressing, re-wording, or moving a step is exactly when a
rule disappears along with the paragraph that carried it, and it disappears quietly: the prose still
reads well, so nothing looks wrong. That has happened to this text more than once, which is why the
file exists and why the four disciplines above are phrased as warnings rather than advice.

Its two mechanical companions run in the same `validate.sh --needles` pass: the
dead-reference loop (a reference no root can reach fails) and the budget check
(`measure-cost.sh --check`). It is a maintenance instrument, not an operating rule — nothing
at runtime reads it. Treat a missing
needle as a prompt to go and look, never as proof of loss: wording legitimately changes, and the
check cannot tell a rewrite from a deletion. The file is candid about the four limits it
cannot overcome.

## Run every check with one command

`bash scripts/check-source.sh --mode local` runs everything a change must pass and stops at the
first failure, the quick checks first: the neutrality scan, the generated config schema, the
config-key scan, the example config, the public-hygiene scan and the version-bump rule, then
`validate.sh --needles` (the manifest passes, shell syntax, the script tests, the budgets and the
needles above). On a
machine without the `claude` CLI, `--mode cloud` runs every check that does not need it.
`--base <ref>` names what was last published (default `origin/master`), `--allow-unreleased`
lets a change leave its version to the release (RELEASING.md), and `--list` prints the
steps without running them. The last line is `PLUGIN SOURCE: CLEAN` or
`PLUGIN SOURCE: FAILED at <step>`.

A key, a step contract, a workflow feature or a built-in workflow that is new since the last
release is written with the literal `unreleased` where its first version belongs
(`"since": "unreleased"`, `"minPluginVersion": "unreleased"`); the version registry's check refuses
a new step contract written any other way. Preparing a release runs
`python3 scripts/stamp-unreleased.py <version>`, which names the version in each; nothing else
stamps them, so never write the coming version by hand.

## Scripts a skill runs instead of text it reads

A check an agent can only eyeball in prose belongs in a script the skill runs: scripts are
"executed, not loaded", so they cost no body tokens, they can be tested, and their output is the
same every time. `skills/setup/scripts/check-review-engine.sh` is the model — setup check 3 and
doctor §6 each spend one sentence to run it, and `scripts/tests/check-review-engine.sh` pins every
command template the engine catalogue ships to pass it. A hook is the same idea at the harness
level: `hooks/session-gate.sh` enforces one job class per session from a `UserPromptSubmit` hook
rather than from a step 0 in every body, and fails open. Every script under `hooks/`,
`scripts/` and `skills/*/scripts/` gets `bash -n` in `validate.sh`; every test under
`scripts/tests/` is auto-discovered by `run.sh`; a new hook script must also be added to the
executed-files tuple in `measure-cost.sh`.

## Repo conventions

See [AGENTS.md](AGENTS.md) for public-repo hygiene, how a change reaches this repository, the
release/versioning rule, and layout.
