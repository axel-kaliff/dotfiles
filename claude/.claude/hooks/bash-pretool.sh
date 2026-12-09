#!/usr/bin/env bash
# Unified PreToolUse hook for Bash commands.
# Combines: block-dangerous-commands, check-worktree-venv, pre-format-commit
# Single jq parse instead of three separate shell spawns.
# Exit 0 = allow, Exit 2 = block.

input=$(cat)
command=$(echo "$input" | jq -r '.tool_input.command // empty')
cwd=$(echo "$input" | jq -r '.cwd // empty')

[ -z "$command" ] && exit 0

# --- Frozen paths (companion to protect-frozen.sh, which covers Edit/Write) ---
# Block shell writes to any path listed in <repo>/.claude/frozen-paths: sed -i, rm, mv, cp,
# tee, truncate, chmod, or a redirection into it. Reads stay allowed.
root=$(git -C "${cwd:-.}" rev-parse --show-toplevel 2>/dev/null)
if [ -n "$root" ] && [ -f "$root/.claude/frozen-paths" ]; then
  while IFS= read -r pat; do
    { [ -z "$pat" ] || [[ "$pat" == \#* ]]; } && continue
    lit=${pat%%[\*\?\[]*}          # literal prefix of the glob
    [ -n "$lit" ] || continue
    esc=$(printf '%s' "$lit" | sed 's/[][\.*^$/]/\\&/g')
    if echo "$command" | grep -qF -- "$lit" && \
       { echo "$command" | grep -qE '(^|[;&|[:space:]])(sed|rm|mv|cp|tee|truncate|chmod)([[:space:]]|$)' || \
         echo "$command" | grep -qE ">>?[[:space:]]*['\"]?$esc"; }; then
      echo "BLOCKED: command writes to frozen path '$lit' (.claude/frozen-paths)." >&2
      exit 2
    fi
  done < "$root/.claude/frozen-paths"
fi

# --- Block dangerous commands ---

# Catastrophic deletions
rm_target='"?(/[^/;&|[:space:]"]*|/home/[^/;&|[:space:]"]+|~|\$HOME|\$\{HOME\})(/\*?)?"?'
if echo "$command" | grep -qE "(^|[;&|()[:space:]'\"/])rm([[:space:]]+[^;&|[:space:]]+)*[[:space:]]+$rm_target([[:space:];&|)]|$)"; then
  echo "BLOCKED: Catastrophic deletion detected: $command" >&2
  exit 2
fi
if echo "$command" | grep -qE 'rm\s+-[rRf]+\s+\.$'; then
  echo "BLOCKED: 'rm -rf .' detected: $command" >&2
  exit 2
fi

# Force push to main/master only: a force flag and the branch on the same `git push` invocation
if echo "$command" | grep -oE 'git\s+push[^;&|]*' \
   | grep -E '(^|\s)(-[a-zA-Z]*f[a-zA-Z]*|--force(-with-lease|-if-includes)?(=\S*)?|\+\S+)(\s|$)' \
   | grep -qE '(^|[[:space:]:+/])(main|master)([[:space:]:]|$)'; then
  echo "BLOCKED: Force push to main/master detected: $command" >&2
  exit 2
fi

# pip install outside venv
if echo "$command" | grep -qE 'pip\s+install' && [ -z "$VIRTUAL_ENV" ]; then
  echo "BLOCKED: pip install outside virtual environment. Activate a venv first." >&2
  exit 2
fi

# Destructive SQL
if echo "$command" | grep -iqE '(DROP\s+(TABLE|DATABASE)|TRUNCATE\s+|DELETE\s+FROM)'; then
  echo "BLOCKED: Destructive SQL detected: $command" >&2
  exit 2
fi

# Dangerous sudo
if echo "$command" | grep -qE 'sudo\s+(rm|pip)'; then
  echo "BLOCKED: Dangerous sudo command detected: $command" >&2
  exit 2
fi

# pkill -f matches full command lines, and the shell running this command has
# the pattern in its own, so it kills itself mid-script. Kill by PID instead.
if echo "$command" | grep -qE '(^|[;&|(`[:space:]])pkill([[:space:]]+[^;&|]*)?[[:space:]](-[a-zA-Z0-9]*f[a-zA-Z0-9]*|--full)([[:space:]]|$)'; then
  echo "BLOCKED: pkill -f also matches this command's own shell and kills it. Find the PIDs (pgrep without -f, \$!, or the app's own listing) and kill those." >&2
  exit 2
fi

# Ask for git push, including global options and quoted subcommands.
ask_push=false
git_arg="([^[:space:];&|\"']+|\"[^\"]*\"|'[^']*')"
if echo "$command" | grep -qE "(^|[;&|()[:space:]'\"/])git['\"]?[[:space:]]+((-[Cc][[:space:]]+$git_arg|--(git-dir|work-tree|namespace)[[:space:]]+$git_arg|--(git-dir|work-tree|namespace|config-env|exec-path|attr-source|super-prefix)=$git_arg|-[pP]|--(paginate|no-pager|bare|no-replace-objects|no-lazy-fetch|no-optional-locks|no-advice|literal-pathspecs|glob-pathspecs|noglob-pathspecs|icase-pathspecs))[[:space:]]+)*(subtree[[:space:]]+)?(push|'push'|\"push\")([[:space:];&|()'\"]|$)" || \
   echo "$command" | grep -qE "(^|[;&|()[:space:]'\"/])gh['\"]?[[:space:]]+repo[[:space:]]+sync([[:space:];&|()'\"]|$)"; then
  ask_push=true
fi

# Reject verification bypasses; push -n remains a dry run.
if echo "$command" | grep -oE "(^|[;&|()[:space:]'\"/])git['\"]?[[:space:]]+((-[Cc][[:space:]]+$git_arg|--(git-dir|work-tree|namespace)[[:space:]]+$git_arg|--(git-dir|work-tree|namespace|config-env|exec-path|attr-source|super-prefix)=$git_arg|-[pP]|--(paginate|no-pager|bare|no-replace-objects|no-lazy-fetch|no-optional-locks|no-advice|literal-pathspecs|glob-pathspecs|noglob-pathspecs|icase-pathspecs))[[:space:]]+)*(commit|'commit'|\"commit\")[^;&|]*" \
   | grep -qE '(^|[[:space:]])(--no-verify|-[a-zA-Z]*n[a-zA-Z]*)([[:space:]]|$)' || \
   echo "$command" | grep -oE "(^|[;&|()[:space:]'\"/])git['\"]?[[:space:]]+((-[Cc][[:space:]]+$git_arg|--(git-dir|work-tree|namespace)[[:space:]]+$git_arg|--(git-dir|work-tree|namespace|config-env|exec-path|attr-source|super-prefix)=$git_arg|-[pP]|--(paginate|no-pager|bare|no-replace-objects|no-lazy-fetch|no-optional-locks|no-advice|literal-pathspecs|glob-pathspecs|noglob-pathspecs|icase-pathspecs))[[:space:]]+)*(push|'push'|\"push\")[^;&|]*" \
   | grep -qE '(^|[[:space:]])--no-verify([[:space:]]|$)'; then
  echo "BLOCKED: --no-verify (including git commit -n) bypasses required verification." >&2
  exit 2
fi

# Reject verification bypasses, parsed with hq's shell tokenizer (quotes, option values, heredocs).
hq_available=false
hq_lines=""
if echo "$command" | grep -qE 'commit|push|no-verify'; then
  hq_lines=$(printf '%s' "$command" | /home/akaliff/.local/bin/hq check-git)
  case $? in
    0) hq_available=true ;;
    10) exit 2 ;;
    *) echo "WARNING: hq check-git unavailable; --no-verify not checked" >&2 ;;
  esac
fi

session_id=$(echo "$input" | jq -r '.session_id // empty')
agent_id=$(echo "$input" | jq 'has("agent_id")')

# --- Pre-format staged files before git commit ---

m="$HOME/.claude/state/orchestrator-sessions/$session_id"
if ! { [ "$agent_id" = false ] &&
       [[ "$session_id" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]] &&
       [ -f "$m" ] && [ ! -L "$m" ]; } &&
   [ "$hq_available" = true ] && printf '%s\n' "$hq_lines" | grep -qx 'commit'; then
  staged_py=$(git diff --cached --name-only --diff-filter=ACM 2>/dev/null | grep '\.py$')
  if [ -n "$staged_py" ]; then
    restage=()
    for f in $staged_py; do
      [ -f "$f" ] || continue
      # A partially staged file is left alone: the formatter would run over its unstaged hunks
      # too, and re-staging it would commit them.
      git diff --quiet "$f" 2>/dev/null || continue
      before=$(md5sum "$f")
      if command -v black &> /dev/null; then
        black --quiet "$f" 2>/dev/null
      fi
      if command -v ruff &> /dev/null; then
        ruff check --fix --unfixable F401 "$f" 2>/dev/null
      fi
      [ "$(md5sum "$f")" != "$before" ] && restage+=("$f")
    done
    if [ "${#restage[@]}" -gt 0 ]; then
      echo "Pre-format: formatted staged files, re-staging..." >&2
      git add "${restage[@]}" 2>/dev/null
    fi
  fi
fi

if [ "$ask_push" = true ]; then
  jq -n --arg reason "git push needs the user's approval (user rule: never push without asking)" \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "ask", permissionDecisionReason: $reason}}'
fi

exit 0
