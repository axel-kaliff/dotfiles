#!/bin/bash
# queue.sh poll's desktop notices, sent to lib.sh's notify-send stub: one per
# session at a permission prompt, per blocked session, per host whose sessions
# wait at the limit, per quota window at 90 % or more and per open card, each
# once while it lasts (a failed or empty session listing ends none), but none
# for a card open, or a session answered, at a poll with no file of the last
# reply's keys (the first after a boot); none on a 304; one for two polls
# at once; a second when a condition ends and comes back; the host alone in the
# body; under a test override never the notifier on PATH; one when a
# session answers a message sent to it, without the message's text; one when an
# ask's answer is new, without its text; and each notice's click opens its item
# in the window, its command holding a host and a checked number only.
# IDS="<id> ..." runs only those ids (sections 9 and 10).
source "$(dirname "$0")/lib.sh"
fake r2d2
seed r2d2 sessions.json
N=$T/notify.log C=$T/run/pneuma-queue-test
want() { [[ -z ${IDS:-} || " $IDS " == *" $1 "* ]]; }
# since <n>: the notices after the first <n>, without the click's command (section 10's).
since() { tail -n +$(($1 + 1)) "$N" | sed 's/\[--exec\].*//'; }
count() { grep -c . "$N"; }
line() { echo "[--app-name][hq queue][-u][normal][$1][r2d2]"; }
echo "## Notices: queue.sh against the fake (${URL[r2d2]})"

if [[ -z ${IDS:-} ]]; then
echo "## 1. each condition once, across three polls; the card open at the first, recorded"
vary r2d2 sessions.json '.items |= .[:1]'
q r2d2 poll >/dev/null
q r2d2 poll >/dev/null
q r2d2 poll >/dev/null
all="$(line "sample-super waits: permission prompt")
$(line "demo-lane is blocked")
$(line "2 sessions wait at the limit")
$(line "default: 5-hour use at 91 %")"
check "the prompt, the blocked session, the limit, the quota window; not the card open at the first poll" "$(since 0 | sort)" "$(sort <<<"$all")"
check "  none for a working, failed or done session, nor work's 7-day window at 89.9 %" "$(count)" 4
seed r2d2 sessions.json
o=$(q r2d2 poll)
check "a card opened since: one notice" "$(since 4)" "$(line "New command card u4002")"

echo "## 2. none on a 304; after the notice file is lost, each once again but the open cards"
mv "$C/notified-r2d2.json" "$T/notified.json"
q r2d2 poll "$(jq -r .etag <<<"$o")" >/dev/null
check "a 304 with no notice file: no notice" "$(count)" 5
q r2d2 poll >/dev/null
check "the next 200: the four again, no card" "$(since 5 | sort)" "$(sort <<<"$all")"

echo "## 3. two polls at once send one"
vary r2d2 sessions.json '.sessions[1].key = "00000000-0000-4000-8000-000000000012"'
n=$(count)
exec 8>"$C/notified-r2d2.lock"
flock 8
q r2d2 poll >/dev/null 8>&- &
p1=$!
q r2d2 poll >/dev/null 8>&- &
p2=$!
sleep 1 # both wait for the lock, before their request
exec 8>&-
wait $p1
r1=$?
wait $p2
check "a newly blocked session, polled twice at once: both exit 0, one notice" "$r1 $? $(since "$n")" "0 0 $(line "demo-lane is blocked")"
# Two monitors: one poll is slow to the lock (its flock waits 3 s first) while
# a poll started after it announces a session blocked since.
mkdir -p "$T/late/.local/bin"
cp "$T/home/.local/bin/omarchy-notification-send" "$T/late/.local/bin/"
printf '#!/bin/sh\nsleep 3\nexec /usr/bin/flock "$@"\n' >"$T/late/.local/bin/flock"
chmod +x "$T/late/.local/bin/flock"
vary r2d2 sessions.json '.sessions[1].state = "working"'
q r2d2 poll >/dev/null
n=$(count)
env HOME="$T/late" XDG_RUNTIME_DIR="$T/run" PATH="$T/late/.local/bin:$PATH" \
  QUEUE_TEST_URL_r2d2="${URL[r2d2]}" QUEUE_TEST_TOKEN_FILE_r2d2="${TOKEN[r2d2]}" timeout 40 "$PLUGIN/queue.sh" r2d2 poll >/dev/null &
