#!/bin/bash
# Queue.qml, the panel's model, in a headless quickshell (its own Xvfb, temp
# runtime dir and HOME), read and driven over quickshell's IPC, against the
# fake: what the panel reads after a poll, an unchanged queue kept as it is, a
# dashboard too old for the widget, fetchAnswer's answerFetched, after a
# restart while the host is down the cached view and the retry schedule, while
# it is up but slow the cached view stale until the first poll returns, a poll
# that fails before the cache is read keeping its reason and count, and a
# message: one post at a time, its outcome, an interrupt and a cancel, and a
# retry after a lost reply that makes no second message, and an ask: one post
# at a time, its outcome, and a retry with its request id that makes no second ask.
source "$(dirname "$0")/lib.sh"
fake r2d2
seed r2d2 sessions.json
F=${STORE[r2d2]}
K1=00000000-0000-4000-8000-000000000001
# Quickshell's runtime dir is short: its IPC socket's path must fit in 107 bytes.
RT=$(mktemp -d "${TMPDIR:-/tmp}/q.XXXXXX") || exit 1
trap 'cleanup; rm -r -- "$RT"' EXIT
mkdir -p "$T/qml"
cat >"$T/qml/shell.qml" <<'QML'
import QtQuick
import Quickshell
import Quickshell.Io

// One Queue for r2d2, read and driven over IPC.
ShellRoot {
  id: shell
  Item { id: holder }
  property var queue: Qt.createComponent(Quickshell.env("QTEST_QUEUE")).createObject(holder, { host: "r2d2" })
  property var fetched: []
  property var reasons: []
  property var posted: []
  property var sent: []
  property var asked: []
  Connections {
    target: shell.queue
    function onAnswerFetched(key, ok, reply) { shell.fetched = shell.fetched.concat([{ key: key, ok: ok, reply: reply }]) }
    function onReasonChanged() { shell.reasons = shell.reasons.concat([shell.queue.reason]) }
    function onMessagePosted(id, ok, message) { shell.sent = shell.sent.concat([{ id: id, ok: ok, message: message }]) }
    function onAskPosted(again, ok, unsure, message) { shell.posted = shell.posted.concat([[again, ok, unsure, message]]) }
    function onAskFetched(id, ok, reply) { shell.asked = shell.asked.concat([{ id: id, ok: ok, reply: reply }]) }
  }
  IpcHandler {
    target: "qtest"
    function state(): string {
      var q = shell.queue
      return JSON.stringify({ cards: q.cards.map(function (c) { return c.id }), sessions: q.sessions, quota: q.quota,
        sessionsError: q.sessionsError, stale: q.stale, reason: q.reason, loaded: q.loaded,
        nextTryAt: q.nextTryAt, lastGoodAt: q.lastGoodAt, now: Date.now(), messaging: q.messaging, asks: q.asks })
    }
    // ask: a new ask with its text and request id when again is "-", else that ask again.
    function ask(again: string, text: string, request: string): void { shell.queue.ask(again === "-" ? "" : again, text, request) }
    // Each askPosted, [again, ok, unsure, message], in order.
    function posted(): string { return JSON.stringify(shell.posted) }
    // fetchAsk for each id, one call after the other, and each askFetched in order.
    function fetchAsks(ids: string): void { ids.split(" ").forEach(function (id) { shell.queue.fetchAsk(id) }) }
    function asked(): string { return JSON.stringify(shell.asked) }
    // fetchAnswer for each key, one call after the other.
    function fetch(keys: string): void { keys.split(" ").forEach(function (k) { shell.queue.fetchAnswer(k) }) }
    function fetched(): string { return JSON.stringify(shell.fetched) }
    // Each reason the Queue has given, in order.
    function reasons(): string { return JSON.stringify(shell.reasons) }
    function open(): void { shell.queue.panelOpen = true }
    function message(key: string, id: string, text: string): void { shell.queue.sendMessage(key, id, text) }
    function now(id: string): void { shell.queue.sendNow(id) }
    function cancel(id: string): void { shell.queue.sendCancel(id) }
    // Each messagePosted, in order.
    function sent(): string { return JSON.stringify(shell.sent) }
  }
}
QML

