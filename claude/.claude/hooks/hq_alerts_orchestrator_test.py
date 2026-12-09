"""Test orchestrator hq alert delivery and reminders. © 2026 sics.ai"""

import json
import os
import subprocess
import sys
from pathlib import Path

import pytest

HOOK = Path(__file__).with_name('hq-alerts-orchestrator.py')
SESSION = '0b0b0b0b-1103-4000-8000-0000000000a1'
NOW = 1_800_000_000
EVENT = {'session_id': SESSION, 'hook_event_name': 'PostToolUse'}
FIRST = 'a40 door down since 11:44 [opened, false=False]'
SECOND = 'a450 status stale: working but transcript idle | hq harness steward (408dc29a) since 17:13 [opened, false=False]'
RUN_HOOK = '''
import importlib.util, sys, time
from pathlib import Path
spec = importlib.util.spec_from_file_location('hq_alerts_orchestrator', sys.argv[1])
hook = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hook)
hook.HQ = str(Path(sys.argv[2]) / 'hq')
time.time = lambda: float(sys.argv[3])
hook.main()
'''


def run_hook(home: Path, payload: str = json.dumps(EVENT), now: float = NOW) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, '-c', RUN_HOOK, str(HOOK), str(home), str(now)],
        input=payload, env={**os.environ, 'HOME': str(home), 'PATH': f'{home}:{os.environ["PATH"]}'},
        capture_output=True, text=True, timeout=10, check=False,
    )


@pytest.fixture
def home(tmp_path: Path) -> Path:
    roles = tmp_path / '.local/state/hq/roles'
    roles.mkdir(parents=True)
    (roles / f'{SESSION}.json').write_text('{}')
    (tmp_path / 'alerts').write_text(FIRST + '\n')
    (tmp_path / 'hq').write_text(
        f'#!/bin/sh\n[ "$#" = 4 ] && [ "$*" = "alert list --for {SESSION}" ] || exit 9\n'
        'cat "$(dirname "$0")/alerts"\n'
    )
    (tmp_path / 'hq').chmod(0o755)
    return tmp_path


def expect(result: subprocess.CompletedProcess[str], text: str, event: str = 'PostToolUse') -> None:
    assert result.returncode == 0 and result.stderr == ''
    if not text:
        assert result.stdout == ''
        return
    assert len(result.stdout.splitlines()) == 1
    assert json.loads(result.stdout) == {'hookSpecificOutput': {
        'hookEventName': event, 'additionalContext': text,
    }}


def alert_text(lines: str) -> str:
    return f'hq alerts open: {lines}. Resolve each (answer, stop or relay to the user) or put it in MORNING_BRIEF\'s YOUR QUEUE.'


def test_new_alerts_and_reminder(home: Path) -> None:
    expect(run_hook(home), alert_text(FIRST))
    expect(run_hook(home, now=NOW + 60), '')
    (home / 'alerts').write_text(FIRST + '\n' + SECOND + '\n')
    expect(run_hook(home, now=NOW + 120), alert_text(SECOND))
    expect(run_hook(home, now=NOW + 1799), '')
    expect(run_hook(home, now=NOW + 1800), alert_text(SECOND + '; ' + FIRST))
    expect(run_hook(home, now=NOW + 1801), '')
    state = home / '.local/state/hq' / f'orchestrator-alerts-{SESSION}.json'
    assert json.loads(state.read_text()) == {'shown': ['a40', 'a450'], 'reminded_at': NOW + 1800}
    (home / 'alerts').write_text('')
    expect(run_hook(home, now=NOW + 3600), '')
    assert json.loads(state.read_text()) == {'shown': [], 'reminded_at': NOW + 1800}
    (home / 'alerts').write_text(FIRST + '\n')
    expect(run_hook(home, now=NOW + 3601), alert_text(FIRST))


def test_sub_orchestrator_text(home: Path) -> None:
    (home / '.local/state/hq/roles' / f'{SESSION}.json').write_text('{"group": "O-G"}')
    expect(run_hook(home),
           f'hq alerts open: {FIRST}. Resolve each (answer, stop or send a QUESTION to the super-O) or put it in DIGEST.md.')


@pytest.mark.parametrize('payload', [
    json.dumps({**EVENT, 'session_id': 'other'}), json.dumps({**EVENT, 'agent_id': None}),
    json.dumps({**EVENT, 'agent_id': 'worker'}), json.dumps({**EVENT, 'hook_event_name': 'Stop'}),
    '{invalid json',
])
def test_exempt_event(home: Path, payload: str) -> None:
    result = run_hook(home, payload)
    assert (result.returncode, result.stdout, result.stderr) == (0, '', '')
    assert not list((home / '.local/state/hq').glob('orchestrator-alerts-*.json'))


def test_missing_identity(home: Path) -> None:
    (home / '.local/state/hq/roles' / f'{SESSION}.json').unlink()
    expect(run_hook(home), '')
    assert not list((home / '.local/state/hq').glob('orchestrator-alerts-*.json'))


@pytest.mark.parametrize(('script', 'message'), [
    ('exec sleep 6', 'hq alert list failed: timed out after 5 s'),
    ('printf "\\nstdout detail\\nignored\\n"; echo stderr detail >&2; exit 1', 'hq alert list failed (exit 1): stdout detail'),
    ('printf "\\nstderr detail\\nignored\\n" >&2; exit 2', 'hq alert list failed (exit 2): stderr detail'),
])
def test_hq_error(home: Path, script: str, message: str) -> None:
    expect(run_hook(home), alert_text(FIRST))
    state = home / '.local/state/hq' / f'orchestrator-alerts-{SESSION}.json'
    before = state.read_bytes()
    (home / 'hq').write_text('#!/bin/sh\n' + script + '\n')
    expect(run_hook(home), message)
    assert state.read_bytes() == before


def test_missing_hq(home: Path) -> None:
    (home / 'hq').unlink()
    expect(run_hook(home), f'hq alert list failed: [Errno 2] No such file or directory: {str(home / "hq")!r}')
    assert not list((home / '.local/state/hq').glob('orchestrator-alerts-*.json'))


def test_user_prompt(home: Path) -> None:
    expect(run_hook(home, json.dumps({**EVENT, 'hook_event_name': 'UserPromptSubmit'})),
           alert_text(FIRST), 'UserPromptSubmit')
