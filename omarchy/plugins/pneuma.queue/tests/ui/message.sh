#!/bin/bash
# The message field on the sessions tab. m gives it the keys on a session that
# can take a message, never on a terminal one or one at the usage limit; in it
# every key is text (a d r 1 / post nothing to the queue), Return sends one
# message and gives the keys back, Shift+Return adds a line, Esc gives the keys
# back with the draft kept, 6000 bytes at most, and a draft stays with its
# session. Focus: a click on QUEUE, or Esc then h, leaves no text field with
# the keys and a then acts on the card once selected; h and Left in the field
# switch nothing; a click on another row gives the keys back, and the session
# turning limited gives them back locked;
# closing and reopening the panel gives the keys to the panel. A card's keys
# never send a message. The cost line: warm, cold in the alarm tone, unknown.
# A message's states: SENDING while posted, QUEUED with i i and x, i once
# posting nothing, i i the interrupt and x the cancel with the text back in
# the field, DELIVERING, DELIVERED, ANSWERED, NOT DELIVERED with m giving the
# text back for a new message; a refused post's reason, and a lost reply that
# Return sends again under the same id, one message at the dashboard. A
# session waiting at the usage limit: WAITS and its reset on the row (its
# weekday too when not today), LIMIT without one, what the wait means in the
# detail, and no field. The rest of a sentence typed after a poll drops the
# session under the field, after the field turns off, or after the field's own
# Return acts on nothing until Esc, and the text goes to no other session. A
# session a poll puts under the selection takes no Return, m, i i or x until
# j/k, a click on another row or reopening, nor a message typed into its field
# after a click, and the reader open on the one that left closes; a click away
# and back disarms a first i. While a message is posted the field takes x and
# Return as nothing; held, Return sends one message and i cuts nothing. A body
# over the dashboard's 8192 bytes counts as too long. A session's name in the
# empty field's line is plain text. A failed post's note lasts while the
# message stays as it was; a text known only by its 200-character title is not
# given back to the field. The selected row's chip leaves its message's glyph
# on the row and its state in the detail. The key legend names m, i i and x,
# and neither it nor a held ? lets m, i, x or Return act, nor their repeats; ?
# is a character in the field, and opens nothing straight after its send or
# while the keys are locked; no click or wheel turn reaches the field under the
# legend. A click on the chip, or a double click on the row, of a session a
# poll put under the selection opens no reader, and a message to it still sends
# nothing. Fake servers only.
source "$(dirname "$0")/lib.sh"
guard

