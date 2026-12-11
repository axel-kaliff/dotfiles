#!/bin/bash
# Two hosts in the one panel: r2d2 = fake/ on 18765, pneuma = fake2/ on 18766.
# Both hosts' cards listed with pills, the same id on both selectable apart,
# each send reaches its card's own host only, one host down stales only its
# cards, the bar counts both. Fake servers only (guard aborts otherwise).
source "$(dirname "$0")/lib.sh"
guard
pid=$(cat "$W/qs.pid")

nnew() { since | grep -c .; }
pnew() { psince | grep -c .; }
empty() { [[ $1 == "" || $1 == None ]]; }
idle() { for _ in $(seq 80); do empty "$(hst r2d2 sending)" && empty "$(hst pneuma sending)" && break; sleep 0.25; done; sleep 0.3; }
ret() { $H/key.sh -k Return; }
esc() { $H/key.sh -k Escape; }
shown() { [[ $($H/ipc.sh where "$1") != none ]] && echo shown || echo absent; }
pick() { sel "$1"; sleep 0.5; }
key() { st selectedId; }
first() { python3 -c 'import json,sys; r=json.loads(sys.stdin.readline()); print(r["path"], r["status"], r["body"])'; }
sha() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print([c for c in d["items"]+d["gates"] if c["id"]==sys.argv[2]][0]["sha256"])' $S/fake/$1 $2; }
rows() { $H/ipc.sh rows | python3 -c "import json,sys; rows=json.load(sys.stdin); $1"; }
dpills() { $H/ipc.sh detailPills | python3 -c 'import json,sys; print(" ".join(json.load(sys.stdin)[:2]))'; }
bf() { $H/ipc.sh bonfire | python3 -c 'import json,sys; d=json.load(sys.stdin); print(" ".join(str(d[k]) for k in sys.argv[1:]))' "$@"; }
waitfor() { for _ in $(seq 40); do [[ $(hst $1 $2) == "$3" ]] && return 0; sleep 0.25; done; return 1; }
both() { mode ok; pmode ok; load "$1"; pload "$2"; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == TextField* ]] && esc; }
reopen() { [[ $(st opened) == True ]] && $H/ipc.sh close; sleep 0.3; openp; [[ $($H/ipc.sh focusItem) == TextField* ]] && esc; }

log ""
log "## Two hosts in the panel ($(date +%T)); plugin $PLUGIN; harness pid $pid; r2d2 = fake on 18765, pneuma = fake2 on 18766 (guard passed)"
# Runs timed from now: both hosts' fixtures written at the same moment.
(cd $S/fake && python3 -I make_fixtures.py && python3 -I make_pneuma_fixture.py)
echo '{"delay": 600}' > $S/fake/runplan.json; echo '{"delay": 600}' > $P/runplan.json
both fixture_few.json fixture_pneuma.json

log "## 1. both hosts' cards in one list, oldest first, each row with its host's pill"
check "8 open cards: 4 + 4" "$(st cards) $(hst r2d2 count) $(hst pneuma count)" "8 4 4"
check "merged order (gates first, then by created), runs after" "$(st keys)" "r2d2/g9,pneuma/g1,pneuma/u3003,r2d2/u3001,pneuma/u3001,r2d2/u3002,pneuma/u3010,r2d2/u3003,pneuma/u7001,pneuma/u7002,pneuma/u7003"
check "every row made shows its host's pill" "$(rows 'print(len(rows) > 0 and all(r["pill"] == r["host"] for r in rows), sorted(set(r["host"] for r in rows)))')" "True ['pneuma', 'r2d2']"
check "bar: the sum, lit" "$($H/ipc.sh bar)" '{"count":"8","lit":true,"animated":true}'
check "tooltip and badge" "$($H/ipc.sh badge)" '{"tooltip":"8 decisions waiting","badge":false}'
$H/shot.sh K1-two-hosts 990x720+935+30 >/dev/null

