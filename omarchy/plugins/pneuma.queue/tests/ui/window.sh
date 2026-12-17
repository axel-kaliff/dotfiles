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

shut
check "harness log has no QML warnings" "$(qlog | grep -c .)" 0
log "## end of queue window: $(sed -n "$(grep -n "^## Queue window" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  PASS ') PASS, $(sed -n "$(grep -n "^## Queue window" $R | tail -1 | cut -d: -f1),\$p" $R | grep -c '^  FAIL ') FAIL"