esc() { $H/key.sh -k Escape; }
# keys: who has the keys: field (the message field), reply (a card's reply field), catcher (the panel).
keys() { local f; f=$($H/ipc.sh focusItem); case $f in *TextArea*) echo field ;; TextField*) echo reply ;; PanelKeyCatcher*) echo catcher ;; *) echo "$f" ;; esac; }
both() { mode ok; pmode ok; load "$1"; pload "$2"; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; [[ $(keys) == field ]] && esc; [[ $(st tab) == sessions ]] || k l; sleep 0.3; }
ses() { $H/ipc.sh sessions | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
fld() { $H/ipc.sh field | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
selname() { ses 'print([r["texts"][0] for r in d["rows"] if r["selected"]][0])'; }
# pick <name>: selects that session with k and j, as the user would.
pick() { $H/key.sh $(printf -- '-k k %.0s' $(seq 9)); for _ in $(seq 9); do [[ $(selname) == "$1" ]] && return 0; k j; done; }
row() { ses 'r=[r for r in d["rows"] if r["texts"][:1] == ["'"$1"'"]]; print("|".join(r[0]["texts"]) if r else "none")'; }
shown() { [[ $($H/ipc.sh where "$1") != none ]] && echo shown || echo absent; }
lock() { shown 'The session changed.'; }
colour() { $H/ipc.sh textInfo "$1" | python3 -c 'import json,sys; print(json.load(sys.stdin)["color"])'; }
# cards / sends [<fake dir>]: that fake's posts to the card routes, and to the message routes (r2d2's by default).
cards() { cat "${1:-$S/fake}/posts.log" 2>/dev/null | grep -c '"path": "/api/queue/'; }
sends() { cat "${1:-$S/fake}/posts.log" 2>/dev/null | grep -c '"path": "/api/send'; }
# lastsend: the last post to /api/send on r2d2, as "key|text".
lastsend() { grep '"path": "/api/send"' $S/fake/posts.log | tail -1 | python3 -c 'import json,sys; b=json.loads(json.loads(sys.stdin.read())["body"]); print(b["key"] + "|" + b["text"])'; }
webs() { grep -c . $W/logs/xdg-open.log 2>/dev/null || echo 0; }
eva() { $H/ipc.sh theme | python3 -c 'import json,sys; print(json.load(sys.stdin)["panel"])'; }
# paste <text>: the text on the nested compositor's clipboard, then Ctrl+V.
paste() { printf %s "$1" | WAYLAND_DISPLAY=$NEST timeout 10 wl-copy --paste-once & sleep 0.5; $H/key.sh -M ctrl -k v -m ctrl; sleep 0.5; wait; }
KWARM=00000000-0000-4000-8000-0000000000c9 KCOLD=00000000-0000-4000-8000-0000000000ca

log ""
log "## Message field ($(date +%T)); plugin $PLUGIN; look $($H/ipc.sh theme)"
for d in $S/fake/sends $P/sends; do [[ -d $d ]] && rm -r -- "$d"; done
both fixture_send.json fixture_send_pneuma.json

log "## 1. m gives the field the keys on a session that can take a message"
pick sample-warm
check "sample-warm: the field shows, on and empty, named for the session" "$(fld 'print(d["shown"], d["on"], repr(d["text"]), d["placeholder"])')" "True True '' Message sample-warm"
check "  the keys with the panel; the hint offers m, its own line Return" "$(keys) $(text 'm message') | $(shown 'Return reads the full answer')" \
  "catcher m message  ·  j/k move  ·  h/l tabs  ·  w web  ·  t theme  ·  Esc close  ·  ? keys | shown"
k m
check "m: the field has the keys" "$(keys) $(fld 'print(d["focus"])')" "field True"
check "  the hint says what Return does there" "$(shown 'Return send  ·  Shift+Return new line  ·  Esc keys')" shown
check "  the line that Return reads the full answer goes blank" "$($H/ipc.sh textInfo 'Return reads the full answer' | jq -r .opacity)" 0
esc
check "Esc: the keys back with the panel, that line back" "$(keys) $($H/ipc.sh textInfo 'Return reads the full answer' | jq -r .opacity)" "catcher 1"
check "a terminal session: its role word term on its row" "$(row sample-term | cut -d'|' -f2)" term
pick sample-term
check "  selected: its chip in place of the cells, no field, and why in the detail" "$(row sample-term | cut -d'|' -f2 | cut -c1-19) $(fld 'print(d["shown"])') $(shown 'TERMINAL SESSION · type in its terminal')" "Return  read answer False shown"
k m
check "  m does nothing there" "$(keys)" catcher
pick sample-limit
check "a session at the limit: no field" "$(fld 'print(d["shown"])')" False
k m
check "  m does nothing there" "$(keys)" catcher

log "## 2. in the field every key is text"
pick sample-warm; k m
c=$(cards) pc=$(cards $P) s=$(sends) n=$(webs) look=$(eva)
for key in a d d r 1 / j k h l i x m w t; do k "$key"; done
sleep 1
check "a d d r 1 / j k h l i x m w t: all in the field" "$(fld 'print(d["text"])')" "addr1/jkhlixmwt"
check "  nothing posted on either host, no page opened, the look kept" "$(cards) $(cards $P) $(sends) $(webs) $(eva)" "$c $pc $s $n $look"
check "  the sessions tab, sample-warm selected, the field with the keys" "$(st tab) $(selname) $(keys)" "sessions sample-warm field"

log "## 3. Shift+Return adds a line; Return sends one message"
$H/key.sh -M shift -k Return -m shift; $H/key.sh "the second line"; sleep 0.3
check "Shift+Return: a new line, nothing posted" "$(fld 'print(repr(d["text"]))') $(sends)" "'addr1/jkhlixmwt\\nthe second line' $s"
$H/key.sh -k Return; sleep 1.5
check "Return: one message posted to sample-warm on r2d2, as typed, and no card post" "$(sends) $(lastsend | python3 -c 'import sys; print(repr(sys.stdin.read().rstrip("\n")))') $(cards)" \
  "$((s + 1)) '$KWARM|addr1/jkhlixmwt\\nthe second line' $c"
check "  the field empties and the keys go back to the panel" "$(fld 'print(repr(d["text"]))') $(keys)" "'' catcher"
check "  the fake holds it, queued" "$(cat $S/fake/sends/*.json | python3 -c 'import json,sys; r=json.loads(sys.stdin.read()); print(r["key"], r["state"])')" "$KWARM queued"
pick sample-cold; k m; s=$(sends)
$H/key.sh -k Return; $H/key.sh "   "; $H/key.sh -k Return; sleep 1
check "Return with the field empty, or only spaces: nothing posted, the keys kept" "$(sends) $(keys)" "$s field"

log "## 4. 6000 bytes at most, counted as typed"
$H/key.sh -M ctrl -k a -m ctrl; $H/key.sh -k BackSpace
paste "x$(printf '✓%.0s' $(seq 2000))"
check "2000 three-byte characters and one more: 6001 / 6000 bytes, in the alarm tone" "$(fld 'print(d["count"]["text"], d["count"]["color"])')" "6001 / 6000 bytes $($H/ipc.sh tone bloodLight)"
$H/key.sh -k Return; sleep 1
check "  Return does nothing" "$(sends) $(keys)" "$s field"
$H/key.sh -M ctrl -k a -m ctrl; $H/key.sh -k BackSpace
paste "$(python3 -c 'print("\n" * 3000 + "x" * 2999, end="")')"
check "3000 line breaks and 2999 x: 5999 / 6000 bytes, but 9099 / 8192 as the body is sent (each line break \\n), in the alarm tone" \
  "$(fld 'print(d["count"]["text"], d["count"]["color"])')" "5999 / 6000 bytes, 9099 / 8192 as sent $($H/ipc.sh tone bloodLight)"
$H/key.sh -k Return; sleep 1
check "  Return does nothing" "$(sends) $(keys)" "$s field"
$H/key.sh -M ctrl -k a -m ctrl; $H/key.sh -k BackSpace
paste "x$(printf '✓%.0s' $(seq 2000))"
$H/key.sh -M ctrl -k Home -m ctrl; $H/key.sh -k Delete; sleep 0.3
check "one byte less: 6000 / 6000 bytes, not in the alarm tone" "$(fld 'print(d["count"]["text"], d["count"]["color"] != "'"$($H/ipc.sh tone bloodLight)"'")')" "6000 / 6000 bytes True"
$H/key.sh -k Return; sleep 1.5
check "  Return sends it: 6000 bytes to sample-cold" "$(sends) $(lastsend | python3 -c 'import sys; k, t = sys.stdin.read().rstrip("\n").split("|", 1); print(k, len(t.encode()))')" "$((s + 1)) $KCOLD 6000"

log "## 5. a draft stays with its session"
pick sample-local; k m; $H/key.sh "a draft for sample-local"; esc
check "Esc: the keys back, the draft kept" "$(keys) $(fld 'print(d["text"])')" "catcher a draft for sample-local"
pick sample-new
check "another session: its own field, empty" "$(fld 'print(repr(d["text"]), d["placeholder"])')" "'' Message sample-new"
pick sample-local
check "back: the draft again" "$(fld 'print(d["text"])')" "a draft for sample-local"

log "## 6. focus"
pick sample-local; k m
click QUEUE
check "a click on QUEUE: the queue tab, the keys with the panel" "$(st tab) $(keys)" "queue catcher"
sel "$(st selectedId)"  # a card that came while the sessions tab showed waits for a click
sleep 0.6; mark; s=$(sends)
k a; sleep 1.5
check "  a then acts on the card: one card post, no message" "$(since | grep -c '"path": "/api/queue/') $(sends) $(sends $P)" "1 $s 0"
k l; pick sample-local; k m
k h; $H/key.sh -k Left; sleep 0.3
check "h and Left in the field: still the sessions tab, the field keeps the keys" "$(st tab) $(keys)" "sessions field"
esc; k h
check "Esc, then h: the queue tab, no text field has the keys" "$(st tab) $(keys)" "queue catcher"
k l; pick sample-local; k m
click sample-new
check "a click on another row: it is selected, the keys go to the panel" "$(selname) $(keys)" "sample-new catcher"
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); d["items"]=[]; json.dump(d, open(sys.argv[2], "w"))' $S/fake/fixture_send.json $S/fake/fixture_send_nocards.json
both fixture_send_nocards.json fixture_send_pneuma.json
pick sample-local; k m
$H/ipc.sh close; sleep 0.6; openp
check "the panel closed with the field holding the keys, then reopened: the sessions tab, the keys with the panel" "$(st tab) $(keys)" "sessions catcher"
pick sample-cold; k m
python3 -c '
import json, sys
d = json.load(open(sys.argv[1]))
[s for s in d["sessions"] if s["name"] == "sample-cold"][0]["state"] = "limited"
json.dump(d, open(sys.argv[2], "w"))' $S/fake/fixture_send_nocards.json $S/fake/fixture_send_limited.json
load fixture_send_limited.json; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(fld 'print(d["shown"])') == False ]] && break; sleep 0.25; done
check "sample-cold turns limited while the field has the keys: the field goes, the keys go to the panel, locked" "$(fld 'print(d["shown"])') $(keys) $(lock)" "False catcher shown"
esc

