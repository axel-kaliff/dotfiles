#!/bin/bash
# agent-board fetch and open against fakes: a Claude session run directly in a tab
# of `agents` is a row and opening it focuses that tab, while a `claude attach` view
# in `agents` is not a second row. pneuma's rows come from its hq tree and snapshot,
# like r2d2's, and sessions hq does not know stay local rows. Fake claude, hq, curl,
# ssh, zellij and agents-dropdown, a temp runtime dir and HOME, and sleeping
# processes standing in for the sessions.
set -euo pipefail
board=$(dirname "$(realpath "$0")")/agent-board
T=$(mktemp -d)
pids=()
trap 'tmux -f /dev/null -S "$T/tmux.sock" kill-server 2>/dev/null; kill "${pids[@]}" 2>/dev/null; rm -r "$T"' EXIT
mkdir -p "$T/bin" "$T/run" "$T/home/.config/hypr/bin" "$T/home/.local"
ln -s "$T/bin" "$T/home/.local/bin" # first on the PATH the hq script sets

ZELLIJ_SESSION_NAME=agents ZELLIJ_PANE_ID=3 sleep 60 &
direct=$! pids+=($!)
printf 'sleep 60\n' >"$T/attach" # run by `bash attach`, so the process reads `claude attach 0000bbbb`
(cd "$T" && ZELLIJ_SESSION_NAME=agents ZELLIJ_PANE_ID=4 exec -a claude bash attach 0000bbbb) &
view=$! pids+=($!)
(cd "$T" && ZELLIJ_SESSION_NAME=agents ZELLIJ_PANE_ID=5 exec -a claude bash attach 0000dddd) &
laneview=$! pids+=($!)
ZELLIJ_SESSION_NAME=work ZELLIJ_PANE_ID=1 sleep 60 &
other=$! pids+=($!)
sleep 0.5 # until all three have exec'd

# pneuma: the super-O runs in tab 3 of agents, two hq lanes in the background (one
# blocked), and the user's own sessions: a background one and a blocked one in work.
cat >"$T/bin/claude" <<EOF
#!/bin/bash
echo 'mise ~/.config/mise/config.toml tools: claude'
cat <<'JSON'
[{"kind": "interactive", "pid": $direct, "sessionId": "0000aaaa-0000-0000-0000-000000000000", "name": "direct", "cwd": "/tmp", "startedAt": 1797000000000, "status": "busy"},
 {"kind": "interactive", "pid": $view, "sessionId": "0000bbbb-0000-0000-0000-000000000000", "name": "background", "cwd": "/tmp", "startedAt": 1797000000000, "status": "idle"},
 {"kind": "background", "pid": null, "id": "0000bbbb", "sessionId": "0000bbbb-0000-0000-0000-000000000000", "name": "background", "cwd": "/tmp", "startedAt": 1797000000000, "status": "idle", "state": "idle"},
 {"kind": "interactive", "pid": $other, "sessionId": "0000cccc-0000-0000-0000-000000000000", "name": "elsewhere", "cwd": "/tmp", "startedAt": 1797000000000, "status": "idle", "state": "blocked"},
 {"kind": "interactive", "pid": $laneview, "sessionId": "0000dddd-0000-0000-0000-000000000000", "name": "LANE-1", "cwd": "/tmp", "startedAt": 1797000000000, "status": "idle"},
 {"kind": "background", "pid": null, "id": "0000dddd", "sessionId": "0000dddd-0000-0000-0000-000000000000", "name": "LANE-1", "cwd": "/tmp", "startedAt": 1797000000000, "status": "idle", "state": "blocked"},
 {"kind": "background", "pid": null, "id": "0000eeee", "sessionId": "0000eeee-0000-0000-0000-000000000000", "name": "LANE-2", "cwd": "/tmp", "startedAt": 1797000000000, "status": "busy", "state": "working"}]
JSON
EOF
printf 'super-O: pneuma-O (0000aaaa)\n  LANE-1 (0000dddd) idle\n  LANE-2 (0000eeee) busy\n' >"$T/tree"
printf '#!/bin/bash\ncat %s/tree\n' "$T" >"$T/bin/hq"
recent=$(date -u -d '-10 min' +%FT%TZ)
cat >"$T/bin/curl" <<EOF
#!/bin/bash
cat >/dev/null
cat <<'JSON'
{"sessions": [{"shortId": "0000aaaa", "name": "pneuma-O", "state": "working"},
 {"shortId": "0000dddd", "name": "LANE-1", "state": "input", "waitingFor": "approve"},
 {"shortId": "0000eeee", "name": "LANE-2", "state": "working"},
 {"shortId": "0000ffff", "name": "LANE-0", "state": "failed", "since": "$recent"},
 {"shortId": "00001111", "name": "LANE-OLD", "state": "failed", "since": "2026-12-01T00:00:00Z"},
 {"shortId": "00002222", "name": "DONE-1", "state": "done"}]}
