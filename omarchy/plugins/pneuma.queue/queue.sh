#!/bin/bash
# An hq dashboard queue, on r2d2 (over ssh) or on this machine, pneuma: reads
# the open cards, sessions and plan usage, one session's last answer and one
# ask, posts an answer, a reject, a run, a message or an ask, opens the web page. The
# dashboard token is read on the queue's own host and never crosses the wire or
# appears in an argument list; r2d2's never lands on this machine.
#   queue.sh <host> poll [<etag>]       the dashboard's /api/widget reply ({"open": open cards,
#                                        oldest first, "runs": running commands, then those ended
#                                        in the last 24 h, newest first, at most 20, "sessions",
#                                        "sessionsError", "quota"), each card, run and session with
#                                        "host": <host>, and "etag": its ETag; {"unchanged":true}
#                                        when that is still <etag>; sends the desktop notices
#                                        (notify below)
#   queue.sh <host> cached              the last good `poll` reply, if any, with "seen": when a
#                                        poll last confirmed it (ms since the epoch)
#   queue.sh <host> answer <key>        {"key", "at", "text", "cut"}: session <key>'s last answer
#   queue.sh <host> post answer <id>    stdin, one line: {"option": "...", "text": "..."}
#   queue.sh <host> post reject <id>
#   queue.sh <host> post run <id> <sha256>
#   queue.sh <host> post send <key>     stdin, one line: {"id": "<message uuid>", "text": "..."}: a message
#                                        to session <key>, at most 6000 bytes; prints {"id", "state"}
#   queue.sh <host> post now <message id>     the queued message goes now, cutting the session's turn
#   queue.sh <host> post cancel <message id>  the queued message is not sent
#   queue.sh <host> ask                 stdin, one line: {"text": "...", "request": "<32 hex>"}: a new ask for the host's
#                                        super-O; {"id": "q<n>"} on stdout
#   queue.sh <host> ask <id>            that ask again, with the same text
#   queue.sh <host> asked <id>          {"text", "asked", "answers"}: the whole ask, every answer
#   queue.sh <host> web                 r2d2's page through the local forward of 8765, pneuma's on 8766
#   queue.sh <host> terminal <id> <name>  the drop-down terminal on session <id>'s tab (8 hex digits)
# Exit 0; 10 an HTTP error (answer, post, ask, asked), body {"error": ...} on stdout; 11 ssh
# or network failure, an HTTP error (poll) or a dashboard without /api/widget
# ("dashboard too old"), the reason on stderr; 12 refused here before any request.
# QUEUE_TEST_URL_<host> and QUEUE_TEST_TOKEN_FILE_<host> point that host's
# remote half at a local fake server for tests; nothing else sets them.
set -euo pipefail
export PATH=$HOME/.local/bin:$HOME/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/bin:$PATH

host=${1:-}
case $host in
r2d2) port=8765 ;;
pneuma) port=8766 ;;
*) echo "usage: queue.sh r2d2|pneuma poll|cached|answer|post|ask|asked|web|terminal" >&2; exit 12 ;;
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

