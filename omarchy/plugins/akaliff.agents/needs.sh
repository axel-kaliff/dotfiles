#!/bin/bash
# What needs the user, from hq on r2d2 and from local zellij panes; and the two
# click actions. The hq token is read on r2d2 and never crosses the wire.
#   needs.sh r2d2 | local                  rows as JSON lines, then "ok"
#   needs.sh open-r2d2 <name> <short-id>   focus or create the tab in session agents
#   needs.sh focus-local <session> <pane>  focus a pane in a local zellij session
set -euo pipefail

r2d2() { ssh -o BatchMode=yes -o ConnectTimeout=5 r2d2 bash -s -- "$@"; }

case ${1:-} in
r2d2)
  r2d2 <<'REMOTE'
export PATH=$HOME/.local/bin:$HOME/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/bin:$PATH
set -o pipefail
printf 'Authorization: Bearer %s' "$(cat ~/.local/state/hq-dash/token)" |
  curl -fsS -m 5 -H @- http://127.0.0.1:8765/api/snapshot |
  jq -c '.sessions[] | select(.state | IN("prompt", "input", "failed"))
    | {key: ("r2d2/" + .shortId), where: "r2d2", id: .shortId, name, state,
       wait: ((.waitingFor // .ask // "") | if type == "string" then . else tojson end)}'
echo ok
REMOTE
  ;;
local)
  for s in $(timeout 5 zellij list-sessions -ns); do
    timeout 5 zellij -s "$s" action list-panes --all --json |
      jq -c --arg s "$s" '.[] | select(.is_plugin | not)
        | select(.attention.status | IN("NeedsYou", "Failed"))
        | {key: ("local/" + $s + "/" + (.id | tostring)), where: ($s + " · " + .tab_name),
           session: $s, id: ("terminal_" + (.id | tostring)), name: .title,
           state: .attention.status, wait: .attention.text}'
  done
  echo ok
  ;;
open-r2d2)
  name=${2//[^A-Za-z0-9._-]/_}-$3
  [[ $3 =~ ^[0-9a-f]+$ ]]
  r2d2 "$name" "$3" <<'REMOTE'
export PATH=$HOME/.local/bin:$HOME/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/bin:$PATH
zellij list-sessions -ns | grep -qx agents || zellij attach --create-background agents
if zellij -s agents action query-tab-names | grep -qxF "$1"; then
  zellij -s agents action go-to-tab-name "$1"
else
  zellij -s agents action new-tab -n "$1" -- claude attach "$2"
fi
REMOTE
  ;;
focus-local)
  zellij -s "$2" action focus-pane-id "$3"
  ;;
esac
