#!/bin/bash
# Two views of one store (two monitors, so two bars, each with its panel): a
# card can be read in both and answered in one. A view holds a card while its
# reply field has the keys on it or its post to it is in flight; every other
# view shows that card read-only, with "Being answered in the panel on
# <monitor>", until the field lets go (Esc, the window losing the keys, 120 s
# without a key), the post settles, or the view closes or goes away.
# IDS="<id> ..." runs only those ids. Fake servers only.
source "$(dirname "$0")/lib.sh"
guard

NEW="$H/ipc.sh"
esc() { $H/key.sh -k Escape; }
keys() { [[ $($NEW focusItem) == @(TextField|*TextArea)* ]] && esc; }
idle() { for _ in $(seq 80); do [[ "$(hst r2d2 sending)" == "" ]] && break; sleep 0.25; done; sleep 0.3; }
nnew() { since | grep -c .; }
want() { [[ -z ${IDS:-} || " $IDS " == *" $1 "* ]]; }
# bar <1|2>: the calls below go to that monitor's bar and panel.
bar() { $NEW useBar "$1"; }
field() { [[ $($NEW focusItem) == @(TextField|*TextArea)* ]] && echo field || echo panel; }
held() { text 'Being answered in'; }
# both <id>: both panels open on that r2d2 card, bar 1's with the keys, the 400 ms waited out.
both() {
  mode ok; load fixture_few.json; $NEW refresh; sleep 1.5
  bar 2; openp; keys; sel "r2d2/$1"; bar 1; openp; keys; sel "r2d2/$1"; sleep 0.6
}
closeall() { bar 2; $NEW close; bar 1; $NEW close; sleep 0.5; }
LINE1="Being answered in the panel on QLAPTOP"
LINE2="Being answered in the panel on QSECOND"

log ""
log "## Two views, one store ($(date +%T)); plugin $PLUGIN; look $($NEW theme); ids ${IDS:-all}"
echo '{"delay": 600}' > $S/fake/runplan.json; echo '{"delay": 600}' > $P/runplan.json
mode ok; pmode ok; load fixture_few.json; pload fixture_pneuma.json
hyprctl -i "$NSIG" output create headless QSECOND >/dev/null; sleep 1
QTEST_OUTPUT2=QSECOND restart; sleep 2
check "two bars, each with its own panel, closed" "$(bar 1; st opened) $(bar 2; st opened)" "False False"

if want claim-locks-other-view; then
  log "## claim-locks-other-view"
  both u3001; bar 1; k -k Tab; k hel
  got="$(bar 1; field) [$(bar 2; held)] $(bar 2; $NEW replyOn) $(bar 2; st lost) [$(bar 2; st title)]"
  mark; bar 2; $NEW acceptNow; sleep 0.5; got="$got $(nnew)"
  check "claim-locks-other-view: while one panel's reply field has the keys, the other shows the card with the line, its field off and its keys locked, and its accept posts nothing" \
    "$got" "field [$LINE1] false True [$(bar 1; st title)] 0"
  mode slow-post; bar 1; k -k Return; sleep 1
  got="$(hst r2d2 sending) [$(bar 2; held)]"; idle; mode ok
  check "claim-locks-other-view: while that panel's answer is in flight, the other still shows the line" "$got" "u3001 [$LINE1]"
  closeall
  # Off the queue tab the claim locks no key; the card's actions stay refused there.
  mode ok; load fixture_few.json; $NEW refresh; sleep 1.5; bar 2; openp; keys; sel r2d2/u3001; k l; bar 1; openp; keys; sel r2d2/u3001; sleep 0.6; k -k Tab; k hel
  check "claim-locks-other-view: a panel on another tab is not locked" "$(bar 2; st tab) $(bar 2; st lost)" "sessions False"
  closeall
fi

if want release-on-blur; then
  log "## release-on-blur"
  both u3001; bar 1; k -k Tab; k hel; got="[$(bar 2; held)]"
  bar 1; esc; got="$got [$(bar 2; held)] $(bar 2; $NEW replyOn)"
  bar 1; k -k Tab; got="$got [$(bar 2; held)]"
  # Not a click: a click on another monitor closes the open panel (KeyboardPanel's dismiss twins).
  bar 2; $NEW close; sleep 0.3; openp; sleep 0.3
  got="$got $(bar 2; $NEW focus) $(bar 1; st opened) [$(bar 2; held)] $(bar 2; $NEW replyOn)"
  check "release-on-blur: Esc in the field frees the card in the other panel; so does the other panel taking the keys while the first stays open" \
    "$got" "[$LINE1] [none] true [$LINE1] true True [none] true"
  closeall
