#!/bin/bash
# usage: shots.sh <prefix>   screenshots of every state, in the harness's current look, into shots/<prefix>*.png
# Fake servers only. Panel crop 990x720+935+30, bar crop BAR (output pixels).
source "$(dirname "$0")/lib.sh"
guard
X=$1
PANEL=990x720+935+30
BAR=${BAR:-260x60+1660+0}
esc() { $H/key.sh -k Escape; }
idle() { for _ in $(seq 80); do [[ -z $(hst r2d2 sending) || $(hst r2d2 sending) == None ]] && break; sleep 0.25; done; sleep 0.3; }
# Through the first card, so the list scrolls the same way whatever the poll order.
pick() { sel "$(st keys | cut -d, -f1)"; sleep 0.6; sel "$1"; sleep 0.6; }
both() { mode ok; pmode ok; load "$1"; pload "$2"; $H/ipc.sh refresh; sleep 2; [[ $(st opened) == True ]] || openp; [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && esc; }
shot() { [[ -n ${FREEZE:-} ]] && { $H/ipc.sh freeze >/dev/null; sleep 0.4; }; $H/shot.sh "$X$1" "${2:-$PANEL}" >/dev/null; }
park() { vclick 100 900 move; }
echo '{"delay": 600}' > $S/fake/runplan.json; echo '{"delay": 600}' > $P/runplan.json
park

# bar: lit (cards), cold (none), badge (a host down)
both fixture.json fixture_empty.json; $H/ipc.sh close; sleep 0.8; shot bar-lit "$BAR"
both fixture_empty.json fixture_empty.json; $H/ipc.sh close; sleep 0.8; shot bar-cold "$BAR"
both fixture.json fixture_empty.json; $H/ipc.sh close; mode get-fail; $H/ipc.sh refresh; sleep 2; shot bar-badge "$BAR"; mode ok; $H/ipc.sh refresh; sleep 2

# cards
both fixture.json fixture_empty.json; park
pick u1004; shot question
k 3; sleep 0.3; shot picked
pick u1003; shot command
pick g2; shot gate
pick u1009; shot robot
pick u1012; k d; sleep 0.2; shot armed; sleep 2.2
mode slow-post; pick u1008; k a; sleep 0.4; shot sending; idle; mode ok; sleep 0.5
pick u1001; k a; sleep 0.06; shot burn1; sleep 0.08; shot burn2; sleep 0.25; shot herald
mode get-fail; $H/ipc.sh refresh; for _ in $(seq 20); do [[ $(st stale) == True ]] && break; sleep 0.25; done; sleep 0.5
pick u1010; shot stale-card; mode ok; $H/ipc.sh refresh; sleep 2

# dry-run receipts: robot cards without one, with a reason and with a pass; a command card's pass
both fixture_dry.json fixture_empty.json; park
pick u8009; shot dry-robot-none; pick u8003; shot dry-robot-reason; pick u8007; shot dry-robot-pass; pick u8001; shot dry-command-pass

# two hosts: both host pills
both fixture_few.json fixture_pneuma.json; pick pneuma/u3003; shot hosts

# runs: running, done, failed with the unseen dot, the rest art beside them
both fixture_idle.json fixture_empty.json; [[ $(st selectedId) == None || -z $(st selectedId) ]] || esc; sleep 1; shot runs
pick u7003; shot run-failed; esc

# empty, then stale empty
both fixture_empty.json fixture_empty.json; sleep 1.5; shot empty
mode get-fail; $H/ipc.sh refresh; for _ in $(seq 20); do [[ $(st stale) == True ]] && break; sleep 0.25; done; sleep 1; shot stale-empty
mode ok; $H/ipc.sh refresh; sleep 2
ls $S/shots/$X* | wc -l
