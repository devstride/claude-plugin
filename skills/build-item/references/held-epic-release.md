---
load: contract
---
# A held epic release — reviewed while it waits, merged when its holds lift

**A release hold stops only the merge.** At step 8 an epic under a release hold
(`release-holds.md`) is released exactly as an unheld one: refresh, verification, the cut, the one
full review, the pre-ship checks, the ready flip and CI, all while it waits. Nothing reaches the
release target while it is held: the hold is decided again right before the merge, and the
release decides it again over its own delta, as always.

## Held at the merge

Just before `epic-release-steps.md`'s Merge, decide the holds over the unit, its ancestors and
every leaf it carries (each read with `get_item(view: 'full')`, the production branch fetched).
Held, or exit 2:

1. No merge. The pull request stays open and ready, its review proof and CI as they are; the leaves
   stay landed, the unit's status unchanged.
2. Label it `release-held` (`gh label create release-held --description "an epic release waiting on
   a release hold"`, ignoring "already exists"; then `gh pr edit <n> --add-label release-held`).
   Any other failure → say it to a person: the hold stands, but no backstop will resume it.
3. Post `held-epics.py comment` on the pull request (`gh pr comment <n> --body-file -`), with the
   same items, the decision's readings (each hold's `reason`) and `epic`, the unit's number: it
   records the hold lines the backstop re-reads. Skip it when the latest recording already holds the same lines and readings.
   Post the readings on the release-unit item too, once per new reading.
4. Release the `epic-release` claim, outcome `held`, never final, so whichever session resumes it
   can take it.
5. Report "reviewed, held until <readings>" and carry on with the loop, as a dry chain does.

At a dry chain the loop decides a `release-held` unit's holds again from the tracker
(`next-unblocked.md`): still held → reported "reviewed, held until …", never taken to step 8 again;
met (an owner who removed the line included) → step 8, which resumes at its merge. A person resumes
it by naming it (`/devstride:build-item <epic>`), and the backstop does the same once its recorded
holds read met. The release was cut on auto-release or the owner's yes, so its resume needs neither
again: a `release-held` pull request resumes whatever `autoRelease` reads now.

## Resumed by the backstop

The release backstop's check (`${CLAUDE_PLUGIN_ROOT}/skills/release/references/backstop.md`)
lists open pull requests labelled `release-held`, re-decides each one's recorded holds with no
tracker to read, and, when the train has nothing to start and every recorded hold of a ready one
reads met, answers `HOLDS` with `heldEpics`. The session it wakes, for each epic named:

1. Read the epic, its ancestors and every leaf it carries afresh and decide their holds: the
   tracker, not the recording, is the authority (a line the owner removed lifts; one added holds).
   Still held → post a new recording comment if the readings changed, and stop for that epic.
2. Claim it: kind `epic-release`, key the epic, through the configured provider (one winner; the
   backstop's own claim is another key). Lost → another session is releasing it; skip it.
3. Won → `/devstride:build-item <epic>`, which reaches step 8 by its dry chain and resumes the
   release at its merge (below). The label stays until the merge, so a stopped resume is found
   again; the backstop's own claim and its wait between sessions keep it from waking a crowd.

In shadow mode it says which epics it would resume, and claims nothing.

## The resume

The release steps skip what is already done: the pull request exists, ready and reviewed, so there
is no refresh, cut or review unless the merge gate refuses it. The gate's answer then decides, as
for any release that waited: a moved release target it requires is refreshed into the epic branch,
and that new head gets `review`'s follow-up on what changed and its CI again, as does a head
changed any other way. Right before the merge the holds are decided again (held → back to "Held at the
merge"). Merged → `gh pr edit <n> --remove-label release-held`, then close out as usual: the train
landing starts the release by itself where automatic release start is on.

## Cited by

- `skills/build-item/references/release-holds.md` — where a hold is checked.
- `skills/build-item/references/epic-release-steps.md` — the Merge bullet.
- `skills/release/references/backstop.md` — the backstop's `heldEpics` answer.
- `skills/build-item/scripts/held-epics.py` — the recording comment, and which epics may resume.
