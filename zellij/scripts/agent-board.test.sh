#!/bin/bash
# agent-board fetch and open against fakes: a Claude session run directly in a tab
# of `agents` is a row and opening it focuses that tab, while a `claude attach` view
# in `agents` is not a second row. Fake claude, ssh, zellij and agents-dropdown, a
# temp runtime dir and HOME, and sleeping processes standing in for the sessions.
set -euo pipefail
board=$(dirname "$(realpath "$0")")/agent-board
T=$(mktemp -d)
pids=()
trap 'kill "${pids[@]}" 2>/dev/null; rm -r "$T"' EXIT
mkdir -p "$T/bin" "$T/run" "$T/home/.config/hypr/bin"

ZELLIJ_SESSION_NAME=agents ZELLIJ_PANE_ID=3 sleep 60 &
direct=$! pids+=($!)
printf 'sleep 60\n' >"$T/attach" # run by `bash attach`, so the process reads `claude attach 0000bbbb`
(cd "$T" && ZELLIJ_SESSION_NAME=agents ZELLIJ_PANE_ID=4 exec -a claude bash attach 0000bbbb) &
view=$! pids+=($!)
ZELLIJ_SESSION_NAME=work ZELLIJ_PANE_ID=1 sleep 60 &
other=$! pids+=($!)
sleep 0.5 # until all three have exec'd

cat >"$T/bin/claude" <<EOF
#!/bin/bash
cat <<'JSON'
[{"kind": "interactive", "pid": $direct, "sessionId": "0000aaaa-0000-0000-0000-000000000000", "name": "direct", "cwd": "/tmp", "startedAt": 1797000000000, "status": "busy"},
 {"kind": "interactive", "pid": $view, "sessionId": "0000bbbb-0000-0000-0000-000000000000", "name": "background", "cwd": "/tmp", "startedAt": 1797000000000, "status": "idle"},
 {"kind": "background", "pid": null, "id": "0000bbbb", "sessionId": "0000bbbb-0000-0000-0000-000000000000", "name": "background", "cwd": "/tmp", "startedAt": 1797000000000, "status": "idle", "state": "idle"},
 {"kind": "interactive", "pid": $other, "sessionId": "0000cccc-0000-0000-0000-000000000000", "name": "elsewhere", "cwd": "/tmp", "startedAt": 1797000000000, "status": "idle"}]
JSON
EOF
printf '#!/bin/bash\necho %s\n' "'{\"tree\": \"super-O: none alive\", \"sessions\": [], \"panes\": {}, \"agents\": []}'" >"$T/bin/ssh"
printf '#!/bin/bash\necho "$*" >>%s/zellij.log\nif [[ $* == *list-panes* ]]; then echo %s; fi\n' "$T" "'[{\"id\": 3, \"is_plugin\": false, \"tab_id\": 7}]'" >"$T/bin/zellij"
printf '#!/bin/bash\necho "$*" >>%s/dropdown.log\n' "$T" >"$T/home/.config/hypr/bin/agents-dropdown"
chmod +x "$T/bin/"* "$T/home/.config/hypr/bin/agents-dropdown"
export PATH=$T/bin:$PATH XDG_RUNTIME_DIR=$T/run HOME=$T/home

fail=0
check() { if [[ $2 == "$3" ]]; then echo "ok   $1"; else printf 'FAIL %s\n  got:  %s\n  want: %s\n' "$1" "$2" "$3"; fail=1; fi; }

"$board" fetch
check "a session in a tab of agents is a row; the claude attach view there is not" \
  "$(jq -c '[.[].key]' "$T/run/agent-board/sessions.json")" '["pneuma/agents/3","pneuma/0000bbbb","pneuma/work/1"]'

"$board" open pneuma/agents/3 direct
check "opening it shows its tab and pane in agents" "$(<"$T/zellij.log")" "-s agents action list-panes --all --json
-s agents action go-to-tab-by-id 7
-s agents action focus-pane-id terminal_3"
check "and shows the drop-down" "$(<"$T/dropdown.log")" show
exit "$fail"
