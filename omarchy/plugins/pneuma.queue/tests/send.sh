#!/bin/bash
# queue.sh post send, now and cancel against the fake (the installed hq may not
# serve them yet; contract.sh holds the fake to it once it does): a message
# arrives byte for byte, the same id twice is one message, now and cancel act
# on a queued one only; the dashboard's refusals come back with their reason,
# and the ones made here come before any request. Against a real dashboard,
# once the installed hq serves /api/send: the same id twice leaves one record.
source "$(dirname "$0")/lib.sh"
fake r2d2
seed r2d2 send.json
F=${STORE[r2d2]}
K1=00000000-0000-4000-8000-000000000001 K2=00000000-0000-4000-8000-000000000002
K3=00000000-0000-4000-8000-000000000003 K4=00000000-0000-4000-8000-000000000004
K5=00000000-0000-4000-8000-000000000005 K9=00000000-0000-4000-8000-000000000009
M1=00000000-0000-4000-8000-00000000a001 M2=00000000-0000-4000-8000-00000000a002
M3=00000000-0000-4000-8000-00000000a003 M9=00000000-0000-4000-8000-00000000a009
posts() { grep -c . "$F/posts.log" 2>/dev/null || echo 0; }
msg() { jq -cn --arg id "$1" --arg text "$2" '{id: $id, text: $text}'; }
records() { find "$F/sends" -name '[0-9a-f]*.json' | wc -l; }
field() { jq -j "$2" "$F/sends/$1.json"; }
echo "## Messages: queue.sh against the fake (${URL[r2d2]})"

echo "## 1. a message"
TEXT=$'--help /clear !ls $(id) `id` \'single\' "double" \\back\\slash ; rm x\n\tsecond line ✓ 日本'
o=$(q r2d2 post send $K1 <<<"$(msg $M1 "$TEXT")")
check "exit 0, the dashboard's reply" "$? $o" "0 {\"id\": \"$M1\", \"state\": \"queued\"}"
check "  the message as written, byte for byte, for its session" "$([[ $(field $M1 .text) == "$TEXT" ]] && echo same) $(field $M1 .key)" "same $K1"
o=$(q r2d2 post send $K1 <<<"$(msg $M1 "$TEXT")")
check "the same message again: exit 0, its state, still one message" "$? $o $(records)" "0 {\"id\": \"$M1\", \"state\": \"queued\"} 1"

echo "## 2. refused by the dashboard: exit 10 and its reason"
said() { local o; o=$(q r2d2 post send "$1" <<<"$(msg "$2" "$3")"); echo "$? $o"; }
check "a session this host does not list" "$(said $K9 $M2 hello)" '10 {"error":"no such session on this host"}'
check "a terminal session" "$(said $K2 $M2 hello)" '10 {"error":"terminal session: type in its terminal"}'
check "a session with a message waiting" "$(said $K1 $M2 hello)" '10 {"error":"another message is waiting for this session"}'
check "the id of a sent message, other text" "$(said $K1 $M1 hello)" '10 {"error":"message id already used"}'
check "the id of a sent message, another session" "$(said $K5 $M1 "$TEXT")" '10 {"error":"message id already used"}'
check "a session at the limit, with its reset" "$(said $K3 $M2 hello)" "10 {\"error\":\"at the usage limit until $(date -d 2026-12-11T15:20:00Z +%H:%M)\"}"
check "a session at the limit, no reset known" "$(said $K4 $M2 hello)" '10 {"error":"at the usage limit"}'
check "only spaces" "$(said $K5 $M2 '   ')" '10 {"error":"message is empty"}'
check "a zero-width space" "$(said $K5 $M2 $'a​b')" '10 {"error":"message holds hidden characters"}'
check "an escape character" "$(said $K5 $M2 $'a\x1b[31mb')" '10 {"error":"message holds hidden characters"}'
check "  none of them made a message" "$(records)" 1
check "6000 bytes: sent" "$(said $K5 $M2 "$(printf '✓%.0s' $(seq 2000))" | cut -d' ' -f1) $(field $M2 .text | wc -c)" "0 6000"

