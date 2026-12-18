#!/bin/bash
# usage: run.sh <suite>...   (rest accept runs twohost store sendq review rows strip theme dry link tabs sessions reader hint message asks stale twoview early window shots)
# Runs panel suites against two fakes (r2d2 on 18765, pneuma on 18766) in a
# nested Hyprland that this desktop's Hyprland starts on the hidden special
# workspace qtest. PLUGIN picks the plugin dir (default: this one), THEME=eva
# the eva look, UI_OUT a dir to keep (logs, shots); else a temp dir is removed.
# Every process started here is killed by PID on exit.
set -uo pipefail
UI=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export PLUGIN=${PLUGIN:-$(dirname "$(dirname "$UI")")}
if [[ -n ${UI_OUT:-} ]]; then
  mkdir -p "$UI_OUT" && W=$(CDPATH='' cd -- "$UI_OUT" && pwd) || exit 1
else
  W=$(mktemp -d "${TMPDIR:-/tmp}/pneuma-queue-ui.XXXXXX") || exit 1
fi
export W NEST="" NSIG=""
NPID=""
cleanup() {
  local f
  for f in "$W/qs.pid" "$W/fake/pid" "$W/fake2/pid"; do [[ -f $f ]] && kill "$(cat "$f")" 2>/dev/null && rm "$f"; done
  if [[ -n $NPID ]]; then
    kill "$NPID"
    for _ in $(seq 50); do kill -0 "$NPID" 2>/dev/null || break; sleep 0.2; done
    rm -r -- "$XDG_RUNTIME_DIR/hypr/${NSIG:?}"
  fi
  [[ -d $XDG_RUNTIME_DIR/pneuma-queue-test ]] && rm -r -- "$XDG_RUNTIME_DIR/pneuma-queue-test"
  [[ -z ${UI_OUT:-} ]] && rm -r -- "$W"
}
trap cleanup EXIT
for port in 18765 18766; do
  (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null && { echo "ABORT: port $port is in use"; exit 1; }
done

mkdir -p "$W"/{logs,shots,build,fake,fake2,omarchy/shell,home/.local/bin,home/.local/state/pneuma}
# The harness's HOME: the user's config, fonts and Omarchy theme, its own look file.
for d in .config .local/share .local/state/omarchy; do ln -sfn "$HOME/$d" "$W/home/$d"; done
echo "{\"eva\": $([[ ${THEME:-} == eva ]] && echo true || echo false)}" >"$W/home/.local/state/pneuma/queue.json"
printf '#!/bin/sh\necho "$(date +%%T.%%N) xdg-open $*" >>"%s/logs/xdg-open.log"\n' "$W" >"$W/home/.local/bin/xdg-open"
chmod +x "$W/home/.local/bin/xdg-open"
# The drop-down terminal's two scripts (queue.sh terminal): each call one line in terminal.log, its arguments in brackets.
for f in agents-dropdown agent-board; do
  printf '#!/bin/sh\n{ printf %%s %s; for a in "$@"; do printf "[%%s]" "$a"; done; echo; } >>"%s/logs/terminal.log"\n' "$f" "$W" >"$W/home/.local/bin/$f"
  chmod +x "$W/home/.local/bin/$f"
done
# The plugins' omarchy-shell calls reach this harness's stub shell only: its
# folder is $W/omarchy/shell, and the harness's display is the nested one.
printf '#!/bin/sh\necho "$(date +%%T.%%N) omarchy-shell $*" >>"%s/logs/omarchy-shell.log"\nOMARCHY_PATH="%s/omarchy" exec /usr/bin/omarchy-shell "$@"\n' "$W" "$W" >"$W/home/.local/bin/omarchy-shell"
chmod +x "$W/home/.local/bin/omarchy-shell"
cp "$UI/shell.qml" "$W/omarchy/shell/"
ln -sfn /usr/share/omarchy/shell/Commons "$W/omarchy/shell/Commons"
ln -sfn /usr/share/omarchy/shell/Ui "$W/omarchy/shell/Ui"
for f in make_fixtures.py make_pneuma_fixture.py make_dry_fixture.py; do python3 -I "$UI/$f" "$W/fake" || exit 1; done
cp "$W"/fake/fixture_*.json "$W/fake2/"
cp -r "$W/fake/answers" "$W/fake2/"
for d in fake fake2; do head -c 24 /dev/urandom | base64 | tr -d '/+=' >"$W/$d/token"; echo ok >"$W/$d/mode"; done
wayland-scanner client-header "$UI/wlr-virtual-pointer-unstable-v1.xml" "$W/build/vp-client.h" &&
  wayland-scanner private-code "$UI/wlr-virtual-pointer-unstable-v1.xml" "$W/build/vp-protocol.c" &&
  cc -O2 -I"$W/build" -o "$W/vclick" "$UI/vclick.c" "$W/build/vp-protocol.c" $(pkg-config --cflags --libs wayland-client) || exit 1

# The nested compositor: started by the desktop's Hyprland on special:qtest,
# found as the one new instance, and given the headless output QLAPTOP.
before=$(hyprctl instances -j | jq -r '.[].instance')
hyprctl eval "hl.dispatch(hl.dsp.exec_cmd(\"env -u DISPLAY -u HYPRLAND_INSTANCE_SIGNATURE -u HYPRLAND_CMD HYPRLAND_NO_SD_VARS=1 HYPRLAND_NO_SD_NOTIFY=1 HYPRLAND_NO_CRASHREPORTER=1 Hyprland -c '$UI/hypr.lua' >'$W/logs/hypr.log' 2>&1 </dev/null\", { workspace = \"special:qtest silent\" }))" >/dev/null
for _ in $(seq 50); do
  new=$(hyprctl instances -j | jq -c --arg before "$before" '[.[] | select(.instance as $i | $before | split("\n") | index($i) | not)]')
  [[ $(jq length <<<"$new") == 1 ]] && break
  sleep 0.2
done
[[ $(jq length <<<"$new") == 1 ]] || { echo "ABORT: no nested Hyprland ($new)"; exit 1; }
NSIG=$(jq -r '.[0].instance' <<<"$new") NEST=$(jq -r '.[0].wl_socket' <<<"$new") pid=$(jq -r '.[0].pid' <<<"$new")
[[ $NEST != "${WAYLAND_DISPLAY:-}" && $(tr '\0' ' ' </proc/$pid/cmdline) == *"$UI/hypr.lua"* ]] || { echo "ABORT: the new instance is not the nested one"; exit 1; }
NPID=$pid
for _ in $(seq 50); do [[ -S $XDG_RUNTIME_DIR/$NEST ]] && break; sleep 0.2; done
hyprctl -i "$NSIG" output create headless QLAPTOP >/dev/null
sleep 1

source "$UI/lib.sh"
refake fixture.json r2d2
refake fixture_pneuma.json pneuma
restart
openp
echo "## $W: plugin $PLUGIN, look $($H/ipc.sh theme), nested $NEST"
fails=0
for t in "$@"; do
  [[ $t == twohost ]] && { restart; sleep 2; }
  [[ $(st opened) == True ]] || openp
  [[ $($H/ipc.sh focusItem) == @(TextField|*TextArea)* ]] && $H/key.sh -k Escape
  timeout 900 bash "$UI/$t.sh" >"$W/logs/$t.txt" 2>&1
  grep -q '^  FAIL' "$W/logs/$t.txt" && fails=1
  echo "$t: $(grep '^## end of' "$W/logs/$t.txt" | tail -1)  [$(grep -c '^  PASS' "$W/logs/$t.txt") PASS lines, $(grep -c '^  FAIL' "$W/logs/$t.txt") FAIL lines]"
done
exit $fails
