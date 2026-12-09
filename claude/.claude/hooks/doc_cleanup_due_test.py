"""Test the orchestrator's four-hourly document cleanup reminder. © 2026 sics.ai"""

import json
import os
import subprocess
import sys
import time
from pathlib import Path

import pytest

HOOK = Path(__file__).with_name('doc-cleanup-due.py')
SESSION = 'bd8ba0a2-81fb-40a4-8d6a-6866ab95b3fc'
NOW = int(time.time()) + 24 * 3600
RUN_HOOK = '''
import importlib.util, sys, time
from pathlib import Path
spec = importlib.util.spec_from_file_location('doc_cleanup_due', sys.argv[1])
hook = importlib.util.module_from_spec(spec)
spec.loader.exec_module(hook)
hook.R_ROOT = Path(sys.argv[2])
time.time = lambda: float(sys.argv[3])
hook.main()
'''


def run_hook(home: Path, payload: str, now: float = NOW) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, '-c', RUN_HOOK, str(HOOK), str(home), str(now)],
        input=payload, env={**os.environ, 'HOME': str(home)},
        capture_output=True, text=True, timeout=10, check=False,
    )


@pytest.fixture
def archive(tmp_path: Path) -> Path:
    (tmp_path / 'ORCHESTRATOR_SESSION').write_text(f'  {SESSION}  \nother metadata\n')
    directory = tmp_path / 'archive'
    directory.mkdir()
    copy = directory / 'brief.md'
    copy.touch()
    os.utime(copy, (NOW - 5 * 3600, NOW - 5 * 3600))
    return directory


@pytest.mark.parametrize('age', [5 * 3600, 4 * 3600, 4 * 3600 - 1, 3600])
def test_newest_archive(tmp_path: Path, archive: Path, age: int) -> None:
    newest = archive / 'newest.md'
    newest.touch()
    os.utime(newest, (NOW - age, NOW - age))
    nested = archive / 'nested'
    nested.mkdir()
    (nested / 'recent.md').touch()
    (archive / 'symlink').symlink_to(nested / 'recent.md')
    result = run_hook(tmp_path, json.dumps({'session_id': SESSION}))
    assert result.returncode == 0 and result.stderr == ''
    if age < 4 * 3600:
        assert result.stdout == ''
        return
    output = json.loads(result.stdout)
    assert set(output) == {'hookSpecificOutput'}
    context = output['hookSpecificOutput']
    assert set(context) == {'hookEventName', 'additionalContext'}
    assert context['hookEventName'] == 'PostToolUse'
    text = context['additionalContext']
    assert len(text) <= 400
    archived_at = time.strftime('%H:%M', time.localtime(NOW - age))
    assert text == (
        f'Doc cleanup due: the newest archive copy is from {archived_at} '
        f'({age // 3600} h 0 min ago). Every 4 h (user, 2026-10-16) the '
        'orchestrator launches a cleanup worker with R/orch_jobs/DOC_CLEANUP_BRIEF.md '
        'as the template (refresh its doc list and current-state facts first). '
        'Launch it now; the reminder stops once the worker writes its first archive copy.'
    )


@pytest.mark.parametrize('payload', [
    json.dumps({'session_id': '1d8ba0a2-81fb-40a4-8d6a-6866ab95b3fc'}),
    json.dumps({'session_id': SESSION, 'agent_id': None}),
    json.dumps({'session_id': SESSION, 'agent_id': 'worker'}),
    json.dumps({'session_id': '../invalid'}),
    json.dumps({'session_id': 123}),
    '{invalid json',
])
def test_exempt_event(tmp_path: Path, archive: Path, payload: str) -> None:
    assert archive.is_dir()
    result = run_hook(tmp_path, payload)
    assert (result.returncode, result.stdout, result.stderr) == (0, '', '')


def test_missing_identity(tmp_path: Path, archive: Path) -> None:
    assert archive.is_dir()
    (tmp_path / 'ORCHESTRATOR_SESSION').unlink()
    result = run_hook(tmp_path, json.dumps({'session_id': SESSION}))
    assert (result.returncode, result.stdout, result.stderr) == (0, '', '')


def test_fresh_ctime(tmp_path: Path, archive: Path) -> None:
    copy = archive / 'brief.md'
    old = time.time() - 5 * 3600
    os.utime(copy, (old, old))
    now = time.time()
    info = copy.stat()
    assert now - info.st_mtime > 4 * 3600
    assert now - info.st_ctime < 4 * 3600
    result = run_hook(tmp_path, json.dumps({'session_id': SESSION}), now=now)
    assert (result.returncode, result.stdout, result.stderr) == (0, '', '')


@pytest.mark.parametrize('missing', [False, True])
def test_no_archive_copy(tmp_path: Path, archive: Path, missing: bool) -> None:
    (archive / 'brief.md').unlink()
    if missing:
        archive.rmdir()
    result = run_hook(tmp_path, json.dumps({'session_id': SESSION}))
    assert (result.returncode, result.stdout, result.stderr) == (0, '', '')
