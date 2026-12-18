#!/bin/bash
# The link to each host in words: while a host is unreachable the header says
# when it was last seen and counts down to the next try, which comes 2, 5, then
# 10 s after the failures; its rows dim; the empty state repeats the countdown;
# the view is live again at the next try once the host is back; a host never
# heard from says CONNECTING, one without /api/widget DASHBOARD TOO OLD; after a
# restart while the host is down the cached view says when it was last seen, with
# the date when not today. Fake servers only.
source "$(dirname "$0")/lib.sh"
guard
CACHE=$XDG_RUNTIME_DIR/pneuma-queue-test/poll-r2d2.json

esc() { $H/key.sh -k Escape; }
# waitfor <host> <field> <value> [seconds, default 15]
waitfor() { for _ in $(seq $(( ${4:-15} * 4 ))); do [[ $(hst $1 $2) == "$3" ]] && return 0; sleep 0.25; done; return 1; }
both() { mode ok; pmode ok; load "$1"; pload "$2"; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc; }
# secs <phrase>: its countdown in seconds, 0 for NOW.
secs() { python3 -c 'import re,sys; m=re.search(r"RETRYING (?:IN (\d+) S|NOW)", sys.argv[1]); print(m and (m.group(1) or 0))' "$1"; }
opacity() { $H/ipc.sh rows | python3 -c 'import json,sys; rows=json.load(sys.stdin); print(sorted(set((r["host"], r["opacity"]) for r in rows)))'; }
gets() { grep -c . $S/fake/gets.log; }
# format <text prefix>: that Text's textFormat (0 plain, 2 auto).
format() { $H/ipc.sh textInfo "$1" | python3 -c 'import json,sys; print(json.load(sys.stdin)["format"])'; }

log ""
log "## Link to each host ($(date +%T)); plugin $PLUGIN"
both fixture_few.json fixture_pneuma.json

log "## 1. both live: no link words in the header, rows at full strength"
check "no phrase for either host" "$(text '·  R2D2') $(text '·  PNEUMA')" "none none"
check "rows of both hosts at opacity 1" "$(opacity)" "[('pneuma', 1), ('r2d2', 1)]"

log "## 2. r2d2 fails: LAST SEEN and a countdown that decreases"
mode get-fail; $H/ipc.sh refresh; waitfor r2d2 stale True
a=$(text '·  R2D2') seen=$(date -d @$(( $(hst r2d2 lastGoodAt | cut -d. -f1) / 1000 )) +%H:%M)
check "the header: R2D2 LAST SEEN <the last good poll's clock> · RETRYING IN n S" "$(like "·  R2D2 LAST SEEN $seen · RETRYING IN [0-9]+ S" "$a")" yes
# Two reads 2.2 s apart from a countdown of 6 s or more (the third failure's
# 10 s), so no retry falls between them however late the second's tick.
for _ in $(seq 80); do a=$(text '·  R2D2'); (( $(secs "$a") >= 6 )) && break; sleep 0.25; done
sleep 2.2; b=$(text '·  R2D2')
check "2.2 s later it counts down" "$(( $(secs "$b") < $(secs "$a") ))" 1
check "r2d2's rows dim to 0.6, pneuma's stay at 1" "$(opacity)" "[('pneuma', 1), ('r2d2', 0.6)]"
sel r2d2/u3001
check "the footer keeps the reason" "$(text "Can't reach the queue on r2d2")" "Can't reach the queue on r2d2 ($(hst r2d2 reason)); sending is off until it reconnects"
check "  as plain text, as the reason came" "$(format "Can't reach the queue on r2d2")" 0
$H/shot.sh L1-link-stale 990x720+935+30 >/dev/null

log "## 3. a try in flight: RETRYING NOW"
mode slow
for _ in $(seq 60); do [[ $(text '·  R2D2') == *"RETRYING NOW" ]] && break; sleep 0.25; done
check "a hanging try says RETRYING NOW" "$(like '·  R2D2 LAST SEEN [0-9:]+ · RETRYING NOW' "$(text '·  R2D2')")" yes
# It gives up at queue.sh's 10 s timeout.
for _ in $(seq 80); do [[ $(text '·  R2D2') == *" S" ]] && break; sleep 0.25; done

log "## 4. r2d2 back: live at the next try, with no refresh"
s=$(secs "$(text '·  R2D2')"); mode ok
waitfor r2d2 stale False $((s + 3))
check "live within the ${s} s the header gave, no phrase, rows at 1" "$(hst r2d2 stale) $(text '·  R2D2') $(opacity)" "False none [('pneuma', 1), ('r2d2', 1)]"

