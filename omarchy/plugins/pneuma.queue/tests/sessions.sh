#!/bin/bash
# queue.sh poll and answer against the fake's /api/widget and /api/answer (the
# installed hq may serve neither yet; contract.sh holds the fake to it once it
# does): the reply with the host on every card, run and session, an unchanged
# queue as {"unchanged":true}, one session's answer, the refusals made before
# any request, and a dashboard too old for the widget.
source "$(dirname "$0")/lib.sh"
fake r2d2
seed r2d2 sessions.json
F=${STORE[r2d2]}
K1=00000000-0000-4000-8000-000000000001
gets() { grep -c . "$F/gets.log"; }
echo "## Sessions: queue.sh against the fake (${URL[r2d2]})"

echo "## 1. poll"
o=$(q r2d2 poll)
check "exit 0" "$?" 0
check "the reply's keys" "$(jq -c keys <<<"$o")" '["etag","open","quota","runs","sessions","sessionsError"]'
check "every card, run and session has host r2d2" "$(jq -c '[.open[].host, .runs[].host, .sessions[].host] | unique' <<<"$o") $(jq '.open + .runs + .sessions | length' <<<"$o")" '["r2d2"] 9'
check "the sessions as the server sent them, plus host" "$(jq -cS '[.sessions[] | del(.host)]' <<<"$o")" "$(jq -cS .sessions "$F/sessions.json")"
check "quota as the server sent it, without host" "$(jq -cS .quota <<<"$o")" "$(jq -cS .quota "$F/sessions.json")"
check "sessionsError null" "$(jq -c .sessionsError <<<"$o")" null
check "the ETag the server sent" "$(jq -r .etag <<<"$o")" "$(curl -sS -m 5 -D - -o /dev/null -H @<(printf 'Authorization: Bearer %s' "$(cat "${TOKEN[r2d2]}")") "${URL[r2d2]}/api/widget" | tr -d '\r' | sed -n 's/^ETag: //p')"
vary r2d2 sessions.json '.sessionsError = "claude agents failed"'
check "a failed session listing: sessionsError says so" "$(q r2d2 poll | jq -r .sessionsError)" "claude agents failed"
vary r2d2 sessions.json '.gates = [.items[0] | .id = "g1" | .kind = "gate" | .created = null]'
check "a gate with no created time: first, as sort_by(.created) put null" "$(q r2d2 poll | jq -c '[.open[].id]')" '["g1","u4001","u4002"]'
seed r2d2 sessions.json

echo "## 2. an unchanged queue"
o=$(q r2d2 poll)
etag=$(jq -r .etag <<<"$o")
touch -d @1765400000 "$T/run/pneuma-queue-test/poll-r2d2.json"
check "cached: the last 200, and seen, the cache's mtime in ms" "$(q r2d2 cached | jq -c --argjson o "$o" '[del(.seen) == $o, .seen]')" '[true,1765400000000]'
check "poll with the reply's ETag: {\"unchanged\":true}" "$(q r2d2 poll "$etag")" '{"unchanged":true}'
check "  the server answered 304 to that ETag" "$(tail -1 "$F/gets.log" | jq -r --arg e "$etag" '"\(.status) \(.if_none_match == $e)"')" "304 true"
check "  the cache still holds the last 200, seen now" "$(q r2d2 cached | jq -c --argjson o "$o" --argjson now "$(date +%s%3N)" '[del(.seen) == $o, $now - .seen < 5000]')" '[true,true]'
check "poll without an ETag: the whole reply" "$(q r2d2 poll | jq -c '[.open[].id]')" '["u4001","u4002"]'
q r2d2 post reject u4002 >/dev/null
check "after a change, poll with the old ETag: the new reply" "$(q r2d2 poll "$etag" | jq -c '[.open[].id]')" '["u4001"]'
seed r2d2 sessions.json

echo "## 3. answer"
answer_file r2d2 $K1 $'Sample answer title\nThe second line of the sample answer.'
o=$(q r2d2 answer $K1)
check "exit 0" "$?" 0
check "  the session's answer" "$(jq -c '[.key, .text, .cut]' <<<"$o")" "[\"$K1\",\"Sample answer title\\nThe second line of the sample answer.\",false]"
o=$(q r2d2 answer 00000000-0000-4000-8000-000000000009)
check "a session without an answer: exit 10, the server's error" "$? $o" '10 {"error":"answer not found"}'

echo "## 4. refused here, before any request"
n=$(gets)
for key in "" nope 00000000-0000-4000-8000-00000000000A "${K1:0:35}" "${K1}0" "$K1'" "$K1 x" '$(id)'; do
  q r2d2 answer "$key" >/dev/null 2>&1
  check "answer '$key': exit 12" "$?" 12
done
for etag in x 'W/"00ff"' "\"00ff\"'" '$(id)' '"00ff" x'; do
  q r2d2 poll "$etag" >/dev/null 2>&1
  check "poll with ETag '$etag': exit 12" "$?" 12
done
check "  none of them reached the server" "$(gets)" "$n"

echo "## 5. a dashboard without the widget's route, and other errors"
o=$(q r2d2 poll)
echo old >"$F/mode"
q r2d2 poll >/dev/null 2>"$T/err"
check "no /api/widget (404): exit 11, dashboard too old" "$? $(tail -1 "$T/err")" "11 dashboard too old"
check "  the cache still holds the last good poll" "$(q r2d2 cached | jq -c 'del(.seen)')" "$(jq -c . <<<"$o")"
echo get-fail >"$F/mode"
q r2d2 poll >/dev/null 2>"$T/err"
check "a 502: exit 11 and the status" "$? $(tail -1 "$T/err")" "11 queue API error (HTTP 502)"
echo ok >"$F/mode"
check "a wrong token (401): exit 11 and the status" "$(env HOME="$T/home" XDG_RUNTIME_DIR="$T/run" PATH="$T/home/.local/bin:$PATH" QUEUE_TEST_URL_r2d2="${URL[r2d2]}" QUEUE_TEST_TOKEN_FILE_r2d2=/dev/null timeout 40 "$PLUGIN/queue.sh" r2d2 poll 2>&1 >/dev/null; echo "exit $?")" "queue API error (HTTP 401)
exit 11"
finish "sessions (queue.sh)"
