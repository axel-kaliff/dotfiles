#!/bin/bash
# The fake against a real hq dashboard: the same requests, in the same order,
# to both, each loaded with the same cards; a status code that differs fails.
source "$(dirname "$0")/lib.sh"
fake fake
real real
seed fake r2d2.json
seed real r2d2.json
echo "## Contract: fake ${URL[fake]} against real ${URL[real]}"

# send <server> <method> <path> <body> [option...]: the status code; the reply
# goes to $T/said. By default a request carries the server's token, and a POST
# its Origin and Content-Type; the options take one out (-auth, -origin) or set
# it (origin=, type=, site=, host=, token=, etag= for If-None-Match); `match`
# sends the ETag that server gives its widget reply now.
send() {
  local server=$1 method=$2 path=$3 body=$4 token origin type site host etag option args=()
  shift 4
  token=$(cat "${TOKEN[$server]}") origin=${URL[$server]} type=application/json site="" host="" etag=""
  for option in "$@"; do
    case $option in
    -auth) token="" ;;
    -origin) origin="" ;;
    match) etag=$(curl -sS -m 10 -D - -o /dev/null -H @<(printf 'Authorization: Bearer %s' "$token") "${URL[$server]}/api/widget" | tr -d '\r' | sed -n 's/^[Ee][Tt][Aa][Gg]: //p') ;;
    origin=* | type=* | site=* | host=* | token=* | etag=*) printf -v "${option%%=*}" %s "${option#*=}" ;;
    esac
  done
  [[ -n $host ]] && args+=(-H "Host: $host")
  [[ -n $etag ]] && args+=(-H "If-None-Match: $etag")
  if [[ $method == POST ]]; then
    [[ -n $origin ]] && args+=(-H "Origin: $origin")
    [[ -n $site ]] && args+=(-H "Sec-Fetch-Site: $site")
    args+=(-H "Content-Type: $type" --data-binary @-)
  fi
  printf %s "$body" | curl -sS -m 10 -o "$T/said" -w '%{http_code}' -X "$method" \
    -H @<([[ -n $token ]] && printf 'Authorization: Bearer %s' "$token") "${args[@]}" "${URL[$server]}$path"
}
# same <description> <send args...>: the request to the fake, then to the real dashboard.
same() {
  local label=$1 fake real
  shift
  fake=$(send fake "$@")
  real=$(send real "$@")
  check "$label: fake $fake, real $real" "$fake" "$real"
}
# said <description> <send args...>: as same, but the reply's error or state must match too.
said() {
  local label=$1 fake real
  shift
  fake="$(send fake "$@") $(jq -r '.error // .state' "$T/said")"
  real="$(send real "$@") $(jq -r '.error // .state' "$T/said")"
  check "$label: fake $fake, real $real" "$fake" "$real"
}
answer() { printf '{"id":"%s","option":"%s","text":"%s"}' "$1" "$2" "${3:-}"; }

# The real dashboard's plan-usage reader looks for logins under its HOME: there
# it finds none, so it reads no credentials file and asks no usage endpoint.
# Each account as account:error ("read" for a good read), once one is listed.
accounts() {
  local out=""
  for _ in $(seq 60); do
    out=$(curl -sS -m 10 -H @<(printf 'Authorization: Bearer %s' "$(cat "${TOKEN[real]}")") "${URL[real]}/api/widget" |
      jq -c '[.quota[] | .account + ":" + (.error // "read")]')
    [[ $out != "[]" ]] && break
    sleep 0.25
  done
  echo "$out"
}
check "the real dashboard's usage reader finds no login under its HOME" "$(accounts)" '["default:unreadable"]'

