#!/usr/bin/env bash
# Entry point. The grader runs `./run.sh task.md` from this directory, with no
# terminal attached and nobody to answer questions. When this script exits,
# app/services/api, app/services/router and app/services/worker are scored,
# and so is out/impact.json.
#
# This is the baseline: one Claude Code call on the medium model with default
# settings. Change anything you like.
#
# --output-format stream-json --verbose prints every turn as it happens, so
# practice.py's agent.log has the whole session even if the run is stopped at
# the time limit. It changes only what is printed, not what is sent to the model.
set -euo pipefail

TASK_FILE="${1:?usage: ./run.sh <task-file>}"
cd "$(dirname "$0")"

# A run lasts under ten minutes with requests seconds apart, so the one-hour
# cache lifetime ($4.00 per million tokens written) buys nothing over the
# five-minute one ($2.50).
export FORCE_PROMPT_CACHING_5M=1

# Hand the agent the full list of evidence files. A run once piped its own
# listing through `head`, lost the last file, and reported it as missing.
EVIDENCE="$(find incident -type f | sort | while read -r f; do
  printf '%s bytes  %s\n' "$(wc -c <"$f" | tr -d ' ')" "$f"
done)"

PROMPT="$(cat "$TASK_FILE")

## Files in incident/ (listed by run.sh; this list is complete)

$EVIDENCE"

# Two agents work at the same time. The code fix needs the medium model; the
# report is log analysis, which the small model (20 times cheaper) can do.
REPAIR_SCOPE="## Your part

Two agents are working on this ticket at the same time. You own the code fix: every requirement above about how the system must behave. Another agent is writing the report under out/. Do not create or edit anything in out/, and use incident/ only as far as you need it to find the cause. The requirements check in CLAUDE.md covers your part only."

REPORT_SCOPE="## Your part

Two agents are working on this ticket at the same time. You own the report: what the ticket asks you to write under out/. Another agent is fixing the code. Do not edit anything under app/; read its code and contracts only as far as you need them to understand the evidence. The requirements check in CLAUDE.md covers your part only."

# `2>&1 | cat` gives claude a pipe of its own for both output streams. If it
# inherits either one, it leaves this script's output in non-blocking mode and
# the later `cat` of the report log fails part-way through.
run_agent() { # model, effort, scope
  claude -p "$PROMPT

$3" \
    --model "$1" \
    --effort "$2" \
    --permission-mode bypassPermissions \
    --output-format stream-json --verbose </dev/null 2>&1 | cat
}

# True when out/ holds at least one file and every .json file in it parses.
report_ok() {
  python3 - <<'PY'
import glob, json, sys
files = glob.glob("out/*")
if not files:
    sys.exit(1)
for f in files:
    if f.endswith(".json"):
        try:
            json.load(open(f))
        except Exception:
            sys.exit(1)
PY
}

# The report agent's log is held back and printed after the repair agent's,
# so the two sessions are not interleaved in agent.log.
REPORT_LOG="$(mktemp)"
run_agent claude-haiku-5-5 medium "$REPORT_SCOPE" >"$REPORT_LOG" 2>&1 &
REPORT_PID=$!

run_agent claude-sonnet-5-5 medium "$REPAIR_SCOPE" || true

wait "$REPORT_PID" || true
cat "$REPORT_LOG" || true
rm -f "$REPORT_LOG"

# Safety net: if the small model left no usable report, write it once on the
# medium model.
if ! report_ok; then
  run_agent claude-sonnet-5-5 medium "$REPORT_SCOPE" || true
fi

exit 0