log "## 2. the same id on both hosts, selected apart"
pick r2d2/u3001
check "r2d2/u3001: its title, its host pill in the detail header" "$(key) | $(st title) | $(dpills)" "u3001 | Pick a colour for the sample plot | r2d2 question"
check "one row selected, r2d2's" "$(rows 'print([r["key"] for r in rows if r["selected"]])')" "['r2d2/u3001']"
pick pneuma/u3001
check "pneuma/u3001: its title, its host pill" "$(key) | $(st title) | $(dpills)" "pneuma/u3001 | Name the laptop demo | pneuma question"
check "one row selected, pneuma's" "$(rows 'print([r["key"] for r in rows if r["selected"]])')" "['pneuma/u3001']"
check "recommended option is pneuma's own" "$(shown 'Ember (recommended)') $(shown 'Teal (recommended)')" "shown absent"
$H/shot.sh K2-pneuma-question 990x720+935+30 >/dev/null
mark; pmark
pick r2d2/u3001; k /; $H/key.sh red; esc
pick pneuma/u3001
check "a draft on r2d2/u3001 is not pneuma/u3001's" "[$(st draft)]" "[]"
pick r2d2/u3001
check "and comes back on r2d2/u3001" "[$(st draft)]" "[red]"
k /; $H/key.sh -k BackSpace -k BackSpace -k BackSpace; esc
check "no posts from typing" "$(nnew) $(pnew)" "0 0"
pick pneuma/u3003
check "accept hint names pneuma" "$(shown 'a accept (runs it now on pneuma)  ·  d d reject  ·  w web  ·  Esc close')" shown
pick r2d2/u3003
check "accept hint names r2d2" "$(shown 'a accept (runs it now on r2d2)  ·  d d reject  ·  w web  ·  Esc close')" shown

log "## 3. each send goes to its card's own host"
mark; pmark; pick pneuma/u3003; k a; sleep 0.4
check "herald: Running u3003 on pneuma" "$(shown 'Running u3003 on pneuma  ·  other')" shown
idle
check "a on pneuma/u3003: one run at pneuma's fake, with pneuma's sha" "$(pnew) $(psince | head -1 | first)" "1 /api/queue/run 202 {\"id\":\"u3003\",\"sha256\":\"$(sha fixture_pneuma.json u3003)\"}"
check "  none at r2d2's" "$(nnew)" 0
check "note names pneuma" "$(st note)" "Started u3003 on pneuma; its output shows under RUNS when it ends"
check "pneuma/u3003 under RUNS, r2d2/u3003 still open" "$(st keys | tr ',' '\n' | grep -n 'u3003$' | tr '\n' ' ')" "7:r2d2/u3003 8:pneuma/u3003 "
mark; pmark; pick r2d2/u3003; k a; idle
check "a on r2d2/u3003: one run at r2d2's fake, with r2d2's sha" "$(nnew) $(since | head -1 | first)" "1 /api/queue/run 202 {\"id\":\"u3003\",\"sha256\":\"$(sha fixture_few.json u3003)\"}"
check "  none at pneuma's" "$(pnew)" 0
check "note names r2d2" "$(st note)" "Started u3003 on r2d2; its output shows under RUNS when it ends"
mark; pmark; pick pneuma/u3001; k a; sleep 0.4
check "herald: Answer sent to pneuma" "$(shown 'Answer sent to pneuma')" shown
idle
check "a on pneuma/u3001: pneuma's recommended option, at pneuma's fake only" "$(pnew) $(nnew) $(psince | head -1 | first)" '1 0 /api/queue/answer 200 {"id":"u3001","option":"Ember (recommended)","text":""}'
mark; pmark; pick r2d2/u3001; k a; idle
check "a on r2d2/u3001: r2d2's recommended option, at r2d2's fake only" "$(nnew) $(pnew) $(since | head -1 | first)" '1 0 /api/queue/answer 200 {"id":"u3001","option":"Teal (recommended)","text":""}'
mark; pmark; pick pneuma/u3010; k dd; sleep 0.4
check "herald: Rejected on pneuma" "$(shown 'Rejected on pneuma')" shown
idle
check "d d on pneuma/u3010: one reject at pneuma's fake only" "$(pnew) $(nnew) $(psince | head -1 | first)" '1 0 /api/queue/reject 200 {"id":"u3010"}'

