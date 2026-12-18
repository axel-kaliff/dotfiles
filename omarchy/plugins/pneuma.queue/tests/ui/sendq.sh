#!/bin/bash
# Question cards: a, Enter and Send answer all send the marked option, else
# (no answer written) the recommended one, else the written answer alone; the
# button names the option it will send; no Accept button on a question; a keeps
# its guards; command, gate and robot cards keep Accept; the reply field gives
# the keys back whenever the selected card changes, and its text goes to no
# other card; after a swap under it the panel takes no key but Esc, which lifts
# that lock. Fake server only.
source "$(dirname "$0")/lib.sh"
guard
pmode ok; pload fixture_empty.json   # pneuma's queue stays empty here

nnew() { since | grep -c .; }
idle() { for _ in $(seq 80); do [[ -z $(st sending) ]] && break; sleep 0.25; done; sleep 0.3; }
ret() { $H/key.sh -k Return; }
esc() { $H/key.sh -k Escape; }
shown() { [[ $($H/ipc.sh where "$1") != none ]] && echo shown || echo absent; }
first() { since | head -1 | python3 -c 'import json,sys; r=json.loads(sys.stdin.readline()); print(r["path"], r["status"], r["body"])'; }
want() { python3 -c 'import json,sys; print("/api/queue/answer 200", json.dumps({"id": sys.argv[1], "option": sys.argv[2], "text": sys.argv[3] if len(sys.argv) > 3 else ""}, ensure_ascii=False, separators=(",", ":")))' "$@"; }
pick() { sel "$1"; sleep 0.5; }
fresh() { mode ok; load fixture.json; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc; }
write() { k /; $H/key.sh "$1"; esc; }
nlog() { $H/ipc.sh aLog | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))'; }

log ""
log "## Question send ($(date +%T)); plugin $PLUGIN"
echo '{"delay": 600}' > $S/fake/runplan.json
fresh

log "## 1. a marked option is what a, Send answer and Enter send"
mark; pick u1004; k 3
check "marked 3: the button names it" "$(shown 'Send answer (3)')" shown
k a; idle
check "marked 3 then a: option 3, not the recommended 2" "$(nnew) $(first)" "1 $(want u1004 '128 px')"
mark; pick u1015; k 2; click "Send answer (2)"; idle
check "marked 2 then Send answer (2): option 2" "$(nnew) $(first)" "1 $(want u1015 Orange)"
mark; pick u1013; k 1; ret; idle
check "marked 1 then Enter: option 1" "$(nnew) $(first)" "1 $(want u1013 Uppsala)"

log "## 2. nothing marked, nothing written: the recommended option"
mark; pick u1002
check "the button names the recommended option: Send answer (1)" "$(shown 'Send answer (1)')" shown
k a; idle
check "a sends it" "$(nnew) $(first)" "1 $(want u1002 'In the README (recommended)')"
mark; pick u1022; click "Send answer (3)"; idle
check "Send answer (3) sends it" "$(nnew) $(first)" "1 $(want u1022 'Mono (recommended)')"
mark; pick u1007; ret; idle
check "Enter sends it" "$(nnew) $(first)" "1 $(want u1007 'Archive (recommended)')"

log "## 3. an answer written, nothing marked: the text alone"
mark; pick u1011; write 'use two'
check "the button names no option" "$(shown 'Send answer') $(shown 'Send answer (1)')" "shown absent"
k a; idle
check "a sends the text with option empty" "$(nnew) $(first)" "1 $(want u1011 '' 'use two')"
mark; pick u1014; write 'single please'; click "Send answer"; idle
check "Send answer sends the text alone" "$(nnew) $(first)" "1 $(want u1014 '' 'single please')"

log "## 4. marked and written: both"
mark; pick u1018; k 2; write 'once is enough'; k a; idle
check "a sends option 2 and the text" "$(nnew) $(first)" "1 $(want u1018 'Skip it' 'once is enough')"

log "## 5. nothing marked, nothing written, no recommendation: nothing"
mark; pick u1021
check "the button names no option" "$(shown 'Send answer')" shown
k a; sleep 0.4
check "a posts nothing and says why" "$(nnew) | $(st error)" "0 | choose an option or write an answer"
click "Send answer"; ret; sleep 0.4
check "Send answer and Enter post nothing" "$(nnew)" 0
mark; pick u1016; k a; sleep 0.4
check "a question with no options: a posts nothing" "$(nnew)" 0

