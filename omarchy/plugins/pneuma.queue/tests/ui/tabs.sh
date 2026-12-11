#!/bin/bash
# The panel's two tabs: l and h (Right and Left) switch between QUEUE and
# SESSIONS, the shown one's word in gold, the other's in ash, with the kanji
# gloss beside the shown one in eva; on the sessions tab the queue's keys post
# nothing and j/k move the sessions' selection, not the cards'; w and t work on
# both; Esc closes; the panel opens on the queue tab while a card is open, else
# on the tab used last. Fake servers only.
source "$(dirname "$0")/lib.sh"
guard

esc() { $H/key.sh -k Escape; }
nnew() { since | grep -c .; }
pnew() { psince | grep -c .; }
both() { mode ok; pmode ok; load "$1"; pload "$2"; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == TextField* ]] && esc; }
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

log ""
log "## Tabs ($(date +%T)); plugin $PLUGIN; look $($H/ipc.sh theme)"
echo '{"delay": 600}' > $S/fake/runplan.json; echo '{"delay": 600}' > $P/runplan.json
both fixture_sessions.json fixture_sessions_pneuma.json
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
check "l again: still sessions" "$(tab)" sessions
k h
check "h: the queue tab, the sessions view hidden" "$(tab) $(ses 'print(d["shown"])')" "queue False"
$H/key.sh -k Right
check "Right: sessions" "$(tab)" sessions
$H/key.sh -k Left
check "Left: queue" "$(tab)" queue

log "## 2. the queue's keys do nothing on the sessions tab"
sel r2d2/u3001; sleep 0.5; card=$(st selectedId)
k l; mark; pmark
k a; k d; k d; k 1; k r; k /; $H/key.sh -k Return; $H/key.sh -k Tab; sleep 1
check "a, d d, 1, r, /, Return, Tab post nothing on either host" "$(nnew) $(pnew)" "0 0"
check "no option marked, no field focused, the sessions tab still open" "$(st chosen) $([[ $($H/ipc.sh focusItem) == TextField* ]] && echo field || echo panel) $(tab) $(st opened)" "-1 panel sessions True"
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
n=$(webs); k w; sleep 0.8
check "w on the sessions tab: the first session's host's page (pneuma), and the panel closes" "$(webs) $(tail -1 $W/logs/xdg-open.log | grep -o 'http.*') $(st opened)" "$((n + 1)) http://127.0.0.1:8766/queue False"
openp
check "reopened with a card open: the queue tab" "$(tab)" queue
n=$(webs); k w; sleep 0.8
check "w on the queue tab: the selected card's host's page (r2d2)" "$(webs) $(tail -1 $W/logs/xdg-open.log | grep -o 'http.*')" "$((n + 1)) http://127.0.0.1:8765/queue"
openp

log "## 4. Esc closes; with no card open the panel opens on the tab used last"
k l; esc
check "Esc on the sessions tab closes the panel" "$(st opened)" False
both fixture_sessions_none.json fixture_empty.json
k l; reopen
check "no card open: reopens on the sessions tab" "$(tab)" sessions
k h; reopen
check "and on the queue tab when that was last" "$(tab)" queue

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of tabs: $(sed -n "$(grep -n "^## Tabs (" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Tabs (" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