late=$!
sleep 1
seed r2d2 sessions.json
q r2d2 poll >/dev/null
wait $late
q r2d2 poll >/dev/null
check "the slow poll ends last, then a poll with nothing changed: one notice in all" "$(since "$n")" "$(line "demo-lane is blocked")"

echo "## 4. a condition that ends and comes back"
seed r2d2 sessions.json
q r2d2 poll >/dev/null
n=$(count)
vary r2d2 sessions.json '.sessions[0].state = "working" | .sessions[0].waitingFor = null'
q r2d2 poll >/dev/null
check "the prompt answered: no notice" "$(count)" "$n"
seed r2d2 sessions.json
q r2d2 poll >/dev/null
check "a prompt again: one notice" "$(since "$n")" "$(line "sample-super waits: permission prompt")"
n=$(count)
vary r2d2 sessions.json '.sessions = []'
q r2d2 poll >/dev/null
seed r2d2 sessions.json
q r2d2 poll >/dev/null
check "an empty listing (a dashboard just restarted), then the same sessions: no notice" "$(count)" "$n"
vary r2d2 sessions.json '.sessionsError = "claude agents failed" | .sessions |= .[4:]'
q r2d2 poll >/dev/null
seed r2d2 sessions.json
q r2d2 poll >/dev/null
check "a failed listing with only some sessions, then all again: no notice" "$(count)" "$n"
vary r2d2 sessions.json '.sessions = [] | .quota[0].fiveHour.used = 50'
q r2d2 poll >/dev/null
seed r2d2 sessions.json
q r2d2 poll >/dev/null
check "  a quota window that fell under 90 % meanwhile and came back: its notice again, no session's" "$(since "$n")" "$(line "default: 5-hour use at 91 %")"

echo "## 5. a quota window from 89.9 to 90 and on"
n=$(count)
vary r2d2 sessions.json '.quota[1].sevenDay.used = 90'
q r2d2 poll >/dev/null
check "work's 7-day window at 90 %: one notice" "$(since "$n")" "$(line "work: 7-day use at 90 %")"
vary r2d2 sessions.json '.quota[1].sevenDay.used = 97.5'
q r2d2 poll >/dev/null
check "  and at 97.5 %: no second" "$(since "$n" | grep -c .)" 1

echo "## 6. what a notice says"
n=$(count)
vary r2d2 sessions.json '.sessions[0] |= (.key = "00000000-0000-4000-8000-000000000013" | .name = "x<y> & z")
  | .sessions[1] |= (.key = "00000000-0000-4000-8000-000000000014" | .name = "-u critical")
  | .sessions[2:4] |= map(.state = "working") | .sessions[4] |= (.state = "limited")
  | .sessions[5] |= (.key = "00000000-0000-4000-8000-000000000015" | .name = "" | .id = "0000000f" | .state = "input")'
q r2d2 poll >/dev/null
check "&, < and > as written; a name that looks like an option stays the summary, after a word joiner; no name: the id" "$(since "$n" | sort)" "$(sort <<EOF
$(line "x<y> & z waits: permission prompt")
$(line "$(printf '\xe2\x81\xa0')-u critical is blocked")
$(line "0000000f is blocked")
EOF
)"
vary r2d2 sessions.json '.sessions[2:5] |= map(.state = "working")'
q r2d2 poll >/dev/null
n=$(count)
vary r2d2 sessions.json '.sessions[3].state = "working"'
q r2d2 poll >/dev/null
check "none at the limit, then one: the limit's notice in the singular" "$(since "$n" | grep limit)" "$(line "1 session waits at the limit")"

echo "## 7. under a test override, never the notifier on PATH"
mkdir -p "$T/decoy" "$T/bare" "$T/run2"
printf '#!/bin/sh\necho "$*" >>"%s/decoy.log"\n' "$T" >"$T/decoy/omarchy-notification-send"
chmod +x "$T/decoy/omarchy-notification-send"
env HOME="$T/bare" XDG_RUNTIME_DIR="$T/run2" PATH="$T/decoy:$PATH" \
  QUEUE_TEST_URL_r2d2="${URL[r2d2]}" QUEUE_TEST_TOKEN_FILE_r2d2="${TOKEN[r2d2]}" \
  timeout 40 "$PLUGIN/queue.sh" r2d2 poll >/dev/null 2>"$T/err"
check "no stub in HOME: poll exits 0, says the notices were not sent, and the one on PATH is not run" \
  "$? $(grep -c 'notice not sent' "$T/err") $([[ -e $T/decoy.log ]] && echo run || echo 'not run')" "0 4 not run"

