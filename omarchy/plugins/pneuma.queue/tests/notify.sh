#!/bin/bash
# queue.sh poll's desktop notices, sent to lib.sh's notify-send stub: one per
# session at a permission prompt, per blocked session, per host whose sessions
# wait at the limit, per quota window at 90 % or more and per open card, each
# once while it lasts (a failed or empty session listing ends none), but none
# for a card open, or a session answered, at a poll with no file of the last
# reply's keys (the first after a boot); none on a 304; one for two polls
# at once; a second when a condition ends and comes back; the host alone in the
# body; under a test override never the notify-send on PATH; and one when a
# session answers a message sent to it, without the message's text.
source "$(dirname "$0")/lib.sh"
fake r2d2
seed r2d2 sessions.json
N=$T/notify.log C=$T/run/pneuma-queue-test
# since <n>: the notices after the first <n>.
since() { tail -n +$(($1 + 1)) "$N"; }
count() { grep -c . "$N"; }
line() { echo "[-a][hq queue][-u][normal][--][$1][r2d2]"; }
echo "## Notices: queue.sh against the fake (${URL[r2d2]})"

echo "## 1. each condition once, across three polls; the card open at the first, recorded"
vary r2d2 sessions.json '.items |= .[:1]'
q r2d2 poll >/dev/null
q r2d2 poll >/dev/null
q r2d2 poll >/dev/null
all="$(line "sample-super waits: permission prompt")
$(line "demo-lane is blocked")
$(line "2 sessions wait at the limit")
$(line "default: 5-hour use at 91 %")"
check "the prompt, the blocked session, the limit, the quota window; not the card open at the first poll" "$(sort "$N")" "$(sort <<<"$all")"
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
cp "$T/home/.local/bin/notify-send" "$T/late/.local/bin/"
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
check "&, < and > as written; a name that looks like an option stays the summary; no name: the id" "$(since "$n" | sort)" "$(sort <<EOF
$(line "x<y> & z waits: permission prompt")
$(line "-u critical is blocked")
$(line "0000000f is blocked")
EOF
)"
vary r2d2 sessions.json '.sessions[2:5] |= map(.state = "working")'
q r2d2 poll >/dev/null
n=$(count)
vary r2d2 sessions.json '.sessions[3].state = "working"'
q r2d2 poll >/dev/null
check "none at the limit, then one: the limit's notice in the singular" "$(since "$n" | grep limit)" "$(line "1 session waits at the limit")"

echo "## 7. under a test override, never the notify-send on PATH"
mkdir -p "$T/decoy" "$T/bare" "$T/run2"
printf '#!/bin/sh\necho "$*" >>"%s/decoy.log"\n' "$T" >"$T/decoy/notify-send"
chmod +x "$T/decoy/notify-send"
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
finish "notices (queue.sh)"
