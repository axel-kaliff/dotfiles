#!/bin/bash
# The answer reader on the sessions tab: Return on a session with an answer
# fetches it and shows it as plain text, markup as typed and nothing fetched
# for it; j/k, Space/b and g/G scroll it, y copies all of it, Esc returns to
# the same row; a 64 KiB answer opens in under 500 ms and ends with the cut
# line; FETCHING while the fetch runs, the reason and Return to retry when it
# fails. Opening marks the answer read in the harness's own queue-read.json:
# its row loses the unread dot, across a restart too, until a newer answer;
# a write from another panel is followed; a file that is not an object counts
# as nothing read and is written anew; the marks of a host not heard from yet
# are kept. With a message sent: the question on top, waiting for the answer
# with the earlier one dimmed, then the answer under ANSWER; the message field
# under the answer, and j/k, g/G and y scroll and copy while it lacks the keys.
# Fake servers only.
source "$(dirname "$0")/lib.sh"
guard

RF=$W/home/.local/state/pneuma/queue-read.json
CUT="[cut at 64 KiB; the full text is in the session]"
# The user's own read file, never written here: absent, or its time of change.
mine() { stat -c %y "$HOME/.local/state/pneuma/queue-read.json" 2>/dev/null || echo absent; }
MINE=$(mine)
esc() { $H/key.sh -k Escape; }
both() { mode ok; pmode ok; load "$1"; pload "$2"; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc; [[ $(st tab) == sessions ]] || k l; sleep 0.3; }
ses() { $H/ipc.sh sessions | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
rd() { $H/ipc.sh reader | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
selname() { ses 'print([r["texts"][0] for r in d["rows"] if r["selected"]][0])'; }
# pick <name>: selects that session with k and j, as the user would.
pick() { $H/key.sh $(printf -- '-k k %.0s' $(seq 9)); for _ in $(seq 9); do [[ $(selname) == "$1" ]] && return 0; k j; done; }
dots() { ses 'print(" ".join(sorted(r["texts"][0] for r in d["rows"] if r["dot"])) or "none")'; }
# key <fixture path> <name>: the session's key.
key() { python3 -c 'import json,sys; print([s for s in json.load(open(sys.argv[1]))["sessions"] if s["name"] == sys.argv[2]][0]["key"])' "$1" "$2"; }
# same <state dir> <key> <file>: whether the file holds exactly that answer's text.
same() { python3 -c 'import json,sys; print("same" if json.load(open(sys.argv[1]))["text"] == open(sys.argv[2]).read() else "differs")' "$1/answers/$2.json" "$3"; }
shown() { [[ $($H/ipc.sh where "$1") != none ]] && echo shown || echo absent; }
# waitread: until the reader shows a text or a failure (10 s at most).
waitread() { for _ in $(seq 40); do [[ $(rd 'print(d["text"] != "" or any("Return retries" in t for t in d["texts"]))') == True ]] && return 0; sleep 0.25; done; return 1; }
head2() { rd 'print([t for t in d["texts"] if " KB · line " in t][0])'; }
# answerat <key>: the time of r2d2's answer to that session as the header writes it.
answerat() { dayclock "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["at"])' "$S/fake/answers/$1.json")"; }
# lines <head>: "a b n" from "... line a-b of n".
lines() { python3 -c 'import re,sys; print(" ".join(re.search(r"line ([0-9]+)-([0-9]+) of ([0-9]+)$", sys.argv[1]).groups()))' "$1"; }

log ""
log "## Answer reader ($(date +%T)); plugin $PLUGIN; look $($H/ipc.sh theme)"
F=$S/fake/fixture_sessions.json
KSIT=$(key $F sit-lane) KBIG=$(key $F ipsum-lane) KSAMPLE=$(key $F sample-super) KLOCAL=$(key $P/fixture_sessions_pneuma.json adipiscing-local)
mkdir -p "$(dirname $RF)"
echo '{"r2d2/00000000-0000-4000-8000-0000000000ff": "2026-01-01T00:00:00+00:00"}' > $RF
both fixture_sessions.json fixture_sessions_pneuma.json

log "## 1. unread answers"
check "the four answers are unread: a dot on each row" "$(dots)" "adipiscing-local ipsum-lane sample-super sit-lane"
check "FINISHED: unread first, newest answer first" "$(ses 'print(" ".join(d["names"][-4:]))')" "sit-lane adipiscing-local amet-lane consectetur-local"
pick demo-lane-b
n=$(grep -c . $S/fake/gets.log)
$H/key.sh -k Return; sleep 1
check "Return on a session with no answer: no reader, no fetch" "$(rd 'print(d["open"])') $(tail -n +$((n + 1)) $S/fake/gets.log | grep -c /api/answer)" "False 0"
pick sit-lane
check "a session with an answer: the hint offers Return" "$(shown 'Return reads the full answer')" shown

log "## 2. markup shows as typed"
# Its answer written at 23:58 yesterday: the header's time has its date.
python3 -c 'import datetime,json,sys; d=json.load(open(sys.argv[1])); d["at"] = (datetime.datetime.now().astimezone().replace(hour=23, minute=58, second=0, microsecond=0) - datetime.timedelta(days=1)).isoformat(timespec="microseconds"); json.dump(d, open(sys.argv[1], "w"))' $S/fake/answers/$KSIT.json
n=$(grep -c . $S/fake/gets.log)
$H/key.sh -k Return; waitread
check "Return opens the reader on sit-lane, the list and detail hidden" "$(rd 'print(d["open"])') $(shown 'Return reads the full answer')" "True absent"
rd 'sys.stdout.write(d["text"])' > $W/shown.txt
check "the text is the answer as written: <img>, <b>, &amp; and the markdown image as characters" "$(same $S/fake $KSIT $W/shown.txt)" same
check "the header: name, host; time, size, lines" "$(rd 'print(d["texts"][:2])') $(like "$(answerat $KSIT)"' · 0\.[0-9] KB · line 1-[0-9]+ of [0-9]+' "$(head2)")" "['sit-lane', 'r2d2'] yes"
check "the footer names the keys" "$(shown 'j/k line  ·  Space/b page  ·  g/G top/end  ·  y copy all  ·  Esc back  ·  ? keys')" shown
check "the fake saw only API calls: the answer once, nothing for the image links" \
  "$(tail -n +$((n + 1)) $S/fake/gets.log | python3 -c 'import json,sys; p=[json.loads(l)["path"] for l in sys.stdin]; print(all(x.split("?")[0] in ("/api/answer", "/api/widget") for x in p), sum("/api/answer" in x for x in p), sum("canary" in x for x in p))')" \
  "True 1 0"
sleep 0.5
check "the read file: its answer's time, the key no host lists dropped" "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])))' $RF)" \
  "{'r2d2/$KSIT': '$(python3 -c 'import json,sys; print([s for s in json.load(open(sys.argv[1]))["sessions"] if s["name"] == "sit-lane"][0]["answer"]["at"])' $F)'}"
$H/shot.sh R1-reader 990x720+935+30 >/dev/null
k y; sleep 0.5
WAYLAND_DISPLAY=$NEST timeout 5 wl-paste -n > $W/clip.txt
check "y puts the whole text on the clipboard" "$(same $S/fake $KSIT $W/clip.txt)" same
check "  and leaves nothing selected" "$(rd 'print(repr(d["selected"]))')" "''"
esc; sleep 0.3
check "Esc: the reader closed, its text dropped, the same row selected, the panel open" "$(rd 'print(d["open"], repr(d["text"]))') $(selname) $(st opened)" "False '' sit-lane True"
check "its dot is gone; FINISHED now has the unread one first" "$(dots) | $(ses 'print(" ".join(d["names"][-4:]))')" "adipiscing-local ipsum-lane sample-super | adipiscing-local sit-lane amet-lane consectetur-local"

log "## 3. a 64 KiB answer"
pick ipsum-lane
$H/ipc.sh hookRead
$H/key.sh -k Return; waitread; sleep 0.3
ms=$($H/ipc.sh readMs)
check "it opens in under 500 ms (Return to the text laid out: ${ms} ms)" "$(( ms >= 0 && ms < 500 ))" 1
check "the whole answer, then the cut line" "$(rd 'import json; t=d["text"]; print(len(t), t.endswith("\n'"$CUT"'"))') $(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["text"]))' $S/fake/answers/$KBIG.json)" \
  "$((65536 + 1 + ${#CUT})) True 65536"
check "the header says 64.0 KB, from line 1" "$(like "$(answerat $KBIG)"' · 64\.0 KB · line 1-[0-9]+ of [0-9]+' "$(head2)")" yes
read -r line page end < <(rd 'print(d["line"], d["page"], d["end"])')
k j; sleep 0.2
check "j: one line down" "$(rd 'print(abs(d["top"] - '"$line"') <= 1)') $(lines "$(head2)" | cut -d' ' -f1)" "True 2"
k k; sleep 0.2
check "k: back to the top" "$(rd 'print(d["top"])')" 0
$H/key.sh -k space; sleep 0.2
check "Space: a page down, one line kept" "$(rd 'print(abs(d["top"] - ('"$page"' - '"$line"')) <= 1)')" True
k b; sleep 0.2
check "b: a page up" "$(rd 'print(d["top"])')" 0
k G; sleep 0.3
read -r a b n < <(lines "$(head2)")
check "G: the end, the last line shown" "$(rd 'print(d["top"] == d["end"] > 0)') $([[ -n $n && $b == "$n" ]] && echo last || echo "not last: $a-$b of $n")" "True last"
$H/shot.sh R2-reader-end 990x720+935+30 >/dev/null
k g; sleep 0.2
check "g: the top" "$(rd 'print(d["top"])') $(lines "$(head2)" | cut -d' ' -f1)" "0 1"
esc

log "## 4. FETCHING, and a fetch that fails"
pick adipiscing-local
pmode slow; $H/key.sh -k Return; sleep 1
check "pneuma slow: FETCHING" "$(rd 'print(d["open"], "FETCHING" in d["texts"])')" "True True"
$H/shot.sh R3-reader-fetching 990x720+935+30 >/dev/null
esc; sleep 0.3
check "Esc while it fetches closes the reader" "$(rd 'print(d["open"])')" False
pmode ok
for _ in $(seq 140); do grep -q "/api/answer?key=$KLOCAL" $P/gets.log && break; sleep 0.25; done; sleep 0.5
check "the late answer does not reopen it or fill it" "$(rd 'print(d["open"], repr(d["text"]))')" "False ''"
refake fixture_sessions_pneuma.json pneuma; pmode ok; $H/ipc.sh refresh; sleep 1
pick sample-super
mode get-fail; $H/key.sh -k Return; waitread
check "r2d2 failing: the reason and Return retries" "$(rd 'print([t for t in d["texts"] if "Return retries" in t])')" "['bad gateway  ·  Return retries']"
$H/shot.sh R4-reader-failed 990x720+935+30 >/dev/null
mode ok; $H/key.sh -k Return; waitread
rd 'sys.stdout.write(d["text"])' > $W/shown.txt
check "Return after the fix: the answer" "$(same $S/fake $KSAMPLE $W/shown.txt) $(rd 'print(any("Return retries" in t for t in d["texts"]))')" "same False"
esc

log "## 5. read stays read"
check "every answer opened: no dot" "$(dots)" none
restart; openp; [[ $(st tab) == sessions ]] || k l; sleep 1
check "after a restart: still no dot" "$(dots)" none
python3 -c '
import json, sys
d = json.load(open(sys.argv[1]))
[s for s in d["sessions"] if s["name"] == "sit-lane"][0]["answer"]["at"] = "2026-12-01T09:00:00+00:00"
json.dump(d, open(sys.argv[2], "w"))' $F $S/fake/fixture_sessions_newer.json
load fixture_sessions_newer.json; $H/ipc.sh refresh; sleep 2
check "a newer answer on sit-lane: unread again" "$(dots)" sit-lane
python3 -c '
import json, sys
d = json.load(open(sys.argv[1])); d["r2d2/" + sys.argv[2]] = "2026-12-01T09:00:00+00:00"
json.dump(d, open(sys.argv[1], "w"))' $RF $KSIT
sleep 1
check "another panel marks it read: the dot goes" "$(dots)" none

log "## 6. a read file that does not hold an object"
for bad in '{"r2d2/' null; do
  printf '%s' "$bad" > $RF.tmp && mv $RF.tmp $RF; sleep 1
  check "read file $bad: every answer unread, all nine rows drawn" "$(dots) $(ses 'print(len(d["rows"]))')" "adipiscing-local ipsum-lane sample-super sit-lane 9"
  pick ipsum-lane; $H/key.sh -k Return; waitread; esc; sleep 0.5
  check "  opening one writes the file anew" "$(python3 -c 'import json,sys; print(list(json.load(open(sys.argv[1]))))' $RF 2>&1)" "['r2d2/$KBIG']"
done

log "## 7. a host not heard from keeps its read marks"
python3 -c '
import json, sys
s = [s for s in json.load(open(sys.argv[1]))["sessions"] if s["name"] == "adipiscing-local"][0]
json.dump({"pneuma/" + s["key"]: s["answer"]["at"]}, open(sys.argv[2], "w"))' $P/fixture_sessions_pneuma.json $RF
refake stop pneuma; stopq; rm -f $XDG_RUNTIME_DIR/pneuma-queue-test/poll-pneuma.json
restart; openp; [[ $(st tab) == sessions ]] || k l; sleep 1
pick sit-lane; $H/key.sh -k Return; waitread; esc; sleep 0.5
check "an r2d2 answer read while pneuma was never heard: pneuma's mark kept" "$(python3 -c 'import json,sys; print(sorted(json.load(open(sys.argv[1]))))' $RF)" "['pneuma/$KLOCAL', 'r2d2/$KSIT']"
refake fixture_sessions_pneuma.json pneuma; pmode ok; $H/ipc.sh refresh; sleep 2
check "pneuma back: its read answer has no dot" "$(dots)" "ipsum-lane sample-super"

log "## 8. a message and its answer"
for d in $S/fake/sends $P/sends; do [[ -d $d ]] && rm -r -- "$d"; done
both fixture_send.json fixture_send_pneuma.json
fld() { $H/ipc.sh field | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
keys() { case $($H/ipc.sh focusItem) in *TextArea*) echo field ;; PanelKeyCatcher*) echo catcher ;; *) echo other ;; esac; }
KCOLD=$(key $S/fake/fixture_send.json sample-cold)
pick sample-cold; $H/key.sh -k Return; waitread
check "a reader with the field under the answer, the keys with the panel" "$(rd 'print(d["open"])') $(fld 'print(d["shown"], d["focus"])') $(keys)" "True True False catcher"
read -r line < <(rd 'print(d["line"])')
k j; sleep 0.2
check "  j: one line down" "$(rd 'print(abs(d["top"] - '"$line"') <= 1)')" True
k k; k G; sleep 0.3
check "  k, then G: the end" "$(rd 'print(d["top"] == d["end"] > 0)')" True
k g; sleep 0.2
check "  g: the top" "$(rd 'print(d["top"])')" 0
k y; sleep 0.5
WAYLAND_DISPLAY=$NEST timeout 5 wl-paste -n > $W/clip.txt
check "  y copies the whole answer and its cut line" \
  "$(python3 -c 'import json,sys; a=json.load(open(sys.argv[1]))["text"]; print("same" if open(sys.argv[2]).read() == a + "\n" + sys.argv[3] else "differs")' $S/fake/answers/$KCOLD.json $W/clip.txt "$CUT")" same