echo "## 8. a session that answers a message sent to it"
M=00000000-0000-4000-8000-00000000a001
seed r2d2 sessions.json
q r2d2 poll >/dev/null
n=$(count)
q r2d2 post send 00000000-0000-4000-8000-000000000001 <<<"{\"id\":\"$M\",\"text\":\"A sample message, canary-message-61f0.\"}" >/dev/null
q r2d2 poll >/dev/null
curl -fsS -m 5 -o /dev/null "${URL[r2d2]}/ctl/send?id=$M&state=delivered&delivered=0"
q r2d2 poll >/dev/null
check "queued, then delivered after its last answer: no notice" "$(count)" "$n"
curl -fsS -m 5 -o /dev/null "${URL[r2d2]}/ctl/send?id=$M&state=delivered&delivered=3600"
o=$(q r2d2 poll)
check "its answer came after the delivery: answered, one notice" "$(jq -r '.sessions[0].sent.state' <<<"$o") $(since "$n")" "answered $(line "sample-super answered")"
q r2d2 poll >/dev/null
check "  polled again: no second" "$(since "$n" | grep -c .)" 1
vary r2d2 sessions.json '.sessions = []'
q r2d2 poll >/dev/null
seed r2d2 sessions.json
q r2d2 poll >/dev/null
check "  an empty listing (a dashboard just restarted), then the same sessions: no second" "$(since "$n" | grep -c .)" 1
rm -- "$C/notified-r2d2.json"
q r2d2 poll >/dev/null
check "  the notice file lost (the first poll after a boot), the session still answered: no second" "$(since "$n" | grep -c answered)" 1
check "  no notice holds the message's text" "$(grep -c canary-message "$N")" 0
fi

# fresh: the next poll is the first after a boot (no file of the last reply's keys).
F=0
fresh() { F=$((F + 1)); [[ ! -e $C/notified-r2d2.json ]] || mv -- "$C/notified-r2d2.json" "$T/notified-$F.json"; }
# asks <q1's answers> <q2's answers>: the cards as seeded, no session or quota notice, and two asks.
asks() {
  vary r2d2 sessions.json --argjson a "$1" --argjson b "$2" '.sessions = [] | .quota = [] | .asks = [
    {id: "q1", text: "canary-ask-text one", asked: ["2026-12-18T01:00:00Z"], answers: $a},
    {id: "q2", text: "canary-ask-text two", asked: ["2026-12-18T02:00:00Z"], answers: $b}]'
}
# ans <hour>: an answer given at that hour.
ans() { printf '{"at":"2026-12-18T%02d:00:00Z","text":"canary-answer-text"}' "$1"; }
# click <payload>: the command a notice's click runs.
click() { echo "[--exec][omarchy-shell][-q][shell][summon][pneuma.queue-window][$1]"; }

if want notice-ask-answered; then
  echo "## 9. an ask whose answer is new"
  fresh; asks "[$(ans 3)]" '[]'; q r2d2 poll >/dev/null; n=$(count)
  asks "[$(ans 3)]" "[$(ans 4)]"; q r2d2 poll >/dev/null; q r2d2 poll >/dev/null; a=$(since "$n")
  asks "[$(ans 3)]" "[$(ans 4),$(ans 5)]"; q r2d2 poll >/dev/null
  check "notice-ask-answered: none for q1 answered at the first poll after a boot; q2's answer: one, once; its second answer: one more" \
    "$a | $(since "$n" | tail -n +2)" "$(line "q2 answered") | $(line "q2 answered")"
  check "notice-ask-answered: no notice holds an ask's or an answer's text" "$(grep -c canary-a "$N")" 0
fi

if want notice-click-args; then
  echo "## 10. each notice's click: the window, with its item selected"
  fresh; vary r2d2 sessions.json '.items |= .[:1] | .asks = []'; n=$(count); q r2d2 poll >/dev/null
  seed r2d2 sessions.json; q r2d2 poll >/dev/null
  asks "[$(ans 3)]" '[]'; q r2d2 poll >/dev/null
  check "notice-click-args: a session's notice opens it, the limit's and a quota window's the sessions, a card's and an ask's that item" \
    "$(tail -n +$((n + 1)) "$N" | sort)" "$(sort <<EOF
