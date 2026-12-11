#!/bin/bash
# usage: shot.sh <name> [geometry WxH+X+Y in output pixels] [output]
# SHOT_PREFIX (e.g. eva/run-) goes before the name.
set -- "${SHOT_PREFIX:-}$1" "${@:2}"
out=${3:-QLAPTOP}
mkdir -p "$(dirname "$W/shots/$1")"
WAYLAND_DISPLAY="${NEST:?}" grim -o "$out" "$W/shots/.full.png"
if [[ -n ${2:-} ]]; then magick "$W/shots/.full.png" -crop "$2" +repage "$W/shots/$1.png"; else cp "$W/shots/.full.png" "$W/shots/$1.png"; fi
echo "$W/shots/$1.png"