# The headless display: Xvfb picks a free number and writes it to fd 5.
exec 5>"$T/display"
Xvfb -displayfd 5 -nolisten tcp >"$T/xvfb.log" 2>&1 </dev/null &
PIDS+=("$!")
exec 5>&-
for _ in $(seq 50); do [[ -s $T/display ]] && break; sleep 0.1; done
[[ -s $T/display ]] || { echo "ABORT: Xvfb did not start"; cat "$T/xvfb.log"; exit 1; }
# probe: starts the harness quickshell; it is stopped before its display.
probe() {
  env -u WAYLAND_DISPLAY DISPLAY=":$(cat "$T/display")" QT_QPA_PLATFORM=offscreen HOME="$T/home" XDG_RUNTIME_DIR="$RT" \
    PATH="$T/home/.local/bin:$PATH" QTEST_QUEUE="file://$PLUGIN/Queue.qml" \
    QUEUE_TEST_URL_r2d2="${URL[r2d2]}" QUEUE_TEST_TOKEN_FILE_r2d2="${TOKEN[r2d2]}" \
    QUEUE_TEST_URL_pneuma=http://127.0.0.1:9 QUEUE_TEST_TOKEN_FILE_pneuma=/dev/null \
    quickshell --no-color -p "$T/qml" >>"$T/qml.log" 2>&1 </dev/null &
  PIDS=("$!" "${PIDS[@]}")
}
probe
ipc() { env -u WAYLAND_DISPLAY DISPLAY=":$(cat "$T/display")" XDG_RUNTIME_DIR="$RT" timeout 10 qs -p "$T/qml" ipc call qtest "$@"; }
# st [jq args...] <filter>: the Queue's state through the filter.
st() { ipc state | jq -c "$@"; }
# until <jq test on the state> [seconds]: waits for it to hold.
until_state() {
  for _ in $(seq $((${2:-10} * 4))); do [[ $(st "$1" 2>/dev/null) == true ]] && return 0; sleep 0.25; done
  return 1
}
until_state .loaded 15 || { echo "ABORT: the Queue did not load"; cat "$T/qml.log"; exit 1; }
echo "## Queue.qml against the fake (${URL[r2d2]})"

echo "## 1. after a poll"
check "cards" "$(st .cards)" '["u4001","u4002"]'
check "sessions, each with host r2d2" "$(st '[.sessions[] | .name + "@" + .host]')" '["sample-super@r2d2","demo-lane@r2d2","lorem-lane@r2d2","ipsum-lane@r2d2","dolor-sub@r2d2","amet-lane@r2d2","sit-lane@r2d2"]'
check "quota" "$(st '[.quota[].account]')" '["default","work"]'
check "sessionsError empty, not stale" "$(st '[.sessionsError, .stale]')" '["",false]'
check "the panel closed: the next poll 20 s after the last good one" "$(st '(.nextTryAt - .lastGoodAt) / 1000 | round')" 20

echo "## 2. an unchanged queue"
ipc open
n=$(grep -c '"status": 304' "$F/gets.log")
for _ in $(seq 60); do (($(grep -c '"status": 304' "$F/gets.log") > n)) && break; sleep 0.25; done
sleep 0.5
check "a 304 came, and the Queue kept its cards and sessions, not stale" "$(($(grep -c '"status": 304' "$F/gets.log") > n)) $(st '[(.cards | length), (.sessions | length), .stale]')" '1 [2,7,false]'
vary r2d2 sessions.json '.sessionsError = "claude agents failed" | .items |= .[:1]'
check "a change shows at the next poll" "$(until_state '.sessionsError != ""'; st '[.cards, .sessionsError]')" '[["u4001"],"claude agents failed"]'

