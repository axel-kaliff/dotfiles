#!/bin/bash
# The sessions tab: both hosts' sessions in one list, grouped NEEDS YOU,
# WORKING, IDLE, FINISHED, each group in its order; each row's name, role,
# state, age, context and host; the selected session's detail; a host that
# cannot be reached dims its rows and marks their states with ?; the plan usage
# per account, its alarm tone from 90 %, grey with "as of" while reads fail, —
# before a good read and "reset due" past its reset; NO SESSIONS (eva STANDBY)
# with none; 60 rows scroll with the selection kept in view; the tab's count,
# a failed listing's marker and the bar's tooltip. Fake servers only.
source "$(dirname "$0")/lib.sh"
guard

esc() { $H/key.sh -k Escape; }
both() { mode ok; pmode ok; load "$1"; pload "$2"; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc; [[ $(st tab) == sessions ]] || k l; sleep 0.3; }
waitfor() { for _ in $(seq 60); do [[ $(hst $1 $2) == "$3" ]] && return 0; sleep 0.25; done; return 1; }
ses() { $H/ipc.sh sessions | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
# row <name>: that drawn row's texts, joined by |.
row() { ses 'r=[r for r in d["rows"] if r["texts"][:1] == ["'"$1"'"]]; print("|".join(r[0]["texts"]) if r else "none")'; }
shown() { [[ $($H/ipc.sh where "$1") != none ]] && echo shown || echo absent; }
eva() { $H/ipc.sh theme | python3 -c 'import json,sys; print(json.load(sys.stdin)["panel"])'; }
tip() { $H/ipc.sh badge | python3 -c 'import json,sys; print(json.load(sys.stdin)["tooltip"])'; }
# resets <fixture> <account> <window>: "resets" and its time as the strip writes it.
resets() { python3 -c '
import datetime, json, sys
d = json.load(open(sys.argv[1]))
a = [a for a in d["quota"] if a["account"] == sys.argv[2]][0]
t = datetime.datetime.fromisoformat(a[sys.argv[3]]["resetsAt"]).astimezone()
today = t.date() == datetime.datetime.now().astimezone().date()
print("resets " + ("" if today else t.strftime("%a ")) + t.strftime("%H:%M"))' "$S/fake/$1" "$2" "$3"; }
asof() { dayclock "$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print([a for a in d["quota"] if a["account"] == sys.argv[2]][0]["at"])' "$S/fake/$1" "$2")"; }

log ""
log "## Sessions tab ($(date +%T)); plugin $PLUGIN; look $($H/ipc.sh theme)"
pfirst; both fixture_sessions.json fixture_sessions_pneuma.json

log "## 1. nine sessions from both hosts: groups and order"
check "the list: NEEDS YOU longest waiting first, WORKING and IDLE by name, FINISHED newest answer first" "$(ses 'print(" ".join(d["names"]))')" \
  "demo-lane-b sample-super lorem-lane dolor-sub ipsum-lane sit-lane adipiscing-local amet-lane consectetur-local"
check "a group's name above its first row only" "$(ses 'print("; ".join(r["texts"][0] + ":" + r["header"] for r in d["rows"] if r["header"]))')" \
  "demo-lane-b:NEEDS YOU; dolor-sub:WORKING; ipsum-lane:IDLE; sit-lane:FINISHED"
check "all nine drawn and in view without scrolling" "$(ses 'print(len(d["rows"]), all(r["inView"] for r in d["rows"]))')" "9 True"
check "the first row is selected" "$(ses 'print(d["sel"] == d["rows"][0]["key"], [r["selected"] for r in d["rows"]].count(True))')" "True 1"

log "## 2. each row: name, role, state, age, context, host"
check "a prompt: super, PROMPT, minutes in that state, 182k, r2d2" "$(like 'sample-super\|super\|PROMPT\|[0-9]+m\|182k\|r2d2' "$(row sample-super)")" yes
check "a blocked lane" "$(like 'demo-lane-b\|lane\|BLOCKED\|[0-9]+m\|96k\|r2d2' "$(row demo-lane-b)")" yes
check "a failed lane without a context: —, in FINISHED, aged from its start" "$(like 'amet-lane\|lane\|FAILED\|1h\|—\|r2d2' "$(row amet-lane)")" yes
check "a stalled laptop session, in FINISHED, aged from its start" "$(like 'consectetur-local\|lane\|STALLED\|4h\|50k\|pneuma' "$(row consectetur-local)")" yes
check "a working sub, aged from its start" "$(like 'dolor-sub\|sub\|working\|1h\|121k\|r2d2' "$(row dolor-sub)")" yes
check "a done session with no role: ·" "$(like 'sit-lane\|·\|done\|5h\|88k\|r2d2' "$(row sit-lane)")" yes
check "a stopped laptop session" "$(like 'adipiscing-local\|·\|stopped\|9h\|—\|pneuma' "$(row adipiscing-local)")" yes
check "PROMPT in the alarm tone" "$($H/ipc.sh textInfo PROMPT | python3 -c 'import json,sys; print(json.load(sys.stdin)["color"])')" "$($H/ipc.sh tone bloodLight)"
check "working in the live tone" "$($H/ipc.sh textInfo working | python3 -c 'import json,sys; print(json.load(sys.stdin)["color"])')" "$($H/ipc.sh tone live)"
check "the tab counts the three that need the user" "$(ses 'print(d["needYou"])') $(shown "$([[ $(eva) == True ]] && echo 03 || echo 3)")" "3 shown"
check "the bar's tooltip says so" "$(tip)" "4 decisions waiting · 3 sessions need you"
$H/shot.sh S1-sessions 990x720+935+30 >/dev/null

log "## 3. the selected session's detail"
check "the first: demo-lane-b" "$(ses 'print([r["texts"][0] for r in d["rows"] if r["selected"]])')" "['demo-lane-b']"
check "its state, prompt kind, start and context" "$(like 'BLOCKED [0-9]+m' "$(text 'BLOCKED ')") $(shown 'input needed') $(shown 'started 3h ago') $(shown 'context 96k')" "yes shown shown shown"
check "what it waits for, as written" "$(shown 'Waiting for: Which colour should the sample plot use?')" shown
check "role, host and id beside its name" "$(shown 'lane  ·  r2d2  ·  00000002')" shown
check "no answer yet: no LAST ANSWER" "$(text 'LAST ANSWER')" none
k j
check "j: sample-super, its last answer's time and title" "$(like 'LAST ANSWER  [0-9]{2}:[0-9]{2}' "$(text 'LAST ANSWER')") $(shown 'Sample answer title')" "yes shown"
$H/shot.sh S2-sessions-detail 990x720+935+30 >/dev/null

log "## 4. the plan usage per account"
check "four lines: r2d2's two accounts, then pneuma's" "$(ses 'print([l["texts"][0] for l in d["quota"]])')" "['r2d2 default', 'r2d2 work', 'pneuma default', 'pneuma spare']"
check "r2d2 default: both meters, percent and reset" "$(ses 'print("|".join(d["quota"][0]["texts"]))')" \
  "r2d2 default|5h|41 %|$(resets fixture_sessions.json default fiveHour)|7d|63 %|$(resets fixture_sessions.json default sevenDay)"
check "  in gold below 90 %" "$(ses 'print([m["tint"] for m in d["quota"][0]["meters"]])')" "['$($H/ipc.sh tone gold)', '$($H/ipc.sh tone gold)']"
check "r2d2 work: 91 % in the alarm tone" "$(ses 'print(d["quota"][1]["texts"][2], [m["tint"] for m in d["quota"][1]["meters"]])')" "91 % ['$($H/ipc.sh tone bloodLight)', '$($H/ipc.sh tone gold)']"
check "pneuma default, failing: reset due past its reset, grey, as of the last read" "$(ses 'print("|".join(d["quota"][2]["texts"]))')" \
  "pneuma default|5h|reset due|7d|30 %|$(resets fixture_sessions_pneuma.json default sevenDay)|as of $(asof fixture_sessions_pneuma.json default) · login expired"
check "  its meters grey, the bar of the due window hidden" "$(ses 'print([(m["tint"], m["shown"]) for m in d["quota"][2]["meters"]])')" "[('$($H/ipc.sh tone ash)', False), ('$($H/ipc.sh tone ash)', True)]"
check "pneuma spare, never read: — for both" "$(ses 'print("|".join(d["quota"][3]["texts"]))')" "pneuma spare|5h|—|7d|—|offline"
# Its last read at 23:58 yesterday: the "as of" carries its date.
python3 -c 'import datetime,json,sys; d=json.load(open(sys.argv[1])); [a for a in d["quota"] if a["account"] == "default"][0]["at"] = (datetime.datetime.now().astimezone().replace(hour=23, minute=58, second=0, microsecond=0) - datetime.timedelta(days=1)).isoformat(); json.dump(d, open(sys.argv[2], "w"))' $S/fake/fixture_sessions_pneuma.json $S/fake/fixture_sessions_pneuma_late.json
python3 -c 'import json,sys; json.dump(json.load(open(sys.argv[1])), open(sys.argv[2], "w"))' $S/fake/fixture_sessions_pneuma_late.json $P/fixture_sessions_pneuma_late.json
pload fixture_sessions_pneuma_late.json; $H/ipc.sh refresh; sleep 2
check "as-of-yesterday: read before midnight, the as of has its date" "$(ses 'print(d["quota"][2]["texts"][-1])')" "as of $(asof fixture_sessions_pneuma_late.json default) · login expired"
pload fixture_sessions_pneuma.json; $H/ipc.sh refresh; sleep 2

log "## 5. a host that cannot be reached"
# A laptop session with an answer selected: its chip stands in for its cells.
k j; k j; k j; k j; k j
check "adipiscing-local selected" "$(ses 'print([r["texts"][0] for r in d["rows"] if r["selected"]])')" "['adipiscing-local']"
refake stop pneuma; $H/ipc.sh refresh; waitfor pneuma stale True; sleep 0.5
check "pneuma's rows dim to 0.6, r2d2's stay at 1" "$(ses 'print(sorted(set((r["key"].split("/")[0], r["opacity"]) for r in d["rows"])))')" "[('pneuma', 0.6), ('r2d2', 1)]"
check "  and every state shown on them ends in ?" "$(ses 's=[r["texts"] for r in d["rows"] if r["key"].startswith("pneuma/")]; print(len(s), sorted(set(t[2].endswith("?") for t in s if len(t) > 2)))')" "2 [True]"
refake fixture_sessions_pneuma.json pneuma; pmode ok; $H/ipc.sh refresh; waitfor pneuma stale False; sleep 0.3
check "back: none does" "$(ses 's=[r["texts"] for r in d["rows"] if r["key"].startswith("pneuma/")]; print(len(s), sorted(set(t[2].endswith("?") for t in s if len(t) > 2)))')" "2 [False]"

log "## 6. a dashboard that could not list its sessions"
python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); d["sessionsError"]="claude agents failed"; json.dump(d, open(sys.argv[2], "w"))' $S/fake/fixture_sessions.json $S/fake/fixture_sessions_err.json
both fixture_sessions_err.json fixture_sessions_pneuma.json
check "the tab's count is marked" "$(shown "$([[ $(eva) == True ]] && echo 03 || echo 3) !")" shown
check "the bottom line says why, the rows stay" "$(shown 'r2d2: sessions not listed (claude agents failed); these are the last listed') $(ses 'print(len(d["names"]))')" "shown 9"

log "## 7. no session on either host"
both fixture_sessions_none.json fixture_empty.json
check "the empty state's word, and r2d2's usage still on the bottom line" "$(shown "$([[ $(eva) == True ]] && echo STANDBY || echo 'NO SESSIONS')") $(ses 'print(len(d["rows"]), [l["texts"][0] for l in d["quota"]])')" "shown 0 ['r2d2 default']"
check "the tab counts none; the tooltip adds nothing" "$(ses 'print(d["needYou"])') $(tip)" "0 Nothing waiting"
$H/shot.sh S3-sessions-none 990x720+935+30 >/dev/null

log "## 8. sixty sessions"
both fixture_sessions60.json fixture_empty.json
check "60 in the list, 29 need the user" "$(ses 'print(len(d["names"]), d["needYou"])')" "60 29"
check "the selected one is drawn and in view" "$(ses 'print([r["inView"] for r in d["rows"] if r["selected"]])')" "[True]"
$H/key.sh $(printf -- '-k k %.0s' $(seq 59)); sleep 0.8
check "k to the top: the first is selected" "$(ses 'print(d["sel"] == d["rows"][0]["key"], d["rows"][0]["texts"][0] == d["names"][0])')" "True True"
$H/key.sh $(printf -- '-k j %.0s' $(seq 59)); sleep 0.8
check "59 j: the last is selected, drawn and in view" "$(ses 'r=[r for r in d["rows"] if r["selected"]]; print(r[0]["texts"][0] == d["names"][-1], r[0]["inView"])')" "True True"
check "  the first row has scrolled out, FINISHED's name is drawn" "$(ses 'print(any(r["texts"][0] == d["names"][0] and r["inView"] for r in d["rows"]), "FINISHED" in [r["header"] for r in d["rows"]])')" "False True"
$H/key.sh $(printf -- '-k k %.0s' $(seq 59)); sleep 0.8
check "59 k: the first again, in view" "$(ses 'r=[r for r in d["rows"] if r["selected"]]; print(r[0]["texts"][0] == d["names"][0], r[0]["inView"])')" "True True"

k h  # the queue tab again, as the next suite expects
check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of sessions tab: $(sed -n "$(grep -n "^## Sessions tab" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Sessions tab" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
