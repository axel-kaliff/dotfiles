#!/bin/bash
# hq's dry-run receipt on command cards: queue.sh passes `dry` through as
# {at, none}; the detail view shows a "DRY PASS HH:MM" pill in the ok tone, with
# the date when not from today, or "NO DRY RUN: <reason>" in the attention
# tone, in the alarm tone directly under the plate on a robot card; a robot
# card without a passed dry run (a reason, or no time in strict ISO 8601 form at
# most 5 minutes ahead, is none) says NO DRY RUN on its plate; nothing else
# without `dry`; markup in a card's origin shows as written; a long title, or a
# card before it scrolled down, leaves the plate in view. Fake servers only.
source "$(dirname "$0")/lib.sh"
guard
RT=$S/dev/rt-dry-$$; mkdir -p $RT
q() { env XDG_RUNTIME_DIR=$RT QUEUE_TEST_URL_r2d2=http://127.0.0.1:18765 QUEUE_TEST_TOKEN_FILE_r2d2=$S/fake/token timeout 40 $PLUGIN/queue.sh r2d2 "$@"; }
info() { $H/ipc.sh textInfo "$1"; }
field() { python3 -c 'import json,sys; s=sys.argv[1]; print("none" if s == "none" else json.loads(s).get(sys.argv[2]))' "$1" "$2"; }
pills() { $H/ipc.sh detailPills; }
pick() { sel "$1"; sleep 0.5; }
dry() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print([c for c in d["items"] if c["id"]==sys.argv[2]][0]["dry"][sys.argv[3]])' $S/fake/fixture_dry.json "$1" "$2"; }
# pass <id>: the pill its dry run's time should give, with the date when not
# from today, and the year when not from this year.
pass() {
  local at f='DRY PASS %Y-%m-%d %H:%M'
  at=$(dry "$1" at)
  [[ $(date -d "$at" +%Y) == $(date +%Y) ]] && f='DRY PASS %m-%d %H:%M'
  [[ $(date -d "$at" +%F) == $(date +%F) ]] && f='DRY PASS %H:%M'
  date -d "$at" +"$f"
}
# plated: "1" when the robot plate says NO DRY RUN, "0" when it does not, "none" without a plate.
plated() { local p; p=$($H/ipc.sh plate); [[ $p == none ]] && echo none || jq -r '[.texts[] | select(. == "NO DRY RUN")] | length' <<<"$p"; }

log ""
log "## Dry-run receipt ($(date +%T)); plugin $PLUGIN; look $($H/ipc.sh theme)"
mode ok; pmode ok; load fixture_dry.json; pload fixture_empty.json; $H/ipc.sh refresh; sleep 2.5
[[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && $H/key.sh -k Escape

log "## 1. queue.sh poll passes dry through as {at, none}"
o=$(q poll)
check "u8001 (dry passed): at, no none" "$(jq -c '.open[] | select(.id=="u8001") | .dry' <<<"$o")" "{\"at\":\"$(dry u8001 at)\",\"none\":null}"
check "u8002 (no dry run): its reason" "$(jq -c '.open[] | select(.id=="u8002") | .dry' <<<"$o")" '{"at":null,"none":"the issue tracker has no dry mode"}'
check "u8004 (no dry field): null" "$(jq -c '.open[] | select(.id=="u8004") | .dry' <<<"$o")" null
check "u8008 (a question): null" "$(jq -c '.open[] | select(.id=="u8008") | .dry' <<<"$o")" null
check "only at and none cross (no path, sha256 or tail)" "$(jq -c '[.open[].dry | objects | keys[]] | unique' <<<"$o")" '["at","none"]'

log "## 2. a passed dry run: the pill, in the ok tone"
pick u8001
check "u8001 (passed today): pill $(pass u8001)" "$(pills | jq -c 'map(select(startswith("DRY")))')" "[\"$(pass u8001)\"]"
check "  in the ok tone" "$($H/ipc.sh pillTint "$(pass u8001)")" "$($H/ipc.sh tone ok)"
check "  no NO DRY RUN line, no plate" "$(info 'NO DRY RUN') $(plated)" "none none"
pick u8007
check "u8007 (robot, passed 2 days ago): pill $(pass u8007), the plate without NO DRY RUN" "$(pills | jq -c 'map(select(startswith("DRY")))') $($H/ipc.sh count 'ACCEPTING THIS MOVES THE ROBOT') $(plated)" "[\"$(pass u8007)\"] 1 0"
pick u8026
check "u8026 (passed 400 days ago): pill $(pass u8026), with its year" "$(pills | jq -c 'map(select(startswith("DRY")))')" "[\"$(pass u8026)\"]"

log "## 3. no dry run: the line"
pick u8002
i=$(info 'NO DRY RUN')
check "u8002 (github-write): NO DRY RUN: <reason>" "$(field "$i" text)" "NO DRY RUN: $(dry u8002 none)"
check "  in the attention tone" "$(field "$i" color)" "$($H/ipc.sh tone soapstone)"
check "  no pill, no plate" "$(pills | jq -c 'map(select(startswith("DRY")))') $(plated)" '[] none'
pick u8003
i=$(info 'NO DRY RUN:')
check "u8003 (robot): NO DRY RUN: <reason>" "$(field "$i" text)" "NO DRY RUN: $(dry u8003 none)"
check "  in the alarm tone" "$(field "$i" color)" "$($H/ipc.sh tone bloodLight)"
plate=$(field "$i" plate)
check "  directly under the robot plate (index, plate shown)" "$(field "$i" index) $(( plate >= 0 ))" "$(( plate + 1 )) 1"
check "  and the plate says NO DRY RUN" "$(plated)" 1
p=$($H/ipc.sh plate)
check "  the plate's texts fit inside it" "$(jq -c '[.left >= 0, .right <= .width]' <<<"$p")" '[true,true]'
log "    plate: $p"

log "## 4. a robot card without a passed dry run: NO DRY RUN on the plate"
pick u8017
check "u8017 (a time beside a reason): plate says NO DRY RUN; no pill; the line NO DRY RUN: <reason>" \
  "$(plated) $(pills | jq -c 'map(select(startswith("DRY")))') $(field "$(info 'NO DRY RUN:')" text)" "1 [] NO DRY RUN: $(dry u8017 none)"
for id in u8009 u8010 u8011 u8012 u8013 u8014 u8015 u8016 u8018 u8019 u8020 u8021 u8027 u8028 u8029 u8030; do
  pick $id
  check "$id ($(jq -c --arg id $id '.items[] | select(.id == $id) | .dry // "no dry"' $S/fake/fixture_dry.json)): plate says NO DRY RUN; no pill, no line" \
    "$(plated) $(pills | jq -c 'map(select(startswith("DRY")))') $(info 'NO DRY RUN:')" '1 [] none'
done

log "## 5. no dry field on other cards: nothing"
for id in u8004 u8008; do
  pick $id
  check "$id: no pill, no line, no plate" "$(pills | jq -c 'map(select(startswith("DRY")))') $(info 'NO DRY RUN') $(plated)" '[] none none'
done

log "## 6. the reason is plain text"
pick u8005
i=$(info 'NO DRY RUN')
check "u8005: <b> and &amp; shown literally" "$(field "$i" text)" 'NO DRY RUN: <b>not bold</b> &amp; <i>not italic</i>'
check "  as PlainText (0)" "$(field "$i" format)" 0

log "## 7. a 300-character reason wraps inside the panel"
pick u8006
i=$(info 'NO DRY RUN:')
check "u8006: the whole reason" "$(field "$i" text | wc -c)" $(( 12 + 300 + 1 ))
check "  wraps (3 lines or more)" "$(( $(field "$i" lines) >= 3 ))" 1
check "  its lines fit its width, and it fits the column" \
  "$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(d["contentWidth"] <= d["width"], d["x"] + d["width"] <= d["columnWidth"])' "$i")" "True True"

log "## 8. markup in a card's origin is plain text"
pick u8022
i=$(info '<font')
check "u8022: its origin as written, on one line, as PlainText (0)" "$(field "$i" text) | $(field "$i" lines) $(field "$i" format)" \
  "$(jq -r '.items[] | select(.id == "u8022") | .for' $S/fake/fixture_dry.json) | 1 0"

log "## 9. a 40-line title leaves the robot plate in view"
pick u8023
check "u8023: the plate lies wholly in the detail's visible area, unscrolled" "$($H/ipc.sh plate | jq -r .inView)" true

log "## 10. a card that takes the place of one scrolled down shows from its top"
pick u8024
y0=$($H/ipc.sh where 'Sample choice 1' | cut -d' ' -f2)
vclick $($H/ipc.sh where 'Sample choice 1') wheel 600; sleep 0.5
check "u8024 scrolled down" "$(( $($H/ipc.sh where 'Sample choice 1' | cut -d' ' -f2) < y0 ))" 1
curl -s -m 5 "http://127.0.0.1:18765/ctl/settle?id=u8024" >/dev/null; $H/ipc.sh refresh
for _ in $(seq 20); do [[ $(st selectedId) == u8025 ]] && break; sleep 0.25; done
check "a poll settles it: robot u8025 selected, its plate wholly in view" "$(st selectedId) $($H/ipc.sh plate | jq -r .inView)" "u8025 true"

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
load fixture.json; $H/ipc.sh refresh
log "## end of dry-run receipt: $(sed -n "$(grep -n "^## Dry-run receipt" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Dry-run receipt" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