echo "## 3. fetchAnswer"
answer_file r2d2 $K1 $'Sample answer title\nThe second line.'
ipc fetch "$K1 00000000-0000-4000-8000-000000000009"
for _ in $(seq 40); do [[ $(ipc fetched | jq length) == 2 ]] && break; sleep 0.25; done
check "the answer, then (asked during that fetch) a session without one: both signalled, in order" \
  "$(ipc fetched | jq -c '[.[] | [.key[-1:], .ok, (.reply | if type == "object" then .text else . end)]]')" \
  '[["1",true,"Sample answer title\nThe second line."],["9",false,"answer not found"]]'

echo "## 4. a dashboard too old for the widget"
echo old >"$F/mode"
check "stale, its reason, the cards kept" "$(until_state .stale; st '[.stale, .reason, .cards]')" '[true,"dashboard too old",["u4001"]]'

echo "## 5. a restart while the host is down"
kill "${PIDS[0]}" && wait "${PIDS[0]}"
echo get-fail >"$F/mode"
touch -d @1765400000 "$RT/pneuma-queue-test/poll-r2d2.json"
n=$(grep -c . "$F/gets.log")
probe
until_state .loaded 15 || { echo "ABORT: the Queue did not load the cache"; cat "$T/qml.log"; exit 1; }
check "the cached view: stale, lastGoodAt the cache's mtime" "$(st '[.cards, .stale, .lastGoodAt]')" '[["u4001"],true,1765400000000]'
for _ in $(seq 100); do (($(grep -c . "$F/gets.log") >= n + 4)) && break; sleep 0.25; done
sleep 1
tries=$(tail -n +$((n + 1)) "$F/gets.log" | jq -s -c '[.[:4][] | .t]')
check "after failures 1, 2 and 3 the next tries come 2, 5 and 10 s later" \
  "$(jq -r '[range(1; length) as $i | .[$i] - .[$i - 1] | round] | join(" ")' <<<"$tries")" "2 5 10"
check "after the 4th, nextTryAt is 20 s on; lastGoodAt is still the cache's" \
  "$(st --argjson t "$(jq '.[3]' <<<"$tries")" '[(.nextTryAt / 1000 - $t | round), .lastGoodAt]')" '[20,1765400000000]'
echo ok >"$F/mode"
ipc open
check "opening the panel polls at once: live, lastGoodAt now, the next poll 5 s on" \
  "$(until_state '.stale == false' 5; st '[.stale, (.now - .lastGoodAt < 3000), ((.nextTryAt - .lastGoodAt) / 1000 | round)]')" '[false,true,5]'
# A restart with the host up but slow: a copy of the Queue whose queue.sh starts a poll 3 s late.
kill "${PIDS[0]}" && wait "${PIDS[0]}"
mkdir -p "$T/slow"
cp "$PLUGIN/Queue.qml" "$T/slow/"
printf '#!/bin/bash\n[[ $2 == poll ]] && sleep 3\nexec %q "$@"\n' "$PLUGIN/queue.sh" >"$T/slow/queue.sh"
chmod +x "$T/slow/queue.sh"
n=$(grep -c . "$F/gets.log")
PLUGIN=$T/slow probe
until_state .loaded 15 || { echo "ABORT: the Queue did not load the cache"; cat "$T/qml.log"; exit 1; }
check "the host up but slow: the cached view is stale while the first poll runs" "$(st '[.stale, .reason]') $(($(grep -c . "$F/gets.log") - n))" '[true,"not refreshed yet"] 0'
check "  and live once it returns" "$(until_state '.stale == false' 10; st '.stale') $(($(grep -c . "$F/gets.log") - n))" 'false 1'

