#!/bin/bash
# Queue.qml, the panel's model, in a headless quickshell (its own Xvfb, temp
# runtime dir and HOME), read and driven over quickshell's IPC, against the
# fake: what the panel reads after a poll, an unchanged queue kept as it is, a
# dashboard too old for the widget, and fetchAnswer's answerFetched.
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
  Connections {
    target: shell.queue
    function onAnswerFetched(key, ok, reply) { shell.fetched = shell.fetched.concat([{ key: key, ok: ok, reply: reply }]) }
  }
  IpcHandler {
    target: "qtest"
    function state(): string {
      var q = shell.queue
      return JSON.stringify({ cards: q.cards.map(function (c) { return c.id }), sessions: q.sessions, quota: q.quota,
        sessionsError: q.sessionsError, stale: q.stale, reason: q.reason, loaded: q.loaded })
    }
    // fetchAnswer for each key, one call after the other.
    function fetch(keys: string): void { keys.split(" ").forEach(function (k) { shell.queue.fetchAnswer(k) }) }
    function fetched(): string { return JSON.stringify(shell.fetched) }
    function open(): void { shell.queue.panelOpen = true }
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
env -u WAYLAND_DISPLAY DISPLAY=":$(cat "$T/display")" QT_QPA_PLATFORM=offscreen HOME="$T/home" XDG_RUNTIME_DIR="$RT" \
  PATH="$T/home/.local/bin:$PATH" QTEST_QUEUE="file://$PLUGIN/Queue.qml" \
  QUEUE_TEST_URL_r2d2="${URL[r2d2]}" QUEUE_TEST_TOKEN_FILE_r2d2="${TOKEN[r2d2]}" \
  QUEUE_TEST_URL_pneuma=http://127.0.0.1:9 QUEUE_TEST_TOKEN_FILE_pneuma=/dev/null \
  quickshell --no-color -p "$T/qml" >"$T/qml.log" 2>&1 </dev/null &
PIDS=("$!" "${PIDS[@]}") # stopped before its display
ipc() { env -u WAYLAND_DISPLAY DISPLAY=":$(cat "$T/display")" XDG_RUNTIME_DIR="$RT" timeout 10 qs -p "$T/qml" ipc call qtest "$@"; }
st() { ipc state | jq -c "$1"; }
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
  '[["1",true,"Sample answer title\nThe second line."],["9",false,"no answer"]]'

echo "## 4. a dashboard too old for the widget"
echo old >"$F/mode"
check "stale, its reason, the cards kept" "$(until_state .stale; st '[.stale, .reason, .cards]')" '[true,"dashboard too old",["u4001"]]'
check "no QML warning in the log" "$(grep -cE 'WARN|ERROR|TypeError|ReferenceError' "$T/qml.log")" 0
finish "Queue.qml"
