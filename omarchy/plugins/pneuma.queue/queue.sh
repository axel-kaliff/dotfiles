#!/bin/bash
# The hq dashboard queue on r2d2: reads the open cards, posts an answer, a
# reject or a run, opens the web page. The dashboard token is read on r2d2 and
# never crosses the wire, appears in an argument list or lands on this machine.
#   queue.sh open                       open cards as one JSON array, oldest first
#   queue.sh cached                     the last good `open` output, if any
#   queue.sh post answer <id>           stdin, one line: {"option": "...", "text": "..."}
#   queue.sh post reject <id>
#   queue.sh post run <id> <sha256>
#   queue.sh web
# post: exit 0 prints {"status": ...}; 10 an HTTP error, body {"error": ...} on
# stdout; 11 ssh or network failure; 12 refused here before any request.
# QUEUE_TEST_URL and QUEUE_TEST_TOKEN_FILE point the remote half at a local fake
# server for tests; nothing else sets them.
set -euo pipefail
export PATH=$HOME/.local/bin:$HOME/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/bin:$PATH

CACHE_DIR=${XDG_RUNTIME_DIR:-/tmp}/pneuma-queue${QUEUE_TEST_URL:+-test}

# The remote script arrives on stdin, so a request body cannot: it travels
# inside the script as base64, which holds only [A-Za-z0-9+/=].
r2d2() {
  local script=$1
  if [[ -n ${QUEUE_TEST_URL:-} ]]; then
    script=$(printf 'URL=%q\nTOKEN=%q\n%s' "$QUEUE_TEST_URL" "$QUEUE_TEST_TOKEN_FILE" "$script")
    printf '%s\n' "$script" | timeout 25 bash -s
  else
    printf '%s\n' "$script" | timeout 25 ssh -o BatchMode=yes -o ConnectTimeout=5 r2d2 bash -s
  fi
}

# Exit 11 with the reason on stderr when r2d2() failed with status $1.
unreachable() {
  if (($1 == 255)); then echo "ssh failed" >&2; elif (($1 == 124)); then echo "timeout" >&2; else echo "queue API error (exit $1)" >&2; fi
  exit 11
}

cmd_open() {
  local out rc=0
  out=$(r2d2 "$(cat <<'REMOTE'
set -o pipefail
printf 'Authorization: Bearer %s' "$(cat "${TOKEN:-$HOME/.local/state/hq-dash/token}")" |
  curl -fsS -m 10 -H @- "${URL:-http://127.0.0.1:8765}/api/queue" |
  jq -c '[ (.items + .gates)[] | select(.status == "open")
    | { id, kind, title, body: (.body // ""), options: (.options // []),
        links: (.links // []), why: (.why // ""), risk: (.risk // ""),
        cwd: (.cwd // ""), command: (.command // ""), sha256: (.sha256 // ""),
        created, origin: (.for // "" | if type == "string" then . else tojson end) } ]
    | sort_by(.created)'
REMOTE
)") || rc=$?
  ((rc == 0)) || unreachable "$rc"
  jq -e 'type == "array"' <<<"$out" >/dev/null || { echo "bad queue reply" >&2; exit 11; }
  umask 077
  mkdir -p "$CACHE_DIR"
  printf '%s\n' "$out" >"$CACHE_DIR/open.json.tmp"
  mv "$CACHE_DIR/open.json.tmp" "$CACHE_DIR/open.json"
  printf '%s\n' "$out"
}

cmd_post() {
  local route=${1:-} id=${2:-} body input
  [[ $id =~ ^[ug][0-9]{1,9}$ ]] || { echo "bad id" >&2; exit 12; }
  case $route in
  answer)
    IFS= read -r input
    body=$(jq -ce --arg id "$id" 'select((.option | type) == "string" and (.text | type) == "string")
      | {id: $id, option, text}' <<<"$input") || { echo "bad answer input" >&2; exit 12; }
    if [[ $(jq -r '.option + .text' <<<"$body") == "" ]]; then
      echo "choose an option or write an answer" >&2; exit 12
    fi
    (($(printf %s "$body" | wc -c) <= 8000)) || { echo "answer too long (limit about 8000 bytes)" >&2; exit 12; }
    ;;
  reject)
    body=$(jq -cn --arg id "$id" '{id: $id}')
    ;;
  run)
    [[ ${3:-} =~ ^[0-9a-f]{64}$ ]] || { echo "bad sha256" >&2; exit 12; }
    body=$(jq -cn --arg id "$id" --arg sha256 "$3" '{id: $id, sha256: $sha256}')
    ;;
  *) echo "unknown post route" >&2; exit 12 ;;
  esac

  local out rc=0 code
  # The route is one of three literals, the base64 is [A-Za-z0-9+/=]: nothing
  # else is interpolated into the script.
  out=$(r2d2 "$(cat <<REMOTE
set -o pipefail
printf %s '$(printf %s "$body" | base64 -w0)' | base64 -d |
  curl -sS -m 20 -H @<(printf 'Authorization: Bearer %s' "\$(cat "\${TOKEN:-\$HOME/.local/state/hq-dash/token}")") \\
    -H 'Content-Type: application/json' -H "Origin: \${URL:-http://127.0.0.1:8765}" --data-binary @- -w '\n%{http_code}' \\
    "\${URL:-http://127.0.0.1:8765}/api/queue/$route"
REMOTE
)") || rc=$?
  ((rc == 0)) || unreachable "$rc"
  code=${out##*$'\n'}
  out=${out%$'\n'*}
  if [[ $code == 2?? ]]; then
    printf '%s\n' "$out"
  else
    jq -c --arg code "$code" 'if type == "object" and has("error") then {error} else {error: ("HTTP " + $code)} end' <<<"$out" 2>/dev/null ||
      jq -cn --arg code "$code" '{error: ("HTTP " + $code)}'
    exit 10
  fi
}

case ${1:-} in
open) cmd_open ;;
cached) cat "$CACHE_DIR/open.json" 2>/dev/null || true ;;
post) shift; cmd_post "$@" ;;
web) exec xdg-open http://127.0.0.1:8765/queue ;;
*) echo "usage: queue.sh open|cached|post|web" >&2; exit 12 ;;
esac
