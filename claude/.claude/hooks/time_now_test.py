"""Test the hook that puts the real clock time in context. © 2026 sics.ai"""

import json
import re
import subprocess
import time
from pathlib import Path

import pytest

HOOK = Path(__file__).with_name('time-now.sh')
STAMP = re.compile(r'Time now: (\d\d:\d\d:\d\d) (\S+) \((\d{4}-\d\d-\d\d)\)')


@pytest.mark.parametrize('event_name', ['PostToolUse', 'UserPromptSubmit'])
def test_reports_the_current_time(event_name: str) -> None:
    result = subprocess.run(
        [str(HOOK)],
        input=json.dumps({'session_id': 's', 'hook_event_name': event_name}),
        capture_output=True,
        text=True,
        timeout=10,
        check=False,
    )
    assert result.returncode == 0
    output = json.loads(result.stdout)
    assert set(output) == {'hookSpecificOutput'}
    assert output['hookSpecificOutput']['hookEventName'] == event_name
    match = STAMP.fullmatch(output['hookSpecificOutput']['additionalContext'])
    assert match is not None
    clock, zone, day = match.groups()
    assert zone == time.strftime('%Z')
    stamped = time.mktime(time.strptime(f'{day} {clock}', '%Y-%m-%d %H:%M:%S'))
    assert abs(stamped - time.time()) <= 2