echo "## 6. a poll that fails before the cache is read"
kill "${PIDS[0]}" && wait "${PIDS[0]}"
echo old >"$F/mode"
touch -d @1765400000 "$RT/pneuma-queue-test/poll-r2d2.json"
# A copy of the Queue whose queue.sh reads the cache 1 s late, after the first poll has failed.
mkdir -p "$T/late"
cp "$PLUGIN/Queue.qml" "$T/late/"
printf '#!/bin/bash\n[[ $2 == cached ]] && sleep 1\nexec %q "$@"\n' "$PLUGIN/queue.sh" >"$T/late/queue.sh"
chmod +x "$T/late/queue.sh"
n=$(grep -c . "$F/gets.log")
PLUGIN=$T/late probe
until_state .loaded 15 || { echo "ABORT: the Queue did not load the cache"; cat "$T/qml.log"; exit 1; }
for _ in $(seq 60); do (($(grep -c . "$F/gets.log") >= n + 3)) && break; sleep 0.25; done
check "the cached view came after the 404: stale, lastGoodAt the cache's, the reason never replaced" \
  "$(st '[.stale, .lastGoodAt]') $(ipc reasons | jq -c unique)" '[true,1765400000000] ["dashboard too old"]'
check "  nor the failure count: the tries after it come 2, then 5 s later" \
  "$(tail -n +$((n + 1)) "$F/gets.log" | jq -s -r '[.[:3][] | .t] | [range(1; length) as $i | .[$i] - .[$i - 1] | round] | join(" ")')" "2 5"
echo "## 7. messages"
M1=00000000-0000-4000-8000-00000000a001 M2=00000000-0000-4000-8000-00000000a002
TEXT=$'two lines, "quoted", $(id), \'single\' and ✓\nthe second line'
# posted <n>: the first n outcomes, once there are n (10 s at most), as [id's last digit, ok, message].
posted() {
  for _ in $(seq 40); do (($(ipc sent | jq length) >= $1)) && break; sleep 0.25; done
  ipc sent | jq -c --argjson n "$1" '[.[:$n][] | [.id[-1:], .ok, .message]]'
}
messages() { find "$F/sends" -name '*.json' | wc -l; }
echo ok >"$F/mode"
echo slow-post >"$F/mode"
ipc message $K1 $M1 "$TEXT"
check "sendMessage: messaging names it while its post runs" "$(st .messaging)" "\"$M1\""
ipc message $K1 $M2 "a second message"
check "  a second asked for meanwhile is not started" "$(st .messaging)" "\"$M1\""
check "  then messagePosted ok, messaging empty" "$(posted 1) $(st .messaging)" '[["1",true,""]] ""'
check "  the dashboard holds the text byte for byte, and only that message" "$([[ $(jq -j .text "$F/sends/$M1.json") == "$TEXT" ]] && echo same) $(messages)" "same 1"
echo ok >"$F/mode"
ipc message $K1 $M2 "a second message"
check "a refused message: not ok, the dashboard's reason" "$(posted 2 | jq -c '.[1]')" '["2",false,"another message is waiting for this session"]'
ipc now $M1
check "sendNow: ok, the message marked to go now" "$(posted 3 | jq -c '.[2]') $(jq .now "$F/sends/$M1.json")" '["1",true,""] true'
ipc cancel $M1
check "sendCancel: ok, the message cancelled" "$(posted 4 | jq -c '.[3]') $(jq -r .state "$F/sends/$M1.json")" '["1",true,""] cancelled'
echo lose-reply >"$F/mode"
ipc message $K1 $M2 "a second message"
check "a post whose reply is lost: not ok, may not have been sent; the dashboard has it" "$(posted 5 | jq -c '.[4]') $(messages)" '["2",false,"may not have been sent · Return sends again"] 2'
echo ok >"$F/mode"
ipc message $K1 $M2 "a second message"
check "  the same id again: ok, and still one message for it, queued" "$(posted 6 | jq -c '.[5]') $(messages) $(jq -r .state "$F/sends/$M2.json")" '["2",true,""] 2 queued'

