#!/bin/bash
# The way to a session's full answer, and the key legend: the selected row with
# an answer shows a chip, Return and the answer's size, in the focus tone, in
# place of its cells; a row without one shows none; a click on the chip or a double click on a row
# opens the reader, and neither makes a changed card the queue's to accept;
# each group's name says once that Return reads a session's full answer, and
# the detail says it on its own line in the text tone; ? shows the shown tab's
# keys over the body, and meanwhile the panel takes no key but ? and Esc,
# which put it away and leave the panel open, the card waiting 400 ms again
# and a changed card changed; ? is a character in the reply field, opens
# nothing while the keys are locked, and locks them straight after the field's
# own send; no click or wheel turn reaches what the legend covers, a held ?
# toggles it once, a key down before the ? that puts it away comes up acts on
# none of its repeats, and a closed panel reopens without it. Fake servers
# only.
source "$(dirname "$0")/lib.sh"
guard

esc() { $H/key.sh -k Escape; }
nnew() { since | grep -c .; }
idle() { for _ in $(seq 80); do [[ -z $(st sending) ]] && break; sleep 0.25; done; sleep 0.3; }
both() { mode ok; pmode ok; load "$1"; pload "$2"; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc; [[ $(st tab) == sessions ]] || k l; sleep 0.3; }
ses() { $H/ipc.sh sessions | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
rd() { $H/ipc.sh reader | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
selname() { ses 'print([r["texts"][0] for r in d["rows"] if r["selected"]][0])'; }
# pick <name>: selects that session with k and j, as the user would.
pick() { $H/key.sh $(printf -- '-k k %.0s' $(seq 9)); for _ in $(seq 9); do [[ $(selname) == "$1" ]] && return 0; k j; done; }
shown() { [[ $($H/ipc.sh where "$1") != none ]] && echo shown || echo absent; }
colour() { $H/ipc.sh textInfo "$1" | python3 -c 'import json,sys; print(json.load(sys.stdin)["color"])'; }
keys() { [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && echo field || echo panel; }
# queue: the panel open on the queue tab, its keys on the panel, no legend, whatever the check before left.
queue() { [[ $(st opened) == True ]] || openp; [[ $(keys) == field ]] && esc; [[ $(shown KEYS) == shown ]] && esc; [[ $(st tab) == queue ]] || k h; sleep 0.3; }
waitread() { for _ in $(seq 40); do [[ $(rd 'print(d["text"] != "")') == True ]] && return 0; sleep 0.25; done; return 1; }
fetches() { tail -n +$(($1 + 1)) $S/fake/gets.log | grep -c /api/answer; }
# chip <name>: the text of that session's chip, from its answer's bytes.
chip() { python3 -c '
import json, sys
b = [s for f in sys.argv[2:] for s in json.load(open(f))["sessions"] if s["name"] == sys.argv[1]][0]["answer"]["bytes"]
print("Return  read answer · " + (f"{b} B" if b < 1024 else f"{b / 1024:.1f} KB"))' "$1" $S/fake/fixture_sessions.json $P/fixture_sessions_pneuma.json; }
# legend: the legend's key labels on screen, in its order; "none" without any.
LABELS=(a r 1-9 'd d' '/  Tab' Return j/k Space/b g/G y m 'i i' x h/l w t e Esc)
legend() { local l out=(); for l in "${LABELS[@]}"; do [[ $(shown "$l") == shown ]] && out+=("$l"); done; local IFS=,; echo "${out[*]:-none}"; }
sent() { since | python3 -c 'import json,sys; print(" ".join(json.loads(l)["path"].split("/")[-1] + ":" + json.loads(json.loads(l)["body"])["id"] for l in sys.stdin))'; }
LOCK='The card changed. Read it again.'

log ""
log "## Answer hint and key legend ($(date +%T)); plugin $PLUGIN; look $($H/ipc.sh theme)"
both fixture_sessions.json fixture_sessions_pneuma.json

log "## 1. the chip on the selected row"
pick sample-super
check "chip-shown: sample-super selected, its chip with the answer's size" "$(shown "$(chip sample-super)")" shown
check "  one chip, in the focus tone" "$($H/ipc.sh count "$(chip sample-super)") $(colour 'Return  read answer')" "1 $($H/ipc.sh tone focus)"
check "  as plain text (0)" "$($H/ipc.sh textInfo 'Return  read answer' | jq -r .format)" 0
check "  in the row, in place of its cells" "$(ses 'print([r["texts"] for r in d["rows"] if r["selected"]][0])')" "['sample-super', '$(chip sample-super)']"
pick ipsum-lane
check "  a 64 KiB answer: 64.0 KB" "$(text 'Return  read answer')" "Return  read answer · 64.0 KB"
pick adipiscing-local
check "  an answer under 1 KB: its bytes" "$(text 'Return  read answer')" "$(chip adipiscing-local)"
pick demo-lane-b
check "chip-absent-without-answer: demo-lane-b selected, no chip on any row" "$(text 'Return  read answer')" none
$H/shot.sh H1-chip 990x720+935+30 >/dev/null

log "## 2. the lines that say Return reads the answer"
check "each group's name says it once: four groups, four lines" "$($H/ipc.sh count "Return reads a session's full answer")" 4
check "no answer: no Return line in the detail; the key line ends with ? keys" \
  "$(shown 'Return reads the full answer') $(shown 'j/k move  ·  h/l tabs  ·  w web  ·  t theme  ·  Esc close  ·  ? keys')" "absent shown"
pick sit-lane
check "an answer: Return reads the full answer, on its own line in the text tone" \
  "$(text 'Return reads the full answer') | $(colour 'Return reads the full answer')" "Return reads the full answer | $($H/ipc.sh tone text)"

log "## 3. a click on the chip, a double click on a row"
pick sample-super; n=$(grep -c . $S/fake/gets.log)
click "$(chip sample-super)"; waitread
check "chip-click-opens: the reader on sample-super, its answer fetched once" "$(rd 'print(d["open"], d["texts"][0])') $(fetches $n)" "True sample-super 1"
check "  the reader's footer ends with ? keys" "$(shown 'j/k line  ·  Space/b page  ·  g/G top/end  ·  y copy all  ·  Esc back  ·  ? keys')" shown
esc; sleep 0.3
check "  Esc: back on the list, the same row, the panel open" "$(rd 'print(d["open"])') $(selname) $(st opened)" "False sample-super True"
pick sample-super; n=$(grep -c . $S/fake/gets.log)
dbl sit-lane; waitread
check "a double click on sit-lane's row, below the chip's: it is selected and its answer read" "$(rd 'print(d["open"], d["texts"][0])') $(fetches $n)" "True sit-lane 1"
esc; sleep 0.3; n=$(grep -c . $S/fake/gets.log)
dbl amet-lane
check "  on amet-lane's, which has no answer: selected, no reader, no fetch" "$(selname) $(rd 'print(d["open"])') $(fetches $n)" "amet-lane False 0"
vclick $($H/ipc.sh where sit-lane) click; sleep 1
check "  one click on sit-lane's row: selected, no reader" "$(selname) $(rd 'print(d["open"])')" "sit-lane False"

log "## 4. ? shows the keys of the tab shown, and takes no other key"
k h; sel u3001; sleep 0.6
check "no legend yet: none of its keys on screen" "$(legend)" none
$H/key.sh '?'
check "legend-opens: ? on the queue tab, the queue's keys" "$(shown KEYS) $(legend)" "shown a,r,1-9,d d,/  Tab,Return,j/k,h/l,w,t,e,Esc"
$H/shot.sh H2-legend 990x720+935+30 >/dev/null
mark; k 1; k j; k /; $H/key.sh -k Tab; k a; $H/key.sh -k Return; sleep 0.6
check "  on question u3001, 1, j, /, Tab, a and Return meanwhile: nothing marked, the same card, no field, nothing posted" \
  "$(st chosen) $(st selectedId) $(keys) $(nnew)" "-1 u3001 panel 0"
$H/key.sh -k Escape -k a; sleep 0.6
check "legend-esc: Esc puts it away, the panel stays open" "$(shown KEYS) $(st opened)" "absent True"
check "  a straight after it: nothing posted, the card waits 400 ms again, as after a tab switch" "$(nnew)" 0
k a; idle
check "  a once it has: the answer sent" "$(sent)" "answer:u3001"
k l; $H/key.sh '?'
check "? on the sessions tab: the sessions' keys" "$(legend)" "Return,j/k,Space/b,g/G,y,m,i i,x,h/l,w,t,e,Esc"
$H/key.sh '?'
check "? again puts it away" "$(shown KEYS) $(st opened) $(st tab)" "absent True sessions"
$H/key.sh '?'; esc; esc
check "?, Esc, Esc: the legend goes, then the panel closes" "$(shown KEYS) $(st opened)" "absent False"
openp; k l; $H/key.sh '?'; $H/ipc.sh close; sleep 0.4; openp
check "the panel closed and reopened with the legend shown: no legend" "$(shown KEYS) $(st opened)" "absent True"
[[ $(st tab) == sessions ]] || k l
pick ipsum-lane; $H/key.sh -k Return; waitread; $H/key.sh '?'
$H/key.sh -k space; k j; k G; sleep 0.3
check "over the 64 KiB answer's reader: Space, j and G leave it at the top" "$(shown KEYS) $(rd 'print(d["open"], d["top"])')" "shown True 0"
esc; sleep 0.3
check "  Esc puts the legend away only: the reader still open, the panel open" "$(shown KEYS) $(rd 'print(d["open"])') $(st opened)" "absent True True"
esc; sleep 0.3; k h

log "## 5. none of them makes a changed card the queue's to accept"
sel u3003; sleep 0.5
curl -s -m 5 "http://127.0.0.1:18765/ctl/mutate?id=u3003" >/dev/null; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(st changed) == True ]] && break; sleep 0.25; done
check "command card u3003 changed on the server while shown" "$(st selectedId) $(st changed)" "u3003 True"
k l; pick sample-super; click "$(chip sample-super)"; waitread; esc; sleep 0.3
dbl sit-lane; waitread; esc; sleep 0.3; k h
check "  a chip click and a double click on the sessions tab, then h: still changed" "$(st changed)" True
$H/key.sh '?'; esc; sleep 0.3
check "  ? and Esc: still changed" "$(st changed)" True
sleep 0.4; mark; k a; sleep 0.6
check "  a: nothing posted, and says why" "$(nnew) $(st note)" "0 $LOCK"

log "## 6. ? in the reply field, while the keys are locked, and straight after a send"
sel u3002; sleep 0.5; k /; $H/key.sh '?'
check "? typed in the reply field: a character of the answer, no legend" "[$(st draft)] $(keys) $(shown KEYS)" "[?] field absent"
$H/key.sh -M ctrl a -m ctrl -k BackSpace; esc
mode ok; load fixture.json; $H/ipc.sh refresh; sleep 2
sel u1007; sleep 0.5; k /; $H/key.sh 'ok, '
curl -s -m 5 "http://127.0.0.1:18765/ctl/settle?id=u1007" >/dev/null; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(st selectedId) == u1008 ]] && break; sleep 0.25; done
check "a poll settles u1007 under the field, u1008 in its place: the keys locked" "$(st selectedId) $(shown "$LOCK")" "u1008 shown"
$H/key.sh '?'; sleep 0.3
check "  ? while locked: no legend, still locked" "$(shown KEYS) $(shown "$LOCK")" "absent shown"
esc; sleep 0.3
check "  Esc lifts the lock only: no legend, the panel open" "$(shown KEYS) $(shown "$LOCK") $(st opened)" "absent absent True"
load fixture.json; $H/ipc.sh refresh; sleep 2
sel u1007; sleep 0.5; k /; $H/key.sh -M ctrl a -m ctrl -k BackSpace; esc   # no draft left on u1007
mark; sel u1011; sleep 0.5; k /; $H/key.sh -d 120 'yes' -k Return '?'; idle; sleep 0.6
check "'yes', Enter, then ? at once on u1011: only the answer sent, no legend, the keys locked" "$(sent) $(shown KEYS) $(shown "$LOCK")" "answer:u1011 absent shown"
esc; sleep 0.3