k m
check "m: the field has the keys, the reader stays open" "$(keys) $(rd 'print(d["open"])')" "field True"
k j; k G; sleep 0.3
check "  j and G are text there, the answer stays at the top" "$(fld 'print(d["text"])') $(rd 'print(d["top"])')" "jG 0"
$H/key.sh -M ctrl -k a -m ctrl; $H/key.sh -k BackSpace; $H/key.sh "Sample question for the reader"
$H/key.sh -k Return; sleep 1.5
check "  Return sends it; the keys go back to the panel, the reader stays open" "$(ls $S/fake/sends | grep -c json) $(keys) $(rd 'print(d["open"])')" "1 catcher True"
M=$(basename "$(ls $S/fake/sends/*.json)" .json)
curl -fsS -m 5 -o /dev/null "http://127.0.0.1:18765/ctl/send?id=$M&state=delivered&delivered=0"; $H/ipc.sh refresh; sleep 2
check "delivered: the question on top, waiting for the answer, the earlier answer under EARLIER ANSWER" \
  "$(rd 'import re; t=d["texts"]; print(any(re.fullmatch(r"YOU [0-9]{2}:[0-9]{2}  Sample question for the reader", x) for x in t), any("waiting for the answer" in x for x in t), any(re.fullmatch(r"EARLIER ANSWER ([0-9]{2}-[0-9]{2} )?[0-9]{2}:[0-9]{2}", x) for x in t))')" "True True True"