same "GET the queue" GET /api/queue ""
same "GET without a token" GET /api/queue "" -auth
same "GET with a wrong token" GET /api/queue "" token=wrong
same "GET an unknown API path" GET /api/nope ""
same "GET with a foreign Host" GET /api/queue "" host=example.invalid
same "POST answer" POST /api/queue/answer "$(answer u3001 'Teal (recommended)')"
same "POST answer again" POST /api/queue/answer "$(answer u3001 'Teal (recommended)')"
same "POST answer, an option the card lacks" POST /api/queue/answer "$(answer u3002 Nope)"
same "POST answer, no option and no text" POST /api/queue/answer "$(answer u3002 '')"
same "POST answer, no option and only spaces" POST /api/queue/answer "$(answer u3002 '' "   ")"
same "POST answer, an extra field" POST /api/queue/answer '{"id":"u3002","option":"","text":"x","more":1}'
same "POST answer, a bad id" POST /api/queue/answer "$(answer x1 '' text)"
same "POST reject a question" POST /api/queue/reject '{"id":"u3002"}'
same "POST reject an unknown card" POST /api/queue/reject '{"id":"u999999"}'
same "POST reject" POST /api/queue/reject '{"id":"u3003"}'
same "POST run with a wrong sha256" POST /api/queue/run "{\"id\":\"u3004\",\"sha256\":\"$(sha r2d2.json u3003)\"}"
same "POST run" POST /api/queue/run "{\"id\":\"u3004\",\"sha256\":\"$(sha r2d2.json u3004)\"}"
same "POST run again" POST /api/queue/run "{\"id\":\"u3004\",\"sha256\":\"$(sha r2d2.json u3004)\"}"
same "POST without Origin" POST /api/queue/reject '{"id":"u3005"}' -origin
same "POST with a foreign Origin" POST /api/queue/reject '{"id":"u3005"}' origin=http://example.invalid
same "POST with a foreign Host" POST /api/queue/reject '{"id":"u3005"}' host=example.invalid
same "POST with Sec-Fetch-Site cross-site" POST /api/queue/reject '{"id":"u3005"}' site=cross-site
same "POST with Content-Type text/plain" POST /api/queue/reject '{"id":"u3005"}' type=text/plain
same "POST without a token" POST /api/queue/reject '{"id":"u3005"}' -auth
same "POST without a token or Origin" POST /api/queue/reject '{"id":"u3005"}' -auth -origin
same "POST a body over 8192 bytes" POST /api/queue/answer "$(answer u3002 '' "$(head -c 9000 /dev/zero | tr '\0' x)")"
same "POST invalid JSON" POST /api/queue/reject '{"id":'
same "POST an unknown route" POST /api/queue/nope '{"id":"u3005"}'

# The widget's two routes, each compared once the installed hq serves it.
if [[ $(send real GET /api/widget "") == 404 ]]; then
  echo "  SKIP  /api/widget: the installed hq ($HOME/.local/bin/hq) does not serve it yet"
else
  seed fake r2d2.json
  seed real r2d2.json
  same "GET the widget" GET /api/widget ""
  same "GET the widget without a token" GET /api/widget "" -auth
  same "GET the widget with its current ETag" GET /api/widget "" match
  same "GET the widget with its current ETag, without a token" GET /api/widget "" match -auth
  same "GET the widget with another ETag" GET /api/widget "" 'etag="0123456789abcdef"'
  # widget <server>: its cards and runs.
  widget() { curl -fsS -m 10 -H @<(printf 'Authorization: Bearer %s' "$(cat "${TOKEN[$1]}")") "${URL[$1]}/api/widget" | jq -cS '{open, runs}'; }
  for fixture in r2d2.json dry.json; do
    seed fake $fixture
    seed real $fixture
    check "$fixture: the widget's cards and runs, fake against real" "$(widget fake)" "$(widget real)"
  done
fi
if [[ $(send real GET "/api/answer?key=nope" "") == 404 ]]; then
  echo "  SKIP  /api/answer: the installed hq ($HOME/.local/bin/hq) does not serve it yet"
else
  key=00000000-0000-4000-8000-000000000001
  answer_file fake $key "Sample answer title"
  answer_file real $key "Sample answer title"
  same "GET an answer" GET "/api/answer?key=$key" ""
  same "GET an answer without a token" GET "/api/answer?key=$key" "" -auth
  same "GET an answer, a key that is not a UUID" GET "/api/answer?key=nope" ""
  same "GET an answer, an uppercase key" GET "/api/answer?key=00000000-0000-4000-8000-00000000000A" ""
  same "GET an answer, two keys" GET "/api/answer?key=$key&key=$key" ""
  same "GET an answer, no key" GET /api/answer ""
  same "GET an answer, none captured" GET "/api/answer?key=00000000-0000-4000-8000-000000000002" ""
  # The reason the reader shows when an answer cannot be read.
  reason() { curl -sS -m 10 -H @<(printf 'Authorization: Bearer %s' "$(cat "${TOKEN[$1]}")") "${URL[$1]}$2" | jq -c .; }
  check "GET an answer, none captured: the same error, fake against real" \
    "$(reason fake "/api/answer?key=00000000-0000-4000-8000-000000000002")" "$(reason real "/api/answer?key=00000000-0000-4000-8000-000000000002")"
