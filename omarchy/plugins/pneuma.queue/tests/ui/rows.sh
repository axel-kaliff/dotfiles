#!/bin/bash
# List rows from both hosts arriving inside one 360 ms fade-in end fully shown
# and risen: a displacement that interrupts a row's add transition completes it.
# Fake servers only.
source "$(dirname "$0")/lib.sh"
guard

log ""
log "## List rows ($(date +%T)); plugin $PLUGIN"
mode ok; pmode ok
[[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && $H/key.sh -k Escape
res=""
for i in 1 2 3; do
  load fixture_empty.json; pload fixture_empty.json; $H/ipc.sh refresh; sleep 2.5
  load fixture_few.json; pload fixture_pneuma.json; $H/ipc.sh refresh; sleep 3
  r=$($H/ipc.sh fades); log "    trial $i: $r"
  res="$res $(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(d["n"] >= 8, d["minShown"], d["minRise"])' "$r")"
done
check "both hosts update inside 360 ms (3 trials): every row fully shown and risen" "$res" " True 1 1 True 1 1 True 1 1"
check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of list rows: $(sed -n "$(grep -n "^## List rows" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## List rows" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