# The dashboard picks the cards, runs and sessions on its own host. The ETag
# comes from the caller, which holds the reply it names: one Queue per monitor
# polls each host, so a shared one would answer 304 to a Queue that never saw
# that reply. ETAG and KEY are set in the remote script, never taken from r2d2's
# environment, and pass the checks below before they go in.
cmd_poll() {
  local etag=${1:-} out rc=0 code line tag="" body locked=true
  [[ -z $etag || $etag =~ ^[0-9a-f\"-]+$ ]] || { echo "bad etag" >&2; exit 12; }
  umask 077
  mkdir -p "$CACHE_DIR"
  # The notice lock is held from before the request to the exit, so two Queues
  # (one per monitor) write the cache and the known keys in the order they
  # fetched them, never an older reply over a newer one. The remote half does
  # not inherit it.
  exec 9>"$CACHE_DIR/notified-$host.lock"
  flock -w 10 9 || locked=false
  out=$(remote "ETAG='$etag'"$'\n'"$(cat <<'REMOTE'
set -o pipefail
printf 'Authorization: Bearer %s\n%s' "$(cat "${TOKEN:-$HOME/.local/state/hq-dash/token}")" "${ETAG:+If-None-Match: $ETAG}" |
  curl -sS -m 10 -D - -H @- "${URL:-http://127.0.0.1:8765}/api/widget"
REMOTE
)" 9>&-) || rc=$?
  ((rc == 0)) || unreachable "$rc"
  # The status line, the headers up to the blank line, then the body.
  {
    read -r _ code _
    while IFS= read -r line && [[ $line != $'\r' ]]; do
      [[ $line =~ ^[Ee][Tt][Aa][Gg]:\ *([0-9a-f\"-]+)$'\r'$ ]] && tag=${BASH_REMATCH[1]}
    done
    body=$(cat)
  } <<<"$out"
  case $code in
  200) ;;
  304) touch -c "$CACHE_DIR/poll-$host.json"; echo '{"unchanged":true}'; return ;;
  404) echo "dashboard too old" >&2; exit 11 ;;
  *) echo "queue API error (HTTP $code)" >&2; exit 11 ;;
  esac
  out=$(jq -ce --arg host "$host" --arg etag "$tag" 'select([.open, .runs, .sessions, .quota | type] == ["array", "array", "array", "array"])
    | .open[].host = $host | .runs[].host = $host | .sessions[].host = $host | .etag = $etag' <<<"$body") ||
    { echo "bad queue reply" >&2; exit 11; }
  # Each poll its own temp file: two Queues may poll at once.
  printf '%s\n' "$out" >"$CACHE_DIR/poll-$host.json.$$"
  mv "$CACHE_DIR/poll-$host.json.$$" "$CACHE_DIR/poll-$host.json"
  if $locked; then notify "$out"; else echo "notices skipped: $host's notice lock is busy" >&2; fi
  printf '%s\n' "$out"
}

# notify <poll reply>: one desktop notice for each condition in the reply that
# was not in the last one: a session at a permission prompt, a blocked session,
# sessions at the limit (one notice for all), a quota window at 90 % or more,
# an open card, a session that answered a message sent to it, an ask's new
# answer. The body is the host; the summary holds no ask, answer, title or
# message. A click on it opens the queue window with its item selected: the
# summon's payload holds only the host and a pattern-checked number or key.
# The lock and the file of the last reply's keys keep two Queues, or two polls,
# from sending one twice. With no such file (the first poll after a boot: it is
# on tmpfs) the open cards, the answered sessions and the answered asks are
# recorded without a notice. Under a test override
# only a stub in HOME is run.
notify() {
  local notifier=omarchy-notification-send known=$CACHE_DIR/notified-$host.json notices key summary open args first keep failed=() rc
  [[ -z ${!test_url:-} ]] || notifier=$HOME/.local/bin/omarchy-notification-send
  notices=$(jq -c --arg host "$host" --arg uuid "$UUID" 'def name: if (.name // "") != "" then .name else .id end;
    def session: if .key | test($uuid) then {kind: "session", host: $host, key} else null end;
    [ (.sessions[] | select(.state == "prompt") | {key: "prompt/\(.key)", summary: "\(name) waits: \(.waitingFor)", open: session}),
      (.sessions[] | select(.state == "input") | {key: "blocked/\(.key)", summary: "\(name) is blocked", open: session}),
      ([.sessions[] | select(.state == "limited")] | length | select(. > 0)
        | {key: "limited", summary: (if . == 1 then "1 session waits" else "\(.) sessions wait" end) + " at the limit", open: {kind: "sessions"}}),
      (.quota[] as $a | ["fiveHour", "5-hour"], ["sevenDay", "7-day"] | . as [$window, $label]
        | $a[$window] | select(. != null and .used >= 90)
        | {key: "quota/\($a.account)/\($window)", summary: "\($a.account): \($label) use at \(.used | floor) %", open: {kind: "sessions"}}),
      (.open[] | {key: "card/\(.id)", summary: "New \(.kind) card \(.id)",
        open: (if .id | test("^[ug][0-9]{1,9}$") then {kind: "card", host: $host, id} else null end)}),
      (.sessions[] | select(.sent.state? == "answered") | {key: "reply/\(.key)/\(.sent.id)", summary: "\(name) answered", open: session}),
      ((.asks // [])[] | select(.answered != "" and (.id | test("^q[0-9]{1,9}$")))
        | {key: "ask/\(.id)/\(.answered)", summary: "\(.id) answered", open: {kind: "ask", host: $host, id}}) ]
    # The notifier has no `--`: a summary it would take for an option (--image=...) starts with a word joiner.
    | map(.summary |= if startswith("-") then "⁠" + . else . end)' <<<"$1")
  first=false
  [[ -e $known ]] || first=true
  while IFS=$'\t' read -r key summary open; do
    args=(--app-name "hq queue" -u normal "$summary" "$host")
    [[ -z $open ]] || args+=(--exec omarchy-shell -q shell summon pneuma.queue-window "$open")
    timeout 5 "$notifier" "${args[@]}" || { rc=$?; echo "notice not sent: $key" >&2; ((rc == 124)) || failed+=("$key"); }
  done < <(jq -r --slurpfile known <(cat "$known" 2>/dev/null || echo '[]') --argjson first "$first" \
    '.[] | select(.key | IN($known[0][]) | not)
      | select($first and (.key | test("^(card|reply)/")) or (.key | startswith("ask/")) and ("asks" | IN($known[0][]) | not) | not)
      | [.key, .summary, (.open | if . == null then "" else tojson end)] | @tsv' <<<"$notices")
  # A session listing that failed or came back empty (a dashboard just
  # restarted) keeps the sessions' keys known before, so its waiting and
  # answered sessions are not announced again when it lists them.
  # The mark "asks" records that the file holds the asks' keys: answered asks a
  # reply lists to a file without it are recorded without a notice, and a
  # reply without asks keeps their keys. A notice that failed to send stays out,
  # so the next changed reply sends it again (a 304 sends no notices). One that
  # timed out goes in: its call is already on the bus, which delivers it once the
  # stalled server wakes.
  keep=$(jq '(.sessionsError // "") != "" or .sessions == []' <<<"$1")
  asks=$(jq 'has("asks")' <<<"$1")
  jq -c --slurpfile known <(cat "$known" 2>/dev/null || echo '[]') --argjson keep "$keep" --argjson asks "$asks" \
    --argjson failed "$(jq -cn '$ARGS.positional' --args "${failed[@]}")" \
    'map(.key) - $failed + (if $keep then $known[0] | map(select(test("^(prompt|blocked|reply)/") or . == "limited")) else [] end)
      + (if $asks then ["asks"] else $known[0] | map(select(startswith("ask/") or . == "asks")) end) | unique' \
    <<<"$notices" >"$known.tmp"
  mv "$known.tmp" "$known"
}

# A session key or message id: a lowercase UUID.
UUID='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'

# fetch <path?query>: the dashboard's reply to a GET of it; the caller has
# checked the query, so WHAT holds only [a-z0-9/?=-]. Exit 10 on an HTTP error.
fetch() {
  local out rc=0 code
  out=$(remote "WHAT='$1'"$'\n'"$(cat <<'REMOTE'
set -o pipefail
printf 'Authorization: Bearer %s' "$(cat "${TOKEN:-$HOME/.local/state/hq-dash/token}")" |
  curl -sS -m 10 -H @- -w '\n%{http_code}' "${URL:-http://127.0.0.1:8765}$WHAT"
REMOTE
)") || rc=$?
  ((rc == 0)) || unreachable "$rc"
  code=${out##*$'\n'}
  out=${out%$'\n'*}
  [[ $code == 200 ]] || refused "$code" "$out"
  printf '%s\n' "$out"
}

cmd_answer() {
  [[ ${1:-} =~ $UUID ]] || { echo "bad session key" >&2; exit 12; }
  fetch "/api/answer?key=$1"
}

cmd_asked() {
  [[ ${1:-} =~ ^q[0-9]{1,9}$ ]] || { echo "bad ask id" >&2; exit 12; }
  fetch "/api/ask?id=$1"
}

# Exit 10 with the server's {"error"} for HTTP status $1 and body $2 on stdout.
refused() {
  jq -c --arg code "$1" 'if type == "object" and has("error") then {error} else {error: ("HTTP " + $code)} end' <<<"$2" 2>/dev/null ||
    jq -cn --arg code "$1" '{error: ("HTTP " + $code)}'
  exit 10
}

cmd_post() {
  local route=${1:-} id=${2:-} body input path=queue/${1:-}
  case $route in
  answer | reject | run) [[ $id =~ ^[ug][0-9]{1,9}$ ]] || { echo "bad id" >&2; exit 12; } ;;
  send) [[ $id =~ $UUID ]] || { echo "bad session key" >&2; exit 12; } ;;
  now | cancel) [[ $id =~ $UUID ]] || { echo "bad message id" >&2; exit 12; } ;;
  esac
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
  send)
    IFS= read -r input
    body=$(jq -ce --arg key "$id" 'select((.id | type) == "string" and (.text | type) == "string")
      | {id, key: $key, text}' <<<"$input") || { echo "bad message input" >&2; exit 12; }
    [[ $(jq -r .id <<<"$body") =~ $UUID ]] || { echo "bad message id" >&2; exit 12; }
    (($(jq -j .text <<<"$body" | wc -c) <= 6000)) || { echo "message exceeds 6000 bytes" >&2; exit 12; }
    path=send
    ;;
  now | cancel)
    body=$(jq -cn --arg id "$id" '{id: $id}')
    path=send/$route
    ;;
  *) echo "unknown post route" >&2; exit 12 ;;
  esac
  send "/api/$path" "$body"
}

# The dashboard keeps an ask of at most 8000 bytes in UTF-8, in a request of at
# most 8192: the text as jq escapes it, in {"text":"...","request":"..."}. The
# request id, 32 lowercase hex the app draws once per ask, makes a retry return
# the first ask instead of a second one.
cmd_ask() {
  local id=${1:-} input body size
  if [[ -n $id ]]; then
    [[ $id =~ ^q[0-9]{1,9}$ ]] || { echo "bad ask id" >&2; exit 12; }
    body=$(jq -cn --arg id "$id" '{id: $id}')
  else
    IFS= read -r input || true
    body=$(jq -ce 'select((.text | type) == "string" and (.request | type) == "string" and (.request | test("^[0-9a-f]{32}$"))) | {text, request}' <<<"$input" 2>/dev/null) ||
      { echo "bad ask input" >&2; exit 12; }
    jq -e '.text | test("\\S")' <<<"$body" >/dev/null || { echo "an ask needs text" >&2; exit 12; }
    size=$(jq -j .text <<<"$body" | wc -c)
    ((size <= 8000)) || { echo "ask too long: the text is $size bytes, limit 8000" >&2; exit 12; }
    size=$(printf %s "$body" | wc -c)
    ((size <= 8192)) || { echo "ask too long: the request is $size bytes, limit 8192" >&2; exit 12; }
  fi
  send /api/ask "$body"
}

# send <path> <body>: the dashboard's reply to a POST of the body; exit 10 on
# an HTTP error. The path is one of seven literals, the base64 is
# [A-Za-z0-9+/=]: nothing else is interpolated into the script.
send() {
  local out rc=0 code
  out=$(remote "$(cat <<REMOTE
set -o pipefail
printf %s '$(printf %s "$2" | base64 -w0)' | base64 -d |
  curl -sS -m 20 -H @<(printf 'Authorization: Bearer %s' "\$(cat "\${TOKEN:-\$HOME/.local/state/hq-dash/token}")") \\
    -H 'Content-Type: application/json' -H "Origin: \${URL:-http://127.0.0.1:8765}" --data-binary @- -w '\n%{http_code}' \\
    "\${URL:-http://127.0.0.1:8765}$1"
REMOTE
)") || rc=$?
  ((rc == 0)) || unreachable "$rc"
  code=${out##*$'\n'}
  out=${out%$'\n'*}
  [[ $code == 2?? ]] || refused "$code" "$out"
  printf '%s\n' "$out"
}

# The drop-down terminal brought up on session <id>'s tab, through the older
# widget's two scripts; the name only labels a tab. Under a test override, stubs in HOME.
cmd_terminal() {
  [[ ${1:-} =~ ^[0-9a-f]{8}$ ]] || { echo "bad session id" >&2; exit 12; }
  local hypr=$HOME/.config/hypr/bin zellij=$HOME/.config/zellij/scripts
  [[ -z ${!test_url:-} ]] || hypr=$HOME/.local/bin zellij=$HOME/.local/bin
  timeout 10 "$hypr/agents-dropdown" show
  timeout 10 "$zellij/agent-board" open "$host/$1" "${2:-$1}"
}

case ${2:-} in
poll) cmd_poll "${3:-}" ;;
cached) [[ ! -f $CACHE_DIR/poll-$host.json ]] ||
  jq -c --argjson seen "$(date -r "$CACHE_DIR/poll-$host.json" +%s%3N)" '.seen = $seen' "$CACHE_DIR/poll-$host.json" ;;
answer) cmd_answer "${3:-}" ;;
post) shift 2; cmd_post "$@" ;;
ask) cmd_ask "${3:-}" ;;
asked) cmd_asked "${3:-}" ;;
web) exec xdg-open "http://127.0.0.1:$port/queue" ;;
terminal) cmd_terminal "${3:-}" "${4:-}" ;;
*) echo "usage: queue.sh r2d2|pneuma poll|cached|answer|post|ask|asked|web|terminal" >&2; exit 12 ;;
esac
