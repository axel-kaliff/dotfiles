#!/bin/bash
# The queue window (pneuma.queue-window), loaded as the Omarchy shell loads a
# panel plugin and driven through `omarchy-shell shell ...` aimed at this
# harness only (OMARCHY_PATH/shell is the harness's folder, the display the
# nested one, and `shell ping` must answer with this run's HOME first).
# IDS="<id> ..." runs only those ids. Fake servers only.
source "$(dirname "$0")/lib.sh"
guard

[[ -n $NSIG && $NSIG != "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || { echo "ABORT: the nested signature is the desktop's"; exit 1; }
want() { [[ -z ${IDS:-} || " $IDS " == *" $1 "* ]]; }
hn() { hyprctl -i "$NSIG" "$@"; }
ID=pneuma.queue-window
# osh <omarchy-shell args>: only once the harness answers the ping.
osh() {
  local pong
  pong=$(OMARCHY_PATH="$W/omarchy" WAYLAND_DISPLAY="$NEST" /usr/bin/omarchy-shell shell ping 2>&1)
  [[ $pong == "qtest-harness $W/home" ]] || { log "  FAIL  omarchy-shell does not reach this harness ($pong); nothing sent"; exit 1; }
  OMARCHY_PATH="$W/omarchy" WAYLAND_DISPLAY="$NEST" /usr/bin/omarchy-shell "$@"
}
wj() { $H/ipc.sh win | python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
untilw() { for _ in $(seq 40); do [[ $(wj "$1") == True ]] && return 0; sleep 0.25; done; return 1; }
# clients <title>: how many toplevels of the nested compositor have that title.
clients() { hn clients -j | jq --arg t "$1" '[.[] | select(.title == $t)] | length'; }
client() { hn clients -j | jq -c '[.[] | select(.title == "Queue") | {floating, size}][0]'; }
active() { hn activewindow -j | jq -r '.title // "none"'; }
untila() { for _ in $(seq 40); do [[ $(active) == "$1" ]] && return 0; sleep 0.25; done; return 1; }
# wk <wtype args>: keys into the nested compositor, only while the window has focus.
wk() {
  [[ $($H/ipc.sh winFocus) == true ]] || { log "    REFUSED keys $*: the window lacks focus"; return 3; }
  echo "$(date +%T) wtype(window) $*" >>"$W/logs/keys.log"
  WAYLAND_DISPLAY=$NEST wtype "$@"; sleep 0.3
}
shut() { osh -q shell hide $ID; untilw 'd["status"] == "null"'; for _ in $(seq 20); do [[ $(clients Queue) == 0 ]] && return; sleep 0.25; done; }
opened() { untilw 'd["status"] == "error" or (d["status"] == "ready" and d["visible"] is True and d["active"] is True)'; }
fresh() { $H/ipc.sh close >/dev/null; shut; osh shell summon $ID >/dev/null; opened; }
# clipped: the window's texts drawn past their box or the window's edge.
clipped() { wj '[t["text"] for t in d["texts"] if t["cut"]]'; }
# decoy / undecoy: a terminal beside the window, closed by the compositor.
decoy() { WAYLAND_DISPLAY=$NEST setsid foot --title qtest-decoy sleep 60 >/dev/null 2>&1 </dev/null & untila qtest-decoy; }
undecoy() { hn eval 'hl.dispatch(hl.dsp.window.close({ window = hl.get_window("title:^qtest-decoy$") }))' >/dev/null; for _ in $(seq 20); do [[ $(clients qtest-decoy) == 0 ]] && return; sleep 0.25; done; }
polls() { echo "$(grep -c /api/widget $S/fake/gets.log) $(grep -c /api/widget $P/gets.log)"; }
polled() { local a b; a=$(polls); sleep "$1"; b=$(polls); echo "$((${b% *} - ${a% *})) $((${b#* } - ${a#* }))"; }
summons() { grep -c "shell summon $ID" "$W/logs/omarchy-shell.log" 2>/dev/null || echo 0; }

log ""
log "## Queue window ($(date +%T)); plugin $PLUGIN; look $($H/ipc.sh theme); ids ${IDS:-all}"
mode ok; pmode ok; load fixture.json; pload fixture_pneuma.json; $H/ipc.sh refresh; sleep 2
$H/ipc.sh close >/dev/null; sleep 0.5
base=$($H/ipc.sh views)

if want window-toggle; then
  shut
  osh shell toggle $ID; untilw 'd["status"] == "ready" and d["visible"] is True'
  # The compositor maps the window a moment after the shell shows it.
  for _ in $(seq 20); do [[ $(clients Queue) == 1 ]] && break; sleep 0.25; done
  a="$(clients Queue) $(wj 'd["title"], d["views"]')"
  osh shell toggle $ID; untilw 'd["status"] == "null"'; sleep 0.3
  check "window-toggle: toggle opens one window titled Queue that counts as an open view; a second toggle closes it" \
    "$a | $(clients Queue) $($H/ipc.sh views)" "1 Queue $((base + 1)) | 0 $base"
fi

if want window-esc-closes; then
  fresh; wk '?'; a=$(wj 'd["legend"]')
  wk -k Escape; b="$(wj 'd["legend"], d["status"]')"
  wk -k Escape; untilw 'd["status"] == "null"'; sleep 0.3
  check "window-esc-closes: Esc puts the legend away, then closes the window and tells the host" \
    "$a $b | $(wj 'd["status"], d["summoned"]') $(clients Queue) $($H/ipc.sh views)" "True False ready | null False 0 $base"
fi

if want window-min-size; then
  fresh
  hn eval 'hl.dispatch(hl.dsp.window.float({ action = "on", window = hl.get_window("title:^Queue$") }))' >/dev/null; sleep 0.5
  hn eval 'hl.dispatch(hl.dsp.window.resize({ x = 200, y = 150, exact = true, window = hl.get_window("title:^Queue$") }))' >/dev/null; sleep 1
  log "    after a resize to 200x150: compositor $(client); Qt $(wj 'd["size"]')"
  check "window-min-size: a 480x320 minimum; the compositor's resize to 200x150 stops there; nothing cut" \
    "$(wj 'd["min"]') $(client | jq -c '[.size[0] >= 480, .size[1] >= 320]') $(clipped)" "[480, 320] [true,true] []"
fi

if want middle-click-opens; then
  shut; n=$(summons)
  vclick $($H/ipc.sh barButton) middle; opened
  check "middle-click-opens: a middle click on the bar button summons the window through omarchy-shell; the panel stays shut" \
    "$(($(summons) - n)) $(wj 'd["visible"]') $(clients Queue) $(st opened)" "1 True 1 False"
fi

if want window-e-opens; then
  shut; openp; n=$(summons)
  k e; opened
  check "window-e-opens: e in the panel summons the window and closes the panel" \
    "$(($(summons) - n)) $(wj 'd["visible"]') $(st opened)" "1 True False"
  shut; openp; sel u1001; k /; k e
  check "window-e-opens: e in a card's reply field types an e" "$(st draft) $(summons) $(st opened)" "e $((n + 1)) True"
  $H/key.sh -k BackSpace; $H/key.sh -k Escape
  k n; k e
  check "window-e-opens: e in the ask field types an e" "$($H/ipc.sh asks | jq -r .field.text) $(summons) $(st opened)" "e $((n + 1)) True"
  $H/key.sh -k BackSpace; $H/key.sh -k Escape
  pmode ok; pload fixture_send_pneuma.json; load fixture_send.json; $H/ipc.sh refresh; sleep 2
  k h; sleep 0.3; $H/key.sh $(printf -- '-k k %.0s' $(seq 9))
  for _ in $(seq 9); do [[ $($H/ipc.sh field | jq -r .on) == true ]] && break; k j; done
  k m; k e
  check "window-e-opens: e in a session's message field types an e" "$($H/ipc.sh field | jq -r .text) $(summons) $(st opened)" "e $((n + 1)) True"
  $H/key.sh -k BackSpace; $H/key.sh -k Escape
  load fixture.json; pload fixture_pneuma.json; $H/ipc.sh refresh; sleep 2
  $H/ipc.sh close >/dev/null
fi

if want window-raise; then
  fresh; decoy
  foa=$(hn getoption misc:focus_on_activate -j | jq -c .)
  hn eval 'hl.config({ misc = { focus_on_activate = true } })' >/dev/null
  log "    another app (foot) holds focus: $(active); misc:focus_on_activate was $foa, set on as on the desktop"
  osh shell summon $ID >/dev/null; untila Queue
  check "window-raise: a summon of the open window raises and focuses it, and leaves one window" \
    "$(active) $(wj 'd["active"]') $(clients Queue) $($H/ipc.sh views)" "Queue True 1 $((base + 1))"
  hn eval "hl.config({ misc = { focus_on_activate = $(jq -r .bool <<<"$foa") } })" >/dev/null
  undecoy
fi

if want window-counts; then
  fresh
  n=$(( $(hst r2d2 count) + $(hst pneuma count) ))
  check "window-counts: the queue's count is the Store's, as on the bar" \
    "$(wj '[t["text"] for t in d["texts"]][0], int([t["text"] for t in d["texts"]][1])') $($H/ipc.sh bar | jq -r .count)" "QUEUE $n $n"
  check "window-counts: with the panel shut and the window open, one poll per host each 5 s" "$(polled 11)" "2 2"
  refake stop pneuma; $H/ipc.sh refresh
  for _ in $(seq 40); do [[ $(hst pneuma stale) == True ]] && break; sleep 0.25; done; sleep 0.3
  check "window-counts: an unreachable host is named in the window, from the Store's stale queues, as the bar's badge" \
    "$(wj 'len([t for t in d["texts"] if t["text"].startswith("Can\x27t reach the queue on pneuma")])') $($H/ipc.sh badge | jq -r .badge)" "1 true"
  refake fixture_pneuma.json pneuma; $H/ipc.sh refresh
  for _ in $(seq 40); do [[ $(hst pneuma stale) == False ]] && break; sleep 0.25; done
fi

if want window-close-views; then
  fresh; n=$(wj 'd["closed"]')
  a=$(polls)
  hn eval 'hl.dispatch(hl.dsp.window.close({ window = hl.get_window("title:^Queue$") }))' >/dev/null
  untilw 'd["status"] == "null"'; sleep 0.3
  check "window-close-views: the compositor's close fires closed(), unloads the window and gives its view back" \
    "$(wj 'd["closed"] > '"$n"', d["status"], d["summoned"]') $(clients Queue) $($H/ipc.sh views)" "True null False 0 $base"
  # The poll armed while the window was open (5 s) still comes; the next is 20 s after it.
  for _ in $(seq 28); do b=$(polls); [[ ${b% *} != "${a% *}" && ${b#* } != "${a#* }" ]] && break; sleep 0.25; done; sleep 1
  check "window-close-views: after the poll already due, polling is back to each 20 s" "$(polled 12)" "0 0"
  osh shell toggle $ID; opened
  check "window-close-views: one toggle opens it again" "$(clients Queue) $(wj 'd["visible"]') $($H/ipc.sh views)" "1 True $((base + 1))"
fi

if want window-narrow; then
  fresh; decoy
  hn eval 'hl.dispatch(hl.dsp.focus({ window = hl.get_window("title:^Queue$") }))' >/dev/null; untila Queue; sleep 0.5
  log "    tiled beside a terminal: $(client)"
  for s in 0 1 2; do
    [[ $s -gt 0 ]] && wk l
    check "window-narrow: in a half-width tile, section $s: nothing cut" "$(client | jq -c '[.floating, .size[0] < 800]') $(clipped)" "[false,true] []"
  done
  undecoy
fi

if want window-keys; then
  fresh
  wk l; a=$(wj 'd["section"]'); wk l; wk l; b=$(wj 'd["section"]'); wk h; c=$(wj 'd["section"]')
  check "window-keys: l and h move between the three sections, stopping at the ends" "$a $b $c" "1 2 1"
  check "window-keys: each section says it is still read in the bar panel" "$(wj '[t["text"] for t in d["texts"] if "bar panel" in t["text"]]')" "['The sessions are still read in the bar panel.']"
  wk '?'
  check "window-keys: ? shows only the window's keys" "$(wj '[t["text"] for t in d["texts"]][-8:]')" \
    "['h/l', 'switch sections', 'w', 'open the web page', 't', 'switch the look', 'Esc', 'close']"
  wk '?'
  e0=$($H/ipc.sh theme | jq -r .widget); wk t; e1=$($H/ipc.sh theme | jq -r .widget); wk t
  check "window-keys: t switches the look for the bar too, and back" "$e0 $e1 $($H/ipc.sh theme | jq -r .widget)" "$e0 $([[ $e0 == true ]] && echo false || echo true) $e0"
  webs=$(grep -c . $W/logs/xdg-open.log 2>/dev/null || echo 0)
  wk w; untilw 'd["status"] == "null"'; sleep 0.5
  check "window-keys: w opens r2d2's web page and closes the window" "$(($(grep -c . $W/logs/xdg-open.log) - webs)) $(wj 'd["status"]')" "1 null"
fi

# ---- The queue section: the cards, read and answered in the window (row 5).
# wv <command...>: the command with the harness's card calls (st, sel, text, ipc.sh ...) aimed at the window's card view.
wv() { $H/ipc.sh useWin true >/dev/null; "$@"; local rc=$?; $H/ipc.sh useWin false >/dev/null; return $rc; }
nnew() { since | grep -c .; }
pnew() { psince | grep -c .; }
idle() { for _ in $(seq 80); do [[ $(hst r2d2 sending)$(hst pneuma sending) == "" ]] && break; sleep 0.25; done; sleep 0.3; }
post1() { head -1 | python3 -c 'import json,sys; r=json.loads(sys.stdin.readline()); print(r["path"], r["status"], r["body"])'; }
# sha <fixture> <id>
sha() { jq -r --arg id "$2" '[(.items + .gates)[] | select(.id == $id)][0].sha256' "$S/fake/$1"; }
few() { $H/ipc.sh dropDrafts; mode ok; pmode ok; load fixture_few.json; pload fixture_pneuma.json; $H/ipc.sh refresh; sleep 2; }
# pick <host/id>: that card in the window, its 400 ms waited out.
pick() { wv sel "$1"; sleep 0.6; }
claims() { $H/ipc.sh claims; }
infield() { [[ $(wv $H/ipc.sh focusItem) == TextField* ]] && echo field || echo keys; }
# pane: what the window's queue section shows: both panes, the list alone, or the card alone.
pane() { wv $H/ipc.sh panes | jq -r 'if .list > 0 and .card > 0 then "both" elif .list > 0 then "list" elif .card > 0 then "card" else "none" end'; }
# tile: the window tiled beside a terminal, half the output wide, with the keys.
tile() { decoy; hn eval 'hl.dispatch(hl.dsp.focus({ window = hl.get_window("title:^Queue$") }))' >/dev/null; untila Queue; sleep 0.5; }
legend() { wj '[t["text"] for t in d["texts"]][-'"$1"':]'; }
wdry() { jq -r --arg id "$1" '[.items[] | select(.id == $id)][0].dry.'"$2" "$S/fake/fixture_dry.json"; }
wpass() {
  local at f='DRY PASS %Y-%m-%d %H:%M'
  at=$(wdry "$1" at)
  [[ $(date -d "$at" +%Y) == $(date +%Y) ]] && f='DRY PASS %m-%d %H:%M'
  [[ $(date -d "$at" +%F) == $(date +%F) ]] && f='DRY PASS %H:%M'
  date -d "$at" +"$f"
}
wplated() { local p; p=$(wv $H/ipc.sh plate); [[ $p == none ]] && echo none || jq -r '[.texts[] | select(. == "NO DRY RUN")] | length' <<<"$p"; }

if want accept-in-window; then
  few; fresh; pick pneuma/u3010; wv $H/ipc.sh hookEarly; mark; pmark
  # j and a in one burst: the a lands in the first 400 ms of r2d2/u3003.
  wk ja; sleep 0.6
  a="$(wv st selectedId) $(nnew) $(wv $H/ipc.sh earlyLog | jq -c .)"
  wk a; idle
  check "accept-in-window: a in a card's first 0.4 s sends nothing and the window says why; after, a runs it once at its own host with the sha shown" \
    "$a | $(nnew) $(pnew) $(since | post1) | $(wv st note)" \
    "u3003 0 [true,false] | 1 0 /api/queue/run 202 {\"id\":\"u3003\",\"sha256\":\"$(sha fixture_few.json u3003)\"} | Started u3003 on r2d2; its output shows under RUNS when it ends"
fi

if want answer-in-window; then
  few; fresh; pick r2d2/u3001; mark; pmark
  wk -k Tab; a=$(infield); wk 'from the window'; wk -k Return; idle
  a="$a $(nnew) $(since | post1) $(infield)"
  pick pneuma/u3001; wk a; idle
  check "answer-in-window: Tab gives the reply field the keys, Return sends the typed answer and gives them back; a sends the recommended option; each at its own host" \
    "$a | $(pnew) $(psince | post1)" \
    'field 1 /api/queue/answer 200 {"id":"u3001","option":"","text":"from the window"} keys | 1 /api/queue/answer 200 {"id":"u3001","option":"Ember (recommended)","text":""}'
fi

if want reject-in-window; then
  few; fresh; pick pneuma/u3010; mark; pmark
  wk d; a="$(pnew) $(wv st armed)"; wk d; idle
  check "reject-in-window: d arms; d d rejects the card at its own host only" \
    "$a | $(pnew) $(nnew) $(psince | post1)" "0 True | 1 0 /api/queue/reject 200 {\"id\":\"u3010\"}"
fi

if want robot-shows-dry; then
  mode ok; pmode ok; load fixture_dry.json; pload fixture_empty.json; $H/ipc.sh refresh; sleep 2.5; fresh
  pick r2d2/u8007
  a="$(wv $H/ipc.sh count 'ACCEPTING THIS MOVES THE ROBOT') $(wv $H/ipc.sh detailPills | jq -c 'map(select(startswith("DRY")))') $(wplated)"
  pick r2d2/u8003; i=$(wv $H/ipc.sh textInfo 'NO DRY RUN:')
  b="$(wplated) [$(jq -r .text <<<"$i")] $([[ $(jq -r .color <<<"$i") == "$(wv $H/ipc.sh tone bloodLight)" ]] && echo red || echo not-red)"
  mark; wk a; idle
  check "robot-shows-dry: a robot card in the window shows the plate and its DRY PASS time; one without a dry run, the plate saying NO DRY RUN and the reason in red; a still accepts it" \
    "$a | $b $(nnew)" "1 [\"$(wpass u8007)\"] 0 | 1 [NO DRY RUN: $(wdry u8003 none)] red 1"
fi

if want same-card-both-views; then
  few
  # The panel's field has the keys; the window, open beside it, shows where.
  fresh; pick r2d2/u3001; openp; sel r2d2/u3001; sleep 0.6; k -k Tab; k hel
  a="[$(wv text 'Being answered in')] $(wv $H/ipc.sh replyOn) $(wv st lost)"
  mark; wv $H/ipc.sh acceptNow; sleep 0.5; a="$a $(nnew)"
  k -k Escape; $H/ipc.sh close; sleep 0.3
  # The window's field has the keys; the shut panel's view names it; its post in flight shows in the panel.
  fresh; pick r2d2/u3001; wk -k Tab; wk lo; sel r2d2/u3001
  b="[$(st holder)]"; mark; $H/ipc.sh acceptNow; sleep 0.3; b="$b $(nnew)"
  mode slow-post; wk -k Return; sleep 0.3; openp; sel r2d2/u3001; sleep 0.3
  b="$b [$(text 'Being answered in')]"; $H/ipc.sh acceptNow; idle; mode ok; b="$b $(nnew)"
  $H/ipc.sh close
  check "same-card-both-views: while the panel's reply field has the keys, the window shows the card with the line, its field off and its keys locked, and its accept posts nothing" \
    "$a" "[Being answered in the panel on QLAPTOP] false True 0"
  check "same-card-both-views: while the window's field has the keys, the panel's view names it and its accept posts nothing; while the window's answer is in flight the open panel says so and adds no post" \
    "$b" "[the window] 0 [Being answered in the window] 1"
fi

if want window-refocus-guard; then
  few; fresh
  # Floating at its own size (wide), so a terminal opened beside it does not tile it narrow.
  hn eval 'hl.dispatch(hl.dsp.window.float({ action = "on", window = hl.get_window("title:^Queue$") }))' >/dev/null; sleep 0.5
  pick r2d2/u3003; wv $H/ipc.sh hookKeys; decoy
  hn eval 'hl.dispatch(hl.dsp.focus({ window = hl.get_window("title:^Queue$") }))' >/dev/null
  for _ in $(seq 40); do [[ $($H/ipc.sh winFocus) == true ]] && break; sleep 0.05; done
  mark; n=$(wv $H/ipc.sh aLog | jq length)
  echo "$(date +%T) wtype a (straight after the window got the keys back)" >>"$W/logs/keys.log"; WAYLAND_DISPLAY=$NEST wtype a; sleep 0.5
  got="$(nnew) $(wv $H/ipc.sh aLog | jq -r --argjson n "$n" '.[$n:] | map(if .sinceShown < 400 then "guard" else "late \(.sinceShown)" end) | join(",")')"
  wk a; idle
  check "window-refocus-guard: a straight after the window takes the keys back posts nothing (the 400 ms restart); 400 ms on, a accepts" "$got $(nnew)" "0 guard 1"
  undecoy
fi

if want window-claim-ends; then
  grab() { few; fresh; pick r2d2/u3001; wk -k Tab; wk x; claims; }
  # Esc closes only from the keys: the claim it must end is the window's answer in flight.
  a=$(grab); mode slow-post; wk -k Return; a="$a $(claims)"; wk -k Escape; untilw 'd["status"] == "null"'; a="$a $(claims)"; idle; mode ok
  b=$(grab); hn eval 'hl.dispatch(hl.dsp.window.close({ window = hl.get_window("title:^Queue$") }))' >/dev/null; untilw 'd["status"] == "null"'; b="$b $(claims)"
  c=$(grab); osh -q shell hide $ID; untilw 'd["status"] == "null"'; c="$c $(claims)"
  check "window-claim-ends: the card the window's reply field holds is let go when Esc closes the window, when the compositor closes it, and when the shell unloads it" \
    "$a | $b | $c" '["r2d2/u3001 the window"] ["r2d2/u3001 the window"] [] | ["r2d2/u3001 the window"] [] | ["r2d2/u3001 the window"] []'
fi

if want window-draft-kept; then
  few; fresh; pick r2d2/u3002; wk -k Tab; wk 'half a'; wk -k Escape; wk -k Escape; untilw 'd["status"] == "null"'
  osh shell summon $ID >/dev/null; opened; pick r2d2/u3002
  a="[$(wv $H/ipc.sh replyText)]"; wk -k Tab; wk ' reply'
  check "window-draft-kept: a half-typed reply survives closing the window and comes back in its field, held in memory only (no file written)" \
    "$a [$(wv $H/ipc.sh replyText)] $(grep -rl 'half a' "$W/home" | grep -c .)" "[half a] [half a reply] 0"
fi

if want window-narrow-open; then
  few; fresh; tile; pick r2d2/u3003; mark
  a="$(client | jq -c '.size[0] < 800') $(pane) $(wv $H/ipc.sh panes | jq -c '.list >= 0.9 * .width')"
  # The list's keys: none of a card's acts.
  wk a; wk d; wk d; wk 1; a="$a $(pane) $(nnew)"
  # Return opens the card; an a straight after it is too early.
  wv $H/ipc.sh hookEarly; wk -k Return a; sleep 0.6
  a="$a | $(pane) $(nnew) $(wv $H/ipc.sh earlyLog | jq -c .)"
  wk a; idle; a="$a $(nnew)"
  wk -k Escape; a="$a | $(pane) $(wj 'd["visible"]')"
  wk -k Escape; untilw 'd["status"] == "null"'; a="$a $(wj 'd["status"]')"
  check "window-narrow-open: in a half-width tile the list fills the window and no key acts on a card; Return opens it and starts its 400 ms; Esc goes back to the list, and from the list closes the window" \
    "$a" "true list true list 0 | card 0 [true,false] 1 | list True null"
  undecoy
  # A Return held from the press that opened a question does nothing in the card; a new press sends.
  few; fresh; tile; pick r2d2/u3001; mark
  wk -P Return; sleep 1.5; wk -p Return; b="$(pane) $(nnew)"
  sleep 0.5; wk -k Return; idle
  check "window-narrow-open: a Return held from the press that opened a question does nothing in the card; a new press sends its answer" \
    "$b $(nnew) $(since | post1)" 'card 0 1 /api/queue/answer 200 {"id":"u3001","option":"Teal (recommended)","text":""}'
  undecoy
fi

if want window-full-body; then
  # u3003's why made 40 lines long, hq's ledger line last, and a link longer than a line.
  link=https://example.org/a/long/link/that/runs/past/the/width/of/a/half/tile/and/must/wrap/rather/than/be/cut/off/at/the/edge
  jq --arg link "$link" '(.items[] | select(.id == "u3003")) |= (.why = ([range(1; 40) | "Line \(.) of a long why."] + ["PUSHES: origin/main <- 0123abc"] | join("\n")) | .links = [$link])' $S/fake/fixture_few.json >$S/fake/fixture_long.json
  mode ok; pmode ok; load fixture_long.json; pload fixture_empty.json; $H/ipc.sh refresh; sleep 2
  why=$(jq -r '.items[] | select(.id == "u3003") | .why' $S/fake/fixture_long.json)
  whole() {
    local i l; i=$(wv $H/ipc.sh textInfo 'Line 1 of'); l=$(wv $H/ipc.sh textInfo "$link")
    [[ $i == none || $l == none ]] && { echo none; return; }
    echo "$([[ $(jq -r .text <<<"$i") == "$why" ]] && echo whole || echo part) $(jq -c '.lines >= 40 and .contentWidth <= .width' <<<"$i") $(jq -c '.contentWidth <= .width' <<<"$l")"
  }
  fresh; pick r2d2/u3003; a=$(whole)
  tile; wk -k Return; sleep 0.3; a="$a | $(pane) $(whole)"
  check "window-full-body: the card's whole why shows, all 40 lines with hq's PUSHES line last, and its link wraps whole, wide and in the narrow card" "$a" "whole true true | card whole true true"
  undecoy
fi

if want window-two-hosts; then
  few; fresh; mark; pmark; pick pneuma/u3003; wk a; idle
  a="$(pnew) $(nnew) $(psince | post1)"
  mark; pmark; pick r2d2/u3003; wk a; idle
  check "window-two-hosts: a on pneuma/u3003 runs it at pneuma only, with pneuma's sha; a on r2d2/u3003 at r2d2 only, with r2d2's" \
    "$a | $(nnew) $(pnew) $(since | post1)" \
    "1 0 /api/queue/run 202 {\"id\":\"u3003\",\"sha256\":\"$(sha fixture_pneuma.json u3003)\"} | 1 0 /api/queue/run 202 {\"id\":\"u3003\",\"sha256\":\"$(sha fixture_few.json u3003)\"}"
fi

if want window-host-down; then
  few; fresh; refake stop pneuma; $H/ipc.sh refresh
  for _ in $(seq 40); do [[ $(hst pneuma stale) == True ]] && break; sleep 0.25; done; sleep 0.3
  pick pneuma/u3001; mark; wk a; wk 1; wk -k Return; sleep 0.5
  a="$(wv st live) $(wj '[t["text"] for t in d["texts"] if "sending is off" in t["text"]]') [$(hst pneuma sending)]"
  pick r2d2/u3002; wk a; idle
  check "window-host-down: with pneuma down, its card in the window says so and a, 1 and Return send nothing; an r2d2 card still answers at r2d2" \
    "$a | $(nnew) $(since | post1)" \
    "False [\"Can't reach the queue on pneuma ($(hst pneuma reason)); sending is off until it reconnects\"] [] | 1 /api/queue/answer 200 {\"id\":\"u3002\",\"option\":\"Quick refresh (recommended)\",\"text\":\"\"}"
  refake fixture_pneuma.json pneuma; $H/ipc.sh refresh
  for _ in $(seq 40); do [[ $(hst pneuma stale) == False ]] && break; sleep 0.25; done
fi

if want window-queue-legend; then
  few; fresh; wk '?'; a=$(legend 22); wk '?'
  tile; wk '?'; b=$(legend 12); wk '?'; wk -k Return; wk '?'; c=$(legend 2); wk '?'
  check "window-queue-legend: ? on the queue section lists its keys, wide" "$a" \
    "['a', 'accept: run the command, or send the answer', 'r', 'mark the recommended option', '1-9', 'mark an option', 'd d', 'reject the command', '/  Tab', 'write an answer', 'Return', 'send the answer', 'j/k', 'move through the cards and runs', 'h/l', 'switch sections', 'w', 'open the web page', 't', 'switch the look', 'Esc', 'close']"
  check "window-queue-legend: narrow, the list's keys, and in the card Esc goes back" "$b | $c" \
    "['j/k', 'move through the cards and runs', 'Return', 'open the card', 'h/l', 'switch sections', 'w', 'open the web page', 't', 'switch the look', 'Esc', 'close'] | ['Esc', 'back to the list']"
  undecoy
fi

if want window-opens-shown; then
  # The card the window opens on is shown, as the panel's is on open: a accepts it once its 400 ms are over.
  few; fresh; sleep 0.6; s=$(wv st selectedId); c=$(wv st changed); mark; pmark; wk a; idle
  check "window-opens-shown: the card the window opens on is not a changed card; a, 400 ms on, sends it once" \
    "$c $(($(nnew) + $(pnew))) $({ since; psince; } | post1 | grep -c "\"id\":\"${s#*/}\"")" "False 1 1"
fi

if want window-wide-restarts; then
  # A card selected in the narrow list, never shown, starts its 400 ms when the window goes wide and shows it.
  few; fresh; tile; pick r2d2/u3003; wv $H/ipc.sh hookKeys; mark; n=$(wv $H/ipc.sh aLog | jq length)
  $H/ipc.sh useWin true >/dev/null
  hn eval 'hl.dispatch(hl.dsp.window.close({ window = hl.get_window("title:^qtest-decoy$") }))' >/dev/null
  for _ in $(seq 150); do [[ $($H/ipc.sh panes | jq -r '.list > 0 and .card > 0') == true ]] && break; sleep 0.02; done
  echo "$(date +%T) wtype a (straight after the window went wide)" >>"$W/logs/keys.log"; WAYLAND_DISPLAY=$NEST wtype a; sleep 0.5
  $H/ipc.sh useWin false >/dev/null
  got="$(pane) $(nnew) $(wv $H/ipc.sh aLog | jq -r --argjson n "$n" '.[$n:] | map(if .sinceShown < 400 then "guard" else "late \(.sinceShown)" end) | join(",")')"
  wk a; idle
  check "window-wide-restarts: a straight after the narrow window goes wide and first shows its card posts nothing; 400 ms on, a accepts" "$got $(nnew)" "both 0 guard 1"
  undecoy
fi

if want draft-crosses-views; then
  # A draft written in the window shows in the panel's field when the panel opens again on that card.
  few; openp; sel r2d2/u3001; $H/ipc.sh close; sleep 0.3
  fresh; pick r2d2/u3001; wk -k Tab; wk 'use teal'; wk -k Escape; wk -k Escape; untilw 'd["status"] == "null"'
  openp; a=$($H/ipc.sh replyText); $H/ipc.sh close; sleep 0.3
  check "draft-crosses-views: the window's draft shows in the panel's field when the panel opens on the card" "[$a]" "[use teal]"
fi

if want window-shots; then
  # The queue section in each layout, a question shown: wide, then in a half-width tile the list and the card.
  few; fresh; pick r2d2/u3001
  log "    shot $($H/shot.sh window-wide)"
  tile; log "    shot $($H/shot.sh window-narrow-list)"
  wk -k Return; sleep 0.5; log "    shot $($H/shot.sh window-narrow-card)"
  check "window-shots: three shots taken" "$(find "$W/shots" -name '*window-*.png' | grep -c .)" 3
  undecoy
fi

shut
check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of queue window: $(sed -n "$(grep -n "^## Queue window" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Queue window" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
