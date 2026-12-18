#!/bin/bash
# Two monitors, so two bars in one shell: each host is polled once per interval
# whatever the number of bars and open panels, 5 s while any panel is open and
# 20 s once all are closed; and what one panel posts acts on that panel only.
# Fake servers only.
source "$(dirname "$0")/lib.sh"
guard

NEW="$H/ipc.sh"
esc() { $H/key.sh -k Escape; }
keys() { [[ $($NEW focusItem) == @(TextField|*TextArea)* ]] && esc; }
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

log "## 3. one ask field for every panel: written in one, read in the other; the ask sent empties both"
pload fixture_asks.json; $NEW dropDrafts
for b in 2 1; do bar $b; openp; keys; k l; k l; sleep 0.3; done
k n; k 'ask of bar 1'
text2() { $NEW asks | jq -r .field.text; }
check "store-one-ask: the other panel reads the typed ask, its field off" "[$(bar 1; text2)] [$(bar 2; text2)] $(bar 2; $NEW asks | jq .field.enabled)" "[ask of bar 1] [ask of bar 1] false"
bar 1; pmark; pmode slow-post; k -k Return; sleep 1
sending() { $NEW asks | jq '.texts | index("Sending the ask to pneuma...") != null'; }
check "store-other-ask: Sending the ask on the sender's panel only" "$(bar 1; sending) $(bar 2; sending)" "true false"
idle; pmode ok
check "one ask posted; both panels' fields empty" "$(psince | grep -c /api/ask) [$(bar 1; text2)] [$(bar 2; text2)]" "1 [] []"
check "the herald shows on the sender's panel only" "$(bar 1; shown 'Ask sent to pneuma') $(bar 2; shown 'Ask sent to pneuma')" "shown absent"
bar 2; $NEW close; bar 1; $NEW close

log "## 4. another panel's post to the same host leaves this panel's keys alone"
load fixture_few.json; $NEW refresh; sleep 1.5
bar 1; openp; keys; sel r2d2/u3002; bar 2; openp; keys; sel r2d2/u3001; sleep 0.6
k -k Tab; k hello; mode slow-post; bar 1; $NEW acceptNow; sleep 0.8; bar 2; k " wxyz"
got="$(hst r2d2 sending) [$(st draft)] $([[ $($NEW focusItem) == @(TextField|*TextArea)* ]] && echo field || echo elsewhere) $(shown 'Sending...')"
esc; k a; got="$got [$(st note)]"; idle; mode ok
check "store-other-post: during the other panel's answer, the reply field keeps the keys and the words typed, no Sending..., and a says why" \
  "$got" "u3002 [hello wxyz] field absent [Another post is on its way to r2d2; send again once it lands]"
bar 2; $NEW close; bar 1; $NEW close

log "## 5. a post that may not have been sent is no refusal"
load fixture_few.json; $NEW refresh; sleep 1.5
bar 2; openp; keys; sel r2d2/u3003; bar 1; openp; keys; sel r2d2/u3003; sleep 0.6
$NEW refresh; sleep 1; refake stop r2d2; $NEW acceptNow; idle
got="[$(st error)]"
refake fixture_few.json r2d2; $NEW refresh
for _ in $(seq 40); do [[ $(hst r2d2 stale) == False ]] && break; sleep 0.25; done
mode slow-post; bar 2; sleep 0.5; $NEW acceptNow
curl -s -m 5 "http://127.0.0.1:18765/ctl/settle?id=u3003" >/dev/null; idle; mode ok; sleep 2.5
check "store-unreached: the other panel's post refused on a card settled meanwhile is noted on that panel only" \
  "$got [$(bar 1; st note)] [$(bar 2; st note)]" \
  "[u3003: Couldn't reach r2d2, so this may not have been sent. Check the web page.] [] [u3003 was already settled elsewhere on r2d2]"
bar 2; $NEW close; bar 1; $NEW close