log "## 6. Accept is gone from questions only"
pick u1020
check "question: no Accept, Send answer (1)" "$(shown Accept) $(shown 'Send answer (1)')" "absent shown"
check "question key hint" "$(shown 'a or Enter send  ·  1-9 or r mark  ·  / write  ·  w web  ·  Esc close  ·  ? keys')" shown
pick u1003
check "command: Accept, no Send answer" "$(shown Accept) $(shown 'Send answer')" "shown absent"
pick g2
check "gate: Accept" "$(shown Accept)" shown
pick u1009
check "robot: Accept (moves the robot)" "$(shown 'Accept (moves the robot)')" shown
mark; pick u1003; k a; idle
check "a on a command still runs it" "$(nnew) $(first | cut -d' ' -f1-2)" "1 /api/queue/run 202"

log "## 7. a's guards with a marked option"
mark; pick u1024; k 2; $H/key.sh -P a -s 1500 -p a; idle; sleep 0.6
check "marked 2, a held 1.5 s: one answer, option 2" "$(nnew) $(first)" "1 $(want u1024 Playful)"
mark; mode slow-post; pick u1025; k 2; k a
check "u1025 in flight" "$(st sending)" u1025
pick u1026; k 2; k a; k a; idle; mode ok; sleep 1
check "a on u1026 while u1025 was in flight: only u1025 posted" "$(nnew) $(first)" "1 $(want u1025 'Ask for a shorter one')"
mark; mode get-fail; $H/ipc.sh refresh; for _ in $(seq 20); do [[ $(st stale) == True ]] && break; sleep 0.25; done
pick u1019; k 2; k a; click "Send answer (2)" 2>/dev/null; ret
check "stale: a, Send answer and Enter post nothing" "$(st stale) $(nnew)" "True 0"
mode ok; $H/ipc.sh refresh; for _ in $(seq 20); do [[ $(st stale) == False ]] && break; sleep 0.25; done
log "  -- a tap within 400 ms of the auto-advance, the next card with an option marked by r"
fresh; $H/ipc.sh hookKeys; pick u1001
for G in 150 250 350 450; do
  mark; L=$(nlog); cur=$(st selectedId); pick "$cur"
  $H/key.sh -k a -s $G -k r -k a; idle; sleep 0.6
  second=$($H/ipc.sh aLog | python3 -c 'import json,sys
l = json.load(sys.stdin)[int(sys.argv[1]):]
e = l[1] if len(l) > 1 else None
print("none" if e is None else "inflight" if e["sending"] else "guard %d" % e["sinceShown"] if e["sinceShown"] < 400 else "late %d" % e["sinceShown"])' $L)
  log "    gap $G ms: first a on $cur; second a: $second; posts $(nnew)"
  [[ $second == guard* ]] && break
done
check "the early tap posts nothing" "$(nnew) ${second%% *}" "1 guard"
mark; pick u1011; k /; k a; esc
check "a in the reply field types, posts nothing" "$(nnew) [$(st draft)]" "0 [a]"
esc

log "## 8. Enter and Send answer keep a's guards"
vc() { vclick $1 $2 click; }
# u1001 sends and the list moves on to u1002, a question with a recommendation:
# a second press soon after must not answer u1002 unread.
res=""
for G in 150 250 350; do
  fresh; mark; pick u1001; $H/key.sh -k Return -s $G -k Return; idle; sleep 0.6
  log "    Enter, Enter $G ms later: posts $(nnew), now on $(st selectedId)"; res="$res $(nnew)"
done
check "Enter, then Enter again 150/250/350 ms later: one answer each time" "$res" " 1 1 1"
fresh; mark; pick u1001; $H/key.sh -P Return -s 1500 -p Return; idle; sleep 0.6
check "Enter held 1.5 s (auto-repeat): one answer" "$(nnew) $(first)" "1 $(want u1001 'Delete it (recommended)')"
res=""
for G in 0.1 0.2 0.3; do
  fresh; mark; pick u1001; xy=$($H/ipc.sh where "Send answer (1)"); vc $xy; sleep $G; vc $xy; idle; sleep 0.6
  log "    Send answer clicked twice, $G s apart: posts $(nnew), now on $(st selectedId)"; res="$res $(nnew)"
done
check "Send answer double-clicked (0.1/0.2/0.3 s): one answer each time" "$res" " 1 1 1"
fresh; mark; pick u1001; ret; idle
check "Enter 400 ms or more after the card shows: posts" "$(nnew) $(first)" "1 $(want u1001 'Delete it (recommended)')"
mark; pick u1005; k /; $H/key.sh 'no thanks'; $H/key.sh -k Return; idle
check "Enter in the reply field sends the text" "$(nnew) $(first)" "1 $(want u1005 '' 'no thanks')"
[[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc
mark; pick u1014; k /; $H/key.sh 'single' -k Return; idle
check "and again on the next question, Enter straight after typing" "$(nnew) $(first)" "1 $(want u1014 '' single)"
[[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc
fresh; mark; pick u1001; k /; $H/key.sh 'x'; $H/key.sh -P Return -s 1500 -p Return; idle; sleep 0.6
check "Enter held 1.5 s in the reply field: one answer (u1002 not answered)" "$(nnew) $(first)" "1 $(want u1001 '' x)"
[[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc
fresh; mark; pick u1005
curl -s "http://127.0.0.1:18765/ctl/mutate?id=u1005" >/dev/null; $H/ipc.sh refresh; sleep 2
check "the panel saw u1005 change" "$(st changed)" True
ret; sleep 0.4; click "Send answer (1)"; sleep 0.4
check "changed card: Enter and Send answer post nothing, and say why" "$(nnew) $(st note)" "0 The card changed. Read it again."

log "## 9. the reply field gives the keys back whenever the selected card changes"
keys() { [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && echo field || echo panel; }
# panelkeys: k and a at once; k should select the card above, and a reach the
# panel's key catcher inside the 400 ms guard, so it posts nothing.
panelkeys() { local was L; was=$(st selectedId) L=$(nlog); $H/key.sh -k k -k a; sleep 0.5; echo "$(keys) $([[ $(st selectedId) != "$was" ]] && echo moved || echo stuck) $(( $(nlog) - L )) $(nnew)"; }
log "  -- /, text and Enter on u1026; the robot card u1031 comes next"
fresh; $H/ipc.sh hookKeys; mark; pick u1026; k /; $H/key.sh 'ok' -k Return; idle; sleep 1.2
check "u1026 answered, u1031 selected, the panel has the keys, unlocked" "$(nnew) $(st selectedId) $(keys) $(shown 'The card changed. Read it again.')" "1 u1031 panel absent"
mark; $H/key.sh -k Return; k a; sleep 0.6
check "  Enter and a 600 ms later post nothing: a robot card waits to be selected again" "$(nnew) $(st note)" "0 The card changed. Read it again."
check "  k and a act on the panel" "$(panelkeys)" "panel moved 1 0"
k j; sleep 0.5; k a; idle
check "  j back to u1031, then a runs it" "$(nnew) $(first | cut -d' ' -f1-2)" "1 /api/queue/run 202"
log "  -- /, text and Enter on u1011; the ordinary command card u1012 comes next"
fresh; mark; pick u1011; k /; $H/key.sh 'two' -k Return; idle; sleep 1.2; k a; idle
check "u1011 answered, then a more than 1 s after the send settles runs u1012" "$(since | python3 -c 'import json,sys; print(" ".join(json.loads(l)["path"].split("/")[-1] + ":" + json.loads(json.loads(l)["body"])["id"] for l in sys.stdin))')" "answer:u1011 run:u1012"
log "  -- / and text on u1007; a poll settles it and the command card u1008 takes its place"
fresh; mark; pick u1007; k /; $H/key.sh 'x'
curl -s -m 5 "http://127.0.0.1:18765/ctl/settle?id=u1007" >/dev/null; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(st selectedId) == u1008 ]] && break; sleep 0.25; done; sleep 0.6
check "u1008 selected, the panel has the keys" "$(st selectedId) $(keys)" "u1008 panel"
$H/key.sh -k Return; sleep 0.6
check "  Enter: no post" "$(nnew)" 0
check "  k and a do nothing while the keys are locked" "$(panelkeys)" "panel stuck 0 0"
$H/key.sh -k Escape; sleep 0.3
check "  Esc lifts the lock and leaves the panel open; then k and a act on it" "$(st opened) $(panelkeys)" "True panel moved 1 0"
log "  -- / and text on u1007; a click on the row of the command card u1006 (selected first, so its row is in view)"
fresh; mark; pick u1006; pick u1007; k /; $H/key.sh 'x'; click "Refresh the demo API key"; sleep 0.6
check "u1006 selected, the panel has the keys" "$(st selectedId) $(keys)" "u1006 panel"
$H/key.sh -k Return; sleep 0.6
check "  Enter: no post" "$(nnew)" 0
check "  k and a act on the panel" "$(panelkeys)" "panel moved 1 0"
log "  -- / and text on u1001; a poll turns it into a command card in place (no sha256), the field still holding the keys"
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); c=[c for c in d["items"] if c["id"] == "u1001"][0]
c.update(kind="command", options=None, cwd="/srv/example/project", command="echo sample-turned", risk="other", sha256=None)
json.dump(d, open(sys.argv[2], "w"))' $S/fake/fixture.json $S/fake/fixture_turned.json
fresh; mark; pick u1001; k /; $H/key.sh 'x'
load fixture_turned.json; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(shown Accept) == shown ]] && break; sleep 0.25; done
$H/key.sh -k Return; sleep 0.6
check "  Enter in the hidden field sends nothing: no post, no error" "$(nnew) [$(st error)]" "0 []"
$H/key.sh -M ctrl a -m ctrl -k BackSpace -k Escape   # no draft left on u1001

log "## 10. text typed for one question is never sent to another"
fresh; mark; pick u1001; k /; $H/key.sh 'yes go'
curl -s -m 5 "http://127.0.0.1:18765/ctl/settle?id=u1001" >/dev/null; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(st selectedId) == u1002 ]] && break; sleep 0.25; done
check "a poll settles u1001 under the field: u1002 selected, the panel has the keys, the notice" \
  "$(st selectedId) $(keys) $(shown 'The card changed. Read it again.')" "u1002 panel shown"
$H/key.sh ' soon'; sleep 0.6; $H/key.sh -k Return; $H/key.sh -k Return; k a; k a; sleep 0.6
check "  more text, then Enter, Enter, a, a: nothing posted; u1002's draft empty" "$(nnew) [$(st draft)]" "0 []"
load fixture.json; $H/ipc.sh refresh; sleep 2; pick u1001
check "  u1001 back on the list: the text typed for it is its draft" "[$(st draft)]" "[yes go]"
k /; $H/key.sh -M ctrl a -m ctrl -k BackSpace; esc   # no draft left for the suites after this one

log "## 11. the rest of a sentence typed after a swap acts on nothing"
webs() { grep -c . $W/logs/xdg-open.log 2>/dev/null || echo 0; }
# swap <question> <next> <words>: / on the question and some words, then a poll
# settles it and <next> takes its place under the field.
swap() {
  fresh; mark; pick "$1"; k /; $H/key.sh "$3"
  curl -s -m 5 "http://127.0.0.1:18765/ctl/settle?id=$1" >/dev/null; $H/ipc.sh refresh
  for _ in $(seq 20); do [[ $(st selectedId) == "$2" ]] && break; sleep 0.25; done
}
# typed <words...>: the rest of the sentence at a person's pace, 120 ms a key.
typed() { $H/key.sh -d 120 "$@"; sleep 0.6; }
# after: what the panel did meanwhile.
after() { echo "posts $(nnew), $(st selectedId), $(st tab), open $(st opened), web $(webs), look $([[ $($H/ipc.sh theme) == "$LOOK" ]] && echo same || echo changed)"; }
LOOK=$($H/ipc.sh theme); W0=$(webs)
swap u1007 u1008 'ok, '; typed 'just a moment and a bit'
check "'just a moment and a bit' after u1007 left: j, a and t do nothing" "$(after)" "posts 0, u1008, queue, open True, web $W0, look same"
swap u1007 u1008 'ok, '; typed 'just add'
check "'just add': j and d d do nothing" "$(after)" "posts 0, u1008, queue, open True, web $W0, look same"
swap u1007 u1008 'ok, '; typed "I'll check that and"
check "'I'll check that and': l, h, k and a do nothing" "$(after)" "posts 0, u1008, queue, open True, web $W0, look same"
swap u1005 u1006 'ok, '; typed 'just and/or yes' -k Return
check "'just and/or yes' and Enter after u1005 left: / gives no field the keys, Enter sends nothing" "$(after) $(keys)" "posts 0, u1006, queue, open True, web $W0, look same panel"
swap u1007 u1008 'ok, '; typed 'now…' -k Return
check "'now…' and Enter: w neither opens the web page nor closes the panel" "$(after)" "posts 0, u1008, queue, open True, web $W0, look same"
check "  the notice shows while the keys are locked" "$(shown 'The card changed. Read it again.')" shown
$H/key.sh -k Escape; sleep 0.3
check "  Esc lifts the lock only: the panel stays open, the notice goes" "$(st opened) $(shown 'The card changed. Read it again.')" "True absent"
k a; sleep 0.4
check "  a still refuses the changed card, and says why" "$(nnew) $(st note)" "0 The card changed. Read it again."
k k; k j; sleep 0.5; k a; idle
check "  selected again with k then j, a runs u1008" "$(nnew) $(first | cut -d' ' -f1-2)" "1 /api/queue/run 202"
swap u1026 u1031 'ok, '; click SESSIONS; click QUEUE; sleep 0.6; click "Accept (moves the robot)"; idle
check "robot u1031 swapped in under the field; clicks on SESSIONS, QUEUE, then Accept 600 ms on: nothing posted" "$(nnew) $(st selectedId) $(st tab)" "0 u1031 queue"
swap u1007 u1008 'ok, '; click SESSIONS; sleep 0.3
check "locked, then a click on SESSIONS: the notice still shows there" "$(st tab) $(shown 'The card changed. Read it again.')" "sessions shown"
click QUEUE; mode ok; pmode ok; load fixture_empty.json; pload fixture_empty.json; $H/ipc.sh refresh; sleep 2
check "  locked, the list emptied: the notice still shows" "$(st cards) $(shown 'The card changed. Read it again.')" "0 shown"
$H/key.sh -k Escape; sleep 0.3
check "  Esc lifts the lock: the notice goes" "$(shown 'The card changed. Read it again.')" absent

log "## 12. the rest of a sentence typed after the field's own Enter acts on nothing"
# sent: the posts since the mark, as route:id.
sent() { since | python3 -c 'import json,sys; print(" ".join(json.loads(l)["path"].split("/")[-1] + ":" + json.loads(json.loads(l)["body"])["id"] for l in sys.stdin))'; }
fresh; mark; pick u1026; k /; $H/key.sh -d 120 'yes' -k Return ' and ok go ahead'; idle; sleep 0.6
check "'yes', Enter, ' and ok go ahead' on u1026, robot u1031 next: only the answer; the keys locked" "$(sent) $(st selectedId) $(shown 'The card changed. Read it again.')" "answer:u1026 u1031 shown"
fresh; mark; pick u1011; k /; $H/key.sh -d 120 'yes' -k Return ' and ok go ahead'; idle; sleep 0.6
check "the same on u1011, ordinary u1012 next: only the answer; the keys locked" "$(sent) $(st selectedId) $(shown 'The card changed. Read it again.')" "answer:u1011 u1012 shown"
log "  -- / and text on u1011, then a click on Send answer; the ordinary card u1012 comes next"
fresh; mark; pick u1011; k /; $H/key.sh 'two'; click "Send answer"; idle; sleep 1.2
check "u1011 answered by the button: u1012 selected, the keys the panel's, unlocked" "$(sent | cut -d' ' -f1) $(st selectedId) $(keys) $(shown 'The card changed. Read it again.')" "answer:u1011 u1012 panel absent"
k a; idle
check "  then a runs u1012" "$(sent)" "answer:u1011 run:u1012"

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of question send: $(sed -n "$(grep -n "^## Question send" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Question send" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