log "## 7. a card's keys never send a message"
both fixture_send.json fixture_send_pneuma.json
pick sample-local; k m; $H/key.sh -M ctrl -k a -m ctrl; $H/key.sh -k BackSpace; $H/key.sh "still a draft"; esc
s=$(sends $P) r=$(sends) c=$(cards)
k a; k d; k d; k 1; k r; sleep 0.5
$H/key.sh -k Return; sleep 1; esc
check "a, d d, 1, r and Return on the sessions tab with a draft: no message, no card post" "$(sends $P) $(sends) $(cards)" "$s $r $c"
check "  the draft is still there" "$(fld 'print(d["text"])')" "still a draft"
k h; sel "$(st selectedId)"; sleep 0.6; mark
k a; sleep 1.5
check "a on the queue tab: one card post, no message" "$(since | grep -c '"path": "/api/queue/') $(sends $P) $(since | grep -c '"path": "/api/send')" "1 $s 0"

log "## 8. the cost line"
k l
pick sample-warm
check "warm: its last turn, the tokens read from cache" "$(like 'wakes sample-warm only · WARM, last turn [0-9]+ m ago · 96k tokens read from cache' "$(text 'wakes ')")" yes
check "  in the muted tone" "$(colour 'wakes ')" "$($H/ipc.sh tone muted)"
pick sample-cold
check "cold: the tokens rewritten and their list price" "$(like 'wakes sample-cold only · COLD, last turn 3 h ago · rewrites 96k tokens ≈ \$0\.96 at list price' "$(text 'wakes ')")" yes
check "  in the alarm tone" "$(colour 'wakes ')" "$($H/ipc.sh tone bloodLight)"
k m; $H/key.sh "draft"; sleep 0.3
$H/shot.sh M1-message-field 990x720+935+30 >/dev/null
esc
pick sample-new
check "never answered: cost unknown; working: the message waits for its turn's end" \
  "$(text 'wakes ') | $(shown 'in a turn: the message waits for its end')" "wakes sample-new only · no turn captured yet · cost unknown | shown"

