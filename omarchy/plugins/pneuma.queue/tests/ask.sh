#!/bin/bash
# queue.sh ask, ask <id> and asked <id> against the fake's /api/ask (contract.sh
# holds the fake to the installed hq): a new ask and its id, a retry with its
# request id that returns that id, the same ask again, one whole record with its
# answers, and the asks in the poll with the O's status line; the
# refusals made here before any request (a bad id, no text, a text or a
# request over the dashboard's limits, with the numbers) and the server's own
# (400, 404, 413) with their reasons; the token and the text in no process's
# arguments; and a dashboard whose reply has no asks still polls.
source "$(dirname "$0")/lib.sh"
fake pneuma
seed pneuma asks.json
F=${STORE[pneuma]}
count() { if [[ -f $1 ]]; then grep -c . "$1"; else echo 0; fi; }
requests() { echo "$(count "$F/posts.log") posts, $(count "$F/gets.log") gets"; }
# ask <text> [<request id>]: a new ask, with a fresh request id unless given.
ask() { q pneuma ask <<<"$(jq -cn --arg t "$1" --arg r "${2:-$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')}" '{text: $t, request: $r}')"; }
R1=0123456789abcdef0123456789abcdef
last() { tail -1 "$F/posts.log" | jq -c '[.path, .status, .body]'; }
reply() { curl -fsS -m 5 -o /dev/null -G --data-urlencode "id=$1" --data-urlencode "text=$2" "${URL[pneuma]}/ctl/reply"; }
# status <ask id> <line>: the O's status line, as `hq q status` writes it.
status() { curl -fsS -m 5 -o /dev/null -G --data-urlencode "id=$1" --data-urlencode "text=$2" "${URL[pneuma]}/ctl/status"; }
# refusal: queue.sh ask with the caller's stdin, its stderr and exit status.
refusal() { q pneuma ask 2>&1 >/dev/null; echo "exit $?"; }
echo "## Asks: queue.sh against the fake (${URL[pneuma]})"

echo "## 1. a new ask, the same ask again, one whole record"
o=$(ask "Why is the sample plot blue?" "$R1")
check "ask: exit 0, the next number of the counter cards share (u1 and u2 are cards)" "$? $o" '0 {"id": "q3"}'
check "  posted to /api/ask: the text and the request id" "$(last)" "[\"/api/ask\",200,\"{\\\"text\\\":\\\"Why is the sample plot blue?\\\",\\\"request\\\":\\\"$R1\\\"}\"]"
o=$(ask "Why is the sample plot blue?" "$R1")
check "the same ask sent again with its request id (a retry): exit 0, the first ask's id" "$? $o" '0 {"id": "q3"}'
o=$(q pneuma poll)
check "poll: one row for the ask and its retry, no status line yet" "$(jq -c '[.asks[] | {id, title, answered, answers, status}]' <<<"$o")" \
  '[{"id":"q3","title":"Why is the sample plot blue?","answered":"","answers":0,"status":""}]'
status q3 'waits for <b>u106</b> & $(id)'
check "  the O's status line, as written" "$(q pneuma poll | jq -r '.asks[0].status')" 'waits for <b>u106</b> & $(id)'
check "  no card for it: the open cards are the cards alone" "$(jq -c '[.open[].id]' <<<"$o")" '["u1"]'
o=$(q pneuma ask q3)
check "ask q3: exit 0, the same id" "$? $o" '0 {"id": "q3"}'
check "  posted: the id alone" "$(last)" '["/api/ask",200,"{\"id\":\"q3\"}"]'
reply q3 $'The plot is blue by default.\nSet its colour in the config.'
o=$(q pneuma asked q3)
check "asked q3: exit 0, its text, two asks and the answer" "$? $(jq -c '[.text, (.asked | length), [.answers[].text]]' <<<"$o")" \
  '0 ["Why is the sample plot blue?",2,["The plot is blue by default.\nSet its colour in the config."]]'
check "  its row: the last ask, the newest answer's time, one answer" \
  "$(q pneuma poll | jq -c --argjson r "$o" '.asks[0] | [.asked == $r.asked[-1], .answered == $r.answers[-1].at, .answers]')" '[true,true,1]'
t=$'First line with "quotes", a back\\slash and ünïcödé €\nsecond line\twith a tab'
o=$(ask "$t")
check "an ask of two lines, quotes, a backslash, a tab and UTF-8: exit 0" "$? $o" '0 {"id": "q4"}'
check "  its text arrives whole" "$(q pneuma asked q4 | jq -r .text)" "$t"
check "  its title is its first line" "$(q pneuma poll | jq -r '.asks[] | select(.id == "q4") | .title')" "${t%%$'\n'*}"

echo "## 2. refused here, before any request"
n=$(requests)
for id in u1 g1 q Q3 q3x x3 "q3 " " q3" q-1 q1234567890 'q3;id' '$(id)' "q3'"; do
  q pneuma ask "$id" </dev/null >/dev/null 2>&1
  check "ask '$id': exit 12" "$?" 12
  q pneuma asked "$id" >/dev/null 2>&1
  check "asked '$id': exit 12" "$?" 12
done
q pneuma asked >/dev/null 2>&1
check "asked with no id: exit 12" "$?" 12
check "ask with no input: exit 12" "$(refusal </dev/null)" $'bad ask input\nexit 12'
check "ask with input that is not JSON: exit 12" "$(refusal <<<'Why is the plot blue?')" $'bad ask input\nexit 12'
check "ask with a text that is not a string: exit 12" "$(refusal <<<"{\"text\":1,\"request\":\"$R1\"}")" $'bad ask input\nexit 12'
check "ask with no request id: exit 12" "$(refusal <<<'{"text":"x"}')" $'bad ask input\nexit 12'
for r in "${R1:1}" "${R1}0" "${R1^^}" "${R1:1}g" 1; do
  check "ask with the request id '$r': exit 12" "$(refusal <<<"$(jq -cn --arg r "$r" '{text: "x", request: (if $r == "1" then 1 else $r end)}')")" $'bad ask input\nexit 12'
done
check "ask with an empty text: exit 12" "$(refusal <<<"{\"text\":\"\",\"request\":\"$R1\"}")" $'an ask needs text\nexit 12'
check "ask with only spaces, a tab and a newline: exit 12" "$(refusal <<<"{\"text\":\"  \\t\\n \",\"request\":\"$R1\"}")" $'an ask needs text\nexit 12'
check "ask with 8001 bytes: exit 12, the numbers" "$(refusal < <(jq -cn --arg t "$(head -c 8001 /dev/zero | tr '\0' x)" --arg r "$R1" '{text: $t, request: $r}'))" \
  $'ask too long: the text is 8001 bytes, limit 8000\nexit 12'
check "ask with 2667 euro signs (8001 bytes in 2667 characters): exit 12" "$(refusal < <(jq -cn --arg t "$(printf '€%.0s' $(seq 2667))" --arg r "$R1" '{text: $t, request: $r}'))" \
  $'ask too long: the text is 8001 bytes, limit 8000\nexit 12'
check "ask with 8000 bytes, 200 of them quotes, so an 8256-byte request with its id: exit 12, the numbers" \
  "$(refusal < <(jq -cn --arg t "$(head -c 7800 /dev/zero | tr '\0' x)$(head -c 200 /dev/zero | tr '\0' '"')" --arg r "$R1" '{text: $t, request: $r}'))" \
  $'ask too long: the request is 8256 bytes, limit 8192\nexit 12'
check "  none of them reached the server" "$(requests)" "$n"
o=$(ask "$(head -c 8000 /dev/zero | tr '\0' x)")
check "ask with exactly 8000 bytes: sent" "$? $o" '0 {"id": "q5"}'

echo "## 3. the server's refusals, with its reasons"
o=$(ask $'a\u200bb')
check "a zero-width space (400): exit 10, the server's reason" "$? $o" '10 {"error":"the ask holds a character a page cannot show: U+200B"}'
o=$(q pneuma ask q999)
check "ask again an ask it does not hold (404): exit 10, the reason" "$? $o" '10 {"error":"unknown ask"}'
o=$(q pneuma asked q999)
check "asked an ask it does not hold (404): exit 10, the reason" "$? $o" '10 {"error":"ask not found"}'
echo refuse-ask >"$F/mode"
o=$(ask "A sample ask")
check "a request the server finds too long (413): exit 10, the reason" "$? $o" '10 {"error":"body exceeds 8192 bytes"}'
echo ok >"$F/mode"

echo "## 4. the token and the text in no process's arguments"
SAID=canary-ask-5d1e7a
# traced <args...>: queue.sh as q runs it, every program's arguments it runs in $T/trace.
traced() {
  strace -f -qq -e trace=execve -s 1000000 -o "$T/trace" env HOME="$T/home" XDG_RUNTIME_DIR="$T/run" PATH="$T/home/.local/bin:$PATH" \
    QUEUE_TEST_URL_pneuma="${URL[pneuma]}" QUEUE_TEST_TOKEN_FILE_pneuma="${TOKEN[pneuma]}" timeout 40 "$PLUGIN/queue.sh" "$@"
  cat "$T/trace" >>"$T/traces"
}
body=$(jq -cn --arg t "Is $SAID in the notes?" '{text: $t, request: "fedcba9876543210fedcba9876543210"}')
o=$(traced pneuma ask <<<"$body")
check "a traced ask: exit 0" "$? $o" '0 {"id": "q6"}'
traced pneuma ask q6 >/dev/null
traced pneuma asked q6 >/dev/null
traced pneuma poll >/dev/null
check "  the traces of ask, ask q6, asked q6 and poll show curl run four times" "$(grep -c 'execve("[^"]*/curl"' "$T/traces")" 4
check "  no program's arguments hold the token, the text or the request's base64" \
  "$(grep -cF -e "$(cat "${TOKEN[pneuma]}")" -e "$SAID" -e "$(printf %s "$body" | base64 -w0)" "$T/traces")" 0

echo "## 5. a dashboard whose reply has no asks"
seed pneuma sessions.json
o=$(q pneuma poll)
check "poll: exit 0, no asks, its cards" "$? $(jq -c '[has("asks"), [.open[].id]]' <<<"$o")" '0 [false,["u4001","u4002"]]'
o=$(ask "A sample ask")
check "an ask to it: exit 10, not found" "$? $o" '10 {"error":"not found"}'
finish "asks (queue.sh)"