echo "## 8. asks"
echo ok >"$F/mode"
ipc open
check "a dashboard whose reply has no asks: polled, its cards, no asks" "$(until_state '.stale == false' 10; st '[.stale, .cards, .asks]')" '[false,["u4001"],[]]'
seed r2d2 asks.json
# outcome <ipc ask args>: the ask posted, and its askPosted once signalled.
outcome() {
  local n
  n=$(ipc posted | jq length)
  ipc ask "$@"
  for _ in $(seq 40); do (($(ipc posted | jq length) > n)) && break; sleep 0.25; done
  ipc posted | jq -c '.[-1]'
}
R1=0123456789abcdef0123456789abcdef R2=fedcba9876543210fedcba9876543210
check "a new ask: posted, its id signalled" "$(outcome - "Why is the sample plot blue?" "$R1")" '["",true,false,"q3"]'
check "  the post's body is its text and its request id" "$(tail -1 "$F/posts.log" | jq -r .body)" "{\"text\":\"Why is the sample plot blue?\",\"request\":\"$R1\"}"
check "  the poll after it lists it" "$(until_state '.asks | length == 1'; st '[.asks[] | .id + " " + .title]')" '["q3 Why is the sample plot blue?"]'
check "the same ask with the same request id (a retry): the first ask's id signalled" "$(outcome - "Why is the sample plot blue?" "$R1")" '["",true,false,"q3"]'
check "  the poll after it still lists one ask" "$(sleep 1; st '[.asks[] | .id]')" '["q3"]'
check "the ask again: posted, its id signalled" "$(outcome q3 - -)" '["q3",true,false,"q3"]'
check "an ask the dashboard does not hold, again: the server's reason" "$(outcome q999 - -)" '["q999",false,false,"unknown ask"]'
check "8001 bytes: refused before any request, with the numbers" "$(outcome - "$(head -c 8001 /dev/zero | tr '\0' x)" "$R2")" \
  '["",false,false,"ask too long: the text is 8001 bytes, limit 8000"]'
echo slow-post >"$F/mode"
n=$(grep -c . "$F/posts.log") m=$(ipc posted | jq length)
ipc ask - "A first ask" "$R2"
ipc ask - "A second ask" "${R2/f/e}"
for _ in $(seq 40); do (($(ipc posted | jq length) > m)) && break; sleep 0.25; done
sleep 1
check "a second ask while the first is in flight: one post, one outcome" "$(($(grep -c . "$F/posts.log") - n)) $(($(ipc posted | jq length) - m))" "1 1"
echo lose-reply >"$F/mode"
# Just after a poll, so the next one on time is 5 s off.
n=$(grep -c . "$F/gets.log")
for _ in $(seq 40); do (($(grep -c . "$F/gets.log") > n)) && break; sleep 0.25; done
n=$(grep -c . "$F/gets.log")
check "an ask whose reply is lost: unsure, it may have been sent" "$(outcome - "A doubtful ask" "${R2/f/d}")" \
  '["",false,true,"Couldn'"'"'t reach r2d2, so it may not have been sent"]'
check "  and no poll on its heels, as each good poll retries it" "$(sleep 1; echo $(($(grep -c . "$F/gets.log") - n)))" 0
echo ok >"$F/mode"
ipc fetchAsks "q3 q999"
for _ in $(seq 40); do [[ $(ipc asked | jq length) == 2 ]] && break; sleep 0.25; done
check "fetchAsk q3, then (asked during that fetch) q999: both signalled, in order" \
  "$(ipc asked | jq -c '[.[] | [.id, .ok, (.reply | if type == "object" then [.text, (.asked | length)] else . end)]]')" \
  '[["q3",true,["Why is the sample plot blue?",2]],["q999",false,"ask not found"]]'
check "no QML warning in the log" "$(grep -cE 'WARN|ERROR|TypeError|ReferenceError' "$T/qml.log")" 0
finish "Queue.qml"
