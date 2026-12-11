---
load: contract
---
# Building to an item's behaviors

A behavior is one thing a work item must do, written Given / When / Then, with a permanent key:
the item number, a dot and its sequence (`I20130.1`). A test whose reported name ends with that
key in square brackets is what later shows the behavior passing or failing from the repository's
CI runs, so every build names its tests this way without being asked. Two tools carry it:
`list_behaviors` (`itemNumber`) reads one item's behaviors, every one in a single answer, and
`create_behavior` (`itemNumber`, `behaviors`: 1 to 20 of `{title, given, when, then}`, all added or
none) adds them, recorded as added by an agent.

## Procedure

1. **Read.** In phase 1 the main agent calls
   `list_behaviors` with the item number and keeps each behavior's `key`, `title`, `given`, `when`
   and `then` in full. Name those five fields: a summary of the answer is not the record.
2. **Plan.** Each behavior joins the validated spec as an acceptance criterion. The build plan
   lists at least one test per behavior, beside the files that test belongs in (the test-plan
   reader's harness and the mirroring directory under `verify.testDir`).
3. **Write, only when there are none.** No behaviors and a change that is not trivial (unsure
   means not trivial): write them with `create_behavior`, one per key outcome, scaled to the work,
   no fixed number: every key piece of functionality the item describes gets one, so a small item
   may need three and a large one twenty. More than 20 go in several calls; the item's limit of 100
   is the only ceiling, and reaching it is said in the evidence. Do not pad: a behavior that
   restates another, or an internal detail no person or caller can observe, is not written. The
   title is one short sentence of what a person or caller can observe; Given, When and Then are
   each one or more lines of plain text, never HTML or markdown. An item whose description is empty
   or does not say what should happen gets none, and the recap says why; so does a pure refactor
   with no observable change. Read them back with `list_behaviors` for their keys.
4. **Never update or delete a behavior.** `create_behavior` is the only behavior write. A behavior
   that cannot be built as written, or contradicts the item, is an entry in the deviations list
   (what differs and why): never a stop, never an edit of the behavior.
5. **Name every test.** End the test's reported name with the key in square brackets, one space
   after the name: `rejects an expired token [I20130.1]`. A test that proves several behaviors
   lists every key in one bracket, separated by a comma and a space: `[I20130.1, I20130.2]`. The
   key is exactly as `list_behaviors` returned it, never retyped from memory. One line each:
   - Vitest, Jest or Mocha: `it('rejects an expired token [I20130.1]', ...)`;
   - JUnit 5: `@DisplayName("rejects an expired token [I20130.1]")`;
   - Go: `t.Run("rejects an expired token [I20130.1]", ...)`;
   - RSpec: `it "rejects an expired token [I20130.1]"`;
   - pytest: `@pytest.mark.parametrize("behavior", ["I20130.1"])`, reported as
     `test_rejects_expired_token[I20130.1]`.

   A framework that cannot carry brackets in a reported name is said in the evidence, and the build
   carries on: there is no second way to link a test.
6. **Do not rename to cover.** A test that already names a key stays as it is. An existing test is
   renamed to add a key only when it really proves that behavior. A behavior no automated test can
   prove (it needs a person, or a third party the repository cannot reach) is a deviation; no empty
   or fake test is written to carry its key.
7. **When the tools are missing or refuse.** The connection lists no `list_behaviors` (an older
   DevStride): skip this file, say "this DevStride does not offer behaviors yet" once in the recap
   and build as before. `create_behavior` refused for permission, or any tool error: say it in the
   recap and the deviations; never retry in a loop, never stop. Unattended (the session's rules say
   nobody is at the terminal): call `create_behavior` only when the session lists it among its
   allowed tools, because a refused call ends an unattended session; an unlisted tool is never
   tried, and the item simply gets no behaviors written.
8. **Say what happened.** The human recap's evidence gains one line: behaviors read, behaviors
   written, tests named (`2 behaviors read, 0 written, 3 tests named`). The result block does not
   change.

The Build workflow's later "Behaviors covered" step reads the repository and reports every key no
test names; it only reports, so a missed key never stops the build; a person, or a later build of the item,
acts on the report.

## Cited by

- `skills/ultracode-build/SKILL.md` — phase 1, before the build plan is synthesized; phase 2,
  where tests are named.