fi

if want settled-by-other-is-changed; then
  log "## settled-by-other-is-changed"
  both u3003; bar 1; mark; k a; idle; sleep 0.5
  got="$(nnew) $(bar 1; st changed) $(bar 2; st changed) $([[ $(bar 1; st selectedId) == "$(bar 2; st selectedId)" ]] && echo same || echo apart)"
  mark; bar 2; $NEW acceptNow; got="$got $(nnew) [$(bar 2; st note)]"
  check "settled-by-other-is-changed: after one panel's accept, the card in its place is changed in the other panel only, whose accept posts nothing" \
    "$got" "1 False True same 0 [The card changed. Read it again.]"
  closeall
fi

if want refocus-restarts-guard; then
  log "## refocus-restarts-guard"
  # The second panel, reopened, takes the keys with the first still open; closed, it gives them back.
  both u3003; bar 1; $NEW hookKeys; bar 2; $NEW close; sleep 0.3; openp; sleep 0.8
  got="$(bar 2; $NEW focus) $(bar 1; $NEW focus) $(bar 1; st opened)"
  bar 1; mark; n=$($NEW aLog | jq length)
  bar 2; $NEW close; bar 1; for _ in $(seq 40); do [[ $($NEW focus) == true ]] && break; sleep 0.05; done
  echo "$(date +%T) wtype a (straight after the panel got the keys back)" >>"$W/logs/keys.log"; WAYLAND_DISPLAY=$NEST wtype a; sleep 0.5
  got="$got $($NEW focus) $(nnew) $($NEW aLog | jq -r --argjson n "$n" '.[$n:] | map(if .sinceShown < 400 then "guard" else "late \(.sinceShown)" end) | join(",")')"
  k a; idle; got="$got $(nnew)"
  check "refocus-restarts-guard: a straight after the panel takes the keys back posts nothing (the 400 ms restart); 400 ms on, a accepts" \
    "$got" "true false True true 0 guard 1"
  closeall
fi

if want one-post-in-flight; then
  log "## one-post-in-flight"
  both u3002; bar 1; sel r2d2/u3003; sleep 0.6; mode slow-post; mark; k a; sleep 0.5
  bar 2; $NEW acceptNow; got="$(hst r2d2 sending) [$(bar 2; st note)]"; idle; mode ok
  check "one-post-in-flight: during one panel's post, the other's accept to the same host posts nothing and says why" \
    "$(nnew) $got" "1 u3003 [Another post is on its way to r2d2; send again once it lands]"
  closeall
fi

if want claim-expires; then
  log "## claim-expires (full length: 120 s)"
  both u3001; bar 1; k -k Tab; k hel; got="[$(bar 2; held)]"
  sleep 60; bar 1; k lo; sleep 100; got="$got [$(bar 2; held)]"
  # The draft keeps what earlier ids typed into u3001's field: only its end is this id's.
  sleep 25; got="$got [$(bar 2; held)] $(bar 2; $NEW replyOn) $(bar 1; field) $(bar 1; st lost) [$(bar 1; st draft | grep -o 'hello$')]"
  check "claim-expires: a key keeps the card held; 120 s without one frees it, and the field gives the keys back, locked" \
    "$got" "[$LINE1] [$LINE1] [none] true panel True [hello]"
  check "claim-expires: the lock's note says why" "$(bar 1; text 'The answer sat')" "The answer sat 120 s without a key."
  closeall
fi

if want claim-released-on-close; then
  log "## claim-released-on-close"
  both u3001; bar 1; k -k Tab; k hel; got="[$(bar 2; held)]"
  bar 1; $NEW close; sleep 0.5; got="$got [$(bar 2; held)] $(bar 2; $NEW replyOn)"
  bar 1; openp; keys; sel r2d2/u3001; sleep 0.6; mode slow-post; bar 2; $NEW acceptNow; sleep 0.5
  got="$got $(hst r2d2 sending) [$(bar 1; held)]"
  $NEW dropSecond; sleep 0.5; got="$got [$(bar 1; held)] [$(bar 1; st holder)]"; idle; mode ok
  check "claim-released-on-close: a panel that closes, or goes away during its post, leaves no claim" \
    "$got" "[$LINE1] [none] true u3001 [$LINE2] [none] []"
  bar 1; $NEW close
fi

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
load fixture.json; pload fixture_pneuma.json
restart; hyprctl -i "$NSIG" output remove QSECOND >/dev/null; openp
log "## end of two views: $(sed -n "$(grep -n "^## Two views, one store" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Two views, one store" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
