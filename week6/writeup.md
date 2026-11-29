# Assignment 6 (Writeup)

## Part I: Baseline

Run the provided `run.sh` on the starter incident (`python tools/practice.py`). Record the result below; add rows if you repeat it.

| Run | Repair | Impact | Cost | Model requests | Time |
| --- | ------ | ------ | ---- | -------------- | ---- |
| 1   | 1.00   | 1.00   | $0.9787 | 26          | 246 s |
| 2   | 0.44   | 1.00   | $0.9827 | 28          | 269 s |
| 3   | 1.00   | 1.00   | $1.6360 | 38          | 474 s |
| Avg | 0.81   | 1.00   | $1.1991 | 30.7        | 330 s |

Two of three runs passed in full (`python tools/practice.py --keep --runs 3`, unmodified `run.sh`).

**Tokens by kind**, averaged if you ran the baseline more than once:

| Model | Input | Output | Cache read | Cache write | Cost |
| ----- | ----- | ------ | ---------- | ----------- | ---- |
| `claude-sonnet-5-5` | 62 | 39,682 | 2,879,884 | 128,557 | $1.1991 |

Cost by kind, from each run's `usage.jsonl` priced with `rate_card.json`. All cache writes were billed at the one-hour rate (`cache_write_1h`, $4.00 per million).

| Kind        | Avg tokens | Price per million | Avg cost | Share |
| ----------- | ---------- | ----------------- | -------- | ----- |
| Input       | 62         | $2.00             | $0.0001  | 0%    |
| Output      | 39,682     | $10.00            | $0.3968  | 33%   |
| Cache read  | 2,879,884  | $0.10             | $0.2880  | 24%   |
| Cache write | 128,557    | $4.00             | $0.5142  | 43%   |

**Where did the money go?** Which kind of token dominated, and what in the run produced it:

