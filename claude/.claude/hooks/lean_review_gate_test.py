"""Test the first-push and PR creation lean-review gate."""

import json
import os
import shlex
import subprocess
import sys
from pathlib import Path

import pytest

HOOK = Path(__file__).with_name('lean-review-gate.py')


def git(repo: Path, *args: str) -> str:
    return subprocess.run(
        ['git', '-C', str(repo), *args], check=True, capture_output=True,
        text=True, timeout=5,
    ).stdout.strip()


@pytest.fixture
def repo(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> Path:
    root = tmp_path / 'repo'
    root.mkdir()
    git(root, 'init', '-b', 'main')
    git(root, 'config', 'user.email', 'test@example.com')
    git(root, 'config', 'user.name', 'Test')
    git(root, 'config', 'commit.gpgsign', 'false')
    (root / 'file').write_text('base\n', encoding='utf-8')
    git(root, 'add', 'file')
    git(root, 'commit', '-m', 'base')
    git(root, 'remote', 'add', 'origin', 'git@github.com:owner/repo.git')
    git(root, 'update-ref', 'refs/remotes/origin/main', 'HEAD')
    git(root, 'symbolic-ref', 'refs/remotes/origin/HEAD', 'refs/remotes/origin/main')
    git(root, 'checkout', '-b', 'feat/review')
    change(root, 'reviewed\n')
    bin_dir = tmp_path / 'bin'
    bin_dir.mkdir()
    gh = bin_dir / 'gh'
    gh.write_text(
        f'#!{sys.executable}\n'
        'import json, os, sys, time\n'
        'from pathlib import Path\n'
        'Path(os.environ["GH_LOG"]).write_text(json.dumps(sys.argv[1:]))\n'
        'time.sleep(float(os.environ.get("GH_DELAY", "0")))\n'
        'if os.environ.get("GH_ERROR"):\n'
        '    print(os.environ["GH_ERROR"], file=sys.stderr)\n'
        '    sys.exit(1)\n'
        'print(os.environ.get("GH_RESULT", "[]"))\n',
        encoding='utf-8',
    )
    gh.chmod(0o755)
    monkeypatch.setenv('PATH', f'{bin_dir}{os.pathsep}{os.environ["PATH"]}')
    monkeypatch.setenv('GH_LOG', str(tmp_path / 'gh-log'))
    return root


def change(repo: Path, text: str) -> None:
    (repo / 'file').write_text(text, encoding='utf-8')
    git(repo, 'add', 'file')
    git(repo, 'commit', '-m', 'change')


def run_hook(repo: Path, command: str) -> subprocess.CompletedProcess[str]:
    event = {
        'cwd': str(repo), 'hook_event_name': 'PreToolUse',
        'tool_name': 'Bash', 'tool_input': {'command': command},
    }
    return subprocess.run(
        [sys.executable, str(HOOK)], input=json.dumps(event),
        cwd=repo, capture_output=True, text=True, timeout=20, check=False,
    )


def record(repo: Path) -> None:
    result = subprocess.run(
        [sys.executable, str(HOOK), '--record'], cwd=repo,
        capture_output=True, text=True, timeout=20, check=False,
    )
    assert result.returncode == 0, result.stderr


def assert_allow(result: subprocess.CompletedProcess[str]) -> None:
    assert result.returncode == 0, result.stderr
    assert result.stdout == ''


def assert_deny(result: subprocess.CompletedProcess[str], reason: str = 'lean-review') -> None:
    assert result.returncode == 0, result.stderr
    output = json.loads(result.stdout)
    assert set(output) == {'hookSpecificOutput'}
    decision = output['hookSpecificOutput']
    assert decision['hookEventName'] == 'PreToolUse'
    assert decision['permissionDecision'] == 'deny'
    assert reason in decision['permissionDecisionReason']


@pytest.mark.parametrize('command', ['git status', 'gh pr list', 'echo "gh pr create"'])
def test_unrelated_command(repo: Path, command: str) -> None:
    assert_allow(run_hook(repo, command))


def test_apostrophe_heredoc(repo: Path) -> None:
    assert_allow(run_hook(repo, "cat <<'EOF'\nit's done\nEOF"))


def test_unparseable_push(repo: Path) -> None:
    assert_deny(run_hook(repo, "printf 'unterminated\ngit push"), 'No closing quotation')


@pytest.mark.parametrize('option', ['-C', '-c'])
def test_missing_git_option_value(repo: Path, option: str) -> None:
    assert_deny(run_hook(repo, f'git {option}; git push'), f'{option} requires a value')


@pytest.mark.parametrize('command', [
    'gh pr create --draft --title test', 'git push',
    'git push -u origin feat/review',
])
def test_missing_marker(repo: Path, command: str) -> None:
    result = run_hook(repo, command)
    assert_deny(result, "lean-review has not run on this branch's current diff")
    assert f'{HOOK} --record' in result.stdout


@pytest.mark.parametrize('command', ['gh pr create --draft', 'git push -u origin feat/review'])
def test_matching_marker(repo: Path, command: str) -> None:
    record(repo)
    assert_allow(run_hook(repo, command))


def test_existing_pr(repo: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv('GH_RESULT', '[{"number": 12}]')
    assert_allow(run_hook(repo, 'git push origin feat/review'))
    # PR creation is gated even when a PR already exists.
    assert_deny(run_hook(repo, 'gh pr create'))


def test_changed_diff(repo: Path) -> None:
    record(repo)
    change(repo, 'changed after review\n')
    assert_deny(run_hook(repo, 'gh pr create'))


def test_squash_keeps_marker(repo: Path) -> None:
    change(repo, 'second reviewed change\n')
    record(repo)
    git(repo, 'reset', '--soft', 'origin/main')
    git(repo, 'commit', '-m', 'squashed')
    assert_allow(run_hook(repo, 'gh pr create'))


@pytest.mark.parametrize('remote', ['origin', 'https://github.com/other/destination.git'])
def test_directory_credentials_and_refspec(repo: Path, tmp_path: Path, remote: str) -> None:
    command = (
        f'git -C {shlex.quote(str(repo))} -c credential.helper= '
        f'-c "credential.helper=!gh auth git-credential" push {remote} '
        'HEAD:refs/heads/feat/destination'
    )
    assert_deny(run_hook(tmp_path, command))
    expected_repo = 'owner/repo' if remote == 'origin' else 'other/destination'
    assert json.loads((tmp_path / 'gh-log').read_text()) == [
        'pr', 'list', '--repo', expected_repo, '--head', 'feat/destination',
        '--state', 'all', '--json', 'number',
    ]
    record(repo)
    assert_allow(run_hook(tmp_path, command))


def test_bare_destination(repo: Path, tmp_path: Path) -> None:
    assert_deny(run_hook(repo, 'git push origin feat/elsewhere'))
    args = json.loads((tmp_path / 'gh-log').read_text())
    assert args[args.index('--head') + 1] == 'feat/elsewhere'


def test_gh_error(repo: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    record(repo)
    monkeypatch.setenv('GH_ERROR', 'authentication failed')
    assert_deny(run_hook(repo, 'git push'), 'authentication failed')


def test_gh_timeout(repo: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv('GH_DELAY', '11')
    assert_deny(run_hook(repo, 'git push'), 'timed out')


def test_git_error(repo: Path) -> None:
    record(repo)
    git(repo, 'symbolic-ref', '--delete', 'refs/remotes/origin/HEAD')
    assert_deny(run_hook(repo, 'gh pr create'), 'origin/HEAD')


def test_record_patch_id(repo: Path) -> None:
    record(repo)
    diff = git(repo, 'diff', 'origin/main', 'HEAD') + '\n'
    patch_id = subprocess.run(
        ['git', 'patch-id', '--stable'], input=diff, check=True,
        capture_output=True, text=True, timeout=5,
    ).stdout.split()[0]
    assert (repo / '.git/lean-review/feat/review').read_text().strip() == patch_id
    assert_allow(run_hook(repo, 'gh pr create'))


def test_linked_worktree(repo: Path, tmp_path: Path) -> None:
    worktree = tmp_path / 'linked worktree'
    git(repo, 'worktree', 'add', '-b', 'feat/linked', str(worktree))
    record(worktree)
    assert (repo / '.git/lean-review/feat/linked').is_file()
    assert_allow(run_hook(worktree, 'gh pr create'))


def test_compound_command(repo: Path) -> None:
    assert_deny(run_hook(repo, 'git status && gh pr create --draft'))


BRANCH = 'feat/review'


@pytest.fixture
def aidev(repo: Path) -> Path:
    path = repo.parent / 'aidev_review.md'
    path.write_text('ai-dev review: 0 findings\n', encoding='utf-8')
    return path


def gate(*args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(HOOK), *args],
        stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=20, check=False,
    )


def check(repo: Path, aidev: Path, branch: str = BRANCH) -> subprocess.CompletedProcess[str]:
    return gate('--check', '--repo', str(repo), '--branch', branch, '--aidev', str(aidev))


def assert_fail(result: subprocess.CompletedProcess[str], part: str) -> None:
    assert result.returncode == 1, (result.stdout, result.stderr)
    assert part in result.stderr


def test_no_record(repo: Path, aidev: Path) -> None:
    assert_fail(check(repo, aidev), "lean-review has not run on this branch's current diff")


def test_record_on_older_head(repo: Path, aidev: Path) -> None:
    record(repo)
    change(repo, 'changed after review\n')
    assert_fail(check(repo, aidev), "lean-review has not run on this branch's current diff")


@pytest.mark.parametrize('text', [None, ''])
def test_record_on_head_without_aidev(repo: Path, aidev: Path, text: str | None) -> None:
    record(repo)
    if text is None:
        aidev.unlink()
    else:
        aidev.write_text(text, encoding='utf-8')
    assert_fail(check(repo, aidev), f'ai-dev review file is missing or empty: {aidev}')


def test_other_branch(repo: Path, aidev: Path) -> None:
    record(repo)
    assert_fail(check(repo, aidev, 'feat/other'), f'is on {BRANCH}, not --branch feat/other')


def test_both(repo: Path, aidev: Path) -> None:
    record(repo)
    result = check(repo, aidev)
    assert (result.returncode, result.stdout, result.stderr) == (0, '', '')


SIX = (
    'veteran-unix-reviewer', 'leanness-reviewer', 'simplicity-reviewer',
    'agent-speak-reviewer', 'context-reviewer', 'ai-dev:review',
)


def write_sections(repo: Path, aidev: Path, names: tuple[str, ...]) -> None:
    record(repo)
    patch_id = (repo / '.git/lean-review' / BRANCH).read_text(encoding='utf-8').strip()
    aidev.write_text(''.join(f'## {name} {patch_id}\n' for name in names), encoding='utf-8')


@pytest.mark.parametrize('names', [SIX, (*SIX, 'import-boundary-reviewer', 'rethink')])
def test_sections_pass(repo: Path, aidev: Path, names: tuple[str, ...]) -> None:
    write_sections(repo, aidev, names)
    result = check(repo, aidev)
    assert (result.returncode, result.stdout, result.stderr) == (0, '', '')


def test_section_missing(repo: Path, aidev: Path) -> None:
    write_sections(repo, aidev, SIX[1:])
    assert_fail(check(repo, aidev), 'without one: veteran-unix-reviewer;')


@pytest.mark.parametrize('head', [['--chek'], ['--check', '-h'], []])
def test_malformed_call_does_not_pass(repo: Path, aidev: Path, head: list[str]) -> None:
    record(repo)
    result = gate(*head, '--repo', str(repo), '--branch', BRANCH, '--aidev', str(aidev))
    assert (result.returncode, result.stdout) == (2, ''), result.stderr