check "  the earlier answer dimmed to 60 %" "$(rd 'print(d["opacity"])')" 0.6
$H/shot.sh R5-reader-waiting 990x720+935+30 >/dev/null
esc
# The session's answer now, in the row and in the file, as the Stop hook writes both.
python3 -c '
import datetime, json, sys
at = datetime.datetime.now().astimezone().isoformat()
d = json.load(open(sys.argv[1]))
[s for s in d["sessions"] if s["name"] == "sample-cold"][0]["answer"]["at"] = at
json.dump(d, open(sys.argv[2], "w"))
a = json.load(open(sys.argv[3]))
a["at"], a["text"], a["cut"] = at, "The sample answer to the question.\nIt has two lines.", False
json.dump(a, open(sys.argv[3], "w"))' $S/fake/fixture_send.json $S/fake/fixture_send_answered.json $S/fake/answers/$KCOLD.json
load fixture_send_answered.json; $H/ipc.sh refresh; sleep 2
$H/key.sh -k Return; waitread
check "answered: the question, then ANSWER and the answer, not dimmed" \
  "$(rd 'import re; t=d["texts"]; print(any(re.fullmatch(r"YOU [0-9]{2}:[0-9]{2}  Sample question for the reader", x) for x in t), any(re.fullmatch(r"ANSWER [0-9]{2}:[0-9]{2}", x) for x in t), any("EARLIER ANSWER" in x for x in t), repr(d["text"]), d["opacity"])')" \
  "True True False 'The sample answer to the question.\nIt has two lines.' 1"
$H/shot.sh R6-reader-answered 990x720+935+30 >/dev/null
esc

check "the user's own read file is untouched" "$(mine)" "$MINE"
k h  # the queue tab again, as the next suite expects
check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of answer reader: $(sed -n "$(grep -n "^## Answer reader" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Answer reader" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
