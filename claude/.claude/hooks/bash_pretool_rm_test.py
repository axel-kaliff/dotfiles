"""Test the catastrophic rm rule of the Bash PreToolUse hook. © 2026 sics.ai"""

import json
import subprocess
from pathlib import Path

import pytest

HOOK = Path(__file__).parent / "bash-pretool.sh"
CATASTROPHIC = "BLOCKED: Catastrophic deletion detected:"


def run_hook(cwd: Path, command: str) -> subprocess.CompletedProcess[str]:
    event = {
        "session_id": "sess-1",
        "transcript_path": str(cwd / "transcript.jsonl"),
        "cwd": str(cwd),
        "permission_mode": "default",
        "hook_event_name": "PreToolUse",
        "tool_name": "Bash",
        "tool_input": {"command": command, "description": "Delete files"},
        "tool_use_id": "toolu_rm",
    }
    return subprocess.run(
        [str(HOOK)],
        input=json.dumps(event),
        capture_output=True,
        text=True,
        timeout=10,
        check=False,
    )


@pytest.mark.parametrize(
    "command",
    [
        "rm -rf /",
        "rm -rf /*",
        "rm -rf /etc",
        "rm -rf /home/",
        "rm -rf /space/*",
        "rm -rf ~",
        "rm -rf ~/",
        "rm -rf ~/*",
        "rm -rf $HOME",
        "rm -rf ${HOME}",
        'rm -rf "$HOME"',
        "rm -rf $HOME/",
        "rm -rf $HOME/*",
        "rm -rf /home/akaliff",
        "rm -rf /home/akaliff/",
        "rm -rf /home/akaliff/*",
        "rm /",
        "rm -r /",
        "rm -fR /",
        "rm --recursive /",
        "rm --force /",
        "rm --no-preserve-root -rf /",
        "rm -- /",
        "rm a.txt /",
        "cd x && rm -rf /",
        "sudo rm -rf ~",
    ],
)
def test_blocks_catastrophic_rm(tmp_path: Path, command: str) -> None:
    result = run_hook(tmp_path, command)
    assert result.returncode == 2
    assert CATASTROPHIC in result.stderr


@pytest.mark.parametrize(
    "command",
    [
        "rm /home/akaliff/x/scratch.txt",
        "rm -f /tmp/a.txt",
        "rm ~/foo/bar",
        "rm -rf /space/personal/akaliff/tmpdir",
        "rm $HOME/.cache/x",
        "term /x",
        "echo perm /",
    ],
)
def test_allows_safe_rm(tmp_path: Path, command: str) -> None:
    result = run_hook(tmp_path, command)
    assert result.returncode == 0
    assert CATASTROPHIC not in result.stderr
