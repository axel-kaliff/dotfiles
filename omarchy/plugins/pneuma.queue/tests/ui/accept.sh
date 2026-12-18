#!/bin/bash
# One-key accept (a / Accept button) replaces the typed-run confirmation; a
# card that a poll put in the place of the one shown, or a robot card that came
# next after the user's own send, is accepted, or rejected by d d, only once
# selected again (j/k, a click) or the panel reopened, and d d too waits 400 ms
# after a card shows. Fake server only.
source "$(dirname "$0")/lib.sh"
guard
pmode ok; pload fixture_empty.json   # pneuma's queue stays empty here

nnew() { since | grep -c .; }
idle() { for _ in $(seq 80); do [[ -z $(st sending) ]] && break; sleep 0.25; done; sleep 0.3; }
ret() { $H/key.sh -k Return; }
esc() { $H/key.sh -k Escape; }
shown() { [[ $($H/ipc.sh where "$1") != none ]] && echo shown || echo absent; }
field() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); c=[c for c in d["items"]+d["gates"] if c["id"]==sys.argv[2]][0]; print(c[sys.argv[3]])' $S/fake/fixture.json "$1" "$2"; }
first() { since | head -1 | python3 -c 'import json,sys; r=json.loads(sys.stdin.readline()); print(r["path"], r["status"], r["body"])'; }
want_run() { echo "/api/queue/run 202 {\"id\":\"$1\",\"sha256\":\"$(field $1 sha256)\"}"; }
want_answer() { python3 -c 'import json,sys; print("/api/queue/answer 200", json.dumps({"id": sys.argv[1], "option": sys.argv[2], "text": ""}, ensure_ascii=False, separators=(",", ":")))' "$1" "$2"; }
posts() { since | python3 -c 'import json,sys
for r in map(json.loads, sys.stdin): print("   ", r["path"], r["status"], r["body"])' | tee -a $R; }
pick() { sel "$1"; sleep 0.5; }   # select, then wait out the 400 ms guard
fresh() { mode ok; load fixture.json; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc; }
now() { date +%s%3N; }

# Accepted runs end only in runs.sh, so no DONE herald lands on the heralds checked here.
echo '{"delay": 600}' > $S/fake/runplan.json
log ""
log "## One-key accept ($(date +%T))"
fresh
check "panel open with keyboard focus" "$(st focus)" true
check "31 cards" "$(st count)" 31

log "## 1. a on a question"
mark; pick u1004
check "no Accept button on a question; Send answer names the recommended option" "$(shown Accept) $(shown 'Send answer (2)')" "absent shown"
check "footer" "$(shown 'a or Enter send  ·  1-9 or r mark  ·  / write  ·  w web  ·  Esc close  ·  ? keys')" shown
k a; idle
check "one post" "$(nnew)" 1
check "it is {id, option: the recommended one, text: \"\"}" "$(first)" "$(want_answer u1004 '96 px (recommended)')"
mark; pick u1021
check "no Accept button without a recommended option" "$(shown Accept)" absent
k a; sleep 0.3
check "a without a recommended option posts nothing" "$(nnew)" 0
check "error" "$(st error)" "choose an option or write an answer"
mark; pick u1016; k a; sleep 0.3
check "a on a question with no options posts nothing" "$(nnew)" 0
log "  -- by click, u1001"
mark; pick u1001; click "Send answer (1)"; idle
check "one click posts one answer" "$(first)" "$(want_answer u1001 'Delete it (recommended)')"
check "exactly one post" "$(nnew)" 1

log "## 2. a on a command card and on a gate card"
mark; pick u1003
check "command footer" "$(shown 'a accept (runs it now on r2d2)  ·  d d reject  ·  w web  ·  Esc close  ·  ? keys')" shown
check "detail shows the command before accepting" "$(shown "$(field u1003 command)")" shown
check "detail shows the cwd before accepting" "$(shown "$(field u1003 cwd)")" shown
k a; idle
check "command u1003: one post" "$(nnew)" 1
check "it is {id, sha256}" "$(first)" "$(want_run u1003)"
mark; pick g1
check "gate detail shows the command" "$(shown "$(field g1 command)")" shown
check "gate detail shows the cwd" "$(shown "$(field g1 cwd)")" shown
k a; sleep 0.4
check "herald says RUNNING with the id, host and risk" "$(shown 'Running g1 on r2d2  ·  push')" shown
idle
check "gate g1: one post" "$(nnew)" 1
check "it is {id, sha256}" "$(first)" "$(want_run g1)"
check "note" "$(st note)" "Started g1 on r2d2; its output shows under RUNS when it ends"
log "  -- by click: gate g4 (github-write) and command u1017 (github-write)"
mark; pick g4; click Accept; idle
check "g4: one post, {id, sha256}" "$(nnew) $(first)" "1 $(want_run g4)"
mark; pick u1017; click Accept; idle
check "u1017: one post, {id, sha256}" "$(nnew) $(first)" "1 $(want_run u1017)"

log "## 3. robot cards are accepted like any command"
RB="Accept (moves the robot)"
mark; pick u1009
check "button reads ACCEPT (MOVES THE ROBOT)" "$(shown "$RB")" shown
check "banner says the robot will move" "$(shown 'ACCEPTING THIS MOVES THE ROBOT')" shown
check "footer" "$(shown 'a accept (moves the robot, runs on r2d2)  ·  d d reject  ·  w web  ·  Esc close  ·  ? keys')" shown
check "detail shows the command before accepting" "$(shown "$(field u1009 command)")" shown
check "detail shows the cwd before accepting" "$(shown "$(field u1009 cwd)")" shown
$H/shot.sh G1-robot-accept 990x720+935+30 >/dev/null
k a; sleep 0.4
check "herald reads Running u1009 on r2d2 · robot" "$(shown 'Running u1009 on r2d2  ·  robot')" shown
idle
check "a on u1009 posts exactly one run, {id, sha256}" "$(nnew) $(first)" "1 $(want_run u1009)"
log "  -- u1031: every key but a, then one click"
mark; pick u1031
k x; ret; $H/key.sh -k space; $H/key.sh -k Delete; k r; k 1; k 2; $H/key.sh -k Tab; ret
check "Enter, space, x, r, digits, Tab, Delete post nothing" "$(nnew)" 0
check "still on u1031" "$(st selectedId)" u1031
click "$RB"; idle
check "one click posts exactly one run, {id, sha256}" "$(nnew) $(first)" "1 $(want_run u1031)"

log "## 4. held a, fast taps, and the 400 ms guard, on a fresh 31-card list"
fresh; $H/ipc.sh hookKeys; check "31 cards" "$(st count)" 31
nlog() { $H/ipc.sh aLog | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))'; }
entries() { $H/ipc.sh aLog | python3 -c 'import json,sys
for e in json.load(sys.stdin)[int(sys.argv[1]):]: print("      a reached the panel %d ms after %s was shown; sending=%r" % (e["sinceShown"], e["sel"], e["sending"]))' "$1" | tee -a $R; }
mark; L=$(nlog); pick u1002; $H/key.sh -P a -s 1500 -p a; idle; sleep 0.6
log "    held a: $(( $(nlog) - L )) presses reached the panel (the first, then auto-repeats)"
check "the held key auto-repeated" "$(( $(nlog) - L > 1 ))" 1
check "holding a for 1.5 s accepts exactly one card" "$(nnew)" 1
check "it is the card shown when a went down" "$(first)" "$(want_answer u1002 'In the README (recommended)')"
mark; L=$(nlog); cur=$(st selectedId); pick "$cur"; $H/key.sh -k a -k a -k a; idle; sleep 0.6
entries $L
check "three fast taps accept exactly one card" "$(nnew)" 1
check "it is the card shown ($cur)" "$(since | head -1 | python3 -c 'import json,sys; print(json.loads(json.loads(sys.stdin.readline())["body"])["id"])')" "$cur"
log "  -- two taps, the second timed to land just after the auto-advance"
for G in 150 250 350 450; do
  mark; L=$(nlog); cur=$(st selectedId); pick "$cur"
  $H/key.sh -k a -s $G -k a; idle; sleep 0.6
  second=$($H/ipc.sh aLog | python3 -c 'import json,sys
l = json.load(sys.stdin)[int(sys.argv[1]):]
e = l[1] if len(l) > 1 else None
print("none" if e is None else "inflight" if e["sending"] else "guard %d" % e["sinceShown"] if e["sinceShown"] < 400 else "late %d" % e["sinceShown"])' $L)
  log "    gap $G ms: first a on $cur; second a: $second; posts $(nnew)"
  [[ $second == guard* ]] && break
done
entries $L
check "a tap within 400 ms of the auto-advance posts nothing" "$(nnew) ${second%% *}" "1 guard"
mark; next=$(st selectedId); k a; idle
check "after 400 ms a accepts the next card ($next)" "$(nnew) $(since | head -1 | python3 -c 'import json,sys; print(json.loads(json.loads(sys.stdin.readline())["body"])["id"])')" "1 $next"
log "  -- three ordinary cards in a row, one a each"
fresh; mark; pick u1003; k a; idle; sleep 0.2; k a; idle; sleep 0.2; k a; idle
check "a, a, a from u1003: it runs, then u1004 and u1005 are answered" "$(since | python3 -c 'import json,sys; print(" ".join(json.loads(json.loads(l)["body"])["id"] for l in sys.stdin))')" "u1003 u1004 u1005"

log "## 5. server holds each post 5 s"
mark; mode slow-post; pick u1012; k a
check "sending" "$(st sending)" u1012
k a; k a; $H/key.sh -P a -s 1000 -p a; click "Sending..."; k a
idle; mode ok; sleep 1
check "repeated a and clicks while held: one post in total" "$(nnew)" 1
check "it is {id, sha256}" "$(first)" "$(want_run u1012)"

log "## 6. stale, and a card changed on the server"
mark; mode get-fail; $H/ipc.sh refresh; for _ in $(seq 20); do [[ $(st stale) == True ]] && break; sleep 0.25; done
check "stale" "$(st stale)" True
pick u1023; k a; click Accept 2>/dev/null
check "a and click while stale post nothing" "$(nnew)" 0
check "status says why" "$(shown "Can't reach the queue on r2d2 ($(st reason)); sending is off until it reconnects")" shown
mode ok; $H/ipc.sh refresh; for _ in $(seq 20); do [[ $(st stale) == False ]] && break; sleep 0.25; done
check "fresh again" "$(st stale)" False
mark; pick u1010
curl -s "http://127.0.0.1:18765/ctl/mutate?id=u1010" >/dev/null; $H/ipc.sh refresh; sleep 2
check "the panel saw the change" "$(st changed) $(st note)" "True The card changed. Read it again."
k a; click Accept
check "a and click on the changed card post nothing" "$(nnew)" 0
check "note" "$(st note)" "The card changed. Read it again."
sel u1023; pick u1010; k a; idle
check "selected again, a runs the version now shown (202)" "$(nnew) $(since | head -1 | python3 -c 'import json,sys; print(json.loads(sys.stdin.readline())["status"])')" "1 202"

log "## 7. a in the reply field only types"
mark; pick u1011; k /
check "field has focus" "$($H/ipc.sh focusItem | cut -c1-9)" TextField
$H/key.sh -P a -s 1200 -p a; k a
d=$(st draft); log "    draft now '$d'"
check "held a auto-repeats into the field (more than 2 a's)" "$(( ${#d} > 2 ))" 1
check "no post" "$(nnew)" 0
esc; check "Esc returns to the panel" "$(st opened) $([[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && echo field || echo panel)" "True panel"

log "## 8. the other keys"
mark; pick u1023; k dd; idle
check "d d rejects" "$(first)" '/api/queue/reject 200 {"id":"u1023"}'
mark; pick u1013; k r; ret; idle
check "r then Enter sends the recommended option" "$(first)" "$(want_answer u1013 'Umeå (recommended)')"
mark; pick u1015; k 2; ret; idle
check "2 then Enter sends option 2" "$(first)" "$(want_answer u1015 Orange)"
check "2 then Enter: exactly one post" "$(nnew)" 1
mark; pick g2; k j; a1=$(st selectedId); k k; check "j then k" "$a1 $(st selectedId)" "g3 g2"
esc; check "Esc closes" "$(st opened)" False
openp; before=$(grep -c . $S/logs/xdg-open.log); k w; sleep 0.5
check "w calls the stubbed xdg-open once and closes" "$(( $(grep -c . $S/logs/xdg-open.log) - before )) $(st opened)" "1 False"
check "no posts from j, k, Esc, w" "$(nnew)" 0
openp

log "## 9. refusals"
mark; mode refuse-run; pick g3; k a; idle
check "refused run: text verbatim, after the host and id" "$(st error)" "r2d2 g3: refused: the test server blocks every run in this mode"
check "card stays" "$(st selectedId)" g3
mode refuse-answer; pick u1014; k a; idle
check "refused answer: text verbatim, after the host and id" "$(st error)" "r2d2 u1014: not an open question"
mode ok
check "two posts, both 409" "$(since | python3 -c 'import json,sys; print([json.loads(l)["status"] for l in sys.stdin])')" "[409, 409]"

log "## 10. robot cards under the accept guards"
fresh; mark; pick u1009; $H/key.sh -P a -s 1500 -p a; idle; sleep 0.6
check "holding a on robot u1009 accepts exactly one card" "$(nnew) $(first)" "1 $(want_run u1009)"
fresh; mark; pick u1031; $H/key.sh -k a -k a -k a; idle; sleep 0.6
check "three fast taps on robot u1031 accept exactly one" "$(nnew) $(first)" "1 $(want_run u1031)"
log "  -- arriving on robot u1009 by the auto-advance after u1008"
$H/ipc.sh hookKeys
for G in 150 250 350 450; do
  fresh; mark; L=$(nlog); pick u1008
  $H/key.sh -k a -s $G -k a; idle; sleep 0.6
  second=$($H/ipc.sh aLog | python3 -c 'import json,sys
l = json.load(sys.stdin)[int(sys.argv[1]):]
e = l[1] if len(l) > 1 else None
print("none" if e is None else "inflight" if e["sending"] else "guard %d %s" % (e["sinceShown"], e["sel"]) if e["sinceShown"] < 400 else "late %d" % e["sinceShown"])' $L)
  log "    gap $G ms: second a: $second; posts $(nnew)"
  [[ $second == guard* ]] && break
done
entries $L
check "the early tap on u1009 posts nothing (only u1008 ran)" "$(nnew) ${second%% *} ${second##* } $(first)" "1 guard r2d2/u1009 $(want_run u1008)"
mark; k a; ret; click "$RB"; idle
check "after 400 ms a, Enter and the Accept click on u1009 post nothing, and say why" "$(nnew) $(st note)" "0 The card changed. Read it again."
k k; k j; sleep 0.5; k a; idle
check "  selected again with k then j, a runs u1009" "$(nnew) $(first)" "1 $(want_run u1009)"
log "  -- a poll settles u1008 while it is shown, and robot u1009 takes its place"
fresh; mark; pick u1008
curl -s -m 5 "http://127.0.0.1:18765/ctl/settle?id=u1008" >/dev/null; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(st selectedId) == u1009 ]] && break; sleep 0.25; done; sleep 0.6
k a; ret; click "$RB"; idle
check "u1009 selected; 400 ms on, a, Enter and the Accept click post nothing, and say why" "$(st selectedId) $(nnew) $(st note)" "u1009 0 The card changed. Read it again."
$H/ipc.sh close; sleep 0.4; openp; sleep 0.5; k a; idle
check "  the panel reopened, a runs u1009" "$(nnew) $(first)" "1 $(want_run u1009)"
log "  -- a tab switch keeps a swapped-in card changed"
fresh; mark; pick u1008
curl -s -m 5 "http://127.0.0.1:18765/ctl/settle?id=u1008" >/dev/null; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(st selectedId) == u1009 ]] && break; sleep 0.25; done; sleep 0.6
k l; k h; sleep 0.6; k a; ret; idle
check "robot u1009 swapped in by a poll; l, h, then a and Enter 600 ms on post nothing, and say why" "$(st selectedId) $(nnew) $(st note)" "u1009 0 The card changed. Read it again."
log "  -- a card the user's own accept settled comes back, and a poll swaps it out"
fresh; pick u1003; k a; idle
fresh; pick u1003
curl -s -m 5 "http://127.0.0.1:18765/ctl/settle?id=u1003" >/dev/null; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(st selectedId) == u1004 ]] && break; sleep 0.25; done; sleep 0.6
mark; k a; idle
check "u1004 swapped in by a poll, after u1003's own accept was used up: a posts nothing, and says why" "$(st selectedId) $(nnew) $(st note)" "u1004 0 The card changed. Read it again."
log "  -- d d on a card that a poll put in place of the one shown"
fresh; mark; pick u1008
curl -s -m 5 "http://127.0.0.1:18765/ctl/settle?id=u1008" >/dev/null; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(st selectedId) == u1009 ]] && break; sleep 0.25; done; sleep 0.6
$H/key.sh -k d -s 150 -k d; sleep 0.5
check "u1009 selected; d d 150 ms apart post nothing, and say why" "$(st selectedId) $(nnew) $(st note)" "u1009 0 The card changed. Read it again."
$H/key.sh -k k -k j -k d -s 150 -k d; sleep 0.5
check "  selected again with k then j, d d within 400 ms of that post nothing" "$(st selectedId) $(nnew)" "u1009 0"
sleep 0.5; k dd; idle
check "  d d once it has been shown 400 ms: rejected" "$(nnew) $(first)" '1 /api/queue/reject 200 {"id":"u1009"}'
log "  -- a robot card that comes into an empty list"
# only <fixture> <id>...: fixture.json with only those cards, as <fixture>.
only() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); d["items"]=[c for c in d["items"] if c["id"] in sys.argv[3:]]; d["gates"]=[]; json.dump(d, open(sys.argv[2], "w"))' $S/fake/fixture.json "$S/fake/$1" "${@:2}"; }
only fixture_s1_last.json u1008; only fixture_s1_robot.json u1009
mode ok; load fixture_s1_last.json; $H/ipc.sh refresh; sleep 2; mark; pick u1008; k a; idle
check "u1008, the last card, runs: none left, nothing selected" "$(nnew) $(st cards) [$(st selectedId)]" "1 0 []"
load fixture_s1_robot.json; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(st selectedId) == u1009 ]] && break; sleep 0.25; done; sleep 0.6
mark; k a; ret; click "$RB"; idle
check "robot u1009 comes by a poll and is selected; 400 ms on, a, Enter and Accept post nothing, and say why" "$(st selectedId) $(nnew) $(st note)" "u1009 0 The card changed. Read it again."
sel u1009; sleep 0.5; k a; idle
check "  its row clicked, a runs it" "$(nnew) $(first)" "1 $(want_run u1009)"
log "  -- stale, another send in flight, and a changed robot card"
fresh; mark; mode get-fail; $H/ipc.sh refresh; for _ in $(seq 20); do [[ $(st stale) == True ]] && break; sleep 0.25; done
pick u1009; k a; click "$RB" 2>/dev/null
check "stale: a and click on u1009 post nothing" "$(st stale) $(nnew)" "True 0"
mode ok; $H/ipc.sh refresh; for _ in $(seq 20); do [[ $(st stale) == False ]] && break; sleep 0.25; done
mark; mode slow-post; pick u1008; k a; check "u1008 in flight" "$(st sending)" u1008
pick u1009; k a; k a; click "Sending..." 2>/dev/null
idle; mode ok; sleep 1
check "a and click on u1009 while u1008 was in flight: only u1008 posted" "$(nnew) $(first)" "1 $(want_run u1008)"
mark; pick u1031
curl -s "http://127.0.0.1:18765/ctl/mutate?id=u1031" >/dev/null; $H/ipc.sh refresh; sleep 2
check "the panel saw u1031 change" "$(st changed)" True
k a; click "$RB"
check "a and click on the changed robot card post nothing" "$(nnew)" 0
check "note" "$(st note)" "The card changed. Read it again."
log "  -- a refused robot run"
mark; mode refuse-run; pick u1009; k a; idle; mode ok
check "one 409 and the server's text verbatim" "$(nnew) $(st error)" "1 r2d2 u1009: refused: the test server blocks every run in this mode"
check "card stays" "$(st selectedId)" u1009

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of one-key accept: $(sed -n "$(grep -n "## One-key accept" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c PASS) PASS, $(sed -n "$(grep -n "## One-key accept" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c FAIL) FAIL"
