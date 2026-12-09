#!/usr/bin/env bash
# PostToolUse / UserPromptSubmit hook: put the real clock time beside every tool result and prompt,
# so no session types HH:MM from memory. Always exits 0.
event=$(jq -r '.hook_event_name')
jq -cn --arg event "$event" --arg now "Time now: $(date '+%H:%M:%S %Z (%Y-%m-%d)')" \
    '{hookSpecificOutput: {hookEventName: $event, additionalContext: $now}}'
exit 0