JSON
EOF
# r2d2: a super-O, a sub-O with a worker, an exited parent with a worker, a direct
# worker, a failed session and a live one hq does not list. No times, so its rows
# are the same bytes on every run.
cat >"$T/r2d2.json" <<'JSON'
{"tree": "super-O: r2-O (1111aaaa)\n  O-SUB (1111bbbb) alive\n    W-1 (1111cccc) busy\n  O-GONE exited\n    W-2 (1111dddd) idle\n  W-3 (1111eeee) idle",
 "panes": {"1111eeee": {"zsession": "main", "pane": 2, "busy": true}},
 "agents": [{"id": "1111eeee", "name": "W-3", "status": "busy"}, {"id": "11112222", "name": "own", "cwd": "/home/x", "status": "idle", "state": "blocked"}],
 "sessions": [{"shortId": "1111aaaa", "name": "r2-O", "state": "working"}, {"shortId": "1111cccc", "name": "W-1", "state": "prompt", "waiting": "allow Bash"},
  {"shortId": "1111ffff", "name": "W-F", "state": "failed", "cwd": "/x/orch_jobs/O-SUB/lane"}]}
JSON
printf '#!/bin/bash\ncat %s/r2d2.json\n' "$T" >"$T/bin/ssh"
printf '#!/bin/bash\necho "$*" >>%s/zellij.log\nif [[ $* == *list-panes* ]]; then echo %s; fi\n' "$T" "'[{\"id\": 3, \"is_plugin\": false, \"tab_id\": 7}]'" >"$T/bin/zellij"
printf '#!/bin/bash\necho "$*" >>%s/dropdown.log\n' "$T" >"$T/home/.config/hypr/bin/agents-dropdown"
chmod +x "$T/bin/"* "$T/home/.config/hypr/bin/agents-dropdown"
export PATH=$T/bin:$PATH XDG_RUNTIME_DIR=$T/run HOME=$T/home

fail=0
check() { if [[ $2 == "$3" ]]; then echo "ok   $1"; else printf 'FAIL %s\n  got:  %s\n  want: %s\n' "$1" "$2" "$3"; fail=1; fi; }
rows() { "$board" rows | sed 's/\x1b\[[0-9;]*m//g'; }
S=$T/run/agent-board/sessions.json

"$board" fetch
check "a session in a tab of agents is a row; the claude attach view there is not" \
  "$(jq -c '[.[] | select(.host == "pneuma") | .key] | sort' "$S")" \
  '["pneuma/00001111","pneuma/0000bbbb","pneuma/0000dddd","pneuma/0000eeee","pneuma/0000ffff","pneuma/agents/3","pneuma/work/1"]'
check "pneuma's super-O is SUPER, its lanes WORK under it, drawn with tree lines" \
  "$(rows | awk -F'\t' '$1 ~ /^pneuma\// && $4 ~ /(SUPER|WORK)/ { print $1, $2, ($4 ~ /SUPER/ ? "SUPER" : "WORK"), ($4 ~ /├─/ ? "├─" : $4 ~ /└─/ ? "└─" : "-") }')" \
  "pneuma/00001111 LANE-OLD WORK -
pneuma/agents/3 pneuma-O SUPER -
pneuma/0000dddd LANE-1 WORK ├─
pneuma/0000eeee LANE-2 WORK └─
pneuma/0000ffff LANE-0 WORK -"
check "an hq lane open in a claude attach tab takes no pane from that view, so open attaches as before" \
  "$(jq -r '.[] | select(.key == "pneuma/0000dddd") | .zsession // "none"' "$S")" none
check "a failed pneuma session is listed as r2d2's are: in its section, or with the old ones after a day" \
  "$(rows | awk -F'\t' '/^hdr\// { g = $2 } $2 ~ /^(LANE-0|LANE-OLD|W-F)$/ { print g, $2, $3 }')" \
  "r2d2 W-F failed
