#!/bin/bash
# A command card's dry-run receipt (hq's `dry`): a real dashboard's listing
# returns it as stored, and queue.sh poll keeps {at, none} of it (from the
# fake, which picks it as the real server's widget reply does; contract.sh
# compares the two).
source "$(dirname "$0")/lib.sh"
real dash
fake r2d2
seed dash dry.json
seed r2d2 dry.json
echo "## Dry-run receipt through a real dashboard (${URL[dash]}) and the fake (${URL[r2d2]})"

listed=$(curl -fsS -m 5 -H @<(printf 'Authorization: Bearer %s' "$(cat "${TOKEN[dash]}")") "${URL[dash]}/api/queue")
check "the listing returns each stored dry as it is" \
  "$(jq -cS '[.items[] | {id, dry}]' <<<"$listed")" "$(jq -cS '[.items[] | {id, dry}]' "$TESTS/fixtures/dry.json")"

o=$(q r2d2 poll)
check "poll exits 0 with a dry that is not an object on some cards" "$?" 0
dry() { jq -c --arg id "$1" '.open[] | select(.id == $id) | .dry' <<<"$o"; }
check "u8011-u8014 (dry a string, number, array, boolean): null" "$(dry u8011) $(dry u8012) $(dry u8013) $(dry u8014)" "null null null null"
check "u8001 (dry passed): at, no none" "$(dry u8001)" '{"at":"2026-12-11T13:05:42Z","none":null}'
check "u8002 (no dry run): its reason" "$(dry u8002)" '{"at":null,"none":"the issue tracker has no dry mode"}'
check "u8003 (robot, no dry run): its reason" "$(dry u8003)" '{"at":null,"none":"the sample rig has no dry mode"}'
check "u8004 (no dry field): null" "$(dry u8004)" null
check "u8008 (a question): null" "$(dry u8008)" null
check "only at and none cross (no path, sha256 or tail)" "$(jq -c '[.open[].dry | objects | keys[]] | unique' <<<"$o")" '["at","none"]'
finish "dry-run receipt"