log "## 5. the tries come 2, 5, then 10 s after the failures"
# A fresh fake: the slow one logs section 3's try only when its 30 s sleep ends.
refake fixture_few.json r2d2; $H/ipc.sh refresh; waitfor r2d2 stale False
sleep 0.5; n=$(gets); mode get-fail; $H/ipc.sh refresh
for _ in $(seq 100); do (( $(gets) >= n + 4 )) && break; sleep 0.25; done
check "the gaps between the first four tries" "$(tail -n +$((n + 1)) $S/fake/gets.log | head -4 | python3 -c 'import json,sys; t=[json.loads(l)["t"] for l in sys.stdin]; print(" ".join(str(round(b - a)) for a, b in zip(t, t[1:])))')" "2 5 10"
sleep 0.5
check "after the 4th failure the header counts down from at most 20" "$(( $(secs "$(text '·  R2D2')") <= 20 ))" 1
mode ok; $H/ipc.sh refresh; waitfor r2d2 stale False

log "## 6. a dashboard without /api/widget"
mode old; $H/ipc.sh refresh; waitfor r2d2 stale True
check "the header: R2D2 DASHBOARD TOO OLD" "$(text '·  R2D2')" "·  R2D2 DASHBOARD TOO OLD"
mode ok; $H/ipc.sh refresh; waitfor r2d2 stale False

log "## 7. the empty state repeats the countdown"
both fixture_empty.json fixture_empty.json
mode get-fail; $H/ipc.sh refresh; waitfor r2d2 stale True; sleep 0.3
a=$(text 'R2D2 LAST SEEN')
check "CAN'T REACH THE QUEUE, the countdown line under it" "$(text "CAN'T REACH") | $(like 'R2D2 LAST SEEN [0-9:]+ · RETRYING (IN [0-9]+ S|NOW)' "$a")" "CAN'T REACH THE QUEUE | yes"
for _ in $(seq 80); do a=$(text 'R2D2 LAST SEEN'); (( $(secs "$a") >= 6 )) && break; sleep 0.25; done
sleep 2.2
check "it counts down too" "$(( $(secs "$(text 'R2D2 LAST SEEN')") < $(secs "$a") ))" 1
check "the key line names the reason, as plain text" "$(text 'r2d2: ') | $(format 'r2d2: ')" "r2d2: $(hst r2d2 reason)  ·  w web page  ·  t theme  ·  Esc close  ·  ? keys | 0"
$H/shot.sh L2-link-empty-stale 990x720+935+30 >/dev/null
mode ok; $H/ipc.sh refresh; waitfor r2d2 stale False

check "harness log has no QML warnings (before the restarts)" "$(qlog | grep -c .)" 0

log "## 8. a restart while r2d2 is down: the cached view, last seen at the cache's time"
both fixture_few.json fixture_pneuma.json
refake stop r2d2; touch -d "today 00:05" $CACHE; restart; sleep 2; openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc
check "r2d2's cached cards, stale" "$(hst r2d2 cards) $(hst r2d2 stale)" "g9,u3001,u3002,u3003 True"
check "the header: R2D2 LAST SEEN 00:05" "$(like '·  R2D2 LAST SEEN 00:05 · RETRYING (IN [0-9]+ S|NOW)' "$(text '·  R2D2')")" yes
touch -d "yesterday 14:05" $CACHE; restart; sleep 2; openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc
check "a cache from yesterday: its date before the clock" "$(like "·  R2D2 LAST SEEN $(date -d yesterday +%m-%d) 14:05 · RETRYING (IN [0-9]+ S|NOW)" "$(text '·  R2D2')")" yes
refake fixture_few.json r2d2; mode ok; $H/ipc.sh refresh; waitfor r2d2 stale False

log "## 9. a host never heard from"
refake stop pneuma; stopq; rm -f $XDG_RUNTIME_DIR/pneuma-queue-test/poll-pneuma.json
restart; waitfor pneuma stale True; openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc
check "the header: PNEUMA CONNECTING and the countdown" "$(like '·  PNEUMA CONNECTING · RETRYING (IN [0-9]+ S|NOW)' "$(text '·  PNEUMA')")" yes
refake fixture_pneuma.json pneuma; pmode ok; $H/ipc.sh refresh; waitfor pneuma stale False
check "pneuma heard: no phrase" "$(text '·  PNEUMA')" none

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of link: $(sed -n "$(grep -n "^## Link to each host" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Link to each host" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
