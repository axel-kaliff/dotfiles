#!/bin/bash
# usage: key.sh <wtype args...>
# Sends keystrokes into the nested test compositor only, and only after the
# harness reports its panel open with keyboard focus.
f=$("$(dirname "$0")/ipc.sh" focus)
if [[ $f != true ]]; then echo "REFUSED: harness panel lacks keyboard focus ($f)" >&2; echo "$(date +%T) REFUSED $*" >>"$W/logs/keys.log"; exit 3; fi
echo "$(date +%T) wtype $*" >>"$W/logs/keys.log"
WAYLAND_DISPLAY="${NEST:?}" wtype "$@"
sleep 0.25