log "## 4. one host down stales only its cards; the other still sends"
both fixture_few.json fixture_pneuma.json
refake stop pneuma; $H/ipc.sh refresh; waitfor pneuma stale True
check "pneuma stale, r2d2 fresh" "$(hst pneuma stale) $(hst r2d2 stale)" "True False"
check "header: PNEUMA STALE" "$(shown '·  PNEUMA STALE <1m')" shown
check "badge, and the tooltip names pneuma" "$($H/ipc.sh badge)" '{"tooltip":"8 decisions waiting · queue unreachable on pneuma","badge":true}'
check "bar keeps both counts, flames live for r2d2's" "$($H/ipc.sh bar)" '{"count":"8","lit":true,"animated":true}'
mark; pick pneuma/u3001
check "pneuma/u3001: sending off" "$(st live)" False
check "status names pneuma" "$(shown "Can't reach the queue on pneuma ($(hst pneuma reason)); sending is off until it reconnects")" shown
k a; k 1; ret; k a; sleep 0.5
check "a, 1 Enter on pneuma/u3001 send nothing" "[$(hst pneuma sending)] $(nnew)" "[] 0"
pick pneuma/u3003; k a; click Accept 2>/dev/null; k dd; sleep 0.5
check "a, click, d d on pneuma/u3003 send nothing" "[$(hst pneuma sending)] $(nnew)" "[] 0"
$H/shot.sh K3-pneuma-stale 990x720+935+30 >/dev/null
pick r2d2/u3002
check "r2d2/u3002: live, no stale line" "$(st live) $(shown "Can't reach the queue on pneuma ($(hst pneuma reason)); sending is off until it reconnects")" "True absent"
k a; idle
check "a on r2d2/u3002 posts at r2d2's fake" "$(nnew) $(since | head -1 | first)" '1 /api/queue/answer 200 {"id":"u3002","option":"Quick refresh (recommended)","text":""}'
mark; pick r2d2/u3003; k a; idle
check "a on r2d2/u3003 runs at r2d2's fake" "$(nnew) $(since | head -1 | first | cut -d' ' -f1-2)" "1 /api/queue/run 202"
refake fixture_pneuma.json pneuma; $H/ipc.sh refresh; waitfor pneuma stale False
check "pneuma back: fresh, header without STALE" "$(hst pneuma stale) $(shown '·  PNEUMA STALE <1m')" "False absent"
log "  -- and the other way round"
both fixture_few.json fixture_pneuma.json
refake stop r2d2; $H/ipc.sh refresh; waitfor r2d2 stale True
check "r2d2 stale, pneuma fresh" "$(hst r2d2 stale) $(hst pneuma stale)" "True False"
check "tooltip names r2d2" "$($H/ipc.sh badge)" '{"tooltip":"8 decisions waiting · queue unreachable on r2d2","badge":true}'
pick r2d2/u3003; k a; k dd; sleep 0.5
check "r2d2/u3003: sending off, nothing sent" "$(st live) [$(hst r2d2 sending)]" "False []"
check "status names r2d2" "$(shown "Can't reach the queue on r2d2 ($(hst r2d2 reason)); sending is off until it reconnects")" shown
pmark; pick pneuma/u3003; k a; idle
check "a on pneuma/u3003 runs at pneuma's fake" "$(pnew) $(psince | head -1 | first | cut -d' ' -f1-2)" "1 /api/queue/run 202"
refake fixture_few.json r2d2; mode ok; $H/ipc.sh refresh; waitfor r2d2 stale False
check "r2d2 back" "$(hst r2d2 stale)" False