log "## 6. readers and messages in two panels"
load fixture_send.json; $NEW refresh; sleep 1.5
skey() { python3 -c 'import json,sys; print([s for s in json.load(open(sys.argv[1]))["sessions"] if s["name"] == sys.argv[2]][0]["key"])' $S/fake/fixture_send.json "$1"; }
rd() { $NEW reader | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
KCOLD=$(skey sample-cold)
bar 1; openp; keys; bar 2; openp; keys; k l
mode slow; bar 1; $NEW readSession "r2d2/$(skey sample-warm)" >/dev/null; sleep 1
bar 2; $NEW readSession "r2d2/$KCOLD" >/dev/null; bar 1; $NEW readSession "r2d2/$(skey sample-term)" >/dev/null; mode ok
bar 2; for _ in $(seq 100); do [[ $(rd 'print(d["text"] != "" or any("Return retries" in t for t in d["texts"]))') == True ]] && break; sleep 0.25; done
check "store-readers: a reader opened while the other panel's fetches wait gets its own answer" \
  "$(rd 'print(d["open"], d["text"].split("\n")[0])')" "True $(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["text"].split("\n")[0])' $S/fake/answers/$KCOLD.json)"
k -k Escape; k l
pmode slow-ask; bar 1; $NEW readAsk q1 >/dev/null; sleep 0.5; bar 2; $NEW readAsk q2 >/dev/null; bar 1; $NEW readAsk q4 >/dev/null; pmode ok
bar 2; for _ in $(seq 40); do [[ $($NEW asks | jq .version) != -1 ]] && break; sleep 0.25; done
check "store-readers: the same for an ask" "$($NEW asks | jq -r '"\(.reading) \(.version)"')" "q2 1"
for _ in $(seq 40); do [[ $(hst r2d2 stale) == False ]] && break; sleep 0.25; done
k -k Escape; k h
ses() { $NEW sessions | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
selname() { ses 'print([r["texts"][0] for r in d["rows"] if r["selected"]][0])'; }
$H/key.sh $(printf -- '-k k %.0s' $(seq 9)); for _ in $(seq 9); do [[ $(selname) == sample-warm ]] && break; k j; done
k m; k hello; mode slow-post; bar 1; $NEW messageNow "r2d2/$(skey sample-new)" "from bar 1" >/dev/null; sleep 0.5
bar 2; k -k Return
check "store-other-message: Return during the other panel's message says why, and keeps the text" \
  "[$(st note)] [$($NEW field | jq -r .text)]" "[Another message is on its way to r2d2; Return sends once it lands] [hello]"
sleep 5; mode ok
bar 2; $NEW close; bar 1; $NEW close

log "## 7. a post to the other host leaves this panel's own post in flight"
load fixture_few.json; pload fixture_pneuma.json; $NEW refresh; sleep 1.5
bar 1; openp; keys; sel r2d2/u3001; sleep 0.6; mode slow-post; $NEW acceptNow
sel pneuma/u3003; sleep 0.6; pmode slow-post; $NEW acceptNow; sel r2d2/u3001; sleep 0.3
check "store-own-post: back on the card of its r2d2 post, sent before its pneuma post, the reply field is off and Send answer reads Sending..." \
  "$(hst r2d2 sending) $(hst pneuma sending) $($NEW replyOn) $(shown 'Sending...')" "u3001 u3003 false shown"
idle; mode ok; pmode ok; $NEW close

log "## 8. keys in the reply field and on the options during another panel's post"
load fixture_few.json; $NEW refresh; sleep 1.5
bar 1; openp; keys; sel r2d2/u3001; bar 2; openp; keys; sel r2d2/u3002; sleep 0.6
k -k Tab; k hello; mode slow-post; bar 1; $NEW acceptNow; sleep 0.8
bar 2; k -k Return; k " more"; got="[$(st note)] [$(st draft)] $(st lost)"
esc; k 2; chosen=$(st chosen); idle; mode ok; sleep 1.5
check "store-other-return: Return in the reply field during the other panel's post says why; the field keeps the keys, and nothing locks once it lands" \
  "$got $(st lost)" "[Another post is on its way to r2d2; send again once it lands] [hello more] False False"
check "store-other-choose: an option key during the other panel's post marks the option" "$chosen" 1
sel r2d2/u3003; bar 1; sel r2d2/u3002; sleep 0.6; mode slow-post; $NEW acceptNow; sleep 0.5
bar 2; k d; got="[$(st note)] $(st armed)"; idle; mode ok
check "store-other-reject: d during the other panel's post says why and arms nothing" "$got" "[Another post is on its way to r2d2; send again once it lands] False"
bar 2; $NEW close; bar 1; $NEW close

log "## 9. a refusal while the card stays open is forgotten at the next good poll"
load fixture_few.json; $NEW refresh; sleep 1.5
bar 2; openp; keys; sel r2d2/u3003; bar 1; openp; keys; sel r2d2/u3003; sleep 0.6
mode refuse-run; $NEW acceptNow; idle; mode ok; $NEW refresh; sleep 1.5
got="$(hst r2d2 cards | tr , '\n' | grep -cx u3003)"
mode slow-post; bar 2; $NEW acceptNow
curl -s -m 5 "http://127.0.0.1:18765/ctl/settle?id=u3003" >/dev/null; idle; mode ok; sleep 2.5
check "store-refused-open: after a refusal on a card that stayed open, the other panel's later refusal on it is noted on that panel only" \
  "$got [$(bar 1; st note)] [$(bar 2; st note)]" "1 [] [u3003 was already settled elsewhere on r2d2]"
bar 2; $NEW close; bar 1; $NEW close

log "## 10. one panel skimming readers fetches the one in flight and the latest"
load fixture_send.json; $NEW refresh; sleep 1.5
bar 1; openp; keys; n=$(grep -c . $S/fake/gets.log)
mode slow; $NEW readSession "r2d2/$(skey sample-warm)" >/dev/null; sleep 1
$NEW readSession "r2d2/$KCOLD" >/dev/null; $NEW readSession "r2d2/$(skey sample-term)" >/dev/null; mode ok
for _ in $(seq 100); do [[ $(rd 'print(d["text"] != "" or any("Return retries" in t for t in d["texts"]))') == True ]] && break; sleep 0.25; done
check "store-skim: of three readers opened in turn while the first fetch waits, the second is never fetched" \
  "$(tail -n +$((n + 1)) $S/fake/gets.log | grep -c "$KCOLD") $(tail -n +$((n + 1)) $S/fake/gets.log | grep -c "$(skey sample-term)")" "0 1"
for _ in $(seq 40); do [[ $(hst r2d2 stale) == False ]] && break; sleep 0.25; done
$NEW close

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
load fixture.json; pload fixture_pneuma.json
restart; hyprctl -i "$NSIG" output remove QSECOND >/dev/null; openp
log "## end of one store: $(sed -n "$(grep -n "^## One store" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## One store" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