$(line "sample-super waits: permission prompt")$(click '{"kind":"session","host":"r2d2","key":"00000000-0000-4000-8000-000000000001"}')
$(line "demo-lane is blocked")$(click '{"kind":"session","host":"r2d2","key":"00000000-0000-4000-8000-000000000002"}')
$(line "2 sessions wait at the limit")$(click '{"kind":"sessions"}')
$(line "default: 5-hour use at 91 %")$(click '{"kind":"sessions"}')
$(line "New command card u4002")$(click '{"kind":"card","host":"r2d2","id":"u4002"}')
$(line "q1 answered")$(click '{"kind":"ask","host":"r2d2","id":"q1"}')
EOF
)"
  n=$(count)
  vary r2d2 sessions.json '.sessions[0] |= (.key = "00000000-0000-4000-8000-000000000016" | .name = "--image=/tmp/canary.png" | .state = "input")
    | .sessions[1] |= (.key = "x; touch canary-key" | .name = "odd-key") | .items[1].id = "u4003 x" | .quota[0].account = "--image=/tmp/canary-q.png"'
  q r2d2 poll >/dev/null
  WJ=$(printf '\xe2\x81\xa0')
  check "notice-click-args: a summary the notifier would take for an option starts with a word joiner; a key or a card number that fails its pattern: no click" \
    "$(tail -n +$((n + 1)) "$N" | sort)" "$(sort <<EOF
$(line "$WJ--image=/tmp/canary.png is blocked")$(click '{"kind":"session","host":"r2d2","key":"00000000-0000-4000-8000-000000000016"}')
$(line "odd-key is blocked")
$(line "New command card u4003 x")
$(line "$WJ--image=/tmp/canary-q.png: 5-hour use at 91 %")$(click '{"kind":"sessions"}')
EOF
)"
fi

if want notice-ask-baseline; then
  echo "## 11. answered asks first listed to a file of keys written without them, and a reply without asks"
  fresh; vary r2d2 sessions.json '.sessions = [] | .quota = [] | del(.asks)'; q r2d2 poll >/dev/null; n=$(count)
  asks "[$(ans 3)]" "[$(ans 4)]"; q r2d2 poll >/dev/null; a=$(since "$n" | grep -c .)
  vary r2d2 sessions.json '.sessions = [] | .quota = [] | del(.asks)'; q r2d2 poll >/dev/null
  asks "[$(ans 3)]" "[$(ans 4)]"; q r2d2 poll >/dev/null; b=$(since "$n" | grep -c .)
  asks "[$(ans 3),$(ans 5)]" "[$(ans 4)]"; q r2d2 poll >/dev/null
  check "notice-ask-baseline: answered asks first listed after the file of keys was written are recorded without a notice and kept through a reply without asks; a new answer then notifies" \
    "$a $b $(since "$n")" "0 0 $(line "q1 answered")"
fi

if want notice-failed-not-recorded; then
  echo "## 12. a notice the notifier failed to send is not recorded as sent"
  fresh; asks '[]' '[]'; q r2d2 poll >/dev/null; n=$(count)
  # A notifier that fails q2's notice, sending none for it, and sends q1's but exits as timeout does.
  mkdir -p "$T/flaky/.local/bin"
  printf '#!/bin/sh\ncase "$*" in *q2*) exit 1 ;; *q1*) "%s" "$@"; exit 124 ;; esac\nexec "%s" "$@"\n' "$T/home/.local/bin/omarchy-notification-send" "$T/home/.local/bin/omarchy-notification-send" >"$T/flaky/.local/bin/omarchy-notification-send"
  chmod +x "$T/flaky/.local/bin/omarchy-notification-send"
  asks "[$(ans 3)]" "[$(ans 4)]"
  env HOME="$T/flaky" XDG_RUNTIME_DIR="$T/run" PATH="$T/home/.local/bin:$PATH" \
    QUEUE_TEST_URL_r2d2="${URL[r2d2]}" QUEUE_TEST_TOKEN_FILE_r2d2="${TOKEN[r2d2]}" timeout 40 "$PLUGIN/queue.sh" r2d2 poll >/dev/null 2>"$T/flaky.err"
  a="$(since "$n") [$(grep -c 'notice not sent: ask/q2/' "$T/flaky.err")]"; n=$(count)
  q r2d2 poll >/dev/null; b=$(since "$n"); n=$(count)
  q r2d2 poll >/dev/null
  check "notice-failed-not-recorded: q1's notice sent though it timed out, q2's failed; the next poll sends q2's alone; the one after, none" \
    "$a | $b | $(since "$n" | grep -c .)" "$(line "q1 answered") [1] | $(line "q2 answered") | 0"
fi
finish "notices (queue.sh)"