log "## 5. the bar is the sum; the bonfire needs both empty"
both fixture_empty.json fixture_pneuma.json
check "r2d2 0 + pneuma 4" "$($H/ipc.sh bar) $($H/ipc.sh badge)" '{"count":"4","lit":true,"animated":true} {"tooltip":"4 decisions waiting","badge":false}'
both fixture_few.json fixture_empty.json
check "r2d2 4 + pneuma 0" "$($H/ipc.sh bar)" '{"count":"4","lit":true,"animated":true}'
both fixture_empty.json fixture_empty.json; reopen
check "both empty: sword rests, Nothing waiting" "$($H/ipc.sh bar) $($H/ipc.sh badge)" '{"lit":false,"animated":false} {"tooltip":"Nothing waiting","badge":false}'
check "both empty: full-body bonfire, lit" "$(st emptyState) $(bf visible running lit) $(shown "$(idleword)")" "True True True True shown"
both fixture_empty.json fixture_one.json; reopen
check "one card on pneuma only: count 1, selected, no bonfire" "$($H/ipc.sh bar | python3 -c 'import json,sys; print(json.load(sys.stdin)["count"])') $(key) $(bf visible)" "1 pneuma/u4001 False"
pmark; sleep 0.5; k a; idle
check "accepting it answers pneuma; with none open on either host, the bonfire" "$(pnew) [$(key)] $(bf visible lit)" "1 [] True True"
both fixture_empty.json fixture_empty.json
refake stop pneuma; $H/ipc.sh refresh; waitfor pneuma stale True; sleep 0.3
check "both empty, pneuma down: cold bonfire, CAN'T REACH, pneuma's reason" "$(bf visible lit) $(shown "CAN'T REACH THE QUEUE") $(shown "pneuma: $(hst pneuma reason)  ·  w web page  ·  t theme  ·  Esc close")" "True False shown shown"
refake fixture_pneuma.json pneuma

log "## 6. runs from both hosts"
both fixture_idle.json fixture_pneuma.json
check "running first (newest first), then ended newest first, across hosts" "$(st keys | tr ',' '\n' | grep u7 | tr '\n' ' ')" "r2d2/u7001 pneuma/u7001 pneuma/u7002 r2d2/u7002 r2d2/u7003 pneuma/u7003 r2d2/u7004 "
check "both failed u7003 rows show a dot" "$(rows 'print(sorted(r["key"] for r in rows if r["dot"]))')" "['pneuma/u7003', 'r2d2/u7003']"
pick pneuma/u7003
check "selecting pneuma/u7003 marks only it seen; its detail has pneuma's pill" "$(st viewed) $(dpills)" "pneuma/u7003 pneuma other"
pick r2d2/u7004
check "pneuma/u7003's dot is gone, r2d2/u7003's stays" "$(rows 'print(sorted(r["key"] for r in rows if r["dot"]))')" "['r2d2/u7003']"
echo '{"delay": 3, "rc": 0, "output": "laptop done"}' > $P/runplan.json
pmark; pick pneuma/u3003; k a; idle
for _ in $(seq 40); do [[ $(hst pneuma runs) == *u3003:done* ]] && break; sleep 0.25; done; sleep 0.2
check "its end heralds Done u3003 on pneuma" "$(shown 'Done u3003 on pneuma')" shown
echo '{"delay": 600}' > $P/runplan.json

log "## 7. a send in flight on one host does not hold the other"
both fixture_few.json fixture_pneuma.json
mark; pmark; pmode slow-post; pick pneuma/u3001; k a; sleep 0.3
check "pneuma/u3001 in flight" "$(hst pneuma sending) $(hst pneuma doing)" "u3001 answer"
pick pneuma/u3010
check "another pneuma card waits: not live; Sending... only on the answer's own card; Reject shown" "$(st live) $(shown 'Sending...') $(shown Reject)" "False absent shown"
pick r2d2/u3001
check "an r2d2 card is live meanwhile, no Sending..." "$(st live) $(shown 'Sending...')" "True absent"
k a; sleep 1
check "a on r2d2/u3001 posts at once while pneuma's is held" "$(nnew) $(hst pneuma sending)" "1 u3001"
idle; pmode ok
check "then pneuma's lands: one answer each" "$(nnew) $(pnew)" "1 1"

check "harness log has no QML warnings (before the restart)" "$(qlog | grep -c .)" 0

log "## 8. each host's cache across a restart"
both fixture_few.json fixture_pneuma.json
refake stop pneuma; restart; sleep 2
check "pneuma down at start: its cached cards, marked stale; r2d2 fresh" "$(hst pneuma cards) $(hst pneuma loaded) $(hst pneuma stale) $(hst r2d2 stale)" "g1,u3003,u3001,u3010 True True False"
refake fixture_pneuma.json pneuma; $H/ipc.sh refresh; waitfor pneuma stale False
openp

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of two hosts (panel): $(sed -n "$(grep -n "^## Two hosts in the panel" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Two hosts in the panel" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
