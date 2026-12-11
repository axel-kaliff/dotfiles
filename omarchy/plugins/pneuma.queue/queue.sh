#!/bin/bash
# An hq dashboard queue, on r2d2 (over ssh) or on this machine, pneuma: reads
# the open cards, posts an answer, a reject or a run, opens the web page. The
# dashboard token is read on the queue's own host and never crosses the wire or
# appears in an argument list; r2d2's never lands on this machine.
#   queue.sh <host> poll                {"open": open cards, oldest first,
#                                        "runs": running commands, then those ended in
#                                        the last 24 h, newest first, at most 20;
#                                        each card and run with "host": <host>}
#   queue.sh <host> cached              the last good `poll` output, if any
#   queue.sh <host> post answer <id>    stdin, one line: {"option": "...", "text": "..."}
#   queue.sh <host> post reject <id>
#   queue.sh <host> post run <id> <sha256>
#   queue.sh <host> web                 r2d2's page through the local forward of 8765, pneuma's on 8766
# post: exit 0 prints {"status": ...}; 10 an HTTP error, body {"error": ...} on
# stdout; 11 ssh or network failure; 12 refused here before any request.
# QUEUE_TEST_URL_<host> and QUEUE_TEST_TOKEN_FILE_<host> point that host's
# remote half at a local fake server for tests; nothing else sets them.
set -euo pipefail
export PATH=$HOME/.local/bin:$HOME/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/bin:$PATH

host=${1:-}
case $host in
r2d2) port=8765 ;;
pneuma) port=8766 ;;
*) echo "usage: queue.sh r2d2|pneuma poll|cached|post|web" >&2; exit 12 ;;
esac
test_url=QUEUE_TEST_URL_$host test_token=QUEUE_TEST_TOKEN_FILE_$host
CACHE_DIR=${XDG_RUNTIME_DIR:-/tmp}/pneuma-queue${!test_url:+-test}

# The remote script arrives on stdin, so a request body cannot: it travels
# inside the script as base64, which holds only [A-Za-z0-9+/=]. It runs on the
# queue's host: over ssh on r2d2, under local bash here.
remote() {
  local script=$1
  if [[ -n ${!test_url:-} ]]; then
    printf 'URL=%q\nTOKEN=%q\n%s\n' "${!test_url}" "${!test_token}" "$script" | timeout 25 bash -s
  elif [[ $host == pneuma ]]; then
    printf 'URL=http://127.0.0.1:%s\nTOKEN=\n%s\n' "$port" "$script" | timeout 25 bash -s
  else
    printf 'URL=\nTOKEN=\n%s\n' "$script" | timeout 25 ssh -o BatchMode=yes -o ConnectTimeout=5 r2d2 bash -s
  fi
}

# Exit 11 with the reason on stderr when remote() failed with status $1.
unreachable() {
  if (($1 == 255)); then echo "ssh failed" >&2; elif (($1 == 124)); then echo "timeout" >&2; else echo "queue API error (exit $1)" >&2; fi
  exit 11
}

# The queue holds thousands of settled cards, so the runs are picked on its
# host; a run's output is cut there to its last 8192 characters.
cmd_poll() {
  local out rc=0
  out=$(remote "$(cat <<'REMOTE'
set -o pipefail
printf 'Authorization: Bearer %s' "$(cat "${TOKEN:-$HOME/.local/state/hq-dash/token}")" |
  curl -fsS -m 10 -H @- "${URL:-http://127.0.0.1:8765}/api/queue" |
  jq -c '
    # A timestamp as the server writes them (2026-12-10T21:00:05.123456+01:00) in epoch seconds.
    def epoch: (.[0:19] + "Z" | fromdateiso8601) - (.[-6:] as $z
      | if $z[0:1] == "+" or $z[0:1] == "-"
        then (($z[1:3] | tonumber) * 3600 + ($z[4:6] | tonumber) * 60) * (if $z[0:1] == "-" then -1 else 1 end)
        else 0 end);
    (.items + .gates) as $all
    | { open: [ $all[] | select(.status == "open")
          | { id, kind, title, body: (.body // ""), options: (.options // []),
              links: (.links // []), why: (.why // ""), risk: (.risk // ""),
              cwd: (.cwd // ""), command: (.command // ""), sha256: (.sha256 // ""),
              created, origin: (.for // "" | if type == "string" then . else tojson end),
              # The dry-run receipt of a command card: when its dry run passed, or why it has none.
              dry: (.dry | if type == "object" then { at, none } else null end) } ]
          | sort_by(.created),
        runs: ([ $all[] | select(.kind != "question" and .status == "approved") ] | sort_by(.approved) | reverse)
          + ([ $all[] | select(.kind != "question" and (.status == "done" or .status == "failed")
                 and (.result.at | type) == "string" and (.result.at | epoch) > now - 86400) ]
             | sort_by(.result.at | epoch) | reverse | .[:20])
          | map({ id, kind, title, risk: (.risk // ""), cwd: (.cwd // ""), command: (.command // ""),
                  status, approved: (.approved // ""),
                  result: (.result | if . == null then null else
                    (.output // "") as $o | { rc, at, cut: ($o | length > 8192), output: $o[-8192:] } end) }) }'
REMOTE
)") || rc=$?
  ((rc == 0)) || unreachable "$rc"
  out=$(jq -ce --arg host "$host" 'select((.open | type) == "array" and (.runs | type) == "array")
    | .open[].host = $host | .runs[].host = $host' <<<"$out") || { echo "bad queue reply" >&2; exit 11; }
  umask 077
  mkdir -p "$CACHE_DIR"
  printf '%s\n' "$out" >"$CACHE_DIR/poll-$host.json.tmp"
  mv "$CACHE_DIR/poll-$host.json.tmp" "$CACHE_DIR/poll-$host.json"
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
  out=$(remote "$(cat <<REMOTE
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

case ${2:-} in
poll) cmd_poll ;;
cached) cat "$CACHE_DIR/poll-$host.json" 2>/dev/null || true ;;
post) shift 2; cmd_post "$@" ;;
web) exec xdg-open "http://127.0.0.1:$port/queue" ;;
*) echo "usage: queue.sh r2d2|pneuma poll|cached|post|web" >&2; exit 12 ;;
esac
