"""Test the hook that refuses a Write over an existing BRIEF_*.md under orch_jobs."""

import json
import subprocess
import tempfile
from collections.abc import Iterator
from pathlib import Path

import pytest

HOOK = Path(__file__).with_name('no-brief-overwrite.sh')
ROOT = Path('/space/personal/akaliff/hyperstar-3d-2026-09-29')


@pytest.fixture
def orch_dir() -> Iterator[Path]:
    with tempfile.TemporaryDirectory(dir=ROOT / 'orch_jobs') as d:
        for name in ('BRIEF_x.md', 'REPORT_x.md'):
            (Path(d) / name).write_text('old\n', encoding='utf-8')
        yield Path(d)


def run_hook(stdin: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [str(HOOK)], input=stdin, capture_output=True,
        text=True, timeout=10, check=False,
    )


def write_event(path: Path) -> str:
    return json.dumps({
        'hook_event_name': 'PreToolUse', 'tool_name': 'Write',
        'tool_input': {'file_path': str(path), 'content': 'new\n'},
    })


def test_existing_brief_denied(orch_dir: Path) -> None:
    path = orch_dir / 'BRIEF_x.md'
    result = run_hook(write_event(path))
    assert result.returncode == 2
    assert f'BLOCKED: {path} exists' in result.stderr
    assert 'by message' in result.stderr


@pytest.mark.parametrize('name', ['BRIEF_y.md', 'REPORT_x.md'])
def test_allowed_under_orch_jobs(orch_dir: Path, name: str) -> None:
    result = run_hook(write_event(orch_dir / name))
    assert (result.returncode, result.stdout, result.stderr) == (0, '', '')


def test_brief_outside_orch_jobs_allowed(tmp_path: Path) -> None:
    path = tmp_path / 'BRIEF_x.md'
    path.write_text('old\n', encoding='utf-8')
    result = run_hook(write_event(path))
    assert (result.returncode, result.stdout, result.stderr) == (0, '', '')


@pytest.mark.parametrize('stdin', ['{}', 'not json'])
def test_bad_input_allowed(stdin: str) -> None:
    result = run_hook(stdin)
    assert (result.returncode, result.stdout) == (0, '')
