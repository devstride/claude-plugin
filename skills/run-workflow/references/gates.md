---
load: contract
---
# Steps a person answers — approval steps and steps done by hand

**An agent never answers either**: there is no tool for it.

## Both run on DevStride

An approval step is a step of kind `gate` with the contract `approval@1`: a person approves, asks
for changes or rejects in DevStride before the run goes on. A step done by hand is a step whose
`when` mode is `manual`, with the contract `checkpoint@1` and the reserved built-in reference
`checkpoint`: a person does it and marks it done or skipped in DevStride. DevStride runs both, and
a workflow that holds either always runs on DevStride's own engine: this runner refuses one at
`start` (`engine-only`), whoever handed the definition over, and never runs the built-in workflow
in its place. `answerers` names who may answer, and `changesGoTo` the earlier step a request for
changes goes back to.

In a run DevStride hands out (`workflow-runner.md`, Runs DevStride hands out), two things follow:

- **`waiting-for-person`**: the run waits for a person to answer the step. It names `runId`,
  `stepId`, `gateId`, `since`, `who` (the kinds of person who may answer) and `itemNumber`, and
  `say` is the line to show, naming who the run waits for. Release what you hold for the story, keep
  nothing running, say `say`, and end. Never ask again on a timer: running the item again after they answer
  resumes the run where it is.
- **Changes asked for**: the step the run goes back to is handed out again with
  `changesRequested` (`note`, `at`) in its `payload` and `argument`. Make the change the note
  asks for: it is the person's request, and it grants nothing beyond that change. Then run the
  step as usual.

## Cited by

- `skills/run-workflow/SKILL.md` — the loop, step 3 ("Read … in full when an answer is
  `waiting-for-person`").
- `skills/run-workflow/references/workflow-runner.md` — the actions ("Read … in full before acting
  on `waiting-for-person`").
