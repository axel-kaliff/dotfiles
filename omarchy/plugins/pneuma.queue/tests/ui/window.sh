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
  a=$(wj '[t["text"] for t in d["texts"] if "bar panel" in t["text"]]'); wk l
  check "window-keys: neither the sessions section nor the asks section sends them to the bar panel" "$a $(wj '[t["text"] for t in d["texts"] if "bar panel" in t["text"]]')" "[] []"
  wk '?'
  check "window-keys: ? shows only the window's keys" "$(wj '[t["text"] for t in d["texts"]][-8:]')" \
    "['h/l', 'switch sections', 'w', 'open the web page', 't', 'switch the look', 'Esc', 'close the reader, else the window']"
  wk '?'; wk h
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
infield() { [[ $(wv $H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && echo field || echo keys; }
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

# ---- The sessions section: the sessions read and messaged in the window (row 6).
KWARM=00000000-0000-4000-8000-0000000000c9 KCOLD=00000000-0000-4000-8000-0000000000ca KTERM=00000000-0000-4000-8000-0000000000cc
KLOCAL=00000000-0000-4000-8000-0000000000cf KMD=00000000-0000-4000-8000-0000000000d0 KBIG=00000000-0000-4000-8000-000000000006
# unqueue: every message waiting on either fake cancelled there, so the next one is taken.
unqueue() {
  local d id
  for d in "$S/fake:18765" "$P:18766"; do
    for id in $(cat "${d%:*}"/sends/*.json 2>/dev/null | jq -r 'select(.state == "queued" or .state == "delivering") | .id'); do
      curl -fsS -m 5 -o /dev/null "http://127.0.0.1:${d##*:}/ctl/send?id=$id&state=cancelled"
    done
  done
}
# sfix [<r2d2 fixture>]: the message fixtures, no message waiting and no draft left by an earlier id.
sfix() { unqueue; $H/ipc.sh dropDrafts; mode ok; pmode ok; load "${1:-fixture_send.json}"; pload fixture_send_pneuma.json; $H/ipc.sh refresh; sleep 2; }
# ssel <host/key>: that session selected in the shown view's sessions (wv ssel: the window's), as j/k would.
ssel() { [[ $($H/ipc.sh selectSession "$1") == ok ]] || log "  FAIL  select session $1: not on the list"; sleep 0.3; }
# sact <m|i|x|Return>: the view's sessions act as that key would on the selected session (Return: its field's).
sact() { $H/ipc.sh sessionAct "$1" >/dev/null; sleep 0.3; }
ses() { $H/ipc.sh sessions | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
rd() { $H/ipc.sh reader | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
sfld() { $H/ipc.sh field | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
skeys() { [[ $($H/ipc.sh focusItem) == *TextArea* ]] && echo field || echo keys; }
dot() { ses 'print([r["dot"] for r in d["rows"] if r["texts"][:1] == ["'"$1"'"]][0])'; }
# snew: posts to r2d2's message routes since mark; sbody: the first one's route and key|text.
snew() { since | grep -c '"path": "/api/send'; }
sbody() { since | grep '"path": "/api/send' | head -1 | python3 -c 'import json,sys; r=json.loads(sys.stdin.readline()); b=json.loads(r["body"]); print(r["path"], b.get("key", "") + "|" + b.get("text", ""))'; }
sid() { since | grep '"path": "/api/send"' | head -1 | python3 -c 'import json,sys; print(json.loads(json.loads(sys.stdin.readline())["body"])["id"])'; }
waitread() { for _ in $(seq 40); do [[ $(wv rd 'print(d.get("text", "") != "")') == True ]] && return 0; sleep 0.25; done; return 1; }
# spane: what the window's sessions section shows: the list and the detail, one of them, or the reader.
spane() { wv $H/ipc.sh sessionPanes | jq -r 'if .reader then "reader" elif .list > 0 and .detail > 0 then "both" elif .list > 0 then "list" elif .detail > 0 then "detail" else "none" end'; }
# wclick <x> <y>: a click at those coordinates of the window's scene.
wclick() { local at; at=$(hn clients -j | jq -r '[.[] | select(.title == "Queue")][0].at | "\(.[0]) \(.[1])"'); vclick $((${at% *} + $1)) $((${at#* } + $2)) click; sleep 0.5; }
# gmark / gnew: GETs on both fakes since gmark, but the polls and the answer fetches; canaries: GETs of a canary URL ever.
gmark() { GMARK=$(grep -c . $S/fake/gets.log) PGMARK=$(grep -c . $P/gets.log); }
gnew() { { tail -n +$((GMARK + 1)) $S/fake/gets.log; tail -n +$((PGMARK + 1)) $P/gets.log; } | jq -r .path | grep -cv '^/api/widget\|^/api/answer'; }
canaries() { cat $S/fake/gets.log $P/gets.log | grep -c canary; }
# sentinel / clip: the nested clipboard set to a marker, and what it holds.
sentinel() { printf sentinel | WAYLAND_DISPLAY=$NEST timeout 10 wl-copy --paste-once & sleep 0.5; }
clip() { WAYLAND_DISPLAY=$NEST timeout 5 wl-paste -n; }
raw() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["text"], end="")' "$S/fake/answers/$1.json"; }
# rdmd: sample-md's answer open in the window's reader.
rdmd() { mode ok; pmode ok; load fixture_md.json; pload fixture_send_pneuma.json; $H/ipc.sh refresh; sleep 2; fresh; wk l; wv ssel r2d2/$KMD; wk -k Return; waitread; sleep 1; }
# plain <python expr on p>: the window reader's text as shown, its zero-width spaces dropped.
plain() { wv $H/ipc.sh readerShown | python3 -c 'import sys; p=sys.stdin.read().replace("​", ""); print('"$1"')'; }
openps() { openp; [[ $(st tab) == sessions ]] || k l; sleep 0.3; }

if want sessions-in-window; then
  sfix; fresh; wk l
  a="$(wj 'd["section"]') $(wv ses 'print(d["shown"], sorted(d["names"]))') $(wj '[t["text"] for t in d["texts"] if "bar panel" in t["text"]]')"
  wv ssel r2d2/$KWARM; wk -k Return; waitread
  b="$(wv rd 'print(d["open"])') $(plain 'p.startswith("Warm sample answer")')"; wk -k Escape; sleep 0.3
  check "sessions-in-window: l shows both hosts' sessions in the window, no line sends them to the bar panel; Return reads the selected one's answer there; Esc closes the reader, not the window" \
    "$a | $b $(wv rd 'print(d["open"])') $(wj 'd["visible"]')" \
    "1 True ['sample-cold', 'sample-limit', 'sample-local', 'sample-new', 'sample-term', 'sample-wait', 'sample-warm'] [] | True True False True"
fi

if want session-message-in-window; then
  sfix; fresh; wk l; wv ssel r2d2/$KWARM; mark
  wk m; a=$(wv skeys); wk 'from the window'; wk -k Return; sleep 1.5
  a="$a $(snew) $(sbody) $(wv skeys)"; M=$(sid); $H/ipc.sh refresh; sleep 2
  b="[$(wv text QUEUED)]"; mark; wk i; wk i; sleep 1.5; b="$b $(snew) $(sbody)"
  mark; wk x; sleep 1.5; $H/ipc.sh refresh; sleep 2
  check "session-message-in-window: m gives the window's field the keys, Return sends the typed text to that session once and gives them back" \
    "$a" "field 1 /api/send $KWARM|from the window keys"
  check "session-message-in-window: queued, i i sends it now; x cancels it and gives its text back to the field" \
    "$b | $(snew) $(since | grep -c "/api/send/cancel.*$M") [$(wv sfld 'print(d["text"])')]" \
    "[QUEUED · i i interrupt · x cancel] 1 /api/send/now | | 1 1 [from the window]"
fi

if want same-session-both-views; then
  # The panel's field has sample-warm, a message to it queued and the window's field holding a draft:
  # the window shows where, and none of its four send keys sends.
  sfix; fresh; wk l; wv ssel r2d2/$KWARM; wk m; wk 'queued one'; wk -k Return; sleep 1.5; $H/ipc.sh refresh; sleep 2
  wk m; wk 'window text'; wk -k Escape
  openps; ssel r2d2/$KWARM; k m; k ' from the panel'
  a="$(claims) [$(wv text 'Being written in')] $(wv sfld 'print(d["on"])')"
  mark; wv sact m; wv sact i; wv sact i; wv sact x; wv sact Return
  a="$a $(snew) $(wv skeys) [$(sfld 'print(d["text"])')]"
  k -k Escape; $H/ipc.sh close; sleep 0.3
  # The window's field has it: the shut panel's view names it and sends nothing; the window's post in flight shows in the panel.
  fresh; wk l; wv ssel r2d2/$KWARM; wk m; wk ' and the window'; ssel r2d2/$KWARM
  b="[$($H/ipc.sh sessionHolder)]"; mark; sact m; sact i; sact i; sact x; sact Return; b="$b $(snew)"
  mode slow-post; wk -k Return; sleep 0.3; openps; ssel r2d2/$KWARM; sleep 0.3
  b="$b [$(text 'Being written in')]"; sact Return; sact x; for _ in $(seq 40); do [[ $(hst r2d2 messaging) == "" ]] && break; sleep 0.25; done; mode ok; b="$b $(snew)"
  $H/ipc.sh close
  check "same-session-both-views: while the panel's message field has a session, the window shows where, its field off, and its m, i i, x and Return send nothing; the panel's text is kept" \
    "$a" "[\"session:r2d2/$KWARM the panel on QLAPTOP\"] [Being written in the panel on QLAPTOP] False 0 keys [window text from the panel]"
  check "same-session-both-views: while the window's field has it, the panel names the window and its m, i i, x and Return send nothing; while the window's message is posted the open panel says so and adds no post" \
    "$b" "[the window] 0 [Being written in the window] 1"
fi

if want interrupt-not-split; then
  # A first i in one view and one in the other: no interrupt; two in one view: one.
  sfix; fresh; wk l; wv ssel r2d2/$KWARM; wk m; wk 'cut me'; wk -k Return; sleep 1.5; $H/ipc.sh refresh; sleep 2
  ssel r2d2/$KWARM; mark
  wk i; sact i; sleep 0.5; a=$(snew)
  sleep 2.2; sact i; wk i; sleep 0.5; a="$a $(snew)"
  wk i; sleep 1.5
  check "interrupt-not-split: an i in the window then one in the panel, or the other way round, cuts nothing; i i in the window sends it now, once" \
    "$a $(snew) $(sbody | cut -d' ' -f1)" "0 0 1 /api/send/now"
fi

if want session-claim-ends; then
  grab() { sfix; fresh; wk l; wv ssel r2d2/$KWARM; wk m; wk x; claims; }
  C="[\"session:r2d2/$KWARM the window\"]"
  # Esc closes only from the keys: the claim it must end is the window's message in flight.
  a=$(grab); mode slow-post; wk -k Return; a="$a $(claims)"; wk -k Escape; wk -k Escape; untilw 'd["status"] == "null"'; a="$a $(claims)"
  for _ in $(seq 40); do [[ $(hst r2d2 messaging) == "" ]] && break; sleep 0.25; done; mode ok
  b=$(grab); hn eval 'hl.dispatch(hl.dsp.window.close({ window = hl.get_window("title:^Queue$") }))' >/dev/null; untilw 'd["status"] == "null"'; b="$b $(claims)"
  c=$(grab); osh -q shell hide $ID; untilw 'd["status"] == "null"'; c="$c $(claims)"
  check "session-claim-ends: the session the window's message field holds is let go when Esc closes the window, when the compositor closes it, and when the shell unloads it" \
    "$a | $b | $c" "$C $C [] | $C [] | $C []"
  d=$(grab); sleep 125
  check "session-claim-ends: 120 s without a key in the field lets the session go, and the keys go back to the window, locked, saying why" \
    "$d $(claims) $(wv skeys) $(wv st lost) [$(wv text 'The message sat')]" "$C [] keys True [The message sat 120 s without a key. Esc gives the keys back.]"
fi

if want session-settle-crosses-views; then
  # The window's message posted and the window closed before it lands: the panel's field shows it, and once it
  # lands the field is empty under its keys, so Return sends nothing more.
  sfix; fresh; wk l; wv ssel r2d2/$KWARM; mark; mode slow-post; wk m; wk 'only once'; wk -k Return; wk -k Escape; wk -k Escape; untilw 'd["status"] == "null"'
  openps; ssel r2d2/$KWARM; k m; a="[$(sfld 'print(d["text"])')]"
  for _ in $(seq 40); do [[ $(hst r2d2 messaging) == "" ]] && break; sleep 0.25; done; mode ok; sleep 0.5
  a="$a [$(sfld 'print(d["text"])')] $(skeys)"; k -k Return; sleep 1.5
  check "session-settle-crosses-views: a message the closed window posted shows in the panel's field until it lands, then the field empties and Return sends it no second time" \
    "$a $(snew)" "[only once] [] field 1"
  k -k Escape; $H/ipc.sh close
fi

if want session-draft-crosses-views; then
  # Written in the window, shown in the panel; added to in the panel over the open window, the window's m shows it all.
  sfix; fresh; wk l; wv ssel r2d2/$KCOLD; wk m; wk 'half a note'; wk -k Escape
  openps; ssel r2d2/$KCOLD; a=$(sfld 'print(d["text"])'); k m; k ' more'; k -k Escape; $H/ipc.sh close; untila Queue; sleep 0.5
  wk m; b=$(wv sfld 'print(d["text"])'); wk -k Escape
  check "session-draft-crosses-views: the window's draft shows in the panel's field; the panel's addition shows in the window's field, open beside it, at m" \
    "[$a] [$b] $(grep -rl 'half a note' "$W/home" | grep -c .)" "[half a note] [half a note more] 0"
fi

if want read-mark-crosses-views; then
  sfix; fresh; wk l; a=$(wv dot sample-local); wv ssel pneuma/$KLOCAL; wk -k Return; waitread; wk -k Escape
  openps; a="$a $(dot sample-local) $(dot sample-term)"; ssel r2d2/$KTERM; k -k Return; sleep 1.5; k -k Escape; $H/ipc.sh close; sleep 0.3
  fresh; wk l
  check "read-mark-crosses-views: an answer read in the window loses its dot in the panel, and one read in the panel in the window" \
    "$a $(wv dot sample-term)" "True False True False"
fi

if want sessions-narrow; then
  sfix; fresh; tile; wk l; wv ssel r2d2/$KWARM
  a="$(client | jq -c '.size[0] < 800') $(spane) $(wv $H/ipc.sh sessionPanes | jq -c '.list >= 0.9 * .width')"
  # The list's keys: m gives no field the keys.
  wk m; a="$a $(wv skeys)"
  wk -k Return; a="$a | $(spane) $(wv sfld 'print(d["shown"])')"
  wk -k Return; waitread; a="$a $(spane)"
  wk -k Escape; a="$a | $(spane)"; wk -k Escape; a="$a $(spane)"
  wk -k Escape; untilw 'd["status"] == "null"'; a="$a $(wj 'd["status"]')"
  check "sessions-narrow: in a half-width tile the list fills the window and m does nothing; Return opens the session, Return again its answer; Esc goes back a step, reader, session, list, then closes the window" \
    "$a" "true list true keys | detail True reader | detail list null"
  undecoy
  fresh; tile; wk l; wclick $(wv $H/ipc.sh where sample-cold)
  check "sessions-narrow: a click on a row opens that session" "$(spane) $(wv ses 'print(d["sel"])') $(clipped)" "detail r2d2/$KCOLD []"
  undecoy
fi

if want sessions-legend; then
  sfix; fresh; wk l; wk '?'; a=$(legend 32); wk '?'
  tile; wk '?'; b=$(legend 12); wk '?'; wk -k Return; wk '?'; c=$(legend 2); wk '?'
  check "sessions-legend: ? on the sessions section lists its keys, wide" "$a" \
    "['Return', 'read the full answer (after a failure: retry)', 'j/k', 'move; in the reader, a line', 'Space/b', 'a page down/up in the reader', 'g/G', \"the reader's top/end\", 'y', 'copy the whole answer as written', 'R', 'show the answer as written, or rendered', 'click an address', 'copy it', 'm', 'write a message to the session', 'i i', 'send its queued message now, cutting its turn', 'x', 'cancel its queued message', 'f', 'write an ask about the session', 'o', 'open it in the drop-down terminal', 'h/l', 'switch sections', 'w', 'open the web page', 't', 'switch the look', 'Esc', 'close the reader, else the window']"
  check "sessions-legend: narrow, the list's keys, and in a session Esc goes back" "$b | $c" \
    "['j/k', 'move through the sessions', 'Return', 'open the session', 'h/l', 'switch sections', 'w', 'open the web page', 't', 'switch the look', 'Esc', 'close'] | ['Esc', 'close the reader, else back to the list']"
  undecoy
fi

if want md-renders; then
  rdmd
  a="$(wv rd 'print(d["format"])') $(plain '"Heading one" in p and "# Heading" not in p, "bold" in p and "**" not in p, "item one" in p and "- item one" not in p')"
  wk -k Escape; openps; ssel r2d2/$KMD; k -k Return; sleep 1.5
  check "md-renders: the window's reader shows the answer's markdown rendered (heading, bold, list); the panel's shows it as written" \
    "$a | $(rd 'print(d["format"], "**bold**" in d["text"])')" "markdown True True True | plain True"
  k -k Escape; $H/ipc.sh close
fi

if want md-image-no-fetch; then
  gmark; c=$(canaries); rdmd
  wk R; sleep 0.5; wk R; sleep 1.5
  check "md-image-no-fetch: an inline image, a reference image, an HTML img and a CSS background show as their source and fetch nothing, rendered or switched by R and back: no GET on either fake but the polls and the answer" \
    "$(plain 'all(s in p for s in ["![inline](http://127.0.0.1:18765/canary-inline.png)", "![ref][pic]", "[pic]: http://127.0.0.1:18766/canary-ref.png", "<img src=\"http://127.0.0.1:18766/canary-html.png\">", "background-image:url(http://127.0.0.1:18765/canary-css.png)"])') $(($(canaries) - c)) $(gnew)" "True 0 0"
fi

if want md-link-copies; then
  rdmd; gmark; webs=$(grep -c . $W/logs/xdg-open.log 2>/dev/null || echo 0)
  href() { wv $H/ipc.sh readerLink "$1" | jq -r .href; }
  # copyat <text>: a click on the first place the reader shows it, and what the clipboard then holds.
  copyat() { sentinel; wclick $(wv $H/ipc.sh readerLink "$1" | jq -r .at); clip; }
  a="[$(href 'click me')] [$(href someone)] [$(href www)] [$(href example.org/path)]"
  b="[$(copyat example.org/path)] [$(copyat example.net/canary-link)] [$(copyat 127.0.0.1:18765/canary-link)] [$(copyat 'here.')] [$(copyat '2 here')]"
  b="$b [$(copyat example.com/cell)] [$(copyat example.com/end)]"
  # 300 px right of the last line, which ends in an address.
  at=$(wv $H/ipc.sh readerLink 'org/x' | jq -r .at); sentinel; wclick $((${at% *} + 300)) ${at#* }; b="$b [$(clip)]"
  wk R; sleep 0.5; c="[$(copyat example.org/path)]"; wk R; sleep 0.5
  check "md-link-copies: no text is a link (a titled link, an e-mail, a www or a bare address); a click on an address, in a table cell or ending a sentence, copies it as shown; one on a word, the space after it, the blank past a line's end or in the R view copies nothing; nothing opens or fetches" \
    "$a | $b $c $(plain '"https://example.org/path?q=1&r=2" in p') $(($(grep -c . $W/logs/xdg-open.log 2>/dev/null || echo 0) - webs)) $(gnew)" \
    "[] [] [] [] | [https://example.org/path?q=1&r=2] [https://example.net/canary-link] [http://127.0.0.1:18765/canary-link] [sentinel] [sentinel] [https://example.com/cell] [https://example.com/end] [sentinel] [sentinel] True 0 0"
fi

if want md-bidi-shown; then
  rdmd
  check "md-bidi-shown: a bidi control shows as a replacement mark, so it reorders no address; R shows it as written" \
    "$(plain '"‮" not in p and "�" in p') $(wk R; sleep 0.5; plain '"‮" in p')" "True True"
fi

if want md-html-inert; then
  rdmd
  check "md-html-inert: every HTML tag, comment and entity shows as written" \
    "$(plain 'all(s in p for s in ["<b>not bold</b>", "&amp;", "&copy;", "<script>alert(1)</script>", "<!-- a comment -->", "<span style="])')" True
fi

if want raw-toggle; then
  rdmd; a=$(wv rd 'print(d["format"])')
  raw $KMD >$W/raw.txt
  wk R; sleep 0.5; b="$(wv rd 'print(d["format"], d["text"] == open("'"$W/raw.txt"'").read())')"
  wk R; sleep 0.5; c=$(wv rd 'print(d["format"])')
  sentinel; wk y; sleep 0.5; clip >$W/clip.txt
  check "raw-toggle: R shows the answer as written, R again rendered; y copies it as written" \
    "$a | $b | $c | $(cmp -s $W/clip.txt <(raw $KMD) && echo same || echo differs)" "markdown | plain True | markdown | same"
fi

if want reader-64k-under-500ms; then
  mode ok; pmode ok; load fixture_sessions.json; pload fixture_sessions_pneuma.json; $H/ipc.sh refresh; sleep 2
  fresh; wk l; wv ssel r2d2/$KBIG; wv $H/ipc.sh hookRead; wk -k Return; waitread; sleep 0.5
  ms=$($H/ipc.sh readMs)
  check "reader-64k-under-500ms: a 64 KiB answer opens rendered in the window in under 500 ms (Return to the text laid out: ${ms} ms)" \
    "$(wv rd 'print(d["format"])') $(( ms >= 0 && ms < 500 ))" "markdown 1"
fi

if want sessions-shots; then
  # The sessions section in each layout: wide, the reader rendered, and in a half-width tile the list, the session and the reader.
  sfix fixture_md.json; fresh; wv ssel r2d2/$KMD; wk l; log "    shot $($H/shot.sh sessions-wide)"
  wk -k Return; waitread; sleep 0.5; log "    shot $($H/shot.sh sessions-reader)"
  wk -k Escape; tile; log "    shot $($H/shot.sh sessions-narrow-list)"
  wk -k Return; sleep 0.5; log "    shot $($H/shot.sh sessions-narrow-session)"
  wk -k Return; waitread; sleep 0.5; log "    shot $($H/shot.sh sessions-narrow-reader)"
  check "sessions-shots: five shots taken, nothing cut in the last" "$(find "$W/shots" -name '*sessions-*.png' | grep -c .) $(clipped)" "5 []"
  undecoy
fi

# ---- The asks section: both hosts' asks, read and written in the window (row 10).
RF=$W/home/.local/state/pneuma/asks-read.json
av() { $H/ipc.sh asks | python3 -c "import json,sys; d=json.load(sys.stdin); $1"; }
dots() { wv av 'print(" ".join(r["id"] for r in d["rows"] if r["dot"]))'; }
waitask() { for _ in $(seq 40); do [[ $(wv av 'print(d["answer"] is not None)') == True ]] && return 0; sleep 0.25; done; return 1; }
pidle() { for _ in $(seq 160); do [[ -z $(hst pneuma asking) ]] && break; sleep 0.25; done; sleep 0.4; }
# afix [marks]: both hosts' sessions (fixture_send*.json) and asks: pneuma's five (fixture_asks.json);
# r2d2's q1, answered at the same time as pneuma's q1, and q3, waiting longest. The read marks: marks, or none.
afix() {
  $H/ipc.sh dropDrafts; mode ok; pmode ok
  python3 - "$P" "$S/fake" <<'EOF'
import datetime, json, sys
p, r = sys.argv[1:]
asks = json.load(open(p + "/fixture_asks.json"))["asks"]
q1 = [a for a in asks if a["id"] == "q1"][0]
def ago(s): return (datetime.datetime.now(datetime.UTC) - datetime.timedelta(seconds=s)).isoformat().replace("+00:00", "Z")
mine = [
    {"id": "q1", "text": "Is the r2d2 sample plot blue too?", "asked": [ago(3600)], "answers": [{"at": q1["answers"][0]["at"], "text": "It is **green** on r2d2."}]},
    {"id": "q3", "text": "Check the r2d2 disk", "asked": [ago(8 * 3600)], "answers": []},
]
for src, dst, these in ((p + "/fixture_send_pneuma.json", p + "/fixture_asks_both.json", asks), (r + "/fixture_send.json", r + "/fixture_asks_both.json", mine)):
    d = json.load(open(src))
    d["asks"] = these
    json.dump(d, open(dst, "w"))
EOF
  mkdir -p "$(dirname "$RF")"; printf '%s' "${1:-"{}"}" >"$RF"
  load fixture_asks_both.json; pload fixture_asks_both.json; $H/ipc.sh refresh; sleep 2
}
toasks() { fresh; wk l; wk l; sleep 0.3; }

if want asks-in-window; then
  afix; toasks
  a="$(wj 'd["section"]') $(wv av 'print(d["shown"], " ".join(d["ids"]), d["rows"][0]["texts"][2], d["rows"][1]["texts"][2])') $(wj '[t["text"] for t in d["texts"] if "bar panel" in t["text"]]')"
  r=$(wv av 'print(" | ".join(r["id"] + ": " + " / ".join(r["texts"][2:]) for r in d["rows"][:2]))')
  wv $H/ipc.sh askSelect r2d2/q1 >/dev/null; wk -k Return; waitask; sleep 0.5
  b=$(wv av 'print(d["reading"], d["answer"]["format"], d["answer"]["text"])')
  wk -k Escape; g=$(canaries); wv $H/ipc.sh askSelect q5 >/dev/null; wk -k Return; waitask; sleep 1
  c="$(($(canaries) - g)) $(wv av 'print(d["answer"]["format"])')"; wk -k Escape
  check "asks-in-window: the third section lists both hosts' asks, the host on each row, and no line sends them to the bar panel" \
    "$a" "2 True q1 r2d2/q1 q3 q4 q2 q5 r2d2/q3 pneuma r2d2 []"
  check "ask-r2d2-row-unchanged: a receipt under pneuma's ask, none under r2d2's: its row keeps today's look" \
    "$r" "q1: pneuma / Answered | r2d2/q1: r2d2"
  check "asks-in-window: Return reads r2d2's q1 there, its markdown rendered; q5's images load nothing; Esc closes the reader, not the window" \
    "$b | $c $(wv av 'print(d["reading"] or "-")') $(wj 'd["visible"]')" "r2d2/q1 3 It is green on r2d2. | 0 3 - True"
fi

if want ask-starts-at-pneuma; then
  afix; toasks; wk n
  a="$(wv av 'print(d["to"], d["field"]["focus"])') [$(wv text 'Ask pneuma-O')]"
  wk -k Tab; t=$(wv av 'print(repr(d["field"]["text"]))'); wk -k Escape; toasks; b=$(wv av 'print(d["to"])'); shut
  openp; k n; c=$(av 'print(d["to"], d["field"]["focus"])'); $H/key.sh -k Escape; $H/ipc.sh close
  check "ask-starts-at-pneuma: n in the window gives the field the keys, its frame saying Ask pneuma-O; a Tab there types nothing; closed and opened again, it is to pneuma; so in the panel" \
    "$a | $t $b | $c" "pneuma True [Ask pneuma-O] | '' pneuma | pneuma True"
fi

if want ask-ids-per-host; then
  afix; toasks; gmark
  wv $H/ipc.sh askSelect r2d2/q1 >/dev/null; wk -k Return; waitask
  a="$(wv av 'print(d["sel"], d["reading"], "Is the r2d2 sample plot blue too?" in d["texts"])') $(tail -n +$((GMARK + 1)) $S/fake/gets.log | grep -c '/api/ask?id=q1') $(tail -n +$((PGMARK + 1)) $P/gets.log | grep -c '/api/ask')"
  wk -k Escape
  check "ask-ids-per-host: r2d2's q1 is selected, opened and fetched as r2d2's, not pneuma's q1" "$a" "r2d2/q1 r2d2/q1 True 1 0"
  check "ask-ids-per-host: its read mark is r2d2's: pneuma's q1 keeps its dot" "$(dots) $(jq -c keys "$RF")" 'q1 q4 q2 q5 ["r2d2/q1"]'
fi

if want old-read-marks-kept; then
  afix "$(jq -c '[.asks[] | select(.id == "q1" or .id == "q4") | {key: .id, value: .answers[-1].at}] | from_entries' $P/fixture_asks.json)"
  toasks; a=$(dots)
  wv $H/ipc.sh askSelect q2 >/dev/null; wk -k Return; waitask; wk -k Escape
  check "old-read-marks-kept: marks of before (q1, q4) count as pneuma's; r2d2's q1, answered at the same time, is unread; reading pneuma's q2 keeps them, bare" \
    "$a | $(jq -c keys "$RF")" 'r2d2/q1 q2 q5 | ["q1","q2","q4"]'
fi

if want follow-up-prefix; then
  afix; toasks
  wv $H/ipc.sh askSelect q3 >/dev/null; wk f
  a="[$(wv av 'print(d["field"]["text"])')] $(wv av 'print(d["field"]["focus"], d["to"])')"
  wk 'check it'; wk -k Escape; wk h; wv ssel pneuma/$KLOCAL; wk f
  a="$a | $(wj 'd["section"]') [$(wv av 'print(d["field"]["text"])')]"; wk -k Escape; shut
  openp; k l; k l; $H/ipc.sh askSelect q2 >/dev/null; k f; b="[$(av 'print(d["field"]["text"])')]"
  $H/key.sh -k Escape; k h; ssel pneuma/$KLOCAL; k f; b="$b $(st tab) [$(av 'print(d["field"]["text"])')]"
  check "follow-up-prefix: f on pneuma's q3 in the window gives the field the keys, to pneuma, starting About q3; f on a pneuma session replaces that start with its name" \
    "$a" "[About q3: ] True pneuma | 2 [About sample-local: check it]"
  check "follow-up-prefix: so in the panel, on an ask and on a session" "$b" "[About q2: check it] asks [About sample-local: check it]"
  # Tip A: no way to address r2d2.
  $H/key.sh -k Escape; $H/ipc.sh askSelect r2d2/q1 >/dev/null; k f; c="[$(av 'print(d["field"]["text"])')] $(av 'print(d["field"]["focus"])') [$(st note)]"
  k h; ssel r2d2/$KWARM; k f; c="$c $(st tab) [$(st note)]"; $H/ipc.sh close
  check "follow-up-prefix (tip A): f on r2d2's q1 or an r2d2 session writes nothing, keeps the keys, and says asks to r2d2 come later" \
    "$c" "[About sample-local: check it] False [Asks to r2d2 come later.] sessions [Asks to r2d2 come later.]"
fi

if want follow-up-sends-nothing; then
  afix; toasks; mark; pmark
  wv $H/ipc.sh askSelect q1 >/dev/null; wk f; sleep 1
  wk -k Escape; wk h; wv ssel pneuma/$KLOCAL; wk f; sleep 1
  check "follow-up-sends-nothing: f on an ask, then on a session, posts nothing to either host; the field holds the start, with the keys" \
    "$(since | grep -c .) $(psince | grep -c .) [$(wv av 'print(d["field"]["text"])')] $(wv av 'print(d["field"]["focus"])')" "0 0 [About sample-local: ] True"
  wk -k Escape
fi

if want ask-same-both-views; then
  # The panel's field has the ask: the window reads its text, its field off, naming the panel; its Return sends nothing.
  afix; toasks; openp; k n; k 'from the panel'; pmark
  a="[$(wv av 'print(d["field"]["text"])')] $(wv av 'print(d["field"]["enabled"])') [$(wv text 'Being written in')] $(claims)"
  wv $H/ipc.sh askSend; sleep 1; a="$a $(psince | grep -c /api/ask)"
  $H/key.sh -k Escape; $H/ipc.sh close
  # The window's ask in flight: the open panel names the window, and its Return sends nothing; once sent, both fields are empty.
  toasks; wk n; wk -k End; wk ' and the window'; pmode slow-post; wk -k Return; sleep 0.5
  openp; k l; k l; b="[$(text 'Being written in')] $(av 'print(d["field"]["enabled"])')"; $H/ipc.sh askSend; pidle; pmode ok; sleep 0.5
  b="$b $(psince | grep -c /api/ask) $(psince | grep /api/ask | head -1 | python3 -c 'import json,sys; print(json.loads(json.loads(sys.stdin.readline())["body"])["text"])') [$(av 'print(d["field"]["text"])')] [$(wv av 'print(d["field"]["text"])')]"
  $H/ipc.sh close
  check "ask-same-both-views: while the panel's field has the ask, the window shows its text and where, its field off, and its Return sends nothing" \
    "$a" '[from the panel] False [Being written in the panel on QLAPTOP] ["ask the panel on QLAPTOP"] 0'
  check "ask-same-both-views: while the window's ask is posted the open panel names the window, its field off, and sends nothing; the one ask sent empties both" \
    "$b" "[Being written in the window] False 1 from the panel and the window [] []"
fi

# ---- A notice's click, o to the terminal, and what NEEDS YOU holds (row 11).
TL=$W/logs/terminal.log
# clickw <payload>: the window summoned as a notice's click summons it (queue.sh notify).
clickw() { osh shell summon $ID "$1" >/dev/null; opened; sleep 0.5; }
tlines() { grep -c . "$TL" 2>/dev/null || echo 0; }
tsince() { tail -n +$(($1 + 1)) "$TL" 2>/dev/null | tr '\n' ' '; }
# gw <name>...: each session's group and word, in the shown view's sessions.
gw() { $H/ipc.sh sessions | python3 -c 'import json,sys; d=json.load(sys.stdin); print(" | ".join(n + " " + d["groups"][d["names"].index(n)] + " " + d["words"][d["names"].index(n)] for n in sys.argv[1:]))' "$@"; }
# cfix: the message fixtures and five more r2d2 sessions, failed, stalled or blocked, each in a role.
cfix() {
  python3 - "$S/fake" <<'EOF'
import datetime, json, sys
d = json.load(open(sys.argv[1] + "/fixture_send.json"))
t = d["sessions"][0]
now = datetime.datetime.now().astimezone()
rows = [("c5-lane-failed", "lane", "failed"), ("c5-old-o", "", "stale"), ("c5-o-failed", "super", "failed"), ("c5-sub-stalled", "sub", "stale"), ("c5-lane-blocked", "lane", "input")]
for n, (name, role, state) in enumerate(rows):
    d["sessions"].append(t | {"key": f"00000000-0000-4000-8000-{0x301 + n:012x}", "id": f"{0x301 + n:08x}", "name": name, "role": role,
                              "state": state, "since": (now - datetime.timedelta(minutes=10 * (n + 1))).isoformat(), "answer": None})
json.dump(d, open(sys.argv[1] + "/fixture_c5.json", "w"))
EOF
  sfix fixture_c5.json
}

if want open-selects; then
  afix; shut; mark; pmark
  clickw '{"kind":"card","host":"r2d2","id":"u3003"}'; a="$(wj 'd["section"]') $(wv st selectedId)"
  clickw '{"kind":"session","host":"r2d2","key":"'$KWARM'"}'; a="$a | $(wj 'd["section"]') $(wv ses 'print(d["sel"])')"
  clickw '{"kind":"ask","host":"r2d2","id":"q3"}'; a="$a | $(wj 'd["section"]') $(wv av 'print(d["sel"], d["reading"] or "-", d["field"]["focus"])')"
  clickw '{"kind":"sessions"}'; a="$a | $(wj 'd["section"]')"
  check "open-selects: a notice's click opens the window, closed or open, on its card, session or ask, selected; the limit's on the sessions" \
    "$a" "0 u3003 | 1 r2d2/$KWARM | 2 r2d2/q3 - False | 1"
  check "open-selects: and does nothing else: nothing posted, one window" "$(since | grep -c .) $(psince | grep -c .) $(clients Queue)" "0 0 1"
fi

if want open-bad-ignored; then
  afix; fresh; wk l; wv ssel r2d2/$KCOLD; mark
  for p in 'not json' 'null' '[1]' '{"kind":"card","host":"evil","id":"u3003"}' '{"kind":"card","host":"r2d2","id":"u3003; touch x"}' \
    '{"kind":"session","host":"r2d2","key":"'$KWARM'x"}' '{"kind":"ask","host":"r2d2","id":["q3"]}' '{"kind":"run","host":"r2d2","id":"u3003"}'; do
    clickw "$p"
  done
  check "open-bad-ignored: an item not JSON, of another host or kind, of another shape or failing its pattern changes nothing: section, selection, no word" \
    "$(wj 'd["section"]') $(wv ses 'print(d["sel"])') [$(wv st note)] $(since | grep -c .)" "1 r2d2/$KCOLD [] 0"
fi

if want open-settled-says-so; then
  afix; fresh; c=$(wv st selectedId); wk l; wv ssel r2d2/$KCOLD; wk l; q=$(wv av 'print(d["sel"])'); wk h
  # noted <start>: until the note starts so (the host's poll after the click), at most 10 s.
  noted() { for _ in $(seq 40); do [[ $(wv st note) == "$1"* ]] && break; sleep 0.25; done; }
  clickw '{"kind":"card","host":"r2d2","id":"u3999"}'; noted u3999; a="$(wj 'd["section"]') $([[ $(wv st selectedId) == "$c" ]] && echo kept) [$(wv st note)]"
  clickw '{"kind":"session","host":"pneuma","key":"'$KWARM'"}'; noted That; a="$a | $(wj 'd["section"]') $(wv ses 'print(d["sel"])') [$(wv st note)]"
  clickw '{"kind":"ask","host":"pneuma","id":"q9"}'; noted q9; a="$a | $(wj 'd["section"]') $([[ $(wv av 'print(d["sel"])') == "$q" ]] && echo kept) [$(wv st note)]"
  check "open-settled-says-so: a card, session or ask no longer listed after its host's next poll: its section opens, keeping its selection, and says so" \
    "$a" "0 kept [u3999 is no longer listed.] | 1 r2d2/$KCOLD [That session is no longer listed.] | 2 kept [q9 is no longer listed.]"
fi

if want open-unlisted-polls; then
  afix; fresh
  jq '.items += [.items[0] + {id: "u3998"}]' "$S/fake/fixture_asks_both.json" >"$S/fake/fixture_asks_u3998.json"
  # A card new since the window's last poll: the notice's click polls r2d2 before it says anything.
  load fixture_asks_u3998.json; GMARK=$(grep -c . $S/fake/gets.log)
  clickw '{"kind":"card","host":"r2d2","id":"u3998"}'; sleep 1
  a="$(wj 'd["section"]') $(wv st selectedId) [$(wv st note)] $(($(tail -n +$((GMARK + 1)) $S/fake/gets.log | grep -c /api/widget) > 0))"
  mode get-fail; clickw '{"kind":"card","host":"r2d2","id":"u3997"}'
  for _ in $(seq 40); do [[ $(wv st note) == u3997* ]] && break; sleep 0.25; done
  b="$(wv st selectedId) [$(wv st note)]"; mode ok; load fixture_asks_both.json; $H/ipc.sh refresh
  check "open-unlisted-polls: a card the list on hand lacks: r2d2 polled, the card found and selected, no word" "$a" "0 u3998 [] 1"
  check "open-unlisted-polls: r2d2 failing that poll: the selection kept, says it did not answer" "$b" "u3998 [u3997 is not listed; r2d2 did not answer.]"
fi

if want open-unlisted-typing-kept; then
  afix; fresh; c=$(wv st selectedId)
  jq '.items += [.items[0] + {id: "u3996"}]' "$S/fake/fixture_asks_both.json" >"$S/fake/fixture_asks_u3996.json"
  # The click's poll lands 5 s on, with the card; meanwhile the user goes to the asks and types.
  load fixture_asks_u3996.json; n=$(hst r2d2 count); mode slow-poll; mark; pmark
  clickw '{"kind":"card","host":"r2d2","id":"u3996"}'; wk l; wk l; wk n; wk 'still typing'
  mode ok; sleep 6
  check "open-unlisted-typing-kept: the poll landing after the user moved on takes nothing: the card listed; section, keys, text, selection, no post" \
    "$(($(hst r2d2 count) - n)) $(wj 'd["section"]') $(wv av 'print(d["field"]["focus"], "[" + d["field"]["text"] + "]")') $([[ $(wv st selectedId) == "$c" ]] && echo kept) $(since | grep -c .) $(psince | grep -c .)" \
    "1 2 True [still typing] kept 0 0"
  wk -k Escape; load fixture_asks_both.json; $H/ipc.sh refresh
fi

if want open-closes-reader; then
  afix; fresh; wk l; wv ssel r2d2/$KWARM; wk -k Return; waitread
  clickw '{"kind":"session","host":"r2d2","key":"'$KCOLD'"}'; a="$(wv ses 'print(d["sel"])') $(wv rd 'print(d["open"])')"
  wk l; wv $H/ipc.sh askSelect r2d2/q1 >/dev/null; wk -k Return; waitask
  clickw '{"kind":"ask","host":"pneuma","id":"q2"}'; a="$a | $(wv av 'print(d["sel"], d["reading"] or "-")')"
  check "open-closes-reader: a click on another session or ask closes the reader open on the first, so the keys act on the one shown" \
    "$a" "r2d2/$KCOLD False | q2 -"
fi

if want terminal-args; then
  afix; fresh; wk l; n=$(tlines)
  wv ssel r2d2/$KWARM; wk o; sleep 0.8; wv ssel pneuma/$KLOCAL; wk o; sleep 0.8
  a="$(tsince "$n")$(wj 'd["visible"]')"; shut
  openps; ssel r2d2/$KCOLD; n=$(tlines); k o; sleep 0.8; b="$(tsince "$n")$(st opened)"
  check "terminal-args: o on a session in the window brings the drop-down terminal up on its tab, r2d2's or pneuma's; the window stays" \
    "$a" "agents-dropdown[show] agent-board[open][r2d2/000000c9][sample-warm] agents-dropdown[show] agent-board[open][pneuma/000000cf][sample-local] True"
  check "terminal-args: so in the panel's sessions, and the panel closes" "$b" "agents-dropdown[show] agent-board[open][r2d2/000000ca][sample-cold] False"
fi

if want o-refused-not-running; then
  # sample-cold stopped, sample-warm done, sample-new a failed lane: the board's attach would resume each.
  python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); to={"sample-cold": {"state": "stopped"}, "sample-warm": {"state": "done"}, "sample-new": {"state": "failed", "role": "lane"}}; [s.update(to[s["name"]]) for s in d["sessions"] if s["name"] in to]; json.dump(d, open(sys.argv[2], "w"))' $S/fake/fixture_send.json $S/fake/fixture_send_ended.json
  sfix fixture_send_ended.json; fresh; wk l; n=$(tlines)
  wv ssel r2d2/$KCOLD; wk o; sleep 0.8; a="$(tsince "$n" | grep -c .) [$(wv st note)]"
  wv ssel r2d2/$KWARM; wk o; sleep 0.8; a="$a $(tsince "$n" | grep -c .) [$(wv st note)]"
  wv ssel r2d2/00000000-0000-4000-8000-0000000000cb; wk o; sleep 0.8; a="$a $(tsince "$n" | grep -c .) [$(wv st note)]"
  wv ssel pneuma/$KLOCAL; wk o; sleep 0.8; a="$a | $(tsince "$n")$(wj 'd["visible"]')"; shut
  openps; ssel r2d2/$KCOLD; n=$(tlines); k o; sleep 0.8; b="$(tsince "$n" | grep -c .) $(st opened) [$(st note)]"; $H/ipc.sh close
  # Where the reader or the narrow list hides the detail, the bottom strip shows why; beside the detail, only the detail does.
  fresh; wk l; wv ssel r2d2/$KWARM; wk -k Return; waitread; wk o; sleep 0.3; c="$(spane) [$(wv $H/ipc.sh sessionPanes | jq -r .note)]"
  wk -k Escape; c="$c $(spane) [$(wv $H/ipc.sh sessionPanes | jq -r .note)]"
  fresh; tile; wk l; wv ssel r2d2/$KCOLD; wk o; sleep 0.3; c="$c $(spane) [$(wv $H/ipc.sh sessionPanes | jq -r .note)]"; undecoy
  check "o-refused-not-running: o refused in the reader or the narrow list says why in the bottom strip" \
    "$c" "reader [sample-warm is not running; o opens only a running session] both [] list [sample-cold is not running; o opens only a running session]"
  check "o-refused-not-running: o on a stopped, a done or a failed session raises no terminal and says why; on a running one it still does" \
    "$a" "0 [sample-cold is not running; o opens only a running session] 0 [sample-warm is not running; o opens only a running session] 0 [sample-new is not running; o opens only a running session] | agents-dropdown[show] agent-board[open][pneuma/000000cf][sample-local] True"
  check "o-refused-not-running: so in the panel, which stays open" "$b" "0 True [sample-cold is not running; o opens only a running session]"
fi

if want changed-no-f-o; then
  # A poll that drops the selected sample-cold puts another session under the selection.
  python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); d["sessions"]=[s for s in d["sessions"] if s["name"] != "sample-cold"]; json.dump(d, open(sys.argv[2], "w"))' $S/fake/fixture_send.json $S/fake/fixture_send_nocold.json
  nocold() { load fixture_send_nocold.json; $H/ipc.sh refresh; for _ in $(seq 20); do [[ $($1 ses 'print(d["sel"])') != "r2d2/$KCOLD" ]] && break; sleep 0.25; done; }
  sfix; fresh; wk l; wv ssel r2d2/$KCOLD; nocold wv; n=$(tlines); wk o; sleep 0.8; wk f; sleep 0.3
  a="$(tsince "$n" | grep -c .) $(wj 'd["section"]') [$(wv st note)]"; shut
  sfix; openps; ssel r2d2/$KCOLD; nocold; n=$(tlines); k o; sleep 0.8; k f; sleep 0.3
  b="$(tsince "$n" | grep -c .) $(st opened) $(st tab) [$(st note)]"; $H/ipc.sh close
  check "changed-no-f-o: on a session a poll put under the selection, o raises no terminal and f opens no ask field; the window says so" \
    "$a" "0 1 [The session changed. Read it again.]"
  check "changed-no-f-o: so in the panel, which stays open" "$b" "0 True sessions [The session changed. Read it again.]"
fi

if want o-in-field-types; then
  afix; fresh; wk l; wv ssel r2d2/$KWARM; n=$(tlines)
  wk m; wk o; a="[$(wv sfld 'print(d["text"])')]"; wk -k Escape
  wk n; wk o; a="$a [$(wv av 'print(d["field"]["text"])')]"; wk -k Escape; sleep 0.8
  check "o-in-field-types: o in a session's message field or in the ask field types an o and raises no terminal" "$a $(tsince "$n" | grep -c .)" "[o] [o] 0"
fi

if want failed-lane-not-needing; then
  cfix; fresh; wk l
  check "failed-lane-not-needing: a failed lane moves to FINISHED, keeping its word" "$(wv gw c5-lane-failed)" "c5-lane-failed FINISHED FAILED"
fi

if want replaced-o-not-needing; then
  cfix; fresh; wk l
  check "replaced-o-not-needing: a stalled session with no role, an O that was replaced, moves to FINISHED, keeping its word" "$(wv gw c5-old-o)" "c5-old-o FINISHED STALLED"
fi

if want failed-o-needs-you; then
  cfix; fresh; wk l
  check "failed-o-needs-you: a failed super-O and a stalled sub-O stay in NEEDS YOU" "$(wv gw c5-o-failed c5-sub-stalled)" "c5-o-failed NEEDS YOU FAILED | c5-sub-stalled NEEDS YOU STALLED"
fi

if want blocked-lane-needs-you; then
  cfix; fresh; wk l; a="$(wv gw c5-lane-blocked sample-limit) $(wv ses 'print(d["needYou"])')"; shut
  openps; b="$(gw c5-lane-failed c5-lane-blocked) $(ses 'print(d["needYou"])')"; $H/ipc.sh close
  check "blocked-lane-needs-you: a blocked lane and one at the limit stay in NEEDS YOU; five need the user" "$a" "c5-lane-blocked NEEDS YOU BLOCKED | sample-limit NEEDS YOU LIMIT 5"
  check "blocked-lane-needs-you: so in the panel" "$b" "c5-lane-failed FINISHED FAILED | c5-lane-blocked NEEDS YOU BLOCKED 5"
fi

if want asks-shots; then
  # The asks section: wide with an answer rendered and the field addressed; in a half-width tile the list, an answer and the field; the panel's tab.
  afix; toasks; wv $H/ipc.sh askSelect r2d2/q1 >/dev/null; log "    shot $($H/shot.sh asks-wide)"
  wk -k Return; waitask; sleep 0.5; log "    shot $($H/shot.sh asks-reader)"
  wk -k Escape; wv $H/ipc.sh askSelect q3 >/dev/null; wk f; wk 'check it'; sleep 0.3; log "    shot $($H/shot.sh asks-field)"
  wk -k Escape; tile; log "    shot $($H/shot.sh asks-narrow-list)"
  wv $H/ipc.sh askSelect q1 >/dev/null; wk -k Return; waitask; sleep 0.5; log "    shot $($H/shot.sh asks-narrow-reader)"
  wk -k Escape; wk f; sleep 0.3; log "    shot $($H/shot.sh asks-narrow-field)"
  c=$(wv clipped); wk -k Escape; undecoy; shut
  openp; k l; k l; sleep 0.5; log "    shot $($H/shot.sh asks-panel)"; $H/ipc.sh close
  check "asks-shots: seven shots taken, nothing cut in the narrow field" "$(find "$W/shots" -name '*asks-*.png' | grep -c .) $c" "7 []"
fi

if want needs-you-shots; then
  # NEEDS YOU with both hosts' sessions: the window wide and in a half-width tile, and the panel's tab.
  mode ok; pmode ok; load fixture_sessions.json; pload fixture_sessions_pneuma.json; $H/ipc.sh refresh; sleep 2
  fresh; wk l; sleep 0.5; log "    shot $($H/shot.sh needs-you-wide)"
  tile; log "    shot $($H/shot.sh needs-you-narrow)"; undecoy; shut
  openps; sleep 0.5; log "    shot $($H/shot.sh needs-you-panel)"; $H/ipc.sh close
  check "needs-you-shots: three shots taken" "$(find "$W/shots" -name '*needs-you-*.png' | grep -c .)" 3
fi

shut
check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of queue window: $(sed -n "$(grep -n "^## Queue window" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Queue window" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
