#!/bin/bash
# The second look (eva): t switches it, the choice is kept in the harness's own
# state file (the run's own HOME, never the user's) and across a restart, the
# bar icon follows, a write from another bar is followed, t in the reply field
# types a letter, a held t switches once, a's guards hold, and the sessions tab
# shows in both looks. Fake server only.
source "$(dirname "$0")/lib.sh"
guard
pmode ok; pload fixture_empty.json   # pneuma's queue stays empty here
TF=$W/home/.local/state/pneuma/queue.json
[[ $TF == "$W"/* ]] || { echo "ABORT: state file outside the work dir"; exit 1; }

nnew() { since | grep -c .; }
idle() { for _ in $(seq 80); do [[ -z $(st sending) ]] && break; sleep 0.25; done; sleep 0.3; }
esc() { $H/key.sh -k Escape; }
shown() { [[ $($H/ipc.sh where "$1") != none ]] && echo shown || echo absent; }
pick() { sel "$1"; sleep 0.5; }
fresh() { mode ok; load fixture.json; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc; }
look() { $H/ipc.sh theme | python3 -c 'import json,sys; d=json.load(sys.stdin); print(" ".join(str(d.get(k)) for k in sys.argv[1:]))' "$@"; }
saved() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("eva"))' $TF 2>/dev/null || echo absent; }
first() { since | head -1 | python3 -c 'import json,sys; r=json.loads(sys.stdin.readline()); print(r["path"], r["status"], r["body"])'; }
nlog() { $H/ipc.sh aLog | python3 -c 'import json,sys; print(len(json.load(sys.stdin)))'; }

log ""
log "## Theme switch ($(date +%T)); plugin $PLUGIN; harness HOME=$W/home; state file $TF"
echo '{"delay": 600}' > $S/fake/runplan.json

log "## 1. no state file: Dark Souls, and nothing written until t"
rm -f $TF; restart; sleep 1.5
check "no file yet" "$(saved)" absent
check "widget, panel and bar icon: Dark Souls" "$(look widget panel icon)" "False False sword"
fresh
check "panel open with keyboard focus" "$(st focus)" true

log "## 2. t switches, and is written"
mark; k t; sleep 0.6
check "t: widget, panel, bar icon go eva" "$(look widget panel icon)" "True True hex"
check "the file says eva true" "$(saved)" True
check "the header reads QUEUE with its gloss" "$(shown QUEUE) $(shown 待ち行列)" "shown shown"
k t; sleep 0.6
check "t again: Dark Souls, file eva false" "$(look widget panel icon) $(saved)" "False False sword False"
check "no gloss in Dark Souls" "$(shown 待ち行列)" absent
check "t posts nothing" "$(nnew)" 0
$H/key.sh -P t -s 1500 -p t; sleep 0.6
check "t held 1.5 s switches once" "$(look widget) $(saved)" "True True"
check "the panel stays open" "$(st opened)" True

log "## 3. a restart keeps the choice"
restart; sleep 1.5
check "after a restart: eva, bar icon hex" "$(look widget icon)" "True hex"
check "the widget was eva when created (no Dark Souls first frame)" "$(look first)" True
openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc
check "the panel opens eva" "$(look panel)" True

log "## 4. a write from another bar (another monitor) is followed"
echo '{"eva": false}' > $TF.tmp && mv $TF.tmp $TF; sleep 1.5
check "file set to false elsewhere: widget, panel, icon follow" "$(look widget panel icon)" "False False sword"
echo '{"eva": true}' > $TF.tmp && mv $TF.tmp $TF; sleep 1.5
check "and back to true" "$(look widget panel icon)" "True True hex"
k t; sleep 0.6
check "t still switches after outside writes" "$(look widget) $(saved)" "False False"

log "## 5. t in the reply field is a letter"
fresh; pick u1011; k /
check "field has focus" "$($H/ipc.sh focusItem | cut -c1-9)" TextField
before=$(look widget); k t; $H/key.sh -P t -s 1000 -p t
d=$(st draft)
check "t typed into the field (t, then a held t repeats)" "$(( ${#d} > 2 )) ${d:0:1}" "1 t"
check "the look did not change" "$(look widget)" "$before"
$H/key.sh -M ctrl a -m ctrl -k BackSpace; esc
check "Esc returns to the panel; no post" "$([[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && echo field || echo panel) $(nnew)" "panel 0"

log "## 6. a's guards with t"
fresh; mark; pick u1004; k t; k a; idle
check "t then a on a question: exactly one answer" "$(nnew) $(first | cut -d' ' -f1-2)" "1 /api/queue/answer 200"
mark; pick u1003; $H/key.sh -P a -s 700 -k t -s 700 -p a; idle; sleep 0.6
check "a held, t tapped during the hold, a released: one run" "$(nnew) $(first | cut -d' ' -f1-2)" "1 /api/queue/run 202"
log "  -- t between an accept and a tap 0-400 ms after the auto-advance"
fresh; $H/ipc.sh hookKeys
for G in 150 250 350 450; do
  mark; L=$(nlog); cur=$(st selectedId); pick "$cur"
  $H/key.sh -k a -s $G -k t -k a; idle; sleep 0.6
  second=$($H/ipc.sh aLog | python3 -c 'import json,sys
l = json.load(sys.stdin)[int(sys.argv[1]):]
e = l[1] if len(l) > 1 else None
print("none" if e is None else "inflight" if e["sending"] else "guard %d" % e["sinceShown"] if e["sinceShown"] < 400 else "late %d" % e["sinceShown"])' $L)
  log "    gap $G ms + t: first a on $cur; second a: $second; posts $(nnew)"
  [[ $second == guard* ]] && break
done
check "a tap within 400 ms of the auto-advance posts nothing, t between or not" "$(nnew) ${second%% *}" "1 guard"
mark; mode get-fail; $H/ipc.sh refresh; for _ in $(seq 20); do [[ $(st stale) == True ]] && break; sleep 0.25; done
pick u1008; k t; k a; sleep 0.5
check "stale: t then a posts nothing" "$(st stale) $(nnew)" "True 0"
mode ok; $H/ipc.sh refresh; for _ in $(seq 20); do [[ $(st stale) == False ]] && break; sleep 0.25; done
check "the look is the last t's (file and widget agree)" "$(look widget) $(saved)" "$(saved) $(saved)"

log "## 7. the sessions tab in both looks"
mode ok; pmode ok; load fixture_sessions.json; pload fixture_sessions_pneuma.json; $H/ipc.sh refresh; sleep 2
[[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc
nses() { $H/ipc.sh sessions | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["shown"], len(d["rows"]), len(d["quota"]))'; }
k l; sleep 0.3
check "the sessions tab: nine rows, four quota lines" "$(st tab) $(nses)" "sessions True 9 4"
before=$(look widget); k t; sleep 0.6
check "t: the other look, the same tab and rows" "$(look widget) $(st tab) $(nses)" "$([[ $before == True ]] && echo False || echo True) sessions True 9 4"
k t; sleep 0.6
check "t again: back" "$(look widget) $(st tab) $(nses)" "$before sessions True 9 4"
k h; pload fixture_empty.json; $H/ipc.sh refresh; sleep 1

log "## 8. the run's own look again, for the suites after this one"
own=$([[ ${THEME:-} == eva ]] && echo True || echo False)
echo "{\"eva\": ${own,,}}" > $TF.tmp && mv $TF.tmp $TF
for _ in $(seq 20); do [[ $(look widget) == "$own" ]] && break; sleep 0.25; done
check "widget, panel and file in the look the run started with" "$(look widget panel) $(saved)" "$own $own $own"

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of theme switch: $(sed -n "$(grep -n "^## Theme switch" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Theme switch" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
