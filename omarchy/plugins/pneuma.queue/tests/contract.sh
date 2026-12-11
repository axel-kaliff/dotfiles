#!/bin/bash
# The fake against a real hq dashboard: the same requests, in the same order,
# to both, each loaded with the same cards; a status code that differs fails.
source "$(dirname "$0")/lib.sh"
fake fake
real real
seed fake r2d2.json
seed real r2d2.json
echo "## Contract: fake ${URL[fake]} against real ${URL[real]}"

# send <server> <method> <path> <body> [option...]: the status code. By default a
# request carries the server's token, and a POST its Origin and Content-Type;
# the options take one out (-auth, -origin) or set it (origin=, type=, site=,
# host=, token=).
send() {
  local server=$1 method=$2 path=$3 body=$4 token origin type site host option args=()
  shift 4
  token=$(cat "${TOKEN[$server]}") origin=${URL[$server]} type=application/json site="" host=""
  for option in "$@"; do
    case $option in
    -auth) token="" ;;
    -origin) origin="" ;;
    origin=* | type=* | site=* | host=* | token=*) printf -v "${option%%=*}" %s "${option#*=}" ;;
    esac
  done
  [[ -n $host ]] && args+=(-H "Host: $host")
  if [[ $method == POST ]]; then
    [[ -n $origin ]] && args+=(-H "Origin: $origin")
    [[ -n $site ]] && args+=(-H "Sec-Fetch-Site: $site")
    args+=(-H "Content-Type: $type" --data-binary @-)
  fi
  printf %s "$body" | curl -sS -m 10 -o /dev/null -w '%{http_code}' -X "$method" \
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
answer() { printf '{"id":"%s","option":"%s","text":"%s"}' "$1" "$2" "${3:-}"; }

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
finish "contract"