fi
# The message routes, compared once the installed hq serves them. Both servers
# list sample-lane, a background session alive in a turn, and sample-term, a
# terminal one; the real dashboard's claude is lib.sh's stub, so nothing is
# delivered and a message stays queued.
if [[ $(send real POST /api/send '{}') == 404 ]]; then
  echo "  SKIP  /api/send, /api/send/now, /api/send/cancel: the installed hq ($HOME/.local/bin/hq) does not serve them yet"
else
  K1=00000000-0000-4000-8000-000000000001 K2=00000000-0000-4000-8000-000000000002 K9=00000000-0000-4000-8000-000000000009
  M1=00000000-0000-4000-8000-00000000a001 M2=00000000-0000-4000-8000-00000000a002 M9=00000000-0000-4000-8000-00000000a009
  sleep 600 &
  PIDS+=("$!")
  jq -n --arg k1 $K1 --arg k2 $K2 --argjson pid "$!" '[
    {sessionId: $k1, id: "00000001", name: "sample-lane", kind: "background", pid: $pid, status: "busy"},
    {sessionId: $k2, id: "00000002", name: "sample-term", kind: "interactive", pid: $pid, status: "idle"}]' >"$T/rows.json"
  stop real
  real real "$T/rows.json"
  seed fake send.json
  for _ in $(seq 40); do
    [[ $(curl -sS -m 10 -H @<(printf 'Authorization: Bearer %s' "$(cat "${TOKEN[real]}")") "${URL[real]}/api/widget" | jq '.sessions | length') == 2 ]] && break
    sleep 0.25
  done
  message() { jq -cn --arg id "$1" --arg key "$2" --arg text "$3" '{id: $id, key: $key, text: $text}'; }
  said "POST send to a session neither lists" POST /api/send "$(message $M1 $K9 hello)"
  said "POST send to a terminal session" POST /api/send "$(message $M1 $K2 hello)"
  said "POST send, an extra field" POST /api/send "{\"id\":\"$M1\",\"key\":\"$K1\",\"text\":\"x\",\"more\":1}"
  said "POST send, no text" POST /api/send "{\"id\":\"$M1\",\"key\":\"$K1\"}"
  said "POST send, text not a string" POST /api/send "{\"id\":\"$M1\",\"key\":\"$K1\",\"text\":5}"
  said "POST send, an id that is not a UUID" POST /api/send "$(message nope $K1 hello)"
  said "POST send, an uppercase key" POST /api/send "$(message $M1 00000000-0000-4000-8000-00000000000A hello)"
  said "POST send, empty text" POST /api/send "$(message $M1 $K1 "")"
  said "POST send, only spaces" POST /api/send "$(message $M1 $K1 "   ")"
  said "POST send, 6001 bytes" POST /api/send "$(message $M1 $K1 "$(head -c 6001 /dev/zero | tr '\0' x)")"
  said "POST send, a zero-width space" POST /api/send "$(message $M1 $K1 $'a\u200bb')"
  said "POST send, newline and tab" POST /api/send "$(message $M1 $K1 $'a\n\tb')"
  said "POST send again" POST /api/send "$(message $M1 $K1 $'a\n\tb')"
  said "POST send, its id with other text" POST /api/send "$(message $M1 $K1 other)"
  said "POST send, another message to the same session" POST /api/send "$(message $M2 $K1 hello)"
  said "POST now, a message neither has" POST /api/send/now "{\"id\":\"$M9\"}"
  said "POST now, an extra field" POST /api/send/now "{\"id\":\"$M1\",\"more\":1}"
  said "POST cancel, an id that is not a UUID" POST /api/send/cancel '{"id":"nope"}'
  said "POST cancel" POST /api/send/cancel "{\"id\":\"$M1\"}"
  said "POST cancel again" POST /api/send/cancel "{\"id\":\"$M1\"}"
  said "POST now on a cancelled message" POST /api/send/now "{\"id\":\"$M1\"}"
  said "POST send after the cancel" POST /api/send "$(message $M2 $K1 hello)"
  said "POST now" POST /api/send/now "{\"id\":\"$M2\"}"
  for path in /api/send /api/send/now /api/send/cancel; do
    same "POST $path without a token" POST $path "{\"id\":\"$M9\"}" -auth
    same "POST $path without Origin" POST $path "{\"id\":\"$M9\"}" -origin
    same "POST $path with Content-Type text/plain" POST $path "{\"id\":\"$M9\"}" type=text/plain
    same "POST $path, invalid JSON" POST $path '{"id":'
  done
fi
finish "contract"
