#!/bin/bash
# hq's dry-run receipt on command cards: queue.sh passes `dry` through as
# {at, none}; the detail view shows a "DRY PASS HH:MM" pill in the ok tone, or
# "NO DRY RUN: <reason>" in the attention tone, in the alarm tone directly under
# the plate on a robot card; nothing without `dry`. Fake servers only.
source "$(dirname "$0")/lib.sh"
guard
RT=$S/dev/rt-dry-$$; mkdir -p $RT
q() { env XDG_RUNTIME_DIR=$RT QUEUE_TEST_URL_r2d2=http://127.0.0.1:18765 QUEUE_TEST_TOKEN_FILE_r2d2=$S/fake/token timeout 40 $PLUGIN/queue.sh r2d2 "$@"; }
info() { $H/ipc.sh textInfo "$1"; }
field() { python3 -c 'import json,sys; s=sys.argv[1]; print("none" if s == "none" else json.loads(s).get(sys.argv[2]))' "$1" "$2"; }
pills() { $H/ipc.sh detailPills; }
pick() { sel "$1"; sleep 0.5; }
reason() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print([c for c in d["items"] if c["id"]==sys.argv[2]][0]["dry"]["none"])' $S/fake/fixture_dry.json "$1"; }
CLOCK=$(date -d 2026-12-11T13:05:42Z +%H:%M)

log ""
log "## Dry-run receipt ($(date +%T)); plugin $PLUGIN; look $($H/ipc.sh theme)"
mode ok; pmode ok; load fixture_dry.json; pload fixture_empty.json; $H/ipc.sh refresh; sleep 2.5
[[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == TextField* ]] && $H/key.sh -k Escape

log "## 1. queue.sh poll passes dry through as {at, none}"
o=$(q poll)
check "u8001 (dry passed): at, no none" "$(jq -c '.open[] | select(.id=="u8001") | .dry' <<<"$o")" '{"at":"2026-12-11T13:05:42Z","none":null}'
check "u8002 (no dry run): its reason" "$(jq -c '.open[] | select(.id=="u8002") | .dry' <<<"$o")" '{"at":null,"none":"the issue tracker has no dry mode"}'
check "u8004 (no dry field): null" "$(jq -c '.open[] | select(.id=="u8004") | .dry' <<<"$o")" null
check "u8008 (a question): null" "$(jq -c '.open[] | select(.id=="u8008") | .dry' <<<"$o")" null
check "only at and none cross (no path, sha256 or tail)" "$(jq -c '[.open[].dry | objects | keys[]] | unique' <<<"$o")" '["at","none"]'

log "## 2. a passed dry run: the pill, in the ok tone"
pick u8001
check "u8001: pill DRY PASS $CLOCK (local time of at)" "$(pills | jq -c 'map(select(startswith("DRY")))')" "[\"DRY PASS $CLOCK\"]"
check "  in the ok tone" "$($H/ipc.sh pillTint "DRY PASS $CLOCK")" "$($H/ipc.sh tone ok)"
check "  no NO DRY RUN line" "$(info 'NO DRY RUN')" none
pick u8007
check "u8007 (robot, passed): pill, and the robot plate" "$(pills | jq -c 'map(select(startswith("DRY")))') $($H/ipc.sh count 'ACCEPTING THIS MOVES THE ROBOT')" "[\"DRY PASS $CLOCK\"] 1"

log "## 3. no dry run: the line"
pick u8002
i=$(info 'NO DRY RUN')
check "u8002 (github-write): NO DRY RUN: <reason>" "$(field "$i" text)" "NO DRY RUN: $(reason u8002)"
check "  in the attention tone" "$(field "$i" color)" "$($H/ipc.sh tone soapstone)"
check "  no pill" "$(pills | jq -c 'map(select(startswith("DRY")))')" '[]'
pick u8003
i=$(info 'NO DRY RUN')
check "u8003 (robot): NO DRY RUN: <reason>" "$(field "$i" text)" "NO DRY RUN: $(reason u8003)"
check "  in the alarm tone" "$(field "$i" color)" "$($H/ipc.sh tone bloodLight)"
plate=$(field "$i" plate)
check "  directly under the robot plate (index, plate shown)" "$(field "$i" index) $(( plate >= 0 ))" "$(( plate + 1 )) 1"

log "## 4. no dry field: nothing"
for id in u8004 u8008; do
  pick $id
  check "$id: no pill, no line" "$(pills | jq -c 'map(select(startswith("DRY")))') $(info 'NO DRY RUN')" '[] none'
done

log "## 5. the reason is plain text"
pick u8005
i=$(info 'NO DRY RUN')
check "u8005: <b> and &amp; shown literally" "$(field "$i" text)" 'NO DRY RUN: <b>not bold</b> &amp; <i>not italic</i>'
check "  as PlainText (0)" "$(field "$i" format)" 0

log "## 6. a 300-character reason wraps inside the panel"
pick u8006
i=$(info 'NO DRY RUN')
check "u8006: the whole reason" "$(field "$i" text | wc -c)" $(( 12 + 300 + 1 ))
check "  wraps (3 lines or more)" "$(( $(field "$i" lines) >= 3 ))" 1
check "  its lines fit its width, and it fits the column" \
  "$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(d["contentWidth"] <= d["width"], d["x"] + d["width"] <= d["columnWidth"])' "$i")" "True True"

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
load fixture.json; $H/ipc.sh refresh
log "## end of dry-run receipt: $(sed -n "$(grep -n "^## Dry-run receipt" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Dry-run receipt" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