log "## 9. a message's states"
for d in $S/fake/sends $P/sends; do [[ -d $d ]] && rm -r -- "$d"; done
both fixture_send.json fixture_send_pneuma.json
# glyph <name>: the glyph where that row's unread dot goes ("" for none), and its dot.
glyph() { ses 'r=[r for r in d["rows"] if r["texts"][:1] == ["'"$1"'"]][0]; print(repr(r["glyph"]), r["dot"])'; }
# ctl <id> <name=value>...: moves that message on in r2d2's fake, then polls.
ctl() { local a=(--data-urlencode "id=$1") v; shift; for v in "$@"; do a+=(--data-urlencode "$v"); done; curl -fsS -m 5 -o /dev/null -G "${a[@]}" http://127.0.0.1:18765/ctl/send; $H/ipc.sh refresh; sleep 1.5; }
rec() { python3 -c 'import json,sys; r=json.load(open(sys.argv[1])); print(r[sys.argv[2]])' "$S/fake/sends/$1.json" "$2"; }
you() { like 'YOU [0-9]{2}:[0-9]{2}  First sample message' "$(text 'YOU ')"; }
pick sample-warm; k m; $H/key.sh "First sample message"
mode slow-post; $H/key.sh -k Return; sleep 1
check "while the post runs: … on the row, SENDING" "$(glyph sample-warm) $(text SENDING)" "'…' False SENDING"
for _ in $(seq 40); do [[ $(sends) == 1 ]] && break; sleep 0.25; done
mode ok; $H/ipc.sh refresh; sleep 2
M=$(basename "$(ls $S/fake/sends/*.json)" .json)
check "queued: →, the question as YOU, the line with i i and x" "$(glyph sample-warm) $(you) $(text 'QUEUED')" "'→' False yes QUEUED · i i interrupt · x cancel"
ctl $M "state=queued" "detail=in a turn"
check "  the dashboard's reason in the line" "$(text QUEUED)" "QUEUED · in a turn · i i interrupt · x cancel"
$H/shot.sh M2-message-queued 990x720+935+30 >/dev/null

log "## 10. i i interrupts, x cancels"
s=$(sends)
k i; sleep 0.5
check "i once: nothing posted, the line says what a second cuts" "$(sends) $(text 'i again')" "$s i again: cuts its turn"
sleep 2.2
check "  2 s later: disarmed, the line is the state again" "$(text 'i again') $(text QUEUED)" "none QUEUED · in a turn · i i interrupt · x cancel"
k i; k j; k i; sleep 0.8
check "  i, another key, i: still nothing posted" "$(sends)" "$s"
pick sample-warm; sleep 2.2
ctl $M "state=queued" "detail=a background command runs: sleep 300"
k i; sleep 0.3
check "  a background command runs: the first i says it keeps running unheard" "$(text 'i again')" "i again: cuts its turn; 1 background command keeps running unheard"
k i; sleep 1.5
check "i i: one interrupt posted for that message, nothing else" "$(sends) $(grep '"path": "/api/send/now"' $S/fake/posts.log | grep -c "$M") $(rec $M now)" "$((s + 1)) 1 True"
k x; sleep 1.5
check "x: one cancel posted, the message cancelled" "$(sends) $(grep '"path": "/api/send/cancel"' $S/fake/posts.log | grep -c "$M") $(rec $M state)" "$((s + 2)) 1 cancelled"
$H/ipc.sh refresh; sleep 2
check "  its text back in the field; no glyph but the unread answer's dot, no YOU, no line" "$(fld 'print(d["text"])') | $(glyph sample-warm) $(text 'YOU ') $(text QUEUED)" "First sample message | '' True none none"
check "  the keys stay with the panel" "$(keys)" catcher
k x; k i; k i; sleep 1
check "x and i i with no message waiting: nothing posted" "$(sends)" "$((s + 2))"

log "## 11. delivering, delivered, answered, failed"
k m; $H/key.sh -k Return; sleep 2
M2=$(cd $S/fake/sends && ls -t | head -1 | sed 's/\.json$//')
check "Return after the cancel: a new message, its own id" "$([[ $M2 != "$M" ]] && echo new) $(rec $M2 text)" "new First sample message"
ctl $M2 "state=delivering"
check "delivering: →, DELIVERING" "$(glyph sample-warm) $(text DELIVERING)" "'→' False DELIVERING"
ctl $M2 "state=delivered" "delivered=0"
check "delivered after its last answer: ✓, waiting for the answer" "$(glyph sample-warm) $(text DELIVERED)" "'✓' False DELIVERED · waiting for the answer"
ctl $M2 "state=delivered" "delivered=3600"
check "its answer came after: answered, the unread dot, ANSWERED and its time" "$(glyph sample-warm) $(like 'ANSWERED [0-9]{2}:[0-9]{2}' "$(text ANSWERED)")" "'' True yes"
ctl $M2 "state=failed" "detail=did not stop within 30 s; nothing was sent"
check "failed: ✗ in the alarm tone, why, and m to resend" "$(glyph sample-warm) $(text 'NOT DELIVERED') $(colour 'NOT DELIVERED')" \
  "'✗' False NOT DELIVERED: did not stop within 30 s; nothing was sent · m to edit and resend $($H/ipc.sh tone bloodLight)"
$H/shot.sh M3-message-failed 990x720+935+30 >/dev/null
k m
check "  m: its text in the field, which has the keys" "$(fld 'print(d["text"])') $(keys)" "First sample message field"
s=$(sends); $H/key.sh -k Return; sleep 2
M3=$(cd $S/fake/sends && ls -t | head -1 | sed 's/\.json$//')
check "  Return resends it under a new id" "$(sends) $([[ $M3 != "$M2" ]] && echo new) $(rec $M3 state)" "$((s + 1)) new queued"

log "## 12. a refused post, and one whose reply is lost"
k m; $H/key.sh "A second sample message"; s=$(sends)
$H/key.sh -k Return; sleep 1.5
check "refused (one is waiting): the dashboard's reason, the draft kept, the field keeps the keys" \
  "$(text another) | $(fld 'print(d["text"])') $(keys)" "another message is waiting for this session | A second sample message field"
check "  in the alarm tone" "$(colour another)" "$($H/ipc.sh tone bloodLight)"
esc; pick sample-cold; k m; $H/key.sh -M ctrl -k a -m ctrl; $H/key.sh -k BackSpace; $H/key.sh "A message whose reply is lost"; s=$(sends)
mode lose-reply; $H/key.sh -k Return; sleep 2
check "reply lost, but the poll shows it queued: no 'may not have been sent', the line is the state; the draft kept" \
  "$(text 'may not') | $(text QUEUED) | $(fld 'print(d["text"])') $(keys)" "none | QUEUED · i i interrupt · x cancel | A message whose reply is lost field"
mode ok; $H/key.sh -k Return; sleep 2
check "  Return: the same id again, and one message for it at the dashboard" \
  "$(grep '"path": "/api/send"' $S/fake/posts.log | tail -2 | python3 -c 'import json,sys; ids={json.loads(json.loads(l)["body"])["id"] for l in sys.stdin}; print(len(ids))') $(grep -l "$KCOLD" $S/fake/sends/*.json | wc -l)" "1 1"
check "  the field empties, the keys back with the panel, the line is the state" "$(fld 'print(repr(d["text"]))') $(keys) $(text QUEUED)" "'' catcher QUEUED · i i interrupt · x cancel"

log "## 13. pneuma's session: its own host"
pick sample-local; k m; $H/key.sh "A message for pneuma"; s=$(sends); ps=$(sends $P)
$H/key.sh -k Return; sleep 2
check "a message to sample-local goes to pneuma's dashboard only" "$(sends) $(sends $P)" "$s $((ps + 1))"

log "## 14. a session waiting at the usage limit"
both fixture_send.json fixture_send_pneuma.json
# waits <fixture>: sample-wait's reset as the row writes it (its clock today, else weekday and clock), and its since's clock.
waits() { python3 -c '
import datetime, json, sys
s = [s for s in json.load(open(sys.argv[1]))["sessions"] if s["name"] == "sample-wait"][0]
t = datetime.datetime.fromisoformat(s["waitUntil"]).astimezone()
today = t.date() == datetime.datetime.now().astimezone().date()
print(("" if today else t.strftime("%a ")) + t.strftime("%H:%M") + "|" + datetime.datetime.fromisoformat(s["since"]).astimezone().strftime("%H:%M"))' "$S/fake/$1"; }
IFS='|' read -r reset since <<<"$(waits fixture_send.json)"
check "the rows: WAITS and the reset for sample-wait, LIMIT for sample-limit, both in NEEDS YOU" \
  "$(row sample-wait | cut -d'|' -f3) | $(row sample-limit | cut -d'|' -f3) | $(ses 'print([r["header"] for r in d["rows"]][0])')" "WAITS $reset | LIMIT | NEEDS YOU"
check "  WAITS in the tone LIMIT had" "$(colour "WAITS $reset")" "$($H/ipc.sh tone soapstone)"
pick sample-wait
check "sample-wait's detail: since when, and that it resumes by itself after the reset" "$(shown "At the usage limit since $since. Resumes by itself after $reset.")" shown
check "  no field: at the usage limit until the reset" "$(fld 'print(d["shown"])') $(shown "at the usage limit until $reset")" "False shown"
k m
check "  m does nothing" "$(keys)" catcher
$H/shot.sh M4-message-limit 990x720+935+30 >/dev/null
pick sample-limit
check "sample-limit: no reset known, it will not resume by itself; at the usage limit" \
  "$(shown 'At the usage limit. No reset time known: it will not resume by itself.') $(shown 'at the usage limit')" "shown shown"
python3 -c '
import datetime, json, sys
d = json.load(open(sys.argv[1]))
s = [s for s in d["sessions"] if s["name"] == "sample-wait"][0]
s["waitUntil"] = (datetime.datetime.now().astimezone() + datetime.timedelta(days=2)).isoformat()
json.dump(d, open(sys.argv[2], "w"))' $S/fake/fixture_send.json $S/fake/fixture_send_later.json
load fixture_send_later.json; $H/ipc.sh refresh; sleep 2
check "a reset two days on: its weekday and clock" "$(row sample-wait | cut -d'|' -f3)" "WAITS $(waits fixture_send_later.json | cut -d'|' -f1)"

log "## 15. the rest of a sentence typed after a session swap acts on nothing"
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); d["sessions"]=[s for s in d["sessions"] if s["name"] != "sample-cold"]; json.dump(d, open(sys.argv[2], "w"))' $S/fake/fixture_send.json $S/fake/fixture_send_nocold.json
reading() { $H/ipc.sh reader | python3 -c 'import json,sys; print(json.load(sys.stdin).get("open"))'; }
# unqueue: every message waiting on either fake cancelled there, so the next one is taken.
unqueue() {
  local d id
  for d in "$S/fake:18765" "$P:18766"; do
    for id in $(cat "${d%:*}"/sends/*.json 2>/dev/null | jq -r 'select(.state == "queued" or .state == "delivering") | .id'); do
      curl -fsS -m 5 -o /dev/null "http://127.0.0.1:${d##*:}/ctl/send?id=$id&state=cancelled"
    done
  done
}
# swap <words>: m and some words on sample-cold, then a poll drops it and sample-local takes its place.
# fresh: m, and the field emptied of an earlier section's draft.
fresh() { k m; $H/key.sh -M ctrl -k a -m ctrl; $H/key.sh -k BackSpace; }
swap() {
  both fixture_send.json fixture_send_pneuma.json; pick sample-cold; fresh; $H/key.sh "$1"
  load fixture_send_nocold.json; $H/ipc.sh refresh
  for _ in $(seq 20); do [[ $(selname) == sample-local ]] && break; sleep 0.25; done
}
# typed <words...>: the rest of the sentence at a person's pace, 120 ms a key.
typed() { $H/key.sh -d 120 "$@"; sleep 0.6; }
# after: what the panel did meanwhile.
after() { echo "posts $(cards) $(cards $P) $(sends) $(sends $P), $(selname), $(st tab), open $(st opened), web $(webs), look $([[ $(eva) == "$LOOK" ]] && echo same || echo changed), $(keys), field [$(fld 'print(d["text"])')]"; }
LOOK=$(eva) W0=$(webs)
swap 'ok, '
B="$(cards) $(cards $P) $(sends) $(sends $P)"
check "a poll drops sample-cold under the field: sample-local selected, the panel has the keys, the notice" "$(selname) $(keys) $(lock)" "sample-local catcher shown"
typed 'just a moment and a bit'
check "  'just a moment and a bit': j, m, t and a do nothing" "$(after)" "posts $B, sample-local, sessions, open True, web $W0, look same, catcher, field []"
swap 'ok, '; B="$(cards) $(cards $P) $(sends) $(sends $P)"; typed 'now, mix it well' -k Return
check "'now, mix it well' and Return: w, m, x, i, l and Return do nothing; no reader" "$(after) $(reading)" "posts $B, sample-local, sessions, open True, web $W0, look same, catcher, field [] False"
check "  the notice shows while the keys are locked" "$(lock)" shown
esc
check "  Esc lifts the lock only: the panel stays open, the notice goes" "$(st opened) $(lock)" "True absent"
k k
check "  then k acts: the session above is selected" "$(selname)" sample-new

log "## 16. text typed for one session is never sent to another"
unqueue; swap 'yes go'; B="$(cards) $(cards $P) $(sends) $(sends $P)" ps=$(sends $P)
$H/key.sh ' soon'; sleep 0.6; $H/key.sh -k Return; $H/key.sh -k Return; sleep 1
check "' soon', Return, Return after the swap: nothing posted on either host; sample-local's field empty" "$(cards) $(cards $P) $(sends) $(sends $P) [$(fld 'print(d["text"])')]" "$B []"
esc; load fixture_send.json; $H/ipc.sh refresh; sleep 2; pick sample-cold
check "  sample-cold back on the list: the text typed for it is its draft" "[$(fld 'print(d["text"])')]" "[yes go]"
k m; $H/key.sh -k Return; sleep 1.5
check "  m, Return: it goes to sample-cold, and pneuma gets nothing" "$(lastsend) $(sends $P)" "$KCOLD|yes go $ps"

log "## 17. the rest of a sentence typed after the field's own Return acts on nothing"
unqueue; both fixture_send.json fixture_send_pneuma.json; pick sample-warm; fresh; s=$(sends) B="$(cards) $(cards $P)"
mode slow-post; $H/key.sh -d 120 'yes' -k Return ' x and ok' -k Return ' go ahead'; sleep 6; mode ok
check "'yes', Return, then ' x and ok', Return, ' go ahead' while it is posted (5 s): one message, 'yes', no cancel; the field empty, the keys back" \
  "$(($(sends) - s)) $(lastsend) [$(fld 'print(d["text"])')] $(keys)" "1 $KWARM|yes [] catcher"
check "  no card post, nothing on pneuma, sample-warm still selected, the sessions tab, the look kept" "$(cards) $(cards $P) $(selname) $(st tab) $(st opened) $([[ $(eva) == "$LOOK" ]] && echo same || echo changed)" "$B sample-warm sessions True same"
unqueue; both fixture_send.json fixture_send_pneuma.json; pick sample-warm; fresh; s=$(sends) B="$(cards) $(cards $P)"
$H/key.sh 'yes' -k Return; sleep 0.4; typed 'ok go ahead'
check "'yes', Return, and 'ok go ahead' once the message is posted: one message; k, h and a do nothing" \
  "$(($(sends) - s)) $(cards) $(cards $P) $(selname) $(st tab) $(keys) $(lock)" "1 $B sample-warm sessions catcher shown"
esc
check "  Esc lifts the lock" "$(lock) $(st opened)" "absent True"
unqueue; both fixture_send.json fixture_send_pneuma.json; pick sample-warm; fresh; s=$(sends)
$H/key.sh 'yes' -k Return; sleep 0.4; typed 'x'
check "'yes', Return, then x once the message is posted: no cancel; the keys locked" "$(($(sends) - s)) $(keys) $(lock)" "1 catcher shown"
esc
unqueue; both fixture_send.json fixture_send_pneuma.json; pick sample-warm; fresh; s=$(sends)
$H/key.sh 'yes' -k Return; sleep 0.4; $H/key.sh -k Return; sleep 0.6
check "'yes', Return, then Return once the message is posted: no reader; the keys locked" "$(($(sends) - s)) $(reading) $(keys) $(lock)" "1 False catcher shown"
esc
unqueue; both fixture_send.json fixture_send_pneuma.json; pick sample-warm; fresh; $H/key.sh 'held'; s=$(sends)
$H/key.sh -P Return -s 1500 -p Return; sleep 1.5
check "Return held 1.5 s in the field: one message; the repeats lock the keys, no reader" "$(($(sends) - s)) $(lastsend) $(reading) $(keys) $(lock)" "1 $KWARM|held False catcher shown"
esc
$H/ipc.sh refresh; sleep 2; s=$(sends)
$H/key.sh -P i -s 1500 -p i; sleep 0.5
check "i held 1.5 s on that queued message: no interrupt posted; the last press armed it" "$(($(sends) - s)) $(text 'i again')" "0 i again: cuts its turn"
unqueue; both fixture_send.json fixture_send_pneuma.json; pick sample-cold; $H/key.sh -k Return; sleep 1.5; fresh; s=$(sends)
$H/key.sh 'yes' -k Return; sleep 0.4; typed ' and ok'
check "'yes', Return, ' and ok' in the reader's field: one message; the reader still at its top; the keys locked" \
  "$(($(sends) - s)) $(lastsend) $($H/ipc.sh reader | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["open"], d["top"])') $(keys) $(lock)" "1 $KCOLD|yes True 0 catcher shown"
esc; esc

log "## 18. the rest of a sentence typed after the field turns off acts on nothing"
both fixture_send_nocards.json fixture_send_pneuma.json; pick sample-cold; k m; $H/key.sh 'ok, '
load fixture_send_limited.json; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(fld 'print(d["shown"])') == False ]] && break; sleep 0.25; done
B="$(cards) $(cards $P) $(sends) $(sends $P)"; typed 'just a moment'
check "sample-cold turns limited under the field, then 'just a moment': nothing acts; the notice" \
  "$(cards) $(cards $P) $(sends) $(sends $P) $(selname) $(st tab) $([[ $(eva) == "$LOOK" ]] && echo same || echo changed) $(keys) $(lock)" "$B sample-cold sessions same catcher shown"
esc
both fixture_send_nocards.json fixture_send_pneuma.json; pick sample-cold; k m; $H/key.sh 'ok, '
mode get-fail; $H/ipc.sh refresh; for _ in $(seq 20); do [[ $(fld 'print(d["on"])') == False ]] && break; sleep 0.25; done
B="$(cards) $(cards $P) $(sends) $(sends $P)"; typed 'just a moment'
check "r2d2 unreachable under the field (shown, off), then 'just a moment': nothing acts; the notice" \
  "$(cards) $(cards $P) $(sends) $(sends $P) $(selname) $(st tab) $([[ $(eva) == "$LOOK" ]] && echo same || echo changed) $(keys) $(lock)" "$B sample-cold sessions same catcher shown"
mode ok; $H/ipc.sh refresh; sleep 2
check "  r2d2 back: the field on again, the keys still with the panel, locked" "$(fld 'print(d["on"])') $(keys) $(lock)" "True catcher shown"
esc

log "## 19. a session a poll puts under the selection takes no Return, m, i i or x until the user selects it"
swapnote() { shown 'The session changed. Read it again.'; }
# queue <text>: a message to sample-local, queued on pneuma.
queue() { unqueue; both fixture_send.json fixture_send_pneuma.json; pick sample-local; fresh; $H/key.sh "$1"; $H/key.sh -k Return; sleep 1.5; $H/ipc.sh refresh; sleep 2; }
# under: sample-cold selected, then a poll that drops it puts sample-local in its place.
under() {
  both fixture_send.json fixture_send_pneuma.json; pick sample-cold
  load fixture_send_nocold.json; $H/ipc.sh refresh
  for _ in $(seq 20); do [[ $(selname) == sample-local ]] && break; sleep 0.25; done
}
queue 'for sample-local'; under
check "a poll drops sample-cold: sample-local, its message queued, in its place; the notice" "$(selname) $(text QUEUED | cut -c1-6) $(swapnote)" "sample-local QUEUED shown"
$H/key.sh -k Return; sleep 1
check "  Return: no reader; the notice" "$(reading) $(swapnote)" "False shown"
[[ $(reading) == True ]] && esc
under; k m; sleep 0.3
check "  m: the keys stay with the panel; the notice" "$(keys) $(swapnote)" "catcher shown"
[[ $(keys) == field ]] && esc
under; s=$(sends $P); k i; k i; sleep 1.5
check "  i i: nothing posted on pneuma; the notice" "$(($(sends $P) - s)) $(swapnote)" "0 shown"
under; s=$(sends $P); k x; sleep 1.5
check "  x: nothing posted on pneuma; the notice" "$(($(sends $P) - s)) $(swapnote)" "0 shown"
click "Message sample-local"; $H/key.sh 'typed after a click'; $H/key.sh -k Return; sleep 1.5
check "  a click into its field, text and Return: the field has the keys, nothing posted on pneuma; the notice" "$(keys) $(($(sends $P) - s)) $(swapnote)" "field 0 shown"
esc
k j; k k; sleep 0.3; s=$(sends $P); k x; sleep 1.5
check "j, then k: sample-local selected by the user, and x cancels its message" "$(selname) $(($(sends $P) - s))" "sample-local 1"
under; $H/ipc.sh close; sleep 0.6; openp; [[ $(st tab) == sessions ]] || k l
k m; sleep 0.3
check "the panel closed and reopened: m gives sample-local's field the keys" "$(selname) $(keys)" "sample-local field"
esc
queue 'again for sample-local'; s=$(sends $P)
k i; click sample-cold; click sample-local; k i; sleep 0.8
check "i, a click on another row and one back, i: nothing posted; the second i arms again" "$(($(sends $P) - s)) $(text 'i again')" "0 i again: cuts its turn"
both fixture_send.json fixture_send_pneuma.json; pick sample-cold; $H/key.sh -k Return; sleep 1.5
check "Return on sample-cold: its answer in the reader" "$(reading)" "True"
load fixture_send_nocold.json; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(reading) == False ]] && break; sleep 0.25; done; sleep 0.3
check "  a poll drops sample-cold: the reader closes, sample-cold's name nowhere, sample-local's detail with the notice" \
  "$(reading) $(shown sample-cold) $(selname) $(swapnote)" "False absent sample-local shown"
[[ $(reading) == True ]] && esc
unqueue

log "## 20. a session's name in the empty field's line is plain text"
NAME='<b>bold</b><img src=http://127.0.0.1:18765/x>'
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); [s for s in d["sessions"] if s["name"] == "sample-warm"][0]["name"] = sys.argv[3]; json.dump(d, open(sys.argv[2], "w"))' $S/fake/fixture_send.json $S/fake/fixture_send_html.json "$NAME"
both fixture_send_html.json fixture_send_pneuma.json; pick "$NAME"; sleep 1
check "the line reads 'Message' and the name as written, in plain text" "$(fld 'print(d["placeholder"], d["plain"])')" "Message $NAME True"
check "  nothing asked the fake for the image" "$(grep -c '"path": "/x"' $S/fake/gets.log)" 0

log "## 21. a note lasts while the message stays as it was; a text known only by its title is not given back"
unqueue; both fixture_send.json fixture_send_pneuma.json; pick sample-warm; fresh; $H/key.sh 'a message for a note'; $H/key.sh -k Return; sleep 1.5; $H/ipc.sh refresh; sleep 2
M=$(cd $S/fake/sends && ls -t | head -1 | sed 's/\.json$//')
curl -fsS -m 5 -o /dev/null "http://127.0.0.1:18765/ctl/send?id=$M&state=delivering"
k x; sleep 2
check "x on a message the dashboard already delivers: refused (not queued); the poll shows it delivering, so the line is the state" "$(text 'not queued') $(text DELIVERING)" "none DELIVERING"
ctl $M "state=failed" "detail=did not stop within 30 s; nothing was sent"
check "  its delivery fails: the NOT DELIVERED line" "$(text 'NOT DELIVERED')" "NOT DELIVERED: did not stop within 30 s; nothing was sent · m to edit and resend"
# unknown <state>: a message of 300 characters to sample-warm that this panel never sent, in that state at the fake.
unknown() {
  python3 -c '
import datetime, json, sys, uuid
i = str(uuid.uuid4())
r = {"id": i, "key": sys.argv[2], "name": "sample-warm", "text": "y" * 300, "now": False, "state": sys.argv[3],
     "created": datetime.datetime.now().astimezone().isoformat(timespec="microseconds"),
     "detail": "did not stop within 30 s", "deliveredAt": None, "owners": []}
open(sys.argv[1] + "/" + i + ".json", "w").write(json.dumps(r))' "$S/fake/sends" "$KWARM" "$1"
  $H/ipc.sh refresh; sleep 2
}
unknown failed; k m; sleep 0.3
check "m on a failed message this panel never had the text of: the field stays empty; the line says why" \
  "$(fld 'print(repr(d["text"]))') $(keys) $(text 'only the first')" "'' field only the first 200 characters are known; write it again"
esc; unknown queued; k x; sleep 2
check "x on a queued one: cancelled; the field stays empty; the line says why" \
  "$(fld 'print(repr(d["text"]))') $(text 'only the first')" "'' only the first 200 characters are known; write it again"
unqueue

log "## 22. the chip, the key legend and the message field"
# shut <wtype args>: the legend put away by a ? held while those keys go.
shut() { [[ $(shown KEYS) == shown ]] || k '?'; $H/key.sh -P question "$@" -p question; sleep 0.5; }
# dbl <label>: a double click on the item showing that text.
dbl() { local xy; xy=$($H/ipc.sh where "$1"); vclick $xy click; sleep 0.1; vclick $xy click; sleep 0.5; }
queue 'for the legend'
check "sample-local selected, its message queued: its chip in place of the cells, the → glyph beside it, QUEUED in the detail" \
  "$(row sample-local) $(glyph sample-local) $(text QUEUED | cut -c1-6)" "sample-local|Return  read answer · 19 B '→' False QUEUED"
k '?'
check "? on the sessions tab: the legend names m, i i and x" \
  "$(shown 'write a message to the session') $(shown 'send its queued message now, cutting its turn') $(shown 'cancel its queued message')" "shown shown shown"
s=$(sends $P); k m; k i; k i; k x; $H/key.sh -k Return; sleep 1.5
check "  m, i i, x and Return meanwhile: the field gets no keys, nothing posted on pneuma, no reader, the legend still shown" \
  "$(keys) $(($(sends $P) - s)) $(reading) $(shown KEYS)" "catcher 0 False shown"
[[ $(keys) == field ]] && esc
[[ $(reading) == True ]] && esc
shut -k m
check "  ? held to put it away and m before its release: the legend goes, the field gets no keys" "$(shown KEYS) $(keys)" "absent catcher"
[[ $(keys) == field ]] && esc
shut -k x; shut -k Return; shut -k i; sleep 1
check "  the same with x, with Return and with i: nothing posted on pneuma, no reader, no first i armed" "$(($(sends $P) - s)) $(reading) $(text 'i again')" "0 False none"
[[ $(reading) == True ]] && esc
# rep <key>: with the legend shown, ? puts it away, and the key goes down before ?'s release and stays down 1.5 s, past the repeat delay.
rep() { [[ $(shown KEYS) == shown ]] || k '?'; $H/key.sh -P question -P "$1" -p question -s 1500 -p "$1"; sleep 0.5; }
# rep2 <key>: the same with an s that goes down before the key and comes up while it is held.
rep2() { [[ $(shown KEYS) == shown ]] || k '?'; $H/key.sh -P question -P s -P "$1" -p s -p question -s 1500 -p "$1"; sleep 0.5; }
s=$(sends $P); rep x; rep Return; rep m
check "  x, Return or m down before ?'s release, held past the repeat delay: nothing posted on pneuma, no reader, the field gets no keys" \
  "$(($(sends $P) - s)) $(reading) $(keys)" "0 False catcher"
[[ $(keys) == field ]] && esc
[[ $(reading) == True ]] && esc
s=$(sends $P); rep2 x; rep2 Return; rep2 m
check "  the same with an s that comes up while the key is held" "$(($(sends $P) - s)) $(reading) $(keys)" "0 False catcher"
[[ $(keys) == field ]] && esc
[[ $(reading) == True ]] && esc
fresh; k '?'; sleep 0.3
check "? typed in the message field: a character, no legend" "[$(fld 'print(d["text"])')] $(keys) $(shown KEYS)" "[?] field absent"
$H/key.sh -k BackSpace; unqueue; s=$(sends $P)
$H/key.sh 'one more' -k Return -s 600 '?'; sleep 1
check "'one more', Return, then ? within the second after: the message sent, no legend, the keys locked" "$(($(sends $P) - s)) $(shown KEYS) $(lock)" "1 absent shown"
k '?'; sleep 0.3
check "  ? again while locked: no legend, still locked" "$(shown KEYS) $(lock)" "absent shown"
esc
fresh; paste "$(printf 'line %s\n' 1 2 3 4 5 6 7 8)"; $H/key.sh -M ctrl -k Home -m ctrl; sleep 0.3; esc
check "an eight-line draft, the field at its top, the keys with the panel" "$(fld 'print(d["top"])') $(keys)" "0 catcher"
k '?'; xy=$(fld 'print(d["at"])')
vclick $xy middle; sleep 0.5; vclick $xy click; sleep 0.5
check "under the legend, a middle click and a click on the field: it gets no keys" "$(keys) $(shown KEYS)" "catcher shown"
vclick $xy wheel 600; sleep 0.5
check "  a wheel turn over it: the field stays at its top" "$(fld 'print(d["top"])')" 0
esc; vclick $xy wheel 600; sleep 0.5
check "  the legend put away, the same wheel turn scrolls it" "$(fld 'print(d["top"] > 0)')" True
fresh; esc
under; click "$(text 'Return  read answer')"; sleep 0.8
check "a click on the chip of sample-local, put under the selection by a poll: no reader, the notice" "$(reading) $(swapnote)" "False shown"
[[ $(reading) == True ]] && esc
k m; sleep 0.3
check "  m then: the keys stay with the panel" "$(keys)" catcher
[[ $(keys) == field ]] && esc
under; dbl sample-local
check "  after another such poll, a double click on its row: no reader, the notice" "$(reading) $(swapnote)" "False shown"
[[ $(reading) == True ]] && esc
s=$(sends $P); click "Message sample-local"; $H/key.sh 'typed after a double click'; $H/key.sh -k Return; sleep 1.5
check "  a click into its field, text and Return: the field has the keys, nothing posted on pneuma" "$(keys) $(($(sends $P) - s))" "field 0"
esc; k j; k k; fresh; esc; unqueue

k h  # the queue tab again, as the next suite expects
check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of message field: $(sed -n "$(grep -n "^## Message field" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Message field" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
