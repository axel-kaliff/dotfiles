#!/bin/bash
# A real hq dashboard's POST header rules: queue.sh's posts pass them, and a
# POST without Origin is refused, by curl and by a queue.sh copy with its Origin
# header taken out (the fake once accepted that, and the bug shipped).
source "$(dirname "$0")/lib.sh"
real r2d2
seed r2d2 r2d2.json
U=${URL[r2d2]}
# raw <id> <curl header args...>: a reject of that card with the token, printing body and code.
raw() {
  local id=$1
  shift
  curl -sS -m 5 -H @<(printf 'Authorization: Bearer %s' "$(cat "${TOKEN[r2d2]}")") "$@" \
    --data-binary "{\"id\":\"$id\"}" -w ' %{http_code}' "$U/api/queue/reject"
}
echo "## POST header rules on a real dashboard ($U)"

out=$(q r2d2 post answer u3001 <<<'{"option":"Teal (recommended)","text":""}')
check "queue.sh post answer: exit 0, answered" "$? $out $(status r2d2 u3001)" '0 {"status": "answered"} answered'
out=$(q r2d2 post reject u3003)
check "queue.sh post reject: exit 0, rejected" "$? $out $(status r2d2 u3003)" '0 {"status": "rejected"} rejected'
out=$(q r2d2 post run u3004 "$(sha r2d2.json u3004)")
check "queue.sh post run: exit 0, approved" "$? $out" '0 {"status": "approved"}'

check "curl without Origin: 403 forbidden origin" "$(raw u3005 -H 'Content-Type: application/json')" '{"error": "forbidden origin"} 403'
check "curl with a foreign Origin: 403 forbidden origin" "$(raw u3005 -H 'Content-Type: application/json' -H 'Origin: http://example.invalid')" '{"error": "forbidden origin"} 403'
check "curl with Sec-Fetch-Site cross-site: 403 forbidden fetch site" "$(raw u3005 -H 'Content-Type: application/json' -H "Origin: $U" -H 'Sec-Fetch-Site: cross-site')" '{"error": "forbidden fetch site"} 403'
check "curl with Content-Type text/plain: 415" "$(raw u3005 -H 'Content-Type: text/plain' -H "Origin: $U" | grep -o '[0-9]*$')" 415
check "  none of them settled the card" "$(status r2d2 u3005)" open
check "curl with Sec-Fetch-Site same-origin and the right headers: 200" "$(raw u3005 -H 'Content-Type: application/json' -H "Origin: $U" -H 'Sec-Fetch-Site: same-origin')" '{"status": "rejected"} 200'

# queue.sh as it would be with the Origin header taken out of its post.
mkdir -p "$T/no-origin"
sed 's/ -H "Origin: [^"]*"//' "$PLUGIN/queue.sh" >"$T/no-origin/queue.sh"
chmod +x "$T/no-origin/queue.sh"
check "the copy differs from queue.sh in one line, and names no Origin" \
  "$(diff "$PLUGIN/queue.sh" "$T/no-origin/queue.sh" | grep -c '^<') $(grep -c Origin "$T/no-origin/queue.sh")" "1 0"
out=$(env HOME="$T/home" XDG_RUNTIME_DIR="$T/run" QUEUE_TEST_URL_r2d2="$U" QUEUE_TEST_TOKEN_FILE_r2d2="${TOKEN[r2d2]}" \
  timeout 40 "$T/no-origin/queue.sh" r2d2 post reject u3006)
check "queue.sh without Origin: refused, exit 10, forbidden origin" "$? $out" '10 {"error":"forbidden origin"}'
check "  and the card is still open" "$(status r2d2 u3006)" open
finish "header rules"