log "## 7. over the legend, no click or wheel reaches the card"
sel u1005; sleep 0.5; k /; $H/key.sh 'mid'; esc
$H/key.sh '?'; mark
vclick $($H/ipc.sh where mid) middle; sleep 0.5
check "a middle click on question u1005's reply field under the legend: the field gets no keys" "$(keys) $(shown KEYS)" "panel shown"
$H/key.sh -k Return; sleep 0.6
check "  Return then: nothing posted" "$(nnew)" 0
queue; sel u1005; sleep 0.3; k /; $H/key.sh -M ctrl a -m ctrl -k BackSpace; esc   # no draft left on u1005
mode ok; load fixture_dry.json; $H/ipc.sh refresh; sleep 2; queue
sel u8025; sleep 0.5
PLATE='ACCEPTING THIS MOVES THE ROBOT'
y0=$($H/ipc.sh where "$PLATE" | cut -d' ' -f2)
check "robot card u8025: its plate wholly in view" "$(st selectedId) $($H/ipc.sh plate | jq -r .inView)" "u8025 true"
$H/key.sh '?'
vclick $($H/ipc.sh where "$PLATE") wheel 600; sleep 0.5
check "a wheel over robot card u8025's long detail under the legend: no scroll" "$($H/ipc.sh where "$PLATE" | cut -d' ' -f2)" "$y0"
esc; sleep 0.3
check "  the legend put away: the robot plate wholly in view" "$(shown KEYS) $($H/ipc.sh plate | jq -r .inView)" "absent true"

