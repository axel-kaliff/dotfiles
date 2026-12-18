#!/bin/bash
# usage: capture-guard.sh switcher|overview
# Hyprland 0.56 segfaults capturing a window whose monitor has gone (upstream
# #16373, CScreenshareSession::init), and a pinned window keeps the monitor it
# lost to an unplug even after that output comes back. This builds such a
# window in a nested Hyprland, which this desktop's Hyprland starts on the
# hidden special workspace qtest, with the plugin already running; then opens
# the plugin's thumbnails and fails if the nested Hyprland died, the other
# window went uncaptured, the overview waits for the lost window, or a monitor
# change does not hold the captures. What it starts
# ends by itself (timeout, or the nested exit dispatch); its files stay in the
# temp dir it prints.
set -uo pipefail
case ${1:-} in
  switcher) qml=pneuma.switcher/Switcher.qml open=next ;;
  overview) qml=pneuma.overview/Overview.qml open=toggle ;;
  *) echo "usage: $0 switcher|overview"; exit 2 ;;
esac
PLUGINS=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
W=$(mktemp -d "${TMPDIR:-/tmp}/capture-guard.XXXXXX") || exit 1
mkdir -p "$W/shell" "$W/home" "$W/cache"
ln -s /usr/share/omarchy/shell/Commons "$W/shell/Commons"
ln -s /usr/share/omarchy/shell/Ui "$W/shell/Ui"
printf 'import QtQuick\nimport Quickshell\nShellRoot { Loader { source: "file://%s" } }\n' "$PLUGINS/$qml" >"$W/shell/shell.qml"
cat >"$W/hypr.lua" <<'EOF'
hl.config({
  xwayland = { enabled = false },
  misc = { disable_hyprland_logo = true, disable_splash_rendering = true },
  ecosystem = { no_update_news = true, no_donation_nag = true },
  debug = { disable_logs = false },
})
hl.monitor({ output = "", mode = "1920x1080@60", position = "auto", scale = 1 })
EOF

before=$(hyprctl instances -j | jq -r '.[].instance')
hyprctl eval "hl.dispatch(hl.dsp.exec_cmd(\"env -u DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u HYPRLAND_CMD HYPRLAND_NO_SD_VARS=1 HYPRLAND_NO_SD_NOTIFY=1 HYPRLAND_TRACE=1 XDG_CACHE_HOME=$W/cache timeout 240 Hyprland -c $W/hypr.lua >$W/hypr.log 2>&1 </dev/null\", { workspace = \"special:qtest silent\" }))" >/dev/null
for _ in $(seq 50); do
  new=$(hyprctl instances -j | jq -c --arg before "$before" '[.[] | select(.instance as $i | $before | split("\n") | index($i) | not)]')
  [[ $(jq length <<<"$new") == 1 ]] && break
  sleep 0.2
done
[[ $(jq length <<<"$new") == 1 ]] || { echo "ABORT: no nested Hyprland ($new)"; exit 1; }
NSIG=$(jq -r '.[0].instance' <<<"$new") NEST=$(jq -r '.[0].wl_socket' <<<"$new") pid=$(jq -r '.[0].pid' <<<"$new")
[[ $(tr '\0' ' ' </proc/$pid/cmdline) == *"$W/hypr.lua"* ]] || { echo "ABORT: the new instance is not the nested one"; exit 1; }
echo "nested: WAYLAND_DISPLAY=$NEST HYPRLAND_INSTANCE_SIGNATURE=$NSIG files $W"
for _ in $(seq 50); do [[ -S $XDG_RUNTIME_DIR/$NEST ]] && break; sleep 0.2; done

hn() { hyprctl -i "$NSIG" "$@" >/dev/null; }
hn output create headless QA
hn output create headless QB
sleep 1
hn eval 'hl.dispatch(hl.dsp.exec_cmd("foot -a wa", { workspace = "1 silent" }))'
hn eval 'hl.dispatch(hl.dsp.exec_cmd("foot -a wb", { workspace = "2 silent" }))'
for _ in $(seq 50); do [[ $(hyprctl -i "$NSIG" clients -j | jq length) == 2 ]] && break; sleep 0.2; done
hn eval 'hl.dispatch(hl.dsp.window.float({ action = "on", window = hl.get_window("class:^wb$") }))'
hn eval 'hl.dispatch(hl.dsp.window.pin({ action = "enable", window = hl.get_window("class:^wb$") }))'

env -u DISPLAY WAYLAND_DISPLAY="$NEST" HYPRLAND_INSTANCE_SIGNATURE="$NSIG" HOME="$W/home" \
  XDG_CACHE_HOME="$W/home/cache" XDG_STATE_HOME="$W/home/state" \
  timeout 200 quickshell -p "$W/shell" >"$W/qs.log" 2>&1 &
ipc() { WAYLAND_DISPLAY="$NEST" qs ipc -p "$W/shell" call "pneuma.$1" "$2"; }
for _ in $(seq 50); do [[ $(ipc "$1" state 2>/dev/null) == '{'* ]] && break; sleep 0.2; done
[[ $(ipc "$1" state 2>/dev/null) == '{'* ]] || { echo "ABORT: the plugin never answered"; exit 1; }

hn output remove QB
sleep 1
hn output create headless QB
sleep 2
lost=$(hyprctl -i "$NSIG" clients -j | jq '[.[] | select(.class == "wb" and .monitor == -1)] | length')
wa=$(hyprctl -i "$NSIG" clients -j | jq -r '.[] | select(.class == "wa") | .address | ltrimstr("0x")')
[[ $lost == 1 && -n $wa ]] || { echo "ABORT: the pinned window kept its monitor, nothing to test"; exit 1; }

[[ $(ipc "$1" "$open") == ok ]] || { echo "ABORT: $1 did not open"; exit 1; }
sleep 3
if [[ ! -d /proc/$pid ]]; then
  echo "FAIL: the nested Hyprland died when $1 opened"
  grep -h -E '#[4-8] ' "$W"/cache/hyprland/hyprlandCrashReport*.txt
  exit 1
fi
# The trace log names each new capture session by its window's address.
log=$XDG_RUNTIME_DIR/hypr/$NSIG/hyprland.log
captured=$(grep -c "Created screenshare session for .*$wa" "$log")
# The overview slides in once every screen has the thumbnails it waits for.
ready=$(ipc "$1" state | jq '[.screens[]?.ready] | all')
# A monitor change holds every capture for a second, so the other window's
# capture stops and starts again.
stops=$(grep -c "Stopped screenshare session" "$log") starts=$(grep -c "Started screenshare session" "$log")
hn output create headless QC
held=0
for _ in $(seq 40); do
  (( $(grep -c "Stopped screenshare session" "$log") > stops && $(grep -c "Started screenshare session" "$log") > starts )) && { held=1; break; }
  sleep 0.2
done
hn dispatch 'hl.dsp.exit()'
[[ $captured -gt 0 ]] || { echo "FAIL: $1 did not capture the window that kept its monitor"; exit 1; }
[[ $ready == true ]] || { echo "FAIL: $1 waits for a thumbnail it will never get"; exit 1; }
[[ $held == 1 ]] || { echo "FAIL: $1 did not hold its capture through a monitor change"; exit 1; }
echo "PASS: $1 skipped the window with no monitor, captured the other, and held it through a monitor change"