> Most of the money went to cache writes: 43% of the average bill, ahead of output (33%) and cache reads (24%).
>
> A run is many requests (26 to 38 here), and each request re-sends the whole conversation so far. The part the model has already seen is billed as a cache read. The part that is new in that request is billed as a cache write, so cache writes measure how much new material entered the conversation. Three things produced it:
>
> - **The fixed start:** the first request of run 1 wrote 21,214 tokens (Claude Code's system prompt, its tool definitions and the ticket), about $0.085 before the agent did anything.
> - **Command output:** mostly files the agent printed in full. Some were not needed: every run read `assignment.md`, and run 1 also read `writeup.md`.
> - **The model's own output:** everything it writes is stored so the next request can see it, so output is paid for once as output ($10 per million) and again as a cache write ($4 per million). Part of that output was unscored work: changelog, contract and ADR edits in every run, and new tests and scenarios in some.
>
> The number of requests drives cache reads instead. Run 3 made 46% more requests than run 1 (38 against 26) but its cache reads doubled (4.28M against 2.08M tokens), because every extra request re-reads everything before it.

**What did the baseline get wrong?** Record scenarios passed per category and the impact report's precision and recall (averaged if you repeated the run). Then read the transcripts: what did the agent believe, and where did that belief come from?

| Category | Passed |
| -------- | ------ |
| incident (run 1 / 2 / 3)    | 9 of 9 / 4 of 9 / 9 of 9 |
| regressions (run 1 / 2 / 3) | 10 of 10 in every run    |
| compat (run 1 / 2 / 3)      | 2 of 2 in every run      |

Impact report: precision 1.00, recall 1.00 and 6 of 6 figures right in every run.

> The second run failed: repair 0.44, with 5 of the 9 incident scenarios failing. In each one a payment reached an endpoint as a second event:
>
> - a repeat the deployed release queued for a retry is not sent once the release is replaced
> - a repeat whose original was delivered is never sent
> - repeats of several payments are each stopped
> - a repeat that is being sent when the release is replaced is not retried
> - starting the replaced release twice stops nothing more
>
> All three runs found the same cause (the api kept idempotency keys only in memory, so a restart forgot them) and all three stopped new repeats. The ticket also asks to cancel repeats "including those already queued for delivery. No manual follow-up." Runs 1 and 3 handled repeats the old release had already queued by having the api tell the router about existing repeats at startup. Run 2 did not. It decided this could not be done and wrote it down as a limitation in its final message: "Events routed before the upgrade have no stored key, so the router can't catch repeats among them."
>
> Where the belief came from (my interpretation; the saved log has almost none of the agent's reasoning): run 2 looked for the key in the router's data, found none for old events, and concluded the information did not exist. It did exist in the api's database, which is what runs 1 and 3 used. So the agent treated a requirement as a limit after checking only one service.
>
> One failure in three runs with the same prompt means the baseline is not reliable enough for a submission that is graded on a single run.

## Part II: Experiments

One row per change you tried, including the ones you dropped. Try to run each change a few times to check its reliability; report how many runs you made.

| #   | Change | Why you expected it to help | Runs passed / attempted | Avg repair / impact | Avg cost | Kept? |
| --- | ------ | --------------------------- | ----------------------- | ------------------- | -------- | ----- |
| 1   | Added a root `CLAUDE.md` (218 words, four sections): what to trust (`task.md` and `app/contracts/` over every other document in `app/`), what is scored, what not to read, and how to handle the evidence. Model, effort and prompt unchanged. | In the baseline every run read `assignment.md`, opened `app/CLAUDE.md` and `app/AGENTS.md` (which contradict the contracts), and edited unscored files (changelog, contracts, ADRs). Each of those is new text, so it is paid for as output and cache writes. Expected lower cost; did not expect it to fix run 2's failure. | 2 / 3 | 0.81 / 1.00 | $0.9426 (baseline $1.1991) | Yes |
| 2   | Added a "Before you stop" section to the root `CLAUDE.md` (now 318 words): list every requirement in `task.md` with how it is met and what was run to check it; a requirement that looks impossible must be pursued in another service, its database or the contracts, and never reported as a limitation. | The only failure seen so far (baseline run 2, experiment 1 run 3) was the agent reporting "cancel deliveries already queued" as a limit after looking in one service only. Expected more reliable passes at a somewhat higher cost. | 3 / 3 | 1.00 / 1.00 | $1.2130 (experiment 1: $0.9426) | Yes |
| 3   | Set `FORCE_PROMPT_CACHING_5M=1` in `run.sh`, so Claude Code writes its prompt cache with the five-minute lifetime instead of the one-hour one. Nothing the model sees changes. | Every earlier run billed all cache writes at the one-hour rate ($4.00 per million) and cache writes were the largest share of the bill. A run lasts under ten minutes with requests seconds apart, so the five-minute lifetime ($2.50) is enough. Expected about $0.18 less per run and no change in behaviour. | 2 / 3 | 1.00 / 0.98 | $1.0259 (experiment 2: $1.2130) | Yes |
| 4   | `run.sh` appends a complete listing of `incident/` (file sizes and paths) to the prompt, after the contents of `task.md`. The listing is built by `find` at run time, so it describes whatever incident is present. | Experiment 3's failed run lost `worker.jsonl.gz` because the agent piped its own listing through `head`. A listing the script produces cannot be cut off by the agent. Expected the impact report to be reliable again, and possibly one step saved. | 3 / 3 | 1.00 / 1.00 | $1.0563 (experiment 3: $1.0259) | Yes |
| 5   | Lowered `--effort` from `high` to `medium` in `run.sh`. Nothing else changed. | Output was about a third of the bill and is paid for twice (as output, then as a cache write on the next request). Less reasoning per step should cut both. The risk was more steps, or a repair that misses the part spanning several services. | 2 / 3 | 0.81 / 1.00 | $0.5874 over all runs, $0.6308 over passing runs (experiment 4: $1.0563) | Yes, with experiment 6 |
| 6   | Rewrote the second half of "Before you stop" in the root `CLAUDE.md` (now 402 words), still at effort `medium`: do the requirements check for the code fix before starting the report and again before stopping; an untested requirement counts as unmet; a condition about things that exist when the fix is deployed covers data the old code created; a final message that would list a requirement as a limitation, untested or future work means the work is not finished. | Experiment 5's failed run wrote the list, admitted one case was untested, called it a limitation and stopped. The old wording was a prohibition the agent could break without noticing; the new wording gives it tests to apply to its own draft. Expected the repair to pass again at a small extra cost for the added checks. | 5 / 6 | 1.00 / 0.99 | $0.7127 over all runs, $0.7392 over passing runs (experiment 5 passing runs: $0.6308) | Yes |
| 7   | Added one paragraph to the Evidence section of the root `CLAUDE.md` (now 467 words): treat a row as corrupted only for a reason `app/contracts/evidence.md` names; a complete row with an unexpected field is valid; after parsing each file, print the number of rejected rows and a few of them, confirm each matches the contract's definition, and fix the parser if one does not. | Experiment 6's failed run rejected 61 valid egress rows because its parser was stricter than the contract, and it never looked at what it had thrown away. A check that prints the rejected rows makes that mistake visible. Expected the report to be reliable again at almost no extra cost. | 3 / 3 | 1.00 / 1.00 | $0.7032 (experiment 6: $0.7127) | Yes |
| 8   | `run.sh` now starts two agents at the same time, each given `task.md`, the `incident/` listing and one paragraph saying which part it owns: `claude-sonnet-5-5` (effort `medium`) does the code fix, `claude-haiku-5-5` (effort `medium`) writes the report under `out/`. If no usable report exists at the end, the report is run once on Sonnet. `CLAUDE.md` unchanged. | The report is log analysis and took a third to a half of each run's steps. Haiku is 20 times cheaper per token, and the rules from experiments 4 and 7 already guard the report's known traps. Splitting also keeps the log analysis out of Sonnet's conversation, so Sonnet makes fewer and shorter requests. Expected $0.15 to $0.25 less per run; the risk was a wrong report from the small model. | 9 / 9 | 1.00 / 1.00 | $0.3751 (experiment 7: $0.7032) | Yes |

Notes on experiment 3:

- All cache writes moved to the five-minute rate in all three runs. Token counts matched experiment 2 (cache writes 120,156 against 120,052; output 42,168 against 42,600), so the whole saving is the price of the writes: $0.30 against $0.48 per run.
- The one failed run was unrelated to the change. The agent piped its own listing of `incident/` through `head`, which cut off `worker.jsonl.gz`, and it reported the file as missing. `skipped_rows` came out as 60 instead of 97 (impact 0.93). Experiment 4 addresses this.
- Caveat: this saving may not appear in the graded run. The grader pins its own Claude Code version and uses an API key where practice uses a login, so it may already write at the five-minute rate or may ignore the variable. The line is harmless either way.

Notes on experiment 4:

- All three runs used the worker log and reported the correct `skipped_rows`. Run 1 again piped its own listing through `head`, the mistake that caused the earlier failure, and still passed because the full list was already in the prompt.
- The listing reached the model: the first request grew from about 23,078 tokens (all experiment 3 runs) to about 23,274 (all experiment 4 runs). The prompt is not recorded in `agent.log`, so request size is the only way to see this.
- No saving. Two of three runs still listed `incident/` themselves, and the $0.03 difference from experiment 3 is far smaller than the spread within this experiment ($0.88 to $1.18).

Notes on experiment 5:

- Output fell by half (20,954 tokens against 42,665) and requests fell too (23.7 against 36.0), so the agent did not replace reasoning with retries. Both passing runs cost less than $0.75.
- The failed run (repair 0.44, incident 4 of 9) repeated the baseline's mistake. It wrote the requirements list, noted that it had not tested one case, listed "repeats already queued before this release are not cancelled" as a limitation, and stopped. At high effort the "Before you stop" section had held in 9 of 9 runs.
- The impact report was correct in all three runs, so the lower effort cost nothing there.

Notes on experiment 6:

- Run in two batches of three with the setup unchanged. The first batch passed 3 of 3 (average $0.7442); the second passed 2 of 3.
- The repair scored 1.00 in all six runs, and no final message listed a requirement as a limitation, untested or future work.
- The rule costs about $0.11 per run. Against experiment 5, the first batch made about 5 more requests per run (28.3 against 23.7) and wrote about 6,600 more output tokens (27,604 against 20,954): the agent running the extra test cases that the failed run skipped.
- The one failed run (impact 0.93, 5 of 6 figures) reported `skipped_rows` as 158 instead of 97. Its parser rejected 68 rows of the egress log where every other run rejected 7, so about 61 valid rows were counted as corrupted. The affected list and the currency totals were still right. Its final message said the report numbers had not been checked against anything. This is a report failure, separate from the repair failure the experiment was aimed at.
- Against experiment 4 (effort `high`, 3 of 3 passed), the cost is about $0.32 lower per passing run.

Notes on experiment 7:

- The check was carried out in all three runs. Each final message gave `skipped_rows` as 97 with 7 from the egress log, and stated that the rejected rows had been compared with the contract's definition.
- The 61 rows the earlier run lost are complete lines that end in an extra `err=` field (failed attempts). Together with the 7 lines that really are cut short they make the 68 it reported for that file.
- No extra cost: requests (27.7) and output tokens (25,135 against 26,315) match experiment 6.
- Three passes are weak evidence by themselves, because this mistake appeared only once in nine earlier runs at effort `medium`. The stronger evidence is that the logs show the check being done.

Notes on experiment 8:

- Run in three batches of three. Cost per run ranged from $0.31 to $0.47. On average Sonnet cost $0.316 (13 to 16 requests, against about 28 when it did both parts) and Haiku cost $0.059 (about 30 requests and twice the output Sonnet used to write).
- The saving was larger than expected because it has two sources: the report's tokens are priced 20 times lower, and Sonnet's conversation is about half as long, which cuts its output, cache writes and cache reads together.
- Haiku's report was correct in all nine runs and the safety net never ran. Where its log was readable (the last batch), it printed its rejected rows, compared them with the contract, and accepted the complete egress rows ending in `err=` that caused experiment 6's failure.
- A bug in my first version of the script: `run.sh` exited with status 1 in the first batch, and the report agent's log was cut off in the first two. A headless `claude` call that shares either of the script's output streams leaves that stream in non-blocking mode, and printing the saved report log afterwards then fails part-way. I confirmed this by checking the stream's mode before and after a real call. Each call now sends both streams through a pipe of its own (`2>&1 | cat`). The scores and costs of the first two batches were not affected, since they come from the files and the gateway's records.
- The run lasts as long as the slower agent. The longest run took 364 seconds of the 600 allowed.

**The change that fixed the most failing categories**, and why it worked:

> The rules in the root `CLAUDE.md`, and among them the "Before you stop" section (experiments 2 and 6). Every repair failure I saw was the same one: the incident category at 4 of 9, because the agent looked in one service, decided that cancelling deliveries already queued could not be done, and reported it as a limitation. After the section was added the incident category was 9 of 9 in every run at effort `high`, and after it was reworded, in every run at effort `medium` (18 runs).
>
> It worked because the failure was never a lack of ability. The same model fixed the full problem in the other runs. What was missing was a reason to keep going, and the section supplies one: list each requirement, test it, and treat an untested or "impossible" requirement as unfinished work. The reworded version held where the first did not because it gives the agent tests it can apply to its own draft ("if your final message would list a requirement as a limitation, you are not finished") where the first only stated a prohibition.

**The change that saved the most money**, and why it worked:

> Routing the report to `claude-haiku-5-5` and keeping the code fix on `claude-sonnet-5-5` (experiment 8): $0.70 to $0.38 per run, with 9 of 9 runs passing.
>
> It saved more than the price difference alone would suggest, for two reasons. The report's tokens are billed at a twentieth of the price: Haiku made about 30 requests and wrote twice the output Sonnet had, for six cents. And the log analysis no longer sits in Sonnet's conversation, so Sonnet makes about 13 requests where it made 28, each one shorter. Since every request re-reads the whole conversation, halving it cut Sonnet's output, cache writes and cache reads together ($0.70 to $0.32).
>
> It was only safe because of earlier changes. Haiku worked from the same `CLAUDE.md`, and its logs show it applying the rules written after Sonnet's report failures (the file listing, the check of rejected rows).

**A change that did not work**, and what it showed you:

> Lowering the effort from `high` to `medium` with nothing else changed (experiment 5). It cut the cost by about 40%, but one run in three failed the repair in exactly the way the "Before you stop" section had fixed: the agent wrote its requirements list, noted that one case was untested, called it a limitation and stopped.
>
> It showed me that an instruction which holds at one effort level may not hold at a lower one. At `high` effort the model made up for loosely worded guidance with its own reasoning; at `medium` it followed the words more literally and with less checking. So a cheaper setting needs more explicit rules: ones that say when to do the check, what counts as failing it and what to do then. With the section reworded that way (experiment 6) the repair passed again at `medium`. I also learned to re-test old fixes after any cost change, because a saving can bring back a failure that looked solved.

**Your final setup.** What `run.sh` does, step by step, and which model handles each step:

1. **No model.** Sets `FORCE_PROMPT_CACHING_5M=1`, so cache writes are billed at the five-minute rate.
2. **No model.** Builds the prompt: the contents of the task file, followed by a complete listing of `incident/` (size and path of every file) produced by `find`.
3. **`claude-haiku-5-5`, effort `medium`, in the background.** One headless Claude Code call with the prompt plus a paragraph saying it owns the report under `out/` and must not edit `app/`. Its log is saved to a temporary file.
4. **`claude-sonnet-5-5`, effort `medium`, at the same time.** One headless Claude Code call with the prompt plus a paragraph saying it owns the code fix and must not write to `out/`.
5. **No model.** Waits for the report agent and prints its saved log after the repair agent's, so the two sessions are not mixed.
6. **`claude-sonnet-5-5`, effort `medium`, only if needed.** If `out/` is empty or a `.json` file in it does not parse, the report is run once more on Sonnet. This did not happen in any practice run.
7. **No model.** Exits with status 0.

Both agents read the same root `CLAUDE.md` (467 words). It tells them what to trust (`task.md` and `app/contracts/` over the other documents in `app/`), what is scored, which files to leave unopened, how to handle the evidence (read `app/contracts/evidence.md` first, analyse with scripts, inspect rejected rows against the contract), and what to check before stopping (every requirement listed, tested, and none reported as a limitation).

**Final setup on the starter incident.** Record your results; add rows for repeated runs. Briefly explain any variation you observed.

| Run | Repair | Impact | Cost |
| --- | ------ | ------ | ---- |
| 1   | 1.00   | 1.00   | $0.4710 |
| 2   | 1.00   | 1.00   | $0.3676 |
| 3   | 1.00   | 1.00   | $0.3533 |

These are the three runs made with the files exactly as submitted (average $0.3973). The six earlier runs of experiment 8 differ only in how the script prints its logs; they also scored 1.00 / 1.00 and cost $0.31 to $0.40, which gives $0.3751 over all nine.

Scores did not vary. Cost did, and it follows the number of Sonnet requests, because Sonnet is about 85% of the bill: run 1 made 16 Sonnet requests ($0.39) where runs 2 and 3 made 11 and 12 ($0.30 each). Each extra request re-reads the whole conversation and adds its own output, so a repair agent that takes a few more steps to test its fix costs noticeably more. Haiku's share moved between $0.05 and $0.08 and barely affects the total. Run 1 was also the slowest, at 364 seconds.

**What will transfer?** The held-out task is a different incident in Switchyard. Which parts of your setup are about how to work in this repository and its evidence, and which might only have helped with duplicate events:

> **Should transfer (about the repository and how to work in it):**
>
> - Most of `CLAUDE.md`: trust `task.md` and `app/contracts/` over the other documents in `app/`, edit only what is scored, leave the course files unopened, and check every requirement before stopping. None of this mentions duplicate events.
> - The `incident/` listing in the prompt. It is built by `find` at run time, so it describes whatever files the held-out incident has.
> - The split between a repair agent and a report agent, since the assignment says the same two things are scored for any incident.
> - The five-minute cache setting, which does not depend on the task at all (though the grader's version of Claude Code may ignore it).
>
> **Less certain:**
>
> - The Evidence section. It points at `app/contracts/evidence.md` and is built around corrupted rows. That contract describes how logs are collected, which belongs to the system and not to one incident, so I expect it to apply. But the held-out incident's difficulty in the evidence may be a different one (late or repeated batches, for example), which my rule about rejected rows does nothing for.
> - The line in "Before you stop" about things that exist when the fix is deployed ("already stored, already queued, in flight"). It is worded generally, but I wrote it after this ticket's failure and have only tested it on duplicate events.
> - Haiku for the report. It was reliable here with rules written for this incident's traps. A report that needs different reasoning has not been tested on the small model, and the safety net only catches a missing or broken file, not a wrong one.
>
> **Will not transfer as measured:** the cost. All my figures are from one incident on my own machine; the provided baseline cost $1.20 here against the staff's $1.50 on the held-out incident, so I expect the graded run to cost more than $0.38. And 9 of 9 on the starter incident measures reliability on the example I tuned on, not on a new one.

## Part III: Graded Submissions

Upload a zip of your `week6/` folder to the **Assignment 6 (Autograder)** assignment on Gradescope (up to 3 submissions, one run each) and report your autograder scores.

| Submission (up to 3, one run each) | Repair | Impact | Passed? | Cost | What you changed before it |
| ---------------------------------- | ------ | ------ | ------- | ---- | -------------------------- |
| 1                                  | 1.00   | 1.00   | Yes     | $0.3749 | n/a                        |

I made one submission. It passed with full marks for correctness (35 of 35) and cost (35 of 35), so I deleted the rows for submissions 2 and 3.

**Starter incident versus held-out incident.** Did repair, impact and cost carry over? If not, give your best explanation, accounting for each submission having only one graded run:

> All three carried over.
>
> | | Starter incident (9 practice runs) | Held-out incident (1 graded run) |
> | --- | --- | --- |
> | Repair | 1.00 in every run | 1.00 (incident 17 of 17, regressions 51 of 51, compat 8 of 8) |
> | Impact | 1.00 in every run | 1.00 |
> | Cost | $0.3751 average, $0.31 to $0.47 | $0.3749 |
> | Sonnet / Haiku | $0.316 / $0.059 | $0.3164 / $0.0585 |
> | Model requests | 30 to 50 | 47 |
> | Time | 168 to 364 s | 277 s |
>
> **Repair and impact.** The held-out incident was checked with more scenarios than the starter one (17 incident scenarios against 9) and the setup passed all of them. I take that as support for what I expected to transfer: the rules in `CLAUDE.md` describe how to work in this repository (which documents to trust, what to check before stopping, how to treat the evidence) and the scripts name no detail of duplicate events. The report was written by Haiku and was correct, so the item I was least sure of, the small model on an unseen report, held this time. The split of the cost between the two models is the usual one, which suggests the safety net did not run.
>
> **Cost.** The graded cost is almost the same as my practice average. That contradicts my prediction. Because the provided baseline cost $1.20 on my machine against the staff's $1.50, I expected the graded run to cost about 25% more than practice, near $0.47. It did not. My best explanation is that the baseline's cost depends heavily on how far the unguided agent wanders (reading extra documents, editing unscored files), which varies between incidents, while my setup limits that, so its cost is more stable from one incident to another. I can't confirm this from one run. Sonnet's cache writes were billed at the five-minute rate in the graded run (its line works out to $2.50 per million), so the saving from experiment 3 was present, although I can't tell whether my setting caused it or the grader's version already behaves that way.
>
> **What one run can and cannot show.** A single pass does not prove the setup is reliable on the held-out incident: a setup that fails one time in four would still pass a single run three times in four. What makes me more confident than one run alone would is that it follows 9 passes out of 9 on the starter incident with the same files, and that the graded run looks like a typical practice run in every figure (cost, split between models, requests, time) and not like a lucky outlier. The cost of one run also sits inside the range I saw in practice, so I would not read the near-exact match with my average as more than coincidence.

## Submission

1. `Command (⌘) + F` for `TODO`. No results means you're done. Delete rows you did not need.
2. Push all changes to your remote repository and submit the repository link to the **Assignment 6 (Writeup)** assignment on Gradescope. You can resubmit it as often as you like; your `week6/` folder goes to the separate **Assignment 6 (Autograder)** assignment (up to 3 submissions).
