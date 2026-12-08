---
load: contract
---
# A long command: run it once, wait on it, leave nothing behind

A check that takes minutes or hours (a test suite, a landing gate that queues behind another
run) is run through one helper, by the step that runs it and by a driver that takes the step
over. It starts the command once, detached, and each call waits a short while and says how it
stands. Write the request as a JSON file outside the checkout (where the run's other request files
go), then run exactly this line, as often as it takes:

```
python3 -B "${CLAUDE_PLUGIN_ROOT}/skills/run-workflow/scripts/long_command.py" run < <file>
```

The request: `command` (the shell line exactly as the repository's config names it), `runId`,
`stepId`, `attempt` (the step's own), `tree` (the commit or tree being checked, so a later change
runs again), and optionally `deadlineSeconds` (the whole run's limit, default three hours),
`fresh: true` (run again a command whose result you already have; safe to leave in the file),
`releaseClass` (`light` or `full`) and `releaseCommit` (a commit id), which the command gets as
`RELEASE_CLASS` and `RELEASE_COMMIT`.

The first line is the verdict:

- `RUNNING …` (exit 3) — **not finished, and not a failure.** Run the same line again. It says how
  long is left and when the log last grew; nothing else needs looking at.
- `EXITED <n>` — the command's own exit status, then the end of its log. Only this is a result.
- `DEADLINE`, `GONE`, `STOPPED` — it ended with no result: a failed check, said as such.
- `ERROR: …` (exit 2) — nothing ran: the request is wrong, or the config does not name the command.

More of the log than the verdict shows (the failing test's name): `… long_command.py log < <file>`
with the same file, `lines` up to 2000; the log's own folder is not one to read directly.

Rules, with no exception:

- **Never write a wait of your own**: no loop, no `sleep`, no search of the process list, no
  `tail -f`. A search by a command's text matches the searcher itself and never ends. (A step
  that retries a check which has ENDED, on an interval it names, such as a deploy check, waits
  between tries as it says, each try with `fresh: true`.)
- **Never start the command any other way**, and never a second time: the same request attaches.
- **Never return while the answer is `RUNNING`.** If the shell tool moves the call to the
  background, its notice comes within two minutes: read that call's answer, and run the line again
  only if it was `RUNNING`. To give up, stop it
  first: `… long_command.py stop < <file>` with the same file. A command nobody has waited on for
  twenty minutes is stopped by itself, so a session that ended leaves nothing running for long.
- A release's class and commit go in the request, as `releaseClass` and `releaseCommit`. Never put
  a variable in front of the line: no allow rule matches past it, so a session nobody watches
  would stop there.
- It runs only a command the config names as a check (`verify.*`, `preShipChecks[].command`) or a
  release deploy check (`release.devDeployVerification`, `release.deployApproval`,
  `release.deployVerification`). A short command, or one the config does not name, runs directly.

## Cited by

- `skills/run-workflow/references/step-agents.md` — a step agent's long command.
- `skills/build-item/references/verification-receipts.md` — the local gate, for `local-checks`.
- `skills/pre-ship/SKILL.md` — each pre-ship check.