echo "## 3. refused here, before any request: exit 12"
n=$(posts)
for key in "" nope 00000000-0000-4000-8000-00000000000A "${K1:0:35}" "${K1}0" "$K1'" "$K1 x" '$(id)'; do
  q r2d2 post send "$key" <<<"$(msg $M3 hello)" >/dev/null 2>&1
  check "session key '$key'" "$?" 12
done
for id in "" nope 00000000-0000-4000-8000-00000000a00A '$(id)'; do
  q r2d2 post send $K1 <<<"$(msg "$id" hello)" >/dev/null 2>&1
  check "message id '$id'" "$?" 12
done
for input in "" "not json" "{\"id\":\"$M3\"}" "{\"id\":\"$M3\",\"text\":5}" '{"text":"hello"}' "[\"$M3\",\"hello\"]"; do
  q r2d2 post send $K1 <<<"$input" >/dev/null 2>&1
  check "input '$input'" "$?" 12
done
q r2d2 post send $K1 <<<"$(msg $M3 "$(head -c 6001 /dev/zero | tr '\0' x)")" >/dev/null 2>"$T/err"
check "6001 bytes: exit 12, the limit named" "$? $(tail -1 "$T/err")" "12 message exceeds 6000 bytes"
q r2d2 post send $K1 <<<"$(msg $M3 "x$(printf '✓%.0s' $(seq 2000))")" >/dev/null 2>&1
check "2000 three-byte characters and one more byte" "$?" 12
for verb in now cancel; do
  for id in "" nope "$K1'" '$(id)'; do
    q r2d2 post $verb "$id" >/dev/null 2>&1
    check "$verb '$id'" "$?" 12
  done
done
check "  none of them reached the server" "$(posts)" "$n"

echo "## 4. now and cancel"
o=$(q r2d2 post now $M1)
check "now: exit 0, still queued, marked to go now" "$? $o $(field $M1 .now)" "0 {\"id\": \"$M1\", \"state\": \"queued\"} true"
o=$(q r2d2 post cancel $M1)
check "cancel: exit 0, cancelled" "$? $o $(field $M1 .state)" "0 {\"id\": \"$M1\", \"state\": \"cancelled\"} cancelled"
o=$(q r2d2 post cancel $M1)
check "cancel again: exit 10, not queued" "$? $o" '10 {"error":"not queued"}'
o=$(q r2d2 post now $M1)
check "now on a cancelled message: exit 10, not queued" "$? $o" '10 {"error":"not queued"}'
o=$(q r2d2 post now $M9)
check "now on a message the dashboard does not have: exit 10, not queued" "$? $o" '10 {"error":"not queued"}'
o=$(q r2d2 post send $K1 <<<"$(msg $M3 "a new message")")
check "the session takes a new message after the cancel" "$? $o" "0 {\"id\": \"$M3\", \"state\": \"queued\"}"

echo "## 5. a real dashboard"
stop r2d2
sleep 600 &
PIDS+=("$!")
jq -n --arg key $K1 --argjson pid "$!" '[{sessionId: $key, id: "00000001", name: "sample-lane", kind: "background", pid: $pid, status: "busy"}]' >"$T/rows.json"
real r2d2 "$T/rows.json"
if [[ $(curl -sS -m 10 -o /dev/null -w '%{http_code}' -H @<(printf 'Authorization: Bearer %s' "$(cat "${TOKEN[r2d2]}")") \
  -H "Origin: ${URL[r2d2]}" -H 'Content-Type: application/json' --data-binary '{}' "${URL[r2d2]}/api/send") == 404 ]]; then
  echo "  SKIP  the same id twice on a real dashboard: the installed hq ($HOME/.local/bin/hq) does not serve /api/send yet"
else
  for _ in $(seq 40); do
    [[ $(curl -sS -m 10 -H @<(printf 'Authorization: Bearer %s' "$(cat "${TOKEN[r2d2]}")") "${URL[r2d2]}/api/widget" | jq '.sessions | length') == 1 ]] && break
    sleep 0.25
  done
  q r2d2 post send $K1 <<<"$(msg $M1 hello)" >/dev/null
  o=$(q r2d2 post send $K1 <<<"$(msg $M1 hello)")
  check "the same id twice: exit 0, one record in its state dir" "$? $(find "$T/r2d2/state/hq/sends" -name '*.json' | wc -l)" "0 1"
fi
finish "messages (queue.sh)"
