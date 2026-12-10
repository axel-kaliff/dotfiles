#!/bin/bash
# What needs the user, from hq on r2d2 and from local zellij panes; and the two
# click actions. The hq token is read on r2d2 and never crosses the wire.
#   needs.sh r2d2 | local                  rows as JSON lines, then "ok" (r2d2: waiting under a day)
#   needs.sh open-r2d2 <name> <short-id>   focus or create the tab in the local zellij session agents
#   needs.sh focus-local <session> <pane>  show a pane of a local zellij session
set -euo pipefail

r2d2() { ssh -o BatchMode=yes -o ConnectTimeout=5 r2d2 bash -s; }

case ${1:-} in
r2d2)
  r2d2 <<'REMOTE'
export PATH=$HOME/.local/bin:$HOME/.linuxbrew/bin:/home/linuxbrew/.linuxbrew/bin:$PATH
set -o pipefail
printf 'Authorization: Bearer %s' "$(cat ~/.local/state/hq-dash/token)" |
  curl -fsS -m 5 -H @- http://127.0.0.1:8765/api/snapshot |
  jq -c '.sessions[] | select(.state | IN("prompt", "input", "failed"))
    | select((.since // "") == "" or now - (.since | sub("\\.[0-9]+"; "") | fromdateiso8601) < 86400)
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
  "$HOME/.config/hypr/bin/agents-dropdown" show
  "$HOME/.config/zellij/scripts/agent-board" open "r2d2/$3" "$2"
  ;;
focus-local)
  "$HOME/.config/zellij/scripts/agent-board" open "pneuma/$2/${3#terminal_}"
  ;;
esac
