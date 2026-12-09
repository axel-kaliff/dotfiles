#!/usr/bin/env python3
"""Inject open hq alerts into the marked orchestrator's context.

© 2026 sics.ai
"""

import json
import os
import subprocess
import sys
import time
from contextlib import suppress
from pathlib import Path
from tempfile import NamedTemporaryFile

HQ = '/home/akaliff/.local/bin/hq'


def alert_context(session_id: str, group: str | None) -> str:
    try:
        result = subprocess.run(
            [HQ, 'alert', 'list', '--for', session_id], capture_output=True, text=True, timeout=5, check=False,
        )
    except subprocess.TimeoutExpired:
        return 'hq alert list failed: timed out after 5 s'
    except OSError as error:
        return f'hq alert list failed: {str(error).splitlines()[0]}'
    if result.returncode:
        detail = next((line.strip() for line in (result.stdout + '\n' + result.stderr).splitlines()
                       if line.strip()), 'no output')
        return f'hq alert list failed (exit {result.returncode}): {detail}'

    now = time.time()
    state_path = Path.home() / '.local/state/hq' / f'orchestrator-alerts-{session_id}.json'
    shown: list[str] = []
    reminded_at = now
    if state_path.exists():
        state = json.loads(state_path.read_text())
        shown = state['shown']
        reminded_at = state['reminded_at']
    lines = [line for line in result.stdout.splitlines() if line.strip()]
    new_lines = [line for line in lines if line.split()[0] not in shown]
    if lines and now - reminded_at >= 1800:
        new_lines = lines
        reminded_at = now
    state = {'shown': [line.split()[0] for line in lines], 'reminded_at': reminded_at}
    state_path.parent.mkdir(parents=True, exist_ok=True)
    with NamedTemporaryFile(mode='w', dir=state_path.parent, delete=False) as temporary:
        try:
            json.dump(state, temporary)
            temporary.close()
            os.replace(temporary.name, state_path)
        finally:
            Path(temporary.name).unlink(missing_ok=True)
    if not new_lines:
        return ''
    if group:
        return (
            f'hq alerts open: {"; ".join(reversed(new_lines))}. Resolve each '
            '(answer, stop or send a QUESTION to the super-O) or put it in DIGEST.md.'
        )
    return (
        f'hq alerts open: {"; ".join(reversed(new_lines))}. Resolve each (answer, stop or relay to the user) '
        'or put it in MORNING_BRIEF\'s YOUR QUEUE.'
    )


def main() -> None:
    with suppress(BaseException):
        event = json.load(sys.stdin)
        if 'agent_id' in event:
            return
        session_id = event['session_id']
        role_path = Path.home() / '.local/state/hq/roles' / f'{session_id}.json'
        if not role_path.exists():
            return
        event_name = event['hook_event_name']
        if event_name not in ('PostToolUse', 'UserPromptSubmit'):
            return
        group = json.loads(role_path.read_text()).get('group')
        text = alert_context(session_id, group)
        if text:
            print(json.dumps({'hookSpecificOutput': {
                'hookEventName': event_name,
                'additionalContext': text,
            }}))


if __name__ == '__main__':
    main()
