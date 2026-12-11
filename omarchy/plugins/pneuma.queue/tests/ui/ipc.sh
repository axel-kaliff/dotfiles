#!/bin/bash
# usage: ipc.sh <function> [args]   calls the harness's qtest IPC target
exec env WAYLAND_DISPLAY="${NEST:?}" qs -p "${W:?}/qs" ipc call qtest "$@"
