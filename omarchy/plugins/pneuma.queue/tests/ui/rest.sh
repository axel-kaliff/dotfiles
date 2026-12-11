#!/bin/bash
# The bonfire whenever no card is open, beside the runs or over the whole body.
# Fake server only.
source "$(dirname "$0")/lib.sh"
guard
pmode ok; pload fixture_empty.json   # pneuma's queue stays empty here

pid=$(cat "$W/qs.pid")
env=$(tr '\0' '\n' </proc/$pid/environ)
if ! grep -qx "QUEUE_TEST_URL=http://127.0.0.1:18765" <<<"$env" || ! grep -qx "QUEUE_TEST_TOKEN_FILE=$S/fake/token" <<<"$env"; then
  echo "ABORT: harness pid $pid lacks the test override"; exit 1
fi
srv=$(ss -ltnpH 'sport = :18765' | grep -o 'pid=[0-9]*' | cut -d= -f2)
grep -q fake_queue.py /proc/$srv/cmdline || { echo "ABORT: port 18765 is not the fake server"; exit 1; }

nnew() { since | grep -c .; }
idle() { for _ in $(seq 80); do [[ -z $(st sending) ]] && break; sleep 0.25; done; sleep 0.3; }
ret() { $H/key.sh -k Return; }
esc() { $H/key.sh -k Escape; }
shown() { [[ $($H/ipc.sh where "$1") != none ]] && echo shown || echo absent; }
bf() { $H/ipc.sh bonfire | python3 -c 'import json,sys; d=json.load(sys.stdin); print(" ".join(str(d[k]) for k in sys.argv[1:]))' "$@"; }
reload() { mode ok; load "$1"; $H/ipc.sh refresh; sleep 2.5; }
reopen() { [[ $(st opened) == True ]] && $H/ipc.sh close; sleep 0.3; openp; [[ $($H/ipc.sh focusItem) == TextField* ]] && esc; }

log ""
log "## Bonfire whenever no card is open ($(date +%T)); plugin $PLUGIN; harness pid $pid has QUEUE_TEST_URL=http://127.0.0.1:18765 and the fake token file; port 18765 is fake_queue.py pid $srv"
echo '{"delay": 600}' > $S/fake/runplan.json
vclick 100 900 move

log "## 4 first, for the full-body position: 0 open + 0 runs"
reload fixture_empty.json; reopen
check "full-body bonfire, lit and animating, nothing selected" "$(st emptyState) $(bf visible running lit) [$(st selectedId)]" "True True True True []"
full=$(bf x)

log "## 1. 0 open + runs"
reload fixture_idle.json; reopen; mark
check "nothing selected on open" "[$(st selectedId)] $(st count) $(st runs)" "[] 0 4"
check "RUNS listed on the left" "$(shown RUNS)" shown
check "bonfire shown, lit and animating" "$(bf visible running lit)" "True True True"
check "bonfire sits right of the full-body position (in the detail pane)" "$(( $(bf x) > full + 50 ))" 1
check "NOTHING TO DECIDE with the j/k hint" "$(shown "$(idleword)") $(shown 'j/k runs  ·  w web page  ·  t theme  ·  Esc close')" "shown shown"
k a; k dd; ret; k 1; k 2; k r; k a
check "a, d d, Enter, 1, 2, r post nothing" "$(nnew)" 0
check "still nothing selected" "[$(st selectedId)]" "[]"

log "## 2. j selects the first run; Esc, Esc"
k j
check "j selects the first run and shows its detail" "$(st selectedId) $(st run)" "u7001 u7001"
check "the bonfire is hidden and stops" "$(bf visible running)" "False False"
check "the run footer says Esc goes back" "$(shown 'w web  ·  j/k move  ·  Esc back')" shown
$H/shot.sh J2-rest-run-selected 990x720+935+30 >/dev/null
esc
check "Esc deselects and the bonfire returns" "[$(st selectedId)] $(st opened) $(bf visible running)" "[] True True True"
esc
check "a second Esc closes" "$(st opened)" False
openp
click "Rebuild the sample index"
check "a click selects that run" "$(st selectedId)" u7003
vclick 100 900 move
$H/ipc.sh close; sleep 0.3; openp
check "reopened: nothing selected, bonfire shown" "[$(st selectedId)] $(bf visible)" "[] True"

log "## 3. accepting the last open card"
reload fixture_last.json; reopen
check "the one open card is selected on open" "$(st selectedId) $(st count)" "u8001 1"
check "no bonfire while a card is open" "$(bf visible running)" "False False"
mark; sleep 0.5; k a; k a; sleep 0.3
check "u8001 is under RUNS as running" "$(st runIds | tr ',' '\n' | grep '^u8001:')" "u8001:approved"
check "selection cleared, bonfire shown" "[$(st selectedId)] $(st count) $(bf visible running)" "[] 0 True True"
k a; sleep 1
check "one POST only, exactly {id, sha256}" "$(nnew) $(since | head -1 | python3 -c 'import json,sys; r=json.loads(sys.stdin.readline()); print(r["path"], r["status"], sorted(json.loads(r["body"])))')" "1 /api/queue/run 202 ['id', 'sha256']"
log "  -- answering the last open card (a question, no runs)"
reload fixture_one.json; reopen; mark; sleep 0.5
check "the question is selected" "$(st selectedId)" u4001
k a; idle
check "one answer posted; nothing selected; full-body bonfire" "$(nnew) [$(st selectedId)] $(st emptyState) $(bf visible running)" "1 [] True True True"

log "## 4 stale variants"
reload fixture_idle.json; reopen
mode get-fail; $H/ipc.sh refresh; for _ in $(seq 20); do [[ $(st stale) == True ]] && break; sleep 0.25; done; sleep 0.5
reason=$(st reason)
check "stale, runs still listed, cold bonfire beside them" "$(st stale) $(shown RUNS) $(bf visible lit)" "True shown True False"
check "CAN'T REACH THE QUEUE and the host's reason" "$(shown "CAN'T REACH THE QUEUE") $(shown "r2d2: $reason  ·  j/k runs  ·  w web page  ·  t theme  ·  Esc close")" "shown shown"
$H/shot.sh J3-rest-runs-stale 990x720+935+30 >/dev/null
mode ok; reload fixture_empty.json; reopen
mode get-fail; $H/ipc.sh refresh; for _ in $(seq 20); do [[ $(st stale) == True ]] && break; sleep 0.25; done; sleep 0.5
check "stale with no runs: full-body cold bonfire and the reason" "$(st emptyState) $(bf visible lit) $(( $(bf x) == full )) $(shown "r2d2: $(st reason)  ·  w web page  ·  t theme  ·  Esc close")" "True True False 1 shown"
$H/shot.sh J4-rest-empty-stale 990x720+935+30 >/dev/null
mode ok; $H/ipc.sh refresh; sleep 2

log "## 5. with open cards"
reload fixture.json
check "cards arriving while the bonfire shows: the first is selected" "$(st selectedId) $(bf visible)" "g1 False"
restart; mode ok; $H/ipc.sh refresh; sleep 2; openp; [[ $($H/ipc.sh focusItem) == TextField* ]] && esc
check "a fresh panel opens on the first card" "$(st selectedId)" g1
$H/ipc.sh close; sleep 0.3; $H/ipc.sh select r2d2/u1010 >/dev/null; openp
check "the selection is kept across a reopen as before" "$(st selectedId)" u1010
check "no bonfire" "$(bf visible running)" "False False"
esc; check "Esc closes at once with cards open" "$(st opened)" False

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of bonfire rest: $(sed -n "$(grep -n "^## Bonfire whenever" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Bonfire whenever" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
