#!/bin/bash
# Two-host edge cases: a host down since start shows in the header; a refused
# post's error names its host and card even after the selection moved; reject
# and settled-elsewhere notes name the host; the bar tooltip keeps the count
# while a host is stale. Fake servers only.
source "$(dirname "$0")/lib.sh"
guard

nnew() { since | grep -c .; }
empty() { [[ $1 == "" || $1 == None ]]; }
idle() { for _ in $(seq 80); do empty "$(hst r2d2 sending)" && empty "$(hst pneuma sending)" && break; sleep 0.25; done; sleep 0.3; }
esc() { $H/key.sh -k Escape; }
shown() { [[ $($H/ipc.sh where "$1") != none ]] && echo shown || echo absent; }
pick() { sel "$1"; sleep 0.5; }
waitfor() { for _ in $(seq 40); do [[ $(hst $1 $2) == "$3" ]] && return 0; sleep 0.25; done; return 1; }
tip() { $H/ipc.sh badge | python3 -c 'import json,sys; print(json.load(sys.stdin)["tooltip"])'; }

log ""
log "## Two-host review fixes ($(date +%T)); plugin $PLUGIN"
echo '{"delay": 600}' > $S/fake/runplan.json; echo '{"delay": 600}' > $P/runplan.json

log "## 1. a host down since start (never loaded, no cache) is named in the header"
mode ok; load fixture_few.json
refake stop pneuma; stopq >/dev/null; rm -f $XDG_RUNTIME_DIR/pneuma-queue-test/poll-pneuma.json
restart; sleep 1; waitfor pneuma stale True; openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc
check "pneuma stale and never loaded; r2d2 has 4 cards" "$(hst pneuma stale) $(hst pneuma loaded) $(hst r2d2 count)" "True False 4"
check "the header names it: CONNECTING and the countdown" "$(like '·  PNEUMA CONNECTING · RETRYING (IN [0-9]+ S|NOW)' "$(text '·  PNEUMA')")" yes
check "the tooltip keeps the count and names it" "$(tip)" "4 decisions waiting · queue unreachable on pneuma"
refake fixture_pneuma.json pneuma; pmode ok; $H/ipc.sh refresh; waitfor pneuma stale False; sleep 0.5
check "pneuma back: no phrase for it in the header" "$(text '·  PNEUMA')" none
check "tooltip: the sum only" "$(tip)" "8 decisions waiting"

log "## 2. a refused post's error names its host and card, wherever the selection is"
mode slow-post; pick r2d2/u3003; k a
check "r2d2/u3003 in flight" "$(hst r2d2 sending)" u3003
pick pneuma/u3001; mode refuse-run; idle; mode ok
check "the selection stayed on pneuma/u3001" "$(st selectedId)" pneuma/u3001
check "the error names r2d2 and u3003" "$(st error)" "r2d2 u3003: refused: the test server blocks every run in this mode"

log "## 3. notes name the host"
pick pneuma/u3010; k dd; idle
check "reject note" "$(st note)" "Rejected u3010 on pneuma"
mode slow-post; pick r2d2/g9; k a; curl -s "http://127.0.0.1:18765/ctl/settle?id=g9" >/dev/null; idle; mode ok; sleep 2.5
check "settled-elsewhere note" "$(st note)" "g9 was already settled elsewhere on r2d2"

log "## 4. an unreachable host's error names it once"
mode ok; pmode slow-post; pick pneuma/u3003; k a
check "pneuma/u3003 in flight" "$(hst pneuma sending)" u3003
refake stop pneuma; idle
check "the error" "$(st error)" "u3003: Couldn't reach pneuma, so this may not have been sent. Check the web page."
refake fixture_pneuma.json pneuma; pmode ok; $H/ipc.sh refresh; waitfor pneuma stale False

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of two-host review fixes: $(sed -n "$(grep -n "^## Two-host review fixes" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Two-host review fixes" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
