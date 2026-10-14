#!/usr/bin/env python3
"""Require a recorded lean review before first push or PR creation."""

import json
import re
import shlex
import subprocess
import sys
import tempfile
from pathlib import Path
from urllib.parse import urlsplit


def git(cwd: Path, *args: str) -> str:
    return subprocess.run(
        ['git', *args], cwd=cwd, check=True, capture_output=True,
        text=True, timeout=5,
    ).stdout.strip()


def review_state(cwd: Path) -> tuple[Path, str]:
    branch = git(cwd, 'symbolic-ref', '--short', 'HEAD')
    common = git(cwd, 'rev-parse', '--path-format=absolute', '--git-common-dir')
    default = git(cwd, 'symbolic-ref', 'refs/remotes/origin/HEAD')
    base = git(cwd, 'merge-base', default, 'HEAD')
    with tempfile.TemporaryFile() as patch:
        subprocess.run(
            ['git', 'diff', base, 'HEAD'], cwd=cwd, stdout=patch,
            stderr=subprocess.PIPE, check=True, timeout=5,
        )
        patch.seek(0)
        result = subprocess.run(
            ['git', 'patch-id', '--stable'], cwd=cwd, stdin=patch,
            capture_output=True, text=True, check=True, timeout=5,
        )
    fields = result.stdout.split()
    if not fields:
        raise ValueError('git patch-id returned no patch ID (empty branch diff)')
    return Path(common) / 'lean-review' / branch, fields[0]


def require_review(cwd: Path) -> None:
    marker, patch_id = review_state(cwd)
    if not marker.is_file() or marker.read_text(encoding='utf-8').strip() != patch_id:
        raise ValueError(
            "lean-review has not run on this branch's current diff (or the diff changed since). "
            'Run /lean-review, apply the recommended fixes, then record with '
            f'`{Path(__file__).resolve()} --record`.'
        )


def commands(command: str) -> list[list[str]]:
    lexer = shlex.shlex(command, posix=True, punctuation_chars=';&|()\n')
    lexer.whitespace = ' \t\r'
    lexer.whitespace_split = True
    result: list[list[str]] = [[]]
    for token in lexer:
        if token and all(char in ';&|()\n' for char in token):
            result.append([])
        else:
            result[-1].append(token)
    return [args for args in result if args]


def git_arguments(cwd: Path, args: list[str]) -> tuple[Path, list[str]]:
    index = 0
    while index < len(args) and args[index].startswith('-'):
        option = args[index]
        if option in ('-C', '-c'):
            if index + 1 == len(args):
                raise ValueError(f'git {option} requires a value')
            value = args[index + 1]
            if option == '-C':
                cwd = cwd / value
            index += 2
        elif option.startswith('-C'):
            cwd = cwd / option[2:]
            index += 1
        else:
            index += 1
    return cwd, args[index:]


def push_arguments(args: list[str]) -> tuple[str, list[str]]:
    positional: list[str] = []
    index = 0
    while index < len(args):
        option = args[index]
        if option == '--':
            positional.extend(args[index + 1:])
            break
        if option in ('--repo', '--receive-pack', '--exec', '--push-option', '-o'):
            if option == '--repo':
                positional.insert(0, args[index + 1])
            index += 2
        elif option.startswith('-'):
            index += 1
        else:
            positional.append(option)
            index += 1
    remote = positional[0] if positional else 'origin'
    return remote, positional[1:]


def repository(cwd: Path, remote: str) -> str:
    url = remote if ':' in remote or remote.startswith('/') else git(
        cwd, 'remote', 'get-url', '--push', remote,
    )
    path = urlsplit(url).path if '://' in url else url.split(':', 1)[-1]
    name = path.strip('/').removesuffix('.git')
    if not re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+', name):
        raise ValueError(f'Cannot resolve GitHub owner/repo from push destination: {url}')
    return name


def check_push(cwd: Path, args: list[str]) -> None:
    remote, refspecs = push_arguments(args)
    repo = repository(cwd, remote)
    destinations = [ref.rsplit(':', 1)[-1].lstrip('+') for ref in refspecs]
    if not destinations:
        destinations = [git(cwd, 'symbolic-ref', '--short', 'HEAD')]
    for destination in destinations:
        result = subprocess.run(
            ['gh', 'pr', 'list', '--repo', repo, '--head',
             destination.removeprefix('refs/heads/'), '--state', 'all', '--json', 'number'],
            cwd=cwd, capture_output=True, text=True, check=True, timeout=10,
        )
        prs = json.loads(result.stdout)
        if type(prs) is not list:
            raise ValueError('gh pr list returned a non-list response')
        if not prs:
            require_review(cwd)


def check_command(cwd: Path, args: list[str]) -> None:
    executable = Path(args[0]).name
    if executable == 'gh' and args[1:3] == ['pr', 'create']:
        require_review(cwd)
    elif executable == 'git':
        cwd, git_args = git_arguments(cwd, args[1:])
        if git_args[:1] == ['push']:
            check_push(cwd, git_args[1:])


def main() -> None:
    try:
        if sys.argv[1:] == ['--record']:
            marker, patch_id = review_state(Path.cwd())
            marker.parent.mkdir(parents=True, exist_ok=True)
            marker.write_text(patch_id + '\n', encoding='utf-8')
            return
        event = json.load(sys.stdin)
        if event.get('tool_name') != 'Bash':
            return
        command = event['tool_input']['command']
        if not re.search(r'\bgh\b.*\bpr\b.*\bcreate\b|\bgit\b.*\bpush\b', command, re.DOTALL):
            return
        for args in commands(command):
            check_command(Path(event['cwd']), args)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        detail = error.stderr if type(error) is subprocess.CalledProcessError else str(error)
        if type(detail) is bytes:
            detail = detail.decode(errors='replace')
        reason = ' '.join(str(detail or error).splitlines())
        if sys.argv[1:] == ['--record']:
            print(reason, file=sys.stderr)
            sys.exit(1)
        print(json.dumps({'hookSpecificOutput': {
            'hookEventName': 'PreToolUse',
            'permissionDecision': 'deny',
            'permissionDecisionReason': reason,
        }}))


if __name__ == '__main__':
    main()
