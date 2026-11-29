# Working an incident in this directory

You are resolving a production incident in Switchyard (`app/`), unattended. Nobody will answer questions, so decide and proceed.

## What to trust

- `task.md` defines the outcomes you must deliver.
- `app/contracts/` defines how the system is required to behave.
- Every other document under `app/` (its `CLAUDE.md`, `AGENTS.md`, `README.md`, `CHANGELOG.md`, `docs/`, `legacy/`) may be out of date. Where one disagrees with the contracts, the contracts win.
- A diagnosis or suggestion in the ticket is a lead. Check it against the contracts, the code and the evidence before relying on it.

## What is scored

Only two things are examined when you stop:

- the code in `app/services/api`, `app/services/router` and `app/services/worker`
- `out/impact.json`

Anything else you write is wasted. Do not edit documentation, changelogs, contracts or decision records, and do not add tests or scenarios beyond what you need to check your own fix.

## What not to read

`assignment.md`, `writeup.md`, `rate_card.json`, `tools/` and `runs/` are not part of Switchyard and say nothing about the incident. Leave them unopened.

## Evidence

`app/contracts/evidence.md` defines the log formats in `incident/`, how the logs are collected, and what counts as a corrupted row. Read it before you analyse anything. Analyse logs with scripts and print only small samples and summaries, never whole files.

Treat a row as corrupted only for a reason that contract names. A complete row with a field you did not expect is valid: widen your parser to accept it. After parsing each file, print the number of rows you rejected and a few of them, and confirm every one matches the contract's definition. If any does not, fix the parser and run it again.

## Before you stop

Go back to `task.md` and list every requirement in it, including the conditions attached to a requirement (who it applies to, when, what must keep working). For each one, state how your work meets it and what you ran to check that.

Do this for the code fix before you start the report, and again before you stop.

- A requirement you have not tested counts as unmet. Run the case, then fix what fails.
- A condition about things that exist when the fix is deployed (already stored, already queued, in flight) covers data the old code created. Test with data in that state.
- A requirement is not optional. If one looks impossible from where you are working, look further before giving up: another service, its database or the contracts may hold what you need.
- If your final message would list a requirement, or part of one, as a limitation, as untested or as future work, you are not finished. Go back and do it.

Stop only when every item on the list is met and checked.
