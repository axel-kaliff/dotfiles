#!/bin/bash
# The asks tab, pneuma's only: no ask counts as a card (open count, bar,
# bonfire); the bonfire names n; the rows by newest activity with title, time
# of the last ask, waiting or N answers and an unread dot, which the reader
# clears; the legend's lines; n from every tab, a letter in either field,
# nothing under the legend or while the keys are locked, held typing no n;
# the reader (rail, [ and ] within bounds, never one ask's answers under
# another's question, an answer that comes while it is open);
# one ask post at a time, a held Return sending once, the rest of the
# sentence after the send acting on nothing, the limits shown and enforced
# here, the server's refusals; r r (400 ms, a real second press straight on,
# the ask armed even when a poll moves it); an ask that leaves the list
# changing the selection; the field never keeping the keys, a row clicked
# included; w opening pneuma's page; a post that times out or never arrives
# sending no second ask unasked, nor taken for an older ask of its first
# line; a re-ask in the second of an answer still waiting. Fake servers only.
source "$(dirname "$0")/lib.sh"
guard

LOCK='The card changed. Read it again.'
CHANGED='The ask changed. Read it again.'
F=$P/fixture_asks.json
RF=$W/home/.local/state/pneuma/asks-read.json
esc() { $H/key.sh -k Escape; }
av() { $H/ipc.sh asks | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
tab() { st tab; }
keys() { [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && echo field || echo panel; }
shown() { [[ $($H/ipc.sh where "$1") != none ]] && echo shown || echo absent; }
colour() { $H/ipc.sh textInfo "$1" | python3 -c 'import json,sys; print(json.load(sys.stdin)["color"])'; }
reading() { av 'print(d["reading"] or "-")'; }
field() { av 'print(d["field"]["text"])'; }
ids() { av 'print(" ".join(d["ids"]))'; }
# rtexts <n>: the asks tab's first n texts outside the rows and the field, as JSON.
rtexts() { av "print(json.dumps(d['texts'][:$1], ensure_ascii=False, separators=(',', ':')))"; }
arr() { jq -cn '$ARGS.positional' --args "$@"; }
asks_posted() { psince | grep -c '"path": "/api/ask"'; }
# bodies: the posts' bodies, a well-formed request id written <32 hex>.
bodies() { psince | python3 -c '
import json, re, sys
def shown(body):
    b = json.loads(body)
    if re.fullmatch("[0-9a-f]{32}", str(b.get("request", ""))): b["request"] = "<32 hex>"
    return json.dumps(b, ensure_ascii=False, separators=(",", ":"))
print(" ".join(shown(json.loads(l)["body"]) for l in sys.stdin))'; }
# requests: the request ids of the posts' bodies, each once, in order.
requests() { psince | python3 -c 'import json,sys; r=[json.loads(json.loads(l)["body"]).get("request") for l in sys.stdin]; print(" ".join(dict.fromkeys(x for x in r if x)))'; }
pidle() { for _ in $(seq 120); do [[ -z $(hst pneuma asking) ]] && break; sleep 0.25; done; sleep 0.4; }
# settle: the post landed, and the 1 s after it in which a key counts as typed on.
settle() { pidle; sleep 0.9; }
# waitfor <want> <command...>: until the command prints want, at most 10 s.
waitfor() { local want=$1; shift; for _ in $(seq 40); do [[ $("$@") == "$want" ]] && return 0; sleep 0.25; done; return 1; }
# q <id> <jq path>: from the asks fixture, e.g. q q2 '.asked[-1]'.
q() { jq -r --arg id "$1" ".asks[] | select(.id == \$id) | $2" "$F"; }
# hm <time>: a fixture time as the panel's dayClock writes it.
hm() { python3 -c '
import datetime, sys
t = datetime.datetime.fromisoformat(sys.argv[1].replace("Z", "+00:00")).astimezone()
print(("" if t.date() == datetime.datetime.now().astimezone().date() else t.strftime("%m-%d ")) + t.strftime("%H:%M"))' "$1"; }
unlock() { [[ $(st lost) == True ]] && esc; }
webs() { cat "$W/logs/xdg-open.log" 2>/dev/null | grep -c .; }
toqueue() { [[ $(st opened) == True ]] || openp; [[ $(keys) == field ]] && esc; unlock; [[ $(shown KEYS) == shown ]] && esc; for _ in 1 2; do [[ $(tab) == queue ]] || k h; done; sleep 0.3; }
toasks() { [[ $(st opened) == True ]] || openp; [[ $(keys) == field ]] && esc; unlock; [[ $(shown KEYS) == shown ]] && esc; for _ in 1 2; do [[ $(tab) == asks ]] || k l; done; [[ $(reading) == - ]] || esc; sleep 0.3; }
both() { mode ok; pmode ok; load "$1"; pload "$2"; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; }
# legend: the legend's key labels on screen, in this order; "none" without any.
LABELS=(n a r 'r r' 1-9 'd d' '/  Tab' Return j/k '[  ]' Space/b g/G y h/l w t e Esc)
legend() { local l out=(); for l in "${LABELS[@]}"; do [[ $(shown "$l") == shown ]] && out+=("$l"); done; local IFS=,; echo "${out[*]:-none}"; }
# drop <ask id>: fixture_asks.json without that ask, as fixture_asks_no_<id>.json.
drop() { jq --arg id "$1" '.asks |= map(select(.id != $id))' "$F" >"$P/fixture_asks_no_$1.json"; }
clearfield() { $H/key.sh -M ctrl a -m ctrl -k BackSpace; }

log ""
log "## Asks tab ($(date +%T)); plugin $PLUGIN; look $($H/ipc.sh theme)"
rm -f "$RF"
both fixture_empty.json fixture_empty.json; toqueue
before="$($H/ipc.sh bar) | $($H/ipc.sh badge) | $($H/ipc.sh bonfire)"
both fixture_empty.json fixture_asks.json; toqueue
waitfor 5 av 'print(len(d["ids"]))'

log "## 1. no ask counts as a card"
check "count-unchanged: the bar, its tooltip and the bonfire are as with no asks; both counts 0" \
  "$($H/ipc.sh bar) | $($H/ipc.sh badge) | $($H/ipc.sh bonfire) $(hst r2d2 count) $(hst pneuma count)" "$before 0 0"
check "bonfire-hint: under the bonfire, n names the asks" "$(shown 'n writes an ask for pneuma: a task or a question')" shown
check "the ASKS label carries a dot: four asks answered, none read" "$($H/ipc.sh count ●)" 1
n=$(grep -c /api/widget $S/fake/gets.log); $H/ipc.sh refresh; sleep 1.5
check "no-asks-key: r2d2's dashboard sends no asks; it is polled on, live" "$(($(grep -c /api/widget $S/fake/gets.log) > n)) $(hst r2d2 stale)" "1 False"

log "## 2. the rows"
toasks
check "rows-order: newest activity first (by last ask: q3 q4 q2 q1 q5)" "$(ids)" "q1 q3 q4 q2 q5"
check "  drawn in that order" "$(av 'print(" ".join(r["id"] for r in d["rows"]))')" "q1 q3 q4 q2 q5"
check "rows-texts: title (a first line only), time of the last ask, waiting or N answers, the host, and the receipt (Answered, or Saved q<n> before the O's line)" \
  "$(av 'print(" | ".join(r["id"] + ": " + " / ".join(r["texts"]) for r in d["rows"]))')" \
  "q1: Why is the sample plot blue? / $(hm "$(q q1 '.asked[-1]')")  ·  1 answer / pneuma / Answered | q3: Check the laptop disk / $(hm "$(q q3 '.asked[-1]')")  ·  waiting / pneuma / Saved q3 | q4: Sync the laptop notes / $(hm "$(q q4 '.asked[-1]')")  ·  1 answer  ·  waiting / pneuma / Saved q4 | q2: Rename the demo index / $(hm "$(q q2 '.asked[-1]')")  ·  2 answers / pneuma / Answered | q5: <b>not bold</b> &amp; <i>not italic</i> / $(hm "$(q q5 '.asked[-1]')")  ·  1 answer / pneuma / Answered"
check "  q5's markup as plain text (0)" "$($H/ipc.sh textInfo '<b>not bold' | jq -r .format)" 0
check "unread-dots: on answered q1 q4 q2 q5, not on waiting q3" "$(av 'print(" ".join(r["id"] for r in d["rows"] if r["dot"]))')" "q1 q4 q2 q5"
check "the first row selected, the keys with the panel, the field empty" "$(av 'print(d["sel"])') $(keys) [$(field)]" "q1 panel []"
check "limits-shown: under the field, both limits before any text" "$(text 'text 0 of')" "text 0 of 8000 bytes  ·  request 56 of 8192 bytes"
$H/shot.sh A1-asks 990x720+935+30 >/dev/null
check "the key line names n, Return and r r" "$(shown 'n write  ·  Return read  ·  r r ask again  ·  j/k move  ·  h/l tabs  ·  w web  ·  t theme  ·  Esc close  ·  ? keys')" shown
w0=$(webs); k w; sleep 0.5
check "w-pneuma: w on the asks tab, no card open: pneuma's page, and the panel closes" \
  "$(($(webs) - w0)) $(tail -1 "$W/logs/xdg-open.log" | grep -o '127\.0\.0\.1:[0-9]*/queue') $(st opened)" "1 127.0.0.1:8766/queue False"
openp

log "## 3. the legend"
$H/key.sh '?'
check "legend-asks: ? on the asks tab, the asks' keys" "$(shown KEYS) $(legend)" "shown n,r r,Return,j/k,[  ],Space/b,g/G,y,h/l,w,t,e,Esc"
check "  n writes, r r asks again, [ ] step the answers" \
  "$(shown 'write an ask (Return sends it)') $(shown 'ask the selected ask again') $(shown "the reader's older/newer answer")" "shown shown shown"
k n
check "n-legend: n under the legend: the legend stays, the field gets no keys" "$(shown KEYS) $(keys) $(tab)" "shown panel asks"
$H/key.sh -P question -P Return -p question -s 1500 -p Return; sleep 0.5
check "legend-held: Return down before ?'s release, and held: no reader" "$(shown KEYS) $(reading)" "absent -"
$H/key.sh '?'
esc; toqueue; $H/key.sh '?'
check "legend-queue: on the queue tab, n writes an ask for pneuma" "$(shown n) $(shown 'write an ask for pneuma')" "shown shown"
esc; k l; $H/key.sh '?'
check "legend-sessions: on the sessions tab too" "$(tab) $(shown n) $(shown 'write an ask for pneuma')" "sessions shown shown"
esc

log "## 4. n from every tab"
toqueue; k n
check "n-queue: n on the queue tab: the asks tab, the field with the keys" "$(tab) $(keys)" "asks field"
esc; k h; k n
check "n-sessions: n on the sessions tab: the same" "$(tab) $(keys)" "asks field"
esc; k n
check "n-asks: n on the asks tab: the field has the keys" "$(tab) $(keys)" "asks field"
k n
check "n-field: n typed in the ask field is a letter of the ask" "[$(field)] $(tab) $(keys)" "[n] asks field"
clearfield; esc
$H/key.sh -P n -s 1500 -p n; sleep 0.3
check "n-held: n held 1.5 s: the field has the keys, and no n" "[$(field)] $(keys)" "[] field"
clearfield; esc
$H/ipc.sh askSelect q3 >/dev/null; $H/key.sh -k Return; waitfor q3 reading
k n
check "n-reader: n over the reader: the reader closes, the field has the keys" "$(reading) $(keys)" "- field"
esc
load fixture_sessions.json; $H/ipc.sh refresh; sleep 2; toqueue
sel r2d2/u3001; sleep 0.5; k /; k n
check "n-reply: n typed in the reply field is a letter of the answer" "[$(st draft)] $(tab) $(keys)" "[n] queue field"
clearfield; esc
load fixture_empty.json; $H/ipc.sh refresh; sleep 1

log "## 5. the reader"
toasks
$H/ipc.sh askSelect q2 >/dev/null; $H/key.sh -k Return; waitfor 1 av 'print(d["version"])'
a0=$(hm "$(q q2 '.asked[0]')") a1=$(hm "$(q q2 '.asked[1]')")
check "reader-q2: Return on q2: its whole text, then the newest answer under its rail" "$(rtexts 5)" \
  "$(arr q2 "asked $a0" "$(q q2 .text)" "answer 2/2 · $(hm "$(q q2 '.answers[1].at')") · re-asked $a1" "$(q q2 '.answers[1].text')")"
check "  its id as plain text (0)" "$($H/ipc.sh textInfo q2 | jq -r .format)" 0
$H/shot.sh A2-reader 990x720+935+30 >/dev/null
k '['
check "reader-older: [ shows answer 1/2, the answer before the re-ask" "$(rtexts 5)" \
  "$(arr q2 "asked $a0" "$(q q2 .text)" "answer 1/2 · $(hm "$(q q2 '.answers[0].at')")" "$(q q2 '.answers[0].text')")"
k '['
check "  [ again: still 1/2" "$(av 'print(d["version"])') $(rtexts 5 | jq -r '.[3]' | cut -c1-10)" "0 answer 1/2"
k ']'
check "  ]: 2/2" "$(av 'print(d["version"])') $(rtexts 5 | jq -r '.[3]' | cut -c1-10)" "1 answer 2/2"
k ']'
check "  ] again: still 2/2" "$(av 'print(d["version"])') $(rtexts 5 | jq -r '.[3]' | cut -c1-10)" "1 answer 2/2"
check "unread-file: asks-read.json holds q2's newest answer's time" "$(jq -c . "$RF")" "$(jq -cn --arg at "$(q q2 '.answers[1].at')" '{q2: $at}')"
esc
check "  Esc: the list, q2 selected, its dot gone" "$(reading) $(av 'print(d["sel"], [r["dot"] for r in d["rows"] if r["id"] == "q2"][0])')" "- q2 False"
$H/ipc.sh askSelect q3 >/dev/null; $H/key.sh -k Return; waitfor -1 av 'print(-1 if d["texts"][4:5] == ["no answer yet"] else 0)'
check "reader-waiting: q3: waiting since its ask, no answer yet" "$(rtexts 5)" \
  "$(arr q3 "asked $(hm "$(q q3 '.asked[0]')")" "waiting since $(hm "$(q q3 '.asked[0]')")" "Check the laptop disk" "no answer yet")"
k '['; k ']'
check "  [ and ] there: nothing to step" "$(av 'print(d["version"])') $(rtexts 5 | jq -r '.[4]')" "-1 no answer yet"
esc; $H/ipc.sh askSelect q4 >/dev/null; $H/key.sh -k Return; waitfor 0 av 'print(d["version"])'
check "reader-reasked: q4: its answer 1/1, waiting since the re-ask after it" "$(rtexts 6)" \
  "$(arr q4 "asked $(hm "$(q q4 '.asked[0]')")" "waiting since $(hm "$(q q4 '.asked[1]')")" "Sync the laptop notes" "answer 1/1 · $(hm "$(q q4 '.answers[0].at')")" Synced.)"
esc; $H/ipc.sh askSelect q5 >/dev/null; $H/key.sh -k Return; waitfor 0 av 'print(d["version"])'
check "reader-plain: q5's markup and answer as plain text (0 and 0)" \
  "$(rtexts 5 | jq -r '.[2]') $($H/ipc.sh textInfo '<b>not bold' | jq -r .format) $($H/ipc.sh textInfo '<img src=' | jq -r .format)" "<b>not bold</b> &amp; <i>not italic</i> 0 0"
check "  the image in it never fetched" "$(grep -c canary $P/gets.log)" 0
esc; $H/ipc.sh askSelect q1 >/dev/null; $H/key.sh -k Return; waitfor 0 av 'print(d["version"])'; esc
check "unread-cleared: every answer read: no row dot, no label dot, the file holds the four" \
  "$(av 'print(sum(r["dot"] for r in d["rows"]))') $($H/ipc.sh count ●) $(jq -c 'keys' "$RF")" '0 0 ["q1","q2","q4","q5"]'
$H/ipc.sh askSelect q3 >/dev/null; $H/key.sh -k Return; waitfor -1 av 'print(-1 if d["texts"][4:5] == ["no answer yet"] else 0)'
curl -s -m 5 -G --data-urlencode id=q3 --data-urlencode 'text=The disk is fine.' "http://127.0.0.1:18766/ctl/reply" >/dev/null; $H/ipc.sh refresh
waitfor 0 av 'print(d["version"])'
check "reader-answered: q3's answer comes while it is open: the reader fetches it and shows it" \
  "$(rtexts 5 | jq -r '.[3][:10] + " / " + .[4]')" "answer 1/1 / The disk is fine."
esc
check "  read once shown: no dot on q3, the file holds it" "$(av 'print([r["dot"] for r in d["rows"] if r["id"] == "q3"][0])') $(jq -r 'has("q3")' "$RF")" "False true"
first=$(jq -r .q3 "$RF")
$H/key.sh -k Return; waitfor 0 av 'print(d["version"])'; k h; k h
curl -s -m 5 -G --data-urlencode id=q3 --data-urlencode 'text=Still fine.' "http://127.0.0.1:18766/ctl/reply" >/dev/null; $H/ipc.sh refresh
waitfor True av 'print([r["dot"] for r in d["rows"] if r["id"] == "q3"][0])'; sleep 1.5
check "reader-hidden: q3's second answer comes, its reader open behind the queue tab: still unread, the label's dot on" \
  "$($H/ipc.sh count ●) $(jq -r .q3 "$RF")" "1 $first"
k l; k l; waitfor 1 av 'print(d["version"])'
check "  back on the asks tab: answer 2/2 shown and read" \
  "$(rtexts 5 | jq -r '.[3][:10] + " / " + .[4]') $($H/ipc.sh count ●)" "answer 2/2 / Still fine. 0"
esc
# One ask's record late (3 s): asked for q1, back, then q4.
pmode slow-ask
$H/ipc.sh askSelect q1 >/dev/null; $H/key.sh -k Return; sleep 0.3; esc
$H/ipc.sh askSelect q4 >/dev/null; $H/key.sh -k Return
seen=0; for _ in $(seq 28); do s=$(av 'print(json.dumps(d["texts"]))'); [[ $s == *"sample plot"* || $s == *"blue by default"* ]] && seen=$((seen + 1)); sleep 0.2; done
check "reader-race: q1's record late, q4 opened meanwhile: q1's text and answer never show; q4's do" \
  "$seen $(reading) $(rtexts 6 | jq -r '.[3] + " / " + .[5]')" "0 q4 Sync the laptop notes / Synced."
esc; pmode get-fail
$H/ipc.sh askSelect q1 >/dev/null; $H/key.sh -k Return; waitfor shown shown 'bad gateway  ·  Return retries'
check "reader-failure: the record not fetched: why, and Return retries" "$(shown 'bad gateway  ·  Return retries')" shown
pmode ok; $H/key.sh -k Return; waitfor 0 av 'print(d["version"])'
check "  Return once it can: q1's answer" "$(rtexts 4 | jq -r '.[3]' | cut -c1-12)" "answer 1/1 ·"
esc; $H/ipc.sh refresh; waitfor False hst pneuma stale

log "## 6. sending"
pload fixture_asks.json; $H/ipc.sh refresh; sleep 1; toasks
k n; pmark; $H/key.sh 'Check the backups' -k Return; settle
check "send: Return: one POST, its body the text alone" "$(asks_posted) $(bodies)" '1 {"text":"Check the backups","request":"<32 hex>"}'
check "  the field emptied, the keys with the panel" "[$(field)] $(keys)" "[] panel"
waitfor q6 av 'print(d["ids"][0])'
check "  the new ask q6 tops the list, waiting" "$(av 'print(d["rows"][0]["id"], d["rows"][0]["texts"][1][-7:])')" "q6 waiting"
k n; $H/key.sh 'Held return'; pmark; $H/key.sh -P Return -s 1500 -p Return; settle
check "send-held: Return held 1.5 s in the field: one POST, no reader" "$(asks_posted) $(reading)" "1 -"
k n; pmark; $H/key.sh -d 120 'Check the disk' -k Return 'rr]n[g'; pidle
check "typed-off: the sentence's rest after Return acts on nothing: one POST, no reader, the keys locked" \
  "$(asks_posted) $(bodies) $(reading) $(st lost) $(keys)" '1 {"text":"Check the disk","request":"<32 hex>"} - True panel'
check "lock-ask: the header names the ask, not a card" "$(shown "$CHANGED") $(shown "$LOCK")" "shown absent"
k n
check "n-locked: n while the keys are locked: swallowed" "$(keys) $(st lost) $(tab)" "panel True asks"
esc
check "  Esc lifts the lock" "$(st lost) $(shown "$CHANGED")" "False absent"
sleep 1; pmode slow-post
k n; $H/key.sh 'First of two'; pmark; $H/key.sh -k Return; sleep 1.2
click 'First of two'; $H/key.sh -k Return
check "one-in-flight: Return again while the first post is out: refused, and says why" \
  "$(keys) $(text 'An ask is on its way')" "field An ask is on its way to pneuma; Return sends once it lands"
pidle; sleep 0.5
check "  one POST in all; the field emptied once it landed" "$(asks_posted) [$(field)]" "1 []"
pmode ok; esc
$H/ipc.sh askText "$(head -c 7999 /dev/zero | tr '\0' x)€"
check "limit-text-shown: 7999 x and a euro sign: 8002 of 8000 bytes, in the alarm tone" \
  "$(text 'text 8002') | $(colour 'text 8002')" "text 8002 of 8000 bytes  ·  request 8058 of 8192 bytes |$($H/ipc.sh tone bloodLight)"
[[ $(keys) == field ]] || k n; pmark; $H/key.sh -k Return; sleep 0.5
check "limit-text: Return: no request, the numbers said" "$(psince | grep -c .) $(text 'not sent')" "0 not sent: the text is 8002 bytes, over the limit of 8000"
$H/ipc.sh askText "$(head -c 7800 /dev/zero | tr '\0' x)$(head -c 200 /dev/zero | tr '\0' '"')"
[[ $(keys) == field ]] || k n; $H/key.sh -k Return; sleep 0.5
check "limit-request: 8000 bytes, 200 of them quotes: no request, JSON escaping counted" "$(psince | grep -c .) $(text 'not sent')" \
  "0 not sent: the request is 8256 bytes, over the limit of 8192 (JSON escaping counts)"
$H/ipc.sh askText "   "
[[ $(keys) == field ]] || k n; $H/key.sh -k Return; sleep 0.5
check "limit-blank: only spaces: no request" "$(psince | grep -c .) $(text 'an ask needs')" "0 an ask needs text"
$H/ipc.sh askText "$(head -c 8000 /dev/zero | tr '\0' x)"
[[ $(keys) == field ]] || k n; $H/key.sh -k Return; settle
check "limit-exact: exactly 8000 bytes: sent, and kept" "$(psince | jq -r '.status')" 200
k n; $H/ipc.sh askText $'zero\u200bwidth'; pmark; $H/key.sh -k Return; settle
check "refused-hidden: a zero-width space: the server's reason, the text kept" \
  "$(asks_posted) $(text 'the ask holds') [$(field)]" $'1 the ask holds a character a page cannot show: U+200B [zero\u200bwidth]'
pmode refuse-ask; k n; clearfield; $H/key.sh 'Refused one'; pmark; $H/key.sh -k Return; settle
check "refused-413: a 413: its reason, the text kept" "$(asks_posted) $(text 'body exceeds') [$(field)]" "1 body exceeds 8192 bytes [Refused one]"
pmode ok; k n; clearfield; esc

log "## 7. r r"
pload fixture_asks.json; $H/ipc.sh refresh; sleep 1; toasks
$H/ipc.sh askSelect q1 >/dev/null; pmark; $H/key.sh -k r -k r; sleep 0.6
check "rr-400ms: r r at once on a row just selected: nothing posted, nothing armed" "$(psince | grep -c .) $(av 'print(d["armed"] or "-")')" "0 -"
sleep 0.5; pmark; k r
check "  r once 400 ms have passed: q1 armed, the status line says so" "$(av 'print(d["armed"])') $(text 'r again')" "q1 r again asks q1 again"
k r; pidle
check "rr: r r: one re-ask of q1" "$(bodies)" '{"id":"q1"}'
$H/ipc.sh refresh; sleep 1
check "  q1 waits for an answer to its re-ask" "$(av 'print([r["texts"][1].endswith("1 answer  ·  waiting") for r in d["rows"] if r["id"] == "q1"][0])')" True
sleep 0.5; pmark; $H/key.sh -P r -s 2000 -p r; sleep 0.5
check "rr-held: r held 2 s: nothing posted" "$(psince | grep -c .)" 0
sleep 2; pmark; $H/key.sh -k r -k g -k r; sleep 0.5
check "rr-other-key: r, g, r: nothing posted, r armed anew" "$(psince | grep -c .) $(av 'print(d["armed"] or "-")')" "0 q1"
sleep 2.2; pmark; k r; k j; k k; k r; sleep 0.5
check "rr-selection: r, j, k, r: nothing posted" "$(psince | grep -c .) $(av 'print(d["sel"])')" "0 q1"
sleep 2.2; pmark; k r; sleep 2.3; k r; sleep 0.5
check "rr-2s: r, 2.3 s, r: nothing posted, r armed anew" "$(psince | grep -c .) $(av 'print(d["armed"] or "-")')" "0 q1"
sleep 2.2; pmark; k r; click QUEUE; click ASKS; sleep 0.5; k r; sleep 0.5
check "rr-tab-click: r, a click on QUEUE, one on ASKS, r: nothing posted, r armed anew" "$(psince | grep -c .) $(tab) $(av 'print(d["armed"] or "-")')" "0 asks q1"
sleep 2.2; pmark; k r; $H/key.sh '?'; esc; sleep 0.5; k r; sleep 0.5
check "rr-legend: r, ? (the legend), Esc, r: nothing posted, r armed anew" "$(psince | grep -c .) $(shown KEYS) $(av 'print(d["armed"] or "-")')" "0 absent q1"
sleep 2.2
$H/ipc.sh askSelect q4 >/dev/null; sleep 0.5; order=$(ids); pmark; k r
curl -s -m 5 -G --data-urlencode id=q2 --data-urlencode 'text=A late answer.' "http://127.0.0.1:18766/ctl/reply" >/dev/null; $H/ipc.sh refresh
for _ in $(seq 12); do [[ $(ids) != "$order" ]] && break; sleep 0.1; done
moved=$(ids); k r; pidle
check "rr-reorder: q4 armed, q2 answered and moved above it meanwhile: r re-asks q4" "$order > $moved $(bodies)" \
  'q1 q3 q4 q2 q5 > q2 q1 q3 q4 q5 {"id":"q4"}'
drop q5; drop q2
$H/ipc.sh askSelect q5 >/dev/null; pload fixture_asks_no_q5.json; $H/ipc.sh refresh; waitfor True av 'print(d["changed"])'
check "changed: q5, selected, left the list: the selection on q2 in its place, changed" "$(av 'print(d["sel"], d["changed"])')" "q2 True"
pmark; $H/key.sh -k Return; sleep 0.3
check "  Return: no reader, and says why" "$(reading) $(st note)" "- $CHANGED"
sleep 0.5; k r; k r; k '['; sleep 0.5
check "  r r and [: nothing posted, no reader" "$(psince | grep -c .) $(reading)" "0 -"
k k; k j; $H/key.sh -k Return; waitfor q2 reading
check "  k, j: the user's own selection: Return reads q2" "$(av 'print(d["changed"])') $(reading)" "False q2"
pload fixture_asks_no_q2.json; $H/ipc.sh refresh; waitfor - reading
check "reader-left: q2 left while read: the reader closes, says why, the selection changed" "$(reading) $(av 'print(d["changed"])') $(st note)" "- True $CHANGED"
$H/ipc.sh close; sleep 0.4; openp
check "  closed and reopened: no longer changed" "$(tab) $(av 'print(d["changed"])')" "asks False"

log "## 8. the field never keeps the keys"
pload fixture_asks.json; $H/ipc.sh refresh; sleep 1; toasks
k n; $H/key.sh 'half typed'; click QUEUE
check "keep-tab: a click on QUEUE while typing: the queue tab, the keys with the panel" "$(tab) $(keys)" "queue panel"
click ASKS
check "  back on ASKS: the text kept, the keys still the panel's" "[$(field)] $(keys)" "[half typed] panel"
k n; $H/ipc.sh close; sleep 0.4; openp
check "keep-close: closed while typing, reopened: the keys with the panel" "$(keys) $(tab)" "panel asks"
k n; $H/key.sh ', then'; pmode get-fail; $H/ipc.sh refresh; waitfor True hst pneuma stale
check "keep-stale: pneuma unreachable under the typing: the field off, the keys with the panel, locked" \
  "$(av 'print(d["field"]["enabled"])') $(keys) $(st lost)" "False panel True"
check "  the status line says why" "$(like "Can't reach the queue on pneuma \(.+\); asking is off until it reconnects" "$(text "Can't reach the queue on pneuma")")" yes
pmark; $H/key.sh ' it went rr'; sleep 0.5
check "  the rest of the sentence acts on nothing" "$(psince | grep -c .) $(reading) [$(field)]" "0 - [half typed, then]"
pmode ok; $H/ipc.sh refresh; waitfor False hst pneuma stale; esc
check "  pneuma back, Esc: the field on, the keys still the panel's" "$(av 'print(d["field"]["enabled"])') $(keys) $(st lost)" "True panel False"
k n; $H/key.sh '?'
check "keep-legend: ? in the field is a letter, no legend" "[$(field)] $(shown KEYS)" "[half typed, then?] absent"
clearfield; esc
$H/ipc.sh askSelect q1 >/dev/null
k n; $H/key.sh 'a draft'; pmark; click 'Check the laptop disk'
check "keep-click: typing, a click on q3's row: q3 selected, the keys with the panel" "$(av 'print(d["sel"])') $(keys)" "q3 panel"
$H/key.sh -k Return; waitfor q3 reading
check "  Return reads q3, posts nothing, the draft kept" "$(reading) $(asks_posted) [$(field)]" "q3 0 [a draft]"
toasks; k n; clearfield; $H/key.sh 'a draft'; pmark; dbl 'Sync the laptop notes'
check "keep-double-click: typing, a double click on q4's row: q4 read, the keys with the panel" "$(reading) $(keys)" "q4 panel"
k j; k k; $H/key.sh -k Return; sleep 0.5
check "  j, k and Return act on the reader, post nothing, the draft kept" "$(reading) $(asks_posted) [$(field)]" "q4 0 [a draft]"
toasks; k n; clearfield; esc

log "## 9. a post that times out, a post that never arrives: Checking delivery, a retry with the same request id"
k n; $H/key.sh 'Lost reply'; pmode lost-ask; pmark; $H/key.sh -k Return; sleep 1; pmode get-fail
for _ in $(seq 120); do [[ -z $(hst pneuma asking) ]] && break; sleep 0.25; done
# The retry starts within the second after the post settled, in which a key counts as typed on, and
# lands 5 s later (slow-post): that second ends while it is in flight.
pmode slow-post; $H/ipc.sh refresh
check "ask-checking-delivery: no reply in 20 s: the field keeps the text, the status says Checking delivery" \
  "[$(field)] $(text 'Checking delivery')" "[Lost reply] Checking delivery: Lost reply · each good poll of pneuma asks with the same request id"
for _ in $(seq 60); do [[ $(st note) == "pneuma got the ask"* ]] && break; sleep 0.25; done
check "  the next good poll retries it: the first ask's id, the field emptied, says so" "[$(field)] $(st note)" "[] pneuma got the ask: q6"
pmode ok; sleep 11
check "  one ask so titled; two POSTs, one request id" \
  "$(av 'print(sum(1 for r in d["rows"] if r["texts"][0] == "Lost reply"))') $(asks_posted) $(requests | wc -w)" "1 2 1"
k n
check "retry-keys: the retry landed: a key acts again, n gives the field the keys" "$(keys) $(st lost)" "field False"
# Every ask's reply lost (lose-reply), each retry's too: pneuma stays listed and the field usable, the ask in doubt.
$H/key.sh 'Doubtful'; pmode lose-reply; pmark; $H/key.sh -k Return
for _ in $(seq 40); do [[ $(text 'Checking delivery') == Checking* ]] && break; sleep 0.25; done
# The second after the post, and after a poll's retry landing in it, a key is the rest of the sentence.
sleep 2.5
k n; $H/key.sh -k Return; sleep 0.5
check "send-gate-unsure: Return meanwhile sends nothing, says why" "$(text 'Checking delivery of')" "Checking delivery of the last ask to pneuma; Return sends once it is settled"
esc; $H/ipc.sh askSelect q1 >/dev/null; sleep 0.5; k r; k r; sleep 0.5
check "rr-unsure: r r meanwhile asks nothing again, says why" "$(text 'Checking delivery of')" "Checking delivery of the last ask to pneuma; r r again once it is settled"
check "  every POST meanwhile the one ask's retry: one request id, no re-ask" \
  "$(requests | wc -w) $(psince | python3 -c 'import json,sys; print(sum("id" in json.loads(json.loads(l)["body"]) for l in sys.stdin))')" "1 0"
pmode ok; $H/ipc.sh refresh
for _ in $(seq 60); do [[ $(st note) == "pneuma got the ask"* ]] && break; sleep 0.25; done
check "  lose-reply over: the next good poll's retry settles it as the one ask" "$(st note) $(av 'print(sum(1 for r in d["rows"] if r["texts"][0] == "Doubtful"))')" "pneuma got the ask: q7 1"
waitfor "" st note
k n; $H/key.sh 'Never arrived'; refake stop pneuma; pmark; $H/key.sh -k Return; settle
check "unsent: no connection: the field keeps the text, the status says Checking delivery" \
  "$(asks_posted) [$(field)] $(text 'Checking delivery')" "0 [Never arrived] Checking delivery: Never arrived · each good poll of pneuma asks with the same request id"
esc; refake fixture_asks.json pneuma; $H/ipc.sh refresh; waitfor False hst pneuma stale
for _ in $(seq 80); do [[ $(st note) == "pneuma got the ask"* ]] && break; sleep 0.25; done
check "  pneuma back: its first good poll sends it, once, with its request id; the field emptied" \
  "$(st note) [$(field)] $(asks_posted) $(bodies)" 'pneuma got the ask: q6 [] 1 {"text":"Never arrived","request":"<32 hex>"}'
# q3, of the same first line as the ask in doubt and listed when it was sent, re-asked meanwhile elsewhere.
waitfor "" st note; toasks
k n; $H/key.sh "$(q q3 .text)"; refake stop pneuma; pmark; $H/key.sh -k Return; settle
jq --arg at "$(date -u +%FT%T.%6NZ)" '(.asks[] | select(.id == "q3") | .asked) += [$at]' "$F" >"$P/fixture_asks_q3_again.json"
refake fixture_asks_q3_again.json pneuma; $H/ipc.sh refresh; waitfor False hst pneuma stale
for _ in $(seq 80); do [[ $(st note) == "pneuma "* ]] && break; sleep 0.25; done
check "same-title: q3, so titled, re-asked since the post began: not taken for the ask, which the retry sends as a new one" \
  "$(st note) [$(field)] $(bodies)" "pneuma got the ask: q6 [] {\"text\":\"$(q q3 .text)\",\"request\":\"<32 hex>\"}"
k n; clearfield; esc

log "## 10. a re-ask in the same second as the answer before it"
s=$(q q1 '.answers[0].at' | sed -E 's/(\.[0-9]+)?Z$//')
t2=$(jq -rn --arg s "$s" '$s + "Z" | fromdateiso8601 + 60 | todateiso8601')
jq --arg s "$s" '(.asks[] | select(.id == "q1")) |= (.answers[0].at = $s + ".300000Z" | .asked += [$s + ".700000Z"])' "$F" >"$P/fixture_asks_second.json"
jq --arg t2 "$t2" '(.asks[] | select(.id == "q1") | .answers) += [{at: $t2, text: "Blue again."}]' "$P/fixture_asks_second.json" >"$P/fixture_asks_second_answered.json"
pload fixture_asks_second.json; $H/ipc.sh refresh; sleep 1; toasks
check "same-second: q1 asked again 0.4 s after its answer, in the same second: waiting" \
  "$(av 'print([r["texts"][1] for r in d["rows"] if r["id"] == "q1"][0])')" "$(hm "$s.700000Z")  ·  1 answer  ·  waiting"
$H/ipc.sh askSelect q1 >/dev/null; $H/key.sh -k Return; waitfor 0 av 'print(d["version"])'
check "  its reader: waiting since that re-ask" "$(rtexts 3 | jq -r '.[2]')" "waiting since $(hm "$s.700000Z")"
esc; pload fixture_asks_second_answered.json; $H/ipc.sh refresh; sleep 1
$H/ipc.sh askSelect q1 >/dev/null; $H/key.sh -k Return; waitfor 1 av 'print(d["version"])'
check "  answered again: answer 2/2 names that re-ask" "$(rtexts 4 | jq -r '.[3]')" "answer 2/2 · $(hm "$t2") · re-asked $(hm "$s.700000Z")"
esc

log "## 10. the field and the receipts"
pload fixture_asks.json; $H/ipc.sh refresh; sleep 1; toasks
check "ask-field-names-receiver: the field's frame names pneuma-O in full" "$(text 'Ask pneuma-O')" "Ask pneuma-O"
k n; clearfield; pmark; $H/key.sh 'First line'; $H/key.sh -M shift -k Return -m shift; $H/key.sh 'Second line'; sleep 0.3
check "ask-field-lines: Shift+Return starts a new line in the field and sends nothing" "$(field) | $(asks_posted)" $'First line\nSecond line | 0'
pmark; $H/key.sh -k Return; settle
check "  Return sends both lines, once; the row's title is the first" \
  "$(asks_posted) $(bodies) $(av 'print(d["rows"][0]["texts"][0])')" '1 {"text":"First line\nSecond line","request":"<32 hex>"} First line'
esc
CARD=$(jq -r '.items[0].id' "$P/fixture_pneuma.json")
jq -s '.[0] + {items: .[1].items}' "$F" "$P/fixture_pneuma.json" >"$P/fixture_asks_cards.json"
pload fixture_asks_cards.json
curl -s -m 5 -G --data-urlencode id=q3 --data-urlencode "text=waits for $CARD <b>x</b>" "http://127.0.0.1:18766/ctl/status" >/dev/null
curl -s -m 5 -G --data-urlencode id=q4 --data-urlencode "text=waits for u999999" "http://127.0.0.1:18766/ctl/status" >/dev/null
$H/ipc.sh refresh; sleep 1; toasks
check "ask-status-line: under q3 the O's line as written; Saved q<n> or Answered under the others" \
  "$(av 'print(" | ".join(r["id"] + ": " + r["texts"][-1] for r in d["rows"]))')" \
  "q1: Answered | q3: waits for $CARD <b>x</b> | q4: waits for u999999 | q2: Answered | q5: Answered"
check "ask-status-plain: the line's markup as plain text (0)" "$($H/ipc.sh textInfo "waits for $CARD" | jq -r .format)" 0
$H/ipc.sh askSelect q3 >/dev/null; $H/key.sh -k Return; waitfor "waits for $CARD <b>x</b>  ·  Return opens $CARD" text "waits for $CARD"
check "ask-status-opens-card: the reader ends on q3's line and the listed card it names" "$(text "waits for $CARD")" "waits for $CARD <b>x</b>  ·  Return opens $CARD"
$H/key.sh -k Return; sleep 0.5
check "  Return opens that card: the queue tab, the card selected" "$(tab) $(st selectedId)" "queue pneuma/$CARD"
toasks; $H/ipc.sh askSelect q4 >/dev/null; $H/key.sh -k Return; waitfor q4 reading; sleep 1
check "ask-status-unlisted-card: a line naming a card not listed: no Return opens; Return stays on the ask" \
  "$(text 'waits for u999999')" "waits for u999999"
$H/key.sh -k Return; sleep 0.5
check "  Return there: still reading q4 on the asks tab" "$(tab) $(reading)" "asks q4"
esc; pload fixture_asks.json; $H/ipc.sh refresh; sleep 1

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
mode ok; pmode ok; load fixture.json; pload fixture_pneuma.json; $H/ipc.sh refresh; sleep 1; toqueue
log "## end of asks tab: $(sed -n "$(grep -n "^## Asks tab (" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Asks tab (" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
