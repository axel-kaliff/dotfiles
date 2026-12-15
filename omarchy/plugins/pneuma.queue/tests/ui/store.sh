#!/bin/bash
# Two monitors, so two bars in one shell: each host is polled once per interval
# whatever the number of bars and open panels, 5 s while any panel is open and
# 20 s once all are closed; and what one panel posts acts on that panel only.
# Fake servers only.
source "$(dirname "$0")/lib.sh"
guard

NEW="$H/ipc.sh"
esc() { $H/key.sh -k Escape; }
keys() { [[ $($NEW focusItem) == TextField* ]] && esc; }
polls() { echo "$(grep -c /api/widget $S/fake/gets.log) $(grep -c /api/widget $P/gets.log)"; }
# polled <seconds>: how many polls each host gets in that time, r2d2's then pneuma's.
polled() { local a b; a=$(polls); sleep "$1"; b=$(polls); echo "$((${b% *} - ${a% *})) $((${b#* } - ${a#* }))"; }
idle() { for _ in $(seq 80); do [[ "$(hst r2d2 sending)$(hst pneuma sending)$(hst pneuma asking)" == "" ]] && break; sleep 0.25; done; sleep 0.3; }
shown() { [[ $($NEW where "$1") != none ]] && echo shown || echo absent; }
# bar <1|2>: the calls below go to that monitor's bar and panel.
bar() { $NEW useBar "$1"; }

log ""
log "## One store for every bar ($(date +%T)); plugin $PLUGIN; look $($NEW theme)"
echo '{"delay": 600}' > $S/fake/runplan.json; echo '{"delay": 600}' > $P/runplan.json
mode ok; pmode ok; load fixture_few.json; pload fixture_pneuma.json
hyprctl -i "$NSIG" output create headless QSECOND >/dev/null; sleep 1
QTEST_OUTPUT2=QSECOND restart; sleep 2
check "two bars, each with its own panel, closed, and both hosts' cards" \
  "$(bar 1; st opened) $(st cards) $(bar 2; st opened) $(st cards)" "False 8 False 8"

log "## 1. store-one-poller"
bar 1; $NEW refresh; sleep 2
check "store-one-poller, closed: one poll per host in the 20 s interval" "$(polled 28)" "1 1"
bar 1; openp; sleep 1
check "store-one-poller, one panel open: one poll per host each 5 s" "$(polled 11)" "2 2"
bar 2; openp; sleep 1
check "store-one-poller, both open: still one poll per host each 5 s" "$(polled 11)" "2 2"
bar 1; $NEW close; sleep 1
check "one of the two closed: still each 5 s" "$(st opened) $(polled 11)" "False 2 2"
bar 2; $NEW close; sleep 6
check "both closed: back to the 20 s interval" "$(st opened) $(polled 12)" "False 0 0"

log "## 2. a post acts on the panel that sent it"
bar 2; openp; keys; sel r2d2/u3003; bar 1; openp; keys; sel r2d2/u3003
check "both panels open on r2d2/u3003" "$(bar 1; st opened) $(st selectedId) $(bar 2; st opened) $(st selectedId)" "True u3003 True u3003"
bar 1; sleep 0.5; mark; mode refuse-run; k a; idle; mode ok; sleep 1
check "a refused accept: one post, its error on the sender's panel, none on the other" \
  "$(since | grep -c .) [$(bar 1; st error)] [$(bar 2; st error)]" "1 [r2d2 u3003: refused: the test server blocks every run in this mode] []"
bar 1; mark; k a; idle; sleep 0.5
check "an accept: one post; the sender's next card is unlocked" "$(since | grep -c .) $(st changed)" "1 False"
check "the other panel's next card, put there by someone else's send, is locked" "$(bar 2; st changed)" True
check "the note shows on the sender's panel only" "[$(bar 1; st note)] [$(bar 2; st note)]" "[Started u3003 on r2d2; its output shows under RUNS when it ends] []"
mode slow-post; bar 1; sel r2d2/g9; bar 2; sel r2d2/g9; bar 1; sleep 0.5; k a
curl -s -m 5 "http://127.0.0.1:18765/ctl/settle?id=g9" >/dev/null; idle; mode ok; sleep 2.5
check "settled elsewhere meanwhile: noted on the sender's panel only" "[$(bar 1; st note)] [$(bar 2; st note)]" "[g9 was already settled elsewhere on r2d2] []"
bar 2; $NEW close; bar 1; $NEW close; sleep 0.5

log "## 3. an ask empties the field of the panel that sent it"
pload fixture_asks.json
for b in 2 1; do bar $b; openp; keys; k l; k l; sleep 0.3; $NEW askText "ask of bar $b"; done
text2() { $NEW asks | jq -r .field.text; }
check "both panels hold a typed ask" "[$(bar 1; text2)] [$(bar 2; text2)]" "[ask of bar 1] [ask of bar 2]"
bar 1; [[ $($NEW focusItem) == TextField* ]] || k n; pmark; k -k Return; idle
check "one ask posted; the other panel keeps its text" "$(psince | grep -c /api/ask) [$(bar 1; text2)] [$(bar 2; text2)]" "1 [] [ask of bar 2]"
check "the herald shows on the sender's panel only" "$(bar 1; shown 'Ask sent to pneuma') $(bar 2; shown 'Ask sent to pneuma')" "shown absent"
bar 2; $NEW close; bar 1; $NEW close

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
load fixture.json; pload fixture_pneuma.json
restart; hyprctl -i "$NSIG" output remove QSECOND >/dev/null; openp
log "## end of one store: $(sed -n "$(grep -n "^## One store" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## One store" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
