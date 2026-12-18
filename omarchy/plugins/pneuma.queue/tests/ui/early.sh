#!/bin/bash
# An act in the card's first 400 ms (u77): Accept, Reject and Send answer
# clicked, or a pressed, send nothing, as before, and the status line says why
# until the wait is over; a held or repeated key does not make the line
# flicker; after the wait the next click acts as it always did.
# IDS="<id> ..." runs only those ids. Fake servers only.
source "$(dirname "$0")/lib.sh"
guard

esc() { $H/key.sh -k Escape; }
nnew() { since | grep -c .; }
idle() { for _ in $(seq 80); do [[ -z $(st sending) ]] && break; sleep 0.25; done; sleep 0.3; }
want() { [[ -z ${IDS:-} || " $IDS " == *" $1 "* ]]; }
fresh() { mode ok; load fixture.json; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc; }
# early <id> <button>: the card selected and shown 500 ms, then shown anew and the button clicked at once.
early() {
  local xy
  sel "$1"; sleep 0.5
  xy=$($H/ipc.sh where "$2"); [[ $xy == none ]] && { log "    no '$2' on screen"; return 1; }
  $H/ipc.sh select "r2d2/$1" >/dev/null; vclick $xy click; sleep 0.1
}
LINE="Read the card first: nothing is sent in its first 0.4 s."
line() { text "Read the card first"; }
# The line's changes since hookEarly, as a list of true/false.
flips() { $H/ipc.sh earlyLog | python3 -c 'import json,sys; print(" ".join(str(v).lower() for v in json.load(sys.stdin)))'; }

log ""
log "## A card's first 400 ms ($(date +%T)); plugin $PLUGIN; look $($H/ipc.sh theme); ids ${IDS:-all}"
fresh

if want early-click-accept; then
  mark; early u1003 Accept
  check "early-click-accept: Accept clicked inside 400 ms sends nothing and shows the line" "$(nnew) $(st early) [$(line)]" "0 True [$LINE]"
fi

if want early-click-reject; then
  fresh; mark; early u1023 Reject
  check "early-click-reject: Reject clicked inside 400 ms sends nothing, does not arm, and shows the line" "$(nnew) $(st armed) [$(line)]" "0 False [$LINE]"
fi

if want early-click-send; then
  fresh; mark; early u1001 "Send answer (1)"
  check "early-click-send: Send answer clicked inside 400 ms sends nothing and shows the line" "$(nnew) $(st early) [$(line)]" "0 True [$LINE]"
fi

if want early-key-a; then
  # key.sh waits 0.25 s after the key, so the line is read from its log, not on screen.
  fresh; mark; sel u1003; sleep 0.5; $H/ipc.sh hookEarly >/dev/null
  $H/ipc.sh select r2d2/u1003 >/dev/null; k a; sleep 0.5
  check "early-key-a: a inside 400 ms sends nothing; the line comes, then goes with the wait" "$(nnew) [$(flips)]" "0 [true false]"
fi

if want early-no-flicker; then
  fresh; mark; sel u1003; sleep 0.5
  $H/ipc.sh hookEarly >/dev/null
  $H/ipc.sh select r2d2/u1003 >/dev/null; k -P a -s 1000 -p a; sleep 0.3
  got="$(nnew) [$(flips)]"
  $H/ipc.sh hookEarly >/dev/null
  $H/ipc.sh select r2d2/u1003 >/dev/null; k -k a -s 60 -k a -s 60 -k a; sleep 0.8
  check "early-no-flicker: a held 1 s, then a tapped 3 times inside 400 ms: nothing sent; the line comes once and goes once each time" \
    "$got $(nnew) [$(flips)]" "0 [true false] 0 [true false]"
fi

if want early-after-wait; then
  fresh; mark; early u1003 Accept; sleep 0.6
  got="$(st early) [$(line)] $(nnew)"
  click Accept; idle
  check "early-after-wait: the line goes when the wait is over; the next click runs the card as before" "$got $(nnew) $(st early)" "False [none] 0 1 False"
fi

check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of early acts: $(sed -n "$(grep -n "^## A card's first 400 ms" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## A card's first 400 ms" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