log "## 8. a held ? opens the legend once"
queue
$H/key.sh -P question -s 2000 -p question & held=$!
sleep 1; seen=""; for _ in 1 2 3 4 5; do seen="$seen $(shown KEYS)"; sleep 0.1; done; wait $held
check "? held 2 s: the legend shows throughout, and after" "$seen $(shown KEYS)" " shown shown shown shown shown shown"
esc; sleep 0.3
$H/key.sh -P Shift_L -P question -p Shift_L -s 1500 -p question; sleep 0.3
check "  its Shift up first, ? held 1.5 s: the legend shows" "$(shown KEYS)" shown
[[ $(shown KEYS) == shown ]] && { esc; sleep 0.3; }

log "## 9. a key down before the ? that puts the legend away comes up acts on none of its repeats"
sel u8025; sleep 0.6; $H/key.sh '?'; mark
$H/key.sh -P question -P a -p question -s 1500 -p a; sleep 0.6
check "robot card u8025: a, held 1.5 s past the repeat delay, accepts nothing" "$(st selectedId) $(nnew) $(shown KEYS)" "u8025 0 absent"
$H/key.sh '?'; $H/key.sh -P Shift_L -P question -P a -p Shift_L -p question -s 1500 -p a; sleep 0.6
check "  the same with a Shift that comes up before the ?" "$(st selectedId) $(nnew) $(shown KEYS)" "u8025 0 absent"
$H/key.sh '?'; $H/key.sh -P question -P s -P a -p s -p question -s 1500 -p a; sleep 0.6
check "  the same with an s that comes up while a is held" "$(st selectedId) $(nnew) $(shown KEYS)" "u8025 0 absent"
load fixture.json; $H/ipc.sh refresh; sleep 1
sel u1005; sleep 0.6; k '?'; $H/key.sh -P question -P slash -p question -s 1500 -p slash; sleep 0.3
check "question u1005: / the same way: the reply field gets no keys" "$(shown KEYS) $(keys)" "absent panel"
[[ $(keys) == field ]] && esc
k '?'; k /; k '?'; sleep 0.3; k /
check "question u1005: / under the legend, ? to put it away, / again: the reply field gets the keys" "$(shown KEYS) $(keys)" "absent field"
esc

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of answer hint and key legend: $(sed -n "$(grep -n "^## Answer hint and key legend" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Answer hint and key legend" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
