#!/bin/bash
# The message field on the sessions tab. m gives it the keys on a session that
# can take a message, never on a terminal one or one at the usage limit; in it
# every key is text (a d r 1 / post nothing to the queue), Return sends one
# message and gives the keys back, Shift+Return adds a line, Esc gives the keys
# back with the draft kept, 6000 bytes at most, and a draft stays with its
# session. Focus: a click on QUEUE, or Esc then h, leaves no text field with
# the keys and a then acts on the card; h and Left in the field switch nothing;
# a click on another row, or the session turning limited, gives the keys back;
# closing and reopening the panel gives the keys to the panel. A card's keys
# never send a message. The cost line: warm, cold in the alarm tone, unknown.
# Fake servers only.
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
check "  the keys with the panel; the hint offers m" "$(keys) $(like 'm message  ·  Return read  ·  j/k move.*' "$(text 'm message')")" "catcher yes"
k m
check "m: the field has the keys" "$(keys) $(fld 'print(d["focus"])')" "field True"
check "  the hint says what Return does there" "$(shown 'Return send  ·  Shift+Return new line  ·  Esc keys')" shown
esc
check "Esc: the keys back with the panel" "$(keys)" catcher
pick sample-term
check "a terminal session: its role word term, no field, and why" "$(row sample-term | cut -d'|' -f2) $(fld 'print(d["shown"])') $(shown 'TERMINAL SESSION · type in its terminal')" "term False shown"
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
check "sample-cold turns limited while the field has the keys: the field goes, the keys go to the panel" "$(fld 'print(d["shown"])') $(keys)" "False catcher"

log "## 7. a card's keys never send a message"
both fixture_send.json fixture_send_pneuma.json
pick sample-local; k m; $H/key.sh -M ctrl -k a -m ctrl; $H/key.sh -k BackSpace; $H/key.sh "still a draft"; esc
s=$(sends $P) r=$(sends) c=$(cards)
k a; k d; k d; k 1; k r; sleep 0.5
$H/key.sh -k Return; sleep 1; esc
check "a, d d, 1, r and Return on the sessions tab with a draft: no message, no card post" "$(sends $P) $(sends) $(cards)" "$s $r $c"
check "  the draft is still there" "$(fld 'print(d["text"])')" "still a draft"
k h; sleep 0.6; mark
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

k h  # the queue tab again, as the next suite expects
check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of message field: $(sed -n "$(grep -n "^## Message field" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Message field" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
