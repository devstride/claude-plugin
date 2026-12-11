---
name: behaviors-covered
description: "Report which of the item's behaviors no test in the repository names."
---

**Human output.** Read `${CLAUDE_PLUGIN_ROOT}/skills/build-item/references/plain-language-output.md` once per top-level run; composed skills reuse it. Apply it to every message.

Read `${CLAUDE_PLUGIN_ROOT}/skills/release/references/step-skills.md` first: the rule every step skill follows.

Arguments: $ARGUMENTS — one JSON object, the `behaviors-covered@1` payload
(`${CLAUDE_PLUGIN_ROOT}/schemas/step-contracts.json`): `item` and `workingBase`.

## Verdict

`BEHAVIORS COVERED: ALL COVERED | UNCOVERED <count> | NO BEHAVIORS | NOT AVAILABLE <reason>`

## Steps

1. Call `list_behaviors` with `item` as `itemNumber`; keep each behavior's `key` and `title`. The
   connection lists no such tool (an older DevStride) → `NOT AVAILABLE this DevStride does not
   offer behaviors yet`. The call fails or is refused → `NOT AVAILABLE` with the tool's one-line
   error; never retry in a loop.
2. No behaviors → `NO BEHAVIORS`, a normal answer: the build writes them only for a change that is
   not trivial.
3. Otherwise run the search once, in the checkout, as one command with no pipe and no `cd`:
   `python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/behaviors-covered/scripts/coverage.py" --base origin/<workingBase> <key> <key> ...`
   with every key. It prints one JSON object; its `--help` says what it searches and how a key is
   matched. Exit 1 or 2 prints one line starting `coverage:`: the reason for `NOT AVAILABLE`.
4. Join its keys to the titles. No uncovered key → `ALL COVERED`; otherwise `UNCOVERED` with the
   count.
5. Evidence after the verdict, at most 20 lines of at most 300 characters: one summary line
   ("4 behaviors: 3 named by a test, 1 not"), one line per uncovered behavior (key and title, at
   most 12, then "and N more") and one per covered behavior (key and its first file).

This step only reports. It never edits a file, writes a test, creates or changes a behavior,
posts a comment or commits: a person or the next build acts on the report, and no verdict stops
the run.

## Result

After the verdict and its evidence, one fenced `json` block: `covered` (each `{key, title, files,
fileCount, inThisChange}`, at most three paths in `files`), `uncovered` (each `{key, title}`) and
`unavailable` (the reason for `NOT AVAILABLE`, else null).

**Step rules.** This step only; verdict first; safe to re-run (it writes nothing); config wins
(nothing here is configurable); it starts no subagent and never decides what runs next.
