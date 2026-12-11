#!/bin/bash
# Runs under the open cards: queue.sh poll, the live transition, the bar, keys
# on a run, and the output box. Fake server only.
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
pick() { sel "$1"; sleep 0.5; }
plan() { echo "$1" > $S/fake/runplan.json; }
fresh() { mode ok; plan '{}'; load "$1"; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == TextField* ]] && esc; }
status_of() { st runIds | tr ',' '\n' | grep "^$1:" | cut -d: -f2; }
wait_status() { for _ in $(seq 120); do [[ $(status_of $1) == "$2" ]] && return 0; sleep 0.1; done; return 1; }
ended() { $H/ipc.sh endedLog | python3 -c 'import json,sys; print(" | ".join(json.load(sys.stdin)))'; }
qpoll() { env XDG_RUNTIME_DIR=$S/dev/rt QUEUE_TEST_URL_r2d2=http://127.0.0.1:18765 QUEUE_TEST_TOKEN_FILE_r2d2=$S/fake/token $PLUGIN/queue.sh r2d2 "$@"; }
ob() { $H/ipc.sh outBox "$1" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d[sys.argv[1]])' "$2"; }

log ""
log "## Runs ($(date +%T)); plugin $PLUGIN; harness pid $pid has QUEUE_TEST_URL=http://127.0.0.1:18765 and the fake token file; port 18765 is fake_queue.py pid $srv"

log "## 1. queue.sh poll"
mode ok; load fixture_runs.json; qpoll poll > $S/logs/poll-runs.json
summary=$(python3 - $S/logs/poll-runs.json <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
runs = d["runs"]; ended = [r for r in runs if r["status"] != "approved"]
keys = {"id", "kind", "title", "risk", "cwd", "command", "status", "approved", "result", "host"}
print(json.dumps({
  "all_r2d2": all(e["host"] == "r2d2" for e in d["open"] + runs),
  "fields_ok": all(set(r) == keys for r in runs) and all(r["result"] is None or set(r["result"]) == {"rc", "at", "output", "cut"} for r in runs),
  "running": [r["id"] for r in runs if r["status"] == "approved"],
  "ended": len(ended),
  "newest_first": [r["result"]["at"] for r in ended] == sorted((r["result"]["at"] for r in ended), reverse=True),
  "old_absent": "u5099" not in [r["id"] for r in runs],
  "no_questions": all(r["kind"] != "question" for r in runs),
  "u5003_cut": [(r["result"]["cut"], len(r["result"]["output"])) for r in runs if r["id"] == "u5003"][0],
  "output_chars": sum(len(r["result"]["output"]) for r in ended),
  "bytes": len(open(sys.argv[1]).read()),
}))
PY
)
log "    $summary"
check "every run has exactly the fields asked for" "$(jq -r .fields_ok <<<"$summary")" true
check "every card and run is stamped r2d2" "$(jq -r .all_r2d2 <<<"$summary")" true
check "running first, then 20 ended, newest first" "$(jq -c '[.running, .ended, .newest_first]' <<<"$summary")" '[["u5001"],20,true]'
check "the run ended 25 h ago is absent" "$(jq -r .old_absent <<<"$summary")" true
check "the 30 KB output is cut to 8192 and marked" "$(jq -c .u5003_cut <<<"$summary")" '[true,8192]'

log "## 2. accept a command: running, then done; a failing one: failed"
fresh fixture_runs.json; $H/ipc.sh hookRuns; E0=$(ended)
plan '{"delay": 4, "rc": 0, "output": "cleaned 3 files"}'
mark; pick u6002; k a; sleep 0.3
check "u6002 left the open cards" "$(st count)" 3
check "u6002 is under RUNS as running at once" "$(status_of u6002)" approved
check "selection went to the next open card" "$(st selectedId)" u6003
wait_status u6002 done; sleep 0.1
check "herald shows DONE u6002 on r2d2" "$(shown 'Done u6002 on r2d2')" shown
check "the post was exactly {id, sha256}" "$(since | head -1 | python3 -c 'import json,sys; r=json.loads(sys.stdin.readline()); print(r["status"], sorted(json.loads(r["body"])))')" "202 ['id', 'sha256']"
sleep 6
check "announced once across two more polls" "$(ended)" "u6002:done"
pick u6002
check "detail status line" "$(st runLine | cut -c1-14)" "DONE  ·  rc 0 "
check "output shown" "$(shown 'cleaned 3 files')" shown
plan '{"delay": 4, "rc": 2, "output": "error: example failure"}'
dots=$($H/ipc.sh count "●")
pick u6003; k a; sleep 0.3
check "u6003 under RUNS as running" "$(status_of u6003)" approved
wait_status u6003 failed; sleep 0.1
check "herald shows FAILED u6003 on r2d2 · rc 2" "$(shown 'Failed u6003 on r2d2  ·  rc 2')" shown
$H/shot.sh H9-herald-failed 990x720+935+30 >/dev/null
check "announced once" "$(ended)" "u6002:done | u6003:failed"
check "a new dot on the unselected failed row" "$(( $($H/ipc.sh count "●") - dots ))" 1
pick u6003
check "selecting it clears the dot" "$(( $($H/ipc.sh count "●") - dots )) $(st viewed | tr ',' '\n' | grep -c u6003)" "0 1"
check "detail status line" "$(st runLine | cut -c1-15)" "FAILED  ·  rc 2"
$H/shot.sh H10-failed-detail 990x720+935+30 >/dev/null
log "  -- a run that ends while the panel is closed"
plan '{"delay": 3, "rc": 0, "output": "parked"}'
pick u6004; k a; sleep 0.5; $H/ipc.sh close
for _ in $(seq 60); do [[ $(status_of u6004) == done ]] && break; sleep 0.5; done
check "the end was seen while closed" "$(status_of u6004) $(st opened)" "done False"
openp; sleep 0.2
check "herald shows DONE u6004 on r2d2 on the next open (ended within a minute)" "$(shown 'Done u6004 on r2d2')" shown
[[ $($H/ipc.sh focusItem) == TextField* ]] && esc

log "## 3. the bar ignores runs"
fresh fixture_idle.json
check "0 open, 1 running + 3 ended" "$(st count) $(st runIds)" "0 u7001:approved,u7002:done,u7003:failed,u7004:done"
check "no count shown (label hidden), the sword rests" "$($H/ipc.sh bar)" '{"lit":false,"animated":false}'
check "the panel lists the runs beside the bonfire" "$(st emptyState) $(shown 'RUNS') $($H/ipc.sh bonfire | grep -o '"visible":[a-z]*')" 'False shown "visible":true'
$H/shot.sh H11-idle-runs 990x720+935+30 >/dev/null
$H/shot.sh H12-bar-idle 400x44+1520+0 >/dev/null
fresh fixture_runs.json
check "control: 4 open cards beside the same kind of runs light it" "$($H/ipc.sh bar)" '{"count":"4","lit":true,"animated":true}'
$H/shot.sh H12-bar-lit 400x44+1520+0 >/dev/null

log "## 4. keys on a run post nothing"
fresh fixture_runs.json; mark; pick u5002
k a; k dd; ret; k 1; k 2; k r; k x; $H/key.sh -k space; $H/key.sh -k Tab; $H/key.sh -k Delete; k a
check "a, d d, Enter, 1, 2, r, x, space, Tab, Delete post nothing" "$(nnew)" 0
check "no Accept or Reject button on a run" "$(shown Accept) $(shown Reject)" "absent absent"
check "still on u5002" "$(st selectedId)" u5002
k j; check "j moves to the next run" "$(st selectedId)" u5003
sel u6004; sleep 0.2; k j; check "j from the last open card enters RUNS" "$(st selectedId)" u5001

log "## 5. the output box"
pick u5003
check "starts at the end" "$(ob keep atEnd)" True
check "longer than its box" "$(( $(ob keep contentHeight) > $(ob keep height) ))" 1
check "earlier output cut shown" "$(shown 'earlier output cut')" shown
xy=$(ob keep centre); y0=$(ob keep contentY)
vclick $xy wheel -300; sleep 0.5
check "the wheel scrolls it up" "$(( $(ob keep contentY) < y0 ))" 1
pick u5004
check "empty output says (no output)" "$(shown '(no output)')" shown
pick u5008
check "hostile output is held as plain text, whole" "$(ob keep plain) $(ob keep textLength)" "True $(python3 -c 'import json; d=json.load(open("'$S/logs/poll-runs.json'")); print(len([r for r in d["runs"] if r["id"]=="u5008"][0]["result"]["output"]))')"
check "the 5000-character line wraps inside the box" "$(( $(ob keep contentWidth) <= $(ob keep width) )) $(( $(ob keep lineCount) > 10 ))" "1 1"
check "starts at the end" "$(ob keep atEnd)" True
$H/ipc.sh outBox 0 >/dev/null; sleep 0.3
$H/shot.sh H13-hostile-top 990x720+935+30 >/dev/null
check "the detail pane keeps its width" "$(ob keep boxWidth)" "$(sel u5002; sleep 0.3; ob -1 boxWidth)"

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of runs: $(sed -n "$(grep -n "^## Runs (" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Runs (" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