Waiting over a day, or stale LANE-OLD old
pneuma LANE-0 failed"
check "a blocked session, hq's or the user's own, needs the user" \
  "$(jq -r '.[] | select(.key | IN("pneuma/0000dddd", "pneuma/work/1")) | "\(.key) \(.state)"' "$S")" \
  "pneuma/0000dddd needs
pneuma/work/1 needs"
check "the user's own sessions hq does not know stay local rows" \
  "$(jq -r '.[] | select(.role == "local") | "\(.key) \(.name)"' "$S")" \
  "pneuma/0000bbbb background
pneuma/work/1 elsewhere"
check "r2d2's rows are the bytes they were" "$("$board" rows | grep '^r2d2/' | sha256sum)" "399e370fe890df5153fc6fabbb4bbe853dc6bf3da9332dbae7fc0ce48d96896c  -" # from the board at e16ba06

printf '  pneuma-O (0000aaaa) alive\n' >>"$T/tree" # an hq that lists the super-O under itself
timeout 20 "$board" fetch
check "an hq that lists the super-O under itself neither hangs the board nor makes it its own sub-O" \
  "$(timeout 20 "$board" rows | grep -c '^pneuma/agents/3' || true) $(jq -c '[.[] | select(.key == .parent)]' "$S")" "1 []"

"$board" open pneuma/agents/3 direct
check "opening it shows its tab and pane in agents" "$(<"$T/zellij.log")" "-s agents action list-panes --all --json
-s agents action go-to-tab-by-id 7
-s agents action focus-pane-id terminal_3"
check "and shows the drop-down" "$(<"$T/dropdown.log")" show

# Names come from hq, claude agents and r2d2's data. Return on a row whose name holds
# `)`, `+`, a quote or `$(`, pressed in the board's own fzf in a private tmux, opens that
# row with the name as given and runs no other fzf action or shell command.
cat >"$T/bin/zellij" <<EOF
#!/bin/bash
echo "\$*" >>$T/zellij.log
if [[ \$* == *list-clients* ]]; then printf 'CLIENT\n1\n'; fi
EOF
names=("x)+execute(touch $T/injected)+change-header(y" "x'y" 'x"y' "\$(touch $T/injected)")
jq -n '{tree: "super-O: none alive", sessions: [], agents: [$ARGS.positional | to_entries[] | {id: "2222000\(.key)", name: .value}]}' \
  --args "${names[@]}" >"$T/r2d2.json"
"$board" fetch
: >"$T/zellij.log"
tm() { tmux -f /dev/null -S "$T/tmux.sock" "$@"; }
tm new-session -d -s b -x 200 -y 50 -e ZELLIJ=0 "$board </dev/null"
for _ in {1..100}; do tm capture-pane -p -t b | grep -q 22220000 && break; sleep 0.1; done
want= p=1
for i in "${!names[@]}"; do
  at=$("$board" rows | awk -F'\t' -v k="r2d2/2222000$i" '$1 == k { print NR }')
  while ((p < at)); do tm send-keys -t b j; p=$((p + 1)); done
  while ((p > at)); do tm send-keys -t b k; p=$((p - 1)); done
  tm send-keys -t b Enter
  for _ in {1..50}; do (($(grep -c new-tab "$T/zellij.log") > i)) && break; sleep 0.1; done
  want+="${names[i]:0:24} 2222000$i"$'\n'
done
got=$(sed -n 's/.*new-tab --close-on-exit -n \(.*\) -- .*claude attach \(.*\)$/\1 \2/p' "$T/zellij.log")
[[ -e $T/injected ]] && got+=$'\nan action from a name ran'
check "Return on a row whose name holds ) + a quote or \$( opens it with that name and runs nothing else" \
  "$got" "${want%$'\n'}"

printf '#!/bin/bash\necho "ssh: connect to host r2d2: No route to host" >&2\nexit 255\n' >"$T/bin/ssh"
export XDG_RUNTIME_DIR=$T/run2
check "a board that never reached r2d2 loads pneuma's rows and says r2d2 is unreachable" \
  "$("$board" fetch 2>&1 || echo "fetch failed"; rows | awk -F'\t' '/^hdr\// { print $2 }'; "$board" header | sed 's/\x1b\[[0-9;]*m//g' | grep r2d2)" \
  "Waiting over a day, or stale
pneuma
r2d2 unreachable. Showing pneuma only."
exit "$fail"
