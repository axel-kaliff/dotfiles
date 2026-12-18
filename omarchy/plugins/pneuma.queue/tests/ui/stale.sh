#!/bin/bash
# A host that goes stale while the user types in the reply field: the field
# gives the keys back to the panel, locked, so the rest of the sentence acts
# on nothing until Esc. Fake servers only.
source "$(dirname "$0")/lib.sh"
guard

esc() { $H/key.sh -k Escape; }
waitfor() { for _ in $(seq 40); do [[ $(hst $1 $2) == "$3" ]] && return 0; sleep 0.25; done; return 1; }
where() { [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && echo field || echo panel; }

log ""
log "## A host stale under the typing ($(date +%T)); plugin $PLUGIN"
mode ok; load fixture_few.json; $H/ipc.sh refresh; sleep 1.5
[[ $(where) == field ]] && esc
sel r2d2/u3001; sleep 0.5; k -k Tab; k hel
check "typing in u3001's reply field" "$(where) [$(st draft)]" "field [hel]"
refake stop r2d2; $H/ipc.sh refresh; waitfor r2d2 stale True; sleep 0.3
got="$(st lost) $(where)"
check "stale-while-typing: the lock's note says why" "$(text "Can't reach r2d2")" "Can't reach r2d2."
k lo; k j; got="$got [$(st draft)] $(st selectedId)"
esc; got="$got $(st lost)"
check "stale-while-typing: the keys go back to the panel, locked; the rest of the sentence types nothing and moves nothing; Esc lifts the lock" \
  "$got" "True panel [hel] u3001 False"
refake fixture_few.json r2d2; $H/ipc.sh refresh; waitfor r2d2 stale False

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of stale typing: $(sed -n "$(grep -n "^## A host stale under the typing" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## A host stale under the typing" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
