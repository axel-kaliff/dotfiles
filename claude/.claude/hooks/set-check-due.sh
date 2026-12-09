#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
    printf 'Usage: %s <session_id> <due>\n' "$0" >&2
    exit 2
fi
if [[ ! $1 =~ ^[A-Za-z0-9_-]+$ ]]; then
    printf 'Invalid session_id: use only letters, digits, underscores, and hyphens.\n' >&2
    exit 2
fi

due_epoch=$(date -d "$2" +%s)
directory="$HOME/.claude/orchestra"
mkdir -p "$directory"
temporary=$(mktemp "$directory/check_due.XXXXXX")
printf '{"session_id": "%s", "due_epoch": %s}\n' "$1" "$due_epoch" > "$temporary"
mv -f "$temporary" "$directory/check_due.json"
date -d "@$due_epoch"
