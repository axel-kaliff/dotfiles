#!/bin/bash
# The header's status strip exists only in eva with the panel open: one tick
# per waiting card; none in Dark Souls, none while closed. Fake servers only.
source "$(dirname "$0")/lib.sh"
guard
look() { $H/ipc.sh theme | python3 -c 'import json,sys; print(json.load(sys.stdin)["widget"])'; }
start=$(look)

log ""
log "## Status strip ($(date +%T)); plugin $PLUGIN"
mode ok; pmode ok; load fixture.json; pload fixture_pneuma.json; $H/ipc.sh refresh; sleep 2.5
[[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && $H/key.sh -k Escape
[[ $(look) == True ]] && { k t; sleep 0.6; }
check "Dark Souls, panel open: no ticks" "$(look) $($H/ipc.sh ticks)" "False 0"
k t; sleep 0.6
n=$(( $(hst r2d2 count) + $(hst pneuma count) ))
check "eva, panel open: a tick per waiting card ($n)" "$(look) $($H/ipc.sh ticks)" "True $n"
$H/ipc.sh close; sleep 0.6
check "eva, panel closed: no ticks" "$($H/ipc.sh ticks)" 0
openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && $H/key.sh -k Escape
[[ $(look) == "$start" ]] || { k t; sleep 0.6; }
check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of status strip: $(sed -n "$(grep -n "^## Status strip" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Status strip" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
