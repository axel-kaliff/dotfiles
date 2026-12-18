#!/bin/bash
# The panel's tabs: l and h (Right and Left) step through QUEUE, SESSIONS and
# ASKS, the shown one's word in gold, the other's in ash, with the kanji
# gloss beside the shown one in eva; on the sessions tab the queue's keys post
# nothing and j/k move the sessions' selection, not the cards'; w and t work on
# both; Esc closes; the panel opens on the queue tab while a card is open, else
# on the tab used last; a switch, by click or key, takes the keys from the
# reply field, and back on the queue tab a card waits 400 ms for a again, and
# one that came unbidden meanwhile waits for a click; m, i and x on the queue
# tab post nothing and give no field the keys. Fake servers only.
source "$(dirname "$0")/lib.sh"
guard

esc() { $H/key.sh -k Escape; }
nnew() { since | grep -c .; }
pnew() { psince | grep -c .; }
both() { mode ok; pmode ok; load "$1"; pload "$2"; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc; }
reopen() { [[ $(st opened) == True ]] && $H/ipc.sh close; sleep 0.4; openp; }
tab() { st tab; }
ses() { $H/ipc.sh sessions | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
colour() { $H/ipc.sh textInfo "$1" | python3 -c 'import json,sys; print(json.load(sys.stdin)["color"])'; }
words() { [[ $(colour QUEUE) == $($H/ipc.sh tone "$1") && $(colour SESSIONS) == $($H/ipc.sh tone "$2") ]] && echo "QUEUE $1, SESSIONS $2" || echo "QUEUE $(colour QUEUE), SESSIONS $(colour SESSIONS)"; }
eva() { $H/ipc.sh theme | python3 -c 'import json,sys; print(json.load(sys.stdin)["panel"])'; }
shown() { [[ $($H/ipc.sh where "$1") != none ]] && echo shown || echo absent; }
# glosses: which tab word has its kanji beside it ("none" in Dark Souls).
glosses() { echo "$(shown 待ち行列) $(shown セッション)"; }
webs() { grep -c . $W/logs/xdg-open.log 2>/dev/null || echo 0; }
keys() { [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && echo field || echo panel; }

log ""
log "## Tabs ($(date +%T)); plugin $PLUGIN; look $($H/ipc.sh theme)"
echo '{"delay": 600}' > $S/fake/runplan.json; echo '{"delay": 600}' > $P/runplan.json
pfirst; both fixture_sessions.json fixture_sessions_pneuma.json
reopen

log "## 1. l and h, Right and Left"
check "a card is open: the panel opens on the queue tab" "$(tab)" queue
check "QUEUE gold, SESSIONS ash" "$(words gold ash)" "QUEUE gold, SESSIONS ash"
[[ $(eva) == True ]] && g="shown absent" || g="absent absent"
check "the gloss beside QUEUE in eva only" "$(glosses)" "$g"
k l
check "l: the sessions tab" "$(tab) $(ses 'print(d["shown"])')" "sessions True"
check "SESSIONS gold, QUEUE ash" "$(words ash gold)" "QUEUE ash, SESSIONS gold"
[[ $(eva) == True ]] && g="absent shown" || g="absent absent"
check "the gloss beside SESSIONS in eva only" "$(glosses)" "$g"
k l
check "l again: the asks tab" "$(tab)" asks
k l
check "l on the last tab: still asks" "$(tab)" asks
k h; k h
check "h twice: the queue tab, the sessions view hidden" "$(tab) $(ses 'print(d["shown"])')" "queue False"
$H/key.sh -k Right
check "Right: sessions" "$(tab)" sessions
$H/key.sh -k Left
check "Left: queue" "$(tab)" queue

log "## 2. the queue's keys do nothing on the sessions tab"
sel r2d2/u3001; sleep 0.5; card=$(st selectedId)
k l; mark; pmark
k a; k d; k d; k 1; k r; k /; $H/key.sh -k Return; $H/key.sh -k Tab; sleep 1
check "a, d d, 1, r, /, Return, Tab post nothing on either host" "$(nnew) $(pnew)" "0 0"
check "no option marked, no field focused, the sessions tab still open" "$(st chosen) $([[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && echo field || echo panel) $(tab) $(st opened)" "-1 panel sessions True"
first=$(ses 'print(d["sel"])')
k j
check "j moves the sessions' selection" "$(ses 'print(d["sel"] != "'"$first"'" and d["sel"] == d["rows"][1]["key"])')" True
check "  and not the cards'" "$(st selectedId)" "$card"
k k
check "k moves it back" "$(ses 'print(d["sel"])')" "$first"

log "## 3. t and w on both tabs"
before=$(eva); k t; sleep 0.6
check "t on the sessions tab switches the look" "$(eva)" "$([[ $before == True ]] && echo False || echo True)"
k t; sleep 0.6
check "t again switches it back" "$(eva)" "$before"
$H/key.sh $(printf -- '-k j %.0s' $(seq 8)); n=$(webs); k w; sleep 0.8
check "w on the sessions tab: the last session's host's page (pneuma), and the panel closes" "$(webs) $(tail -1 $W/logs/xdg-open.log | grep -o 'http.*') $(st opened)" "$((n + 1)) http://127.0.0.1:8766/queue False"
openp
check "reopened with a card open: the queue tab" "$(tab)" queue
n=$(webs); k w; sleep 0.8
check "w on the queue tab: the selected card's host's page (r2d2)" "$(webs) $(tail -1 $W/logs/xdg-open.log | grep -o 'http.*')" "$((n + 1)) http://127.0.0.1:8765/queue"
openp

log "## 4. Esc closes; with no card open the panel opens on the tab used last"
k l; esc
check "Esc on the sessions tab closes the panel" "$(st opened)" False
both fixture_sessions_none.json fixture_empty.json
[[ $(tab) == sessions ]] || k l; reopen
check "no card open: reopens on the sessions tab" "$(tab)" sessions
k h; reopen
check "and on the queue tab when that was last" "$(tab)" queue

log "## 5. a switch takes the keys from the reply field"
both fixture_sessions.json fixture_sessions_pneuma.json
[[ $(tab) == queue ]] || k h
sel r2d2/u3001; k /; sleep 0.3
check "/ on a question: the reply field has the keys" "$(keys)" field
mark; pmark
click SESSIONS
check "a click on SESSIONS: the sessions tab, the keys with the panel" "$(tab) $(keys)" "sessions panel"
k j; $H/key.sh -k Return; sleep 1
check "  j and Return there post nothing; the card's draft stays empty" "$(nnew) $(pnew) [$(st draft)]" "0 0 []"
k k; k h
sel r2d2/u3002; k /; sleep 0.3; mark; pmark
click SESSIONS; k h
check "/, a click on SESSIONS, then h: the queue tab, the keys with the panel" "$(tab) $(keys)" "queue panel"
k l; k j; $H/key.sh -k Return; sleep 1
check "  then l, j and Return post nothing; the card's draft stays empty" "$(nnew) $(pnew) [$(st draft)]" "0 0 []"
k k; k h

log "## 6. back on the queue tab, a card that came meanwhile waits for a click"
both fixture_empty.json fixture_empty.json
k l
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); d["items"]=[c for c in d["items"] if c["status"] != "open" or c.get("risk") == "robot"]; json.dump(d, open(sys.argv[2], "w"))' \
  $S/fake/fixture_runs.json $S/fake/fixture_robot.json
load fixture_robot.json; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(st cards) != 0 ]] && break; sleep 0.25; done; sleep 1
check "a robot card came while the sessions tab was shown: it is selected" "$(tab) $(st selectedId)" "sessions u6004"
mark; $H/key.sh -k h -k a; sleep 1
check "h then a at once: nothing posted" "$(nnew)" 0
k a; sleep 1
check "a after 400 ms: still nothing, the card came unbidden" "$(nnew) $(st note)" "0 The card changed. Read it again."
sel u6004; sleep 0.5; k a; sleep 1
check "its row clicked, a: the run posted" "$(since | grep -c '"path": "/api/queue/run"')" 1

log "## 7. m, i and x on the queue tab"
both fixture_send.json fixture_send_pneuma.json
[[ $(tab) == queue ]] || k h
sleep 0.5; card=$(st selectedId); mark; pmark
k m; k i; k i; k x; sleep 1
check "m, i i and x: nothing posted on either host, no field has the keys, the same card selected" "$(nnew) $(pnew) $(keys) $(st selectedId)" "0 0 panel $card"

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of tabs: $(sed -n "$(grep -n "^## Tabs (" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Tabs (" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
