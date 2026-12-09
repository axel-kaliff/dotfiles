#!/usr/bin/env bash
# PreToolUse on Write: refuse a Write over an existing BRIEF_*.md under orch_jobs. A brief is written
# once and amended by message; an orchestrator overwrote 3 briefs on 11-17/18 (O-EVAL PROPOSALS_1118
# P1, card u1962). Edit is not matched. Exit 2 blocks.
file=$(jq -r '.tool_input.file_path // empty')
orch=/space/personal/akaliff/hyperstar-3d-2026-09-29/orch_jobs
if [[ $file == "$orch"/* && ${file##*/} == BRIEF_*.md && -f $file ]]; then
  echo "BLOCKED: $file exists. A brief is written once: send an amendment to the lane by message, and give a new brief a new BRIEF_*.md name." >&2
  exit 2
fi
