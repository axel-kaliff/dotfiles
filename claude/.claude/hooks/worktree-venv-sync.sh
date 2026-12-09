#!/usr/bin/env bash
# PostToolUse EnterWorktree hook: sync the full uv dependency set into the entered worktree's .venv,
# so its first commit's pyright hook doesn't fail on a light venv. Exit 2 feeds a failed sync back to Claude.
dir=$(jq -r '.tool_response.worktreePath // empty')
[ -f "$dir/uv.lock" ] || exit 0
out=$(cd "$dir" && timeout 600 uv sync --frozen --all-groups --inexact 2>&1) && exit 0
printf 'uv sync --frozen --all-groups --inexact failed in %s:\n%s\n' "$dir" "$(tail -20 <<<"$out")" >&2
exit 2
