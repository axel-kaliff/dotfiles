#!/usr/bin/env python3
"""Reject newly introduced placeholder clock times. © 2026 sics.ai"""

import json
import re
import sys
from collections import Counter
from pathlib import Path

WORKTREE = Path('/space/personal/akaliff/zombiesnack/.claude/worktrees/pr-beta-nll')
RUN_FOLDER = Path('/space/personal/akaliff/hyperstar-3d-2026-09-29')
TOKEN = re.compile(r'(?<![\w:])(?:[01]?\d|2[0-3]):[0-5]x(?![\w])')


def main() -> None:
    event = json.load(sys.stdin)
    cwd = Path(event['cwd']).resolve()
    tool = event['tool_name']
    data = event['tool_input']
    path = (cwd / data['file_path']).resolve() if 'file_path' in data else None
    if not cwd.is_relative_to(WORKTREE) and not (
        path is not None and path.is_relative_to(RUN_FOLDER)
    ):
        return
    introduced: Counter[str] = Counter()
    if tool == 'Write':
        path = (cwd / data['file_path']).resolve()
        old: Counter[str] = Counter()
        if path.exists():
            with path.open(encoding='utf-8', errors='replace') as existing:
                for line in existing:
                    old.update(TOKEN.findall(line))
        introduced = Counter(TOKEN.findall(data['content'])) - old
    elif tool in ('Edit', 'MultiEdit'):
        edits = [data] if tool == 'Edit' else data['edits']
        for edit in edits:
            introduced.update(
                Counter(TOKEN.findall(edit['new_string']))
                - Counter(TOKEN.findall(edit['old_string']))
            )
    elif tool == 'SendMessage':
        introduced.update(TOKEN.findall(data.get('message', '')))
    if introduced:
        tokens = ', '.join(list(introduced)[:3])
        reason = (
            f'Guessed clock time {tokens} — run `date` and write the real HH:MM, '
            'or cite the LOG entry header instead.'
        )
        print(json.dumps({'hookSpecificOutput': {
            'hookEventName': 'PreToolUse',
            'permissionDecision': 'deny',
            'permissionDecisionReason': reason,
        }}))


if __name__ == '__main__':
    main()
