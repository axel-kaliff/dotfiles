#!/usr/bin/env python3
"""Block questions when this session's scheduled check is due. © 2026 sics.ai"""

import json
import sys
import time
from pathlib import Path

DUE_FILE = Path.home() / '.claude/orchestra/check_due.json'
WINDOW_SECONDS = 1800


def main() -> None:
    event = json.load(sys.stdin)
    if not DUE_FILE.exists():
        return
    with DUE_FILE.open(encoding='utf-8') as stream:
        due = json.load(stream)
    if due['session_id'] != event['session_id']:
        return
    due_epoch = due['due_epoch']
    now = time.time()
    if now < due_epoch - WINDOW_SECONDS:
        return
    due_time = time.strftime('%H:%M', time.localtime(due_epoch))
    minutes = round(abs(due_epoch - now) / 60)
    status = f'in {minutes} min' if now < due_epoch else f'overdue by {minutes} min'
    reason = (
        f'Scheduled check due at {due_time} ({status}): launch the check, then run '
        '/home/akaliff/dotfiles/claude/.claude/hooks/set-check-due.sh '
        f'{event["session_id"]} <next slot>, then ask.'
    )
    print(json.dumps({'hookSpecificOutput': {
        'hookEventName': 'PreToolUse',
        'permissionDecision': 'deny',
        'permissionDecisionReason': reason,
    }}))


if __name__ == '__main__':
    main()
