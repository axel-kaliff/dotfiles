"""Test the session-specific scheduled check question gate. © 2026 sics.ai"""

import json
import os
import subprocess
import sys
import time
from pathlib import Path

import pytest

HOOK = Path(__file__).with_name('check-due-gate.py')
WRITER = Path(__file__).with_name('set-check-due.sh')
FROZEN_CLOCK = "import runpy, sys, time; time.time = lambda: float(sys.argv[1]); runpy.run_path(sys.argv[2], run_name='__main__')"


def run_hook(
    home: Path, session_id: str, *, now: int | None = None,
) -> subprocess.CompletedProcess[str]:
    event = {
        'session_id': session_id,
        'transcript_path': str(home / 'transcript.jsonl'),
        'cwd': str(home),
        'permission_mode': 'default',
        'hook_event_name': 'PreToolUse',
        'tool_name': 'AskUserQuestion',
        'tool_input': {'questions': [{
            'question': 'Which next slot?',
            'header': 'Next slot',
            'options': [
                {'label': 'Later today', 'description': 'Check again today.'},
                {'label': 'Tomorrow', 'description': 'Check again tomorrow.'},
            ],
            'multiSelect': False,
        }]},
        'tool_use_id': 'toolu_check_due',
    }
    command = [str(HOOK)] if now is None else [
        sys.executable, '-c', FROZEN_CLOCK, str(now), str(HOOK),
    ]
    return subprocess.run(
        command, input=json.dumps(event),
        env={**os.environ, 'HOME': str(home)},
        capture_output=True, text=True, timeout=10, check=False,
    )


def assert_deny(
    result: subprocess.CompletedProcess[str], due_epoch: int, wording: str,
) -> None:
    assert result.returncode == 0
    output = json.loads(result.stdout)
    assert set(output) == {'hookSpecificOutput'}
    decision = output['hookSpecificOutput']
    assert decision['hookEventName'] == 'PreToolUse'
    assert decision['permissionDecision'] == 'deny'
    reason = decision['permissionDecisionReason']
    assert time.strftime('%H:%M', time.localtime(due_epoch)) in reason
    assert wording in reason
    assert 'set-check-due.sh' in reason


def test_no_due_file(tmp_path: Path) -> None:
    result = run_hook(tmp_path, 'sess-1')
    assert result.returncode == 0
    assert result.stdout == ''


@pytest.mark.parametrize(('session_id', 'offset', 'wording'), [
    ('another-session', 1200, ''),
    ('sess-1', 2700, ''),
    ('sess-1', 1800, 'in 30 min'),
    ('sess-1', 1801, ''),
    ('sess-1', 1200, 'in 20 min'),
    ('sess-1', -600, 'overdue by 10 min'),
])
def test_due_file(tmp_path: Path, session_id: str, offset: int, wording: str) -> None:
    now = 1_800_000_000
    due_epoch = now + offset
    due_file = tmp_path / '.claude/orchestra/check_due.json'
    due_file.parent.mkdir(parents=True)
    due_file.write_text(
        json.dumps({'session_id': 'sess-1', 'due_epoch': due_epoch}),
        encoding='utf-8',
    )
    result = run_hook(tmp_path, session_id, now=now)
    if wording:
        assert_deny(result, due_epoch, wording)
    else:
        assert result.returncode == 0
        assert result.stdout == ''


def test_writer_round_trip(tmp_path: Path) -> None:
    env = {**os.environ, 'HOME': str(tmp_path)}
    now = time.time()
    result = subprocess.run(
        [str(WRITER), 'sess-1', 'now + 20 minutes'], env=env,
        capture_output=True, text=True, timeout=10, check=False,
    )
    assert result.returncode == 0
    due_file = tmp_path / '.claude/orchestra/check_due.json'
    with due_file.open(encoding='utf-8') as stream:
        due = json.load(stream)
    assert due['session_id'] == 'sess-1'
    assert type(due['due_epoch']) is int
    assert abs(due['due_epoch'] - (now + 1200)) < 5
    expected = subprocess.run(
        ['date', '-d', f'@{due["due_epoch"]}'], env=env,
        capture_output=True, text=True, timeout=10, check=False,
    )
    assert expected.returncode == 0
    assert result.stdout == expected.stdout
    assert_deny(run_hook(tmp_path, 'sess-1'), due['due_epoch'], 'in 20 min')
    other = run_hook(tmp_path, 'another-session')
    assert other.returncode == 0
    assert other.stdout == ''


def test_malformed_due_file(tmp_path: Path) -> None:
    due_file = tmp_path / '.claude/orchestra/check_due.json'
    due_file.parent.mkdir(parents=True)
    due_file.write_text('{not json', encoding='utf-8')
    result = run_hook(tmp_path, 'sess-1')
    assert result.returncode != 0
    assert result.stdout == ''
