#!/bin/bash
# queue.sh with two hosts against two real hq dashboards, r2d2's and pneuma's,
# each on its own temp state and token: each host's calls reach its own server
# only, every card and run carries its host, a bad host exits 12, the caches are
# separate, and without the test overrides queue.sh reads the default URL and
# token file (in a private network namespace, with a temp HOME).
source "$(dirname "$0")/lib.sh"
real r2d2
real pneuma
seed r2d2 r2d2.json
seed pneuma pneuma.json
open_ids() { jq -c '[.open[].id]'; }
states() { local f; for f in "${STORE[$1]}"/u*.json; do printf '%s:%s ' "$(basename "$f" .json)" "$(jq -r .status "$f")"; done; }
echo "## Two hosts: queue.sh against real dashboards (r2d2 ${URL[r2d2]}, pneuma ${URL[pneuma]})"

echo "## 1. bad host"
before="$(states r2d2)| $(states pneuma)"
for args in "foo poll" "poll" "R2D2 poll" "r2d2x poll" "" "pneuma open" "r2d2 open"; do
  q $args >/dev/null 2>&1 </dev/null # split on purpose: "" is no argument at all
  check "queue.sh $args exits 12" "$?" 12
done
q foo post reject u3003 >/dev/null 2>&1
check "queue.sh foo post reject exits 12" "$?" 12
check "no card changed on either server" "$(states r2d2)| $(states pneuma)" "$before"

echo "## 2. poll: each host's own server, every card and run stamped with the host"
o1=$(q r2d2 poll)
rc1=$?
o2=$(q pneuma poll)
rc2=$?
check "r2d2 poll exit 0" "$rc1" 0
check "pneuma poll exit 0" "$rc2" 0
check "r2d2: its open cards, oldest first" "$(open_ids <<<"$o1")" '["u3001","u3002","u3003","u3004","u3005","u3006"]'
check "pneuma: its open cards, oldest first" "$(open_ids <<<"$o2")" '["u3003","u3001","u3010"]'
check "pneuma: its runs, running first, then newest; one ended 25 h ago left out" "$(jq -c '[.runs[] | .id + ":" + .status]' <<<"$o2")" '["u7001:approved","u7002:done","u7003:failed"]'
check "the same id is a different card on each host" "$(jq -r '.open[] | select(.id=="u3001") | .title' <<<"$o1") / $(jq -r '.open[] | select(.id=="u3001") | .title' <<<"$o2")" "Pick a colour for the sample plot / Name the laptop demo"
check "r2d2: every card has host r2d2" "$(jq -c '[.open[].host] | unique' <<<"$o1") $(jq '.open | length' <<<"$o1")" '["r2d2"] 6'
check "pneuma: every card and run has host pneuma" "$(jq -c '[.open[].host, .runs[].host] | unique' <<<"$o2") $(jq '[.open[], .runs[]] | length' <<<"$o2")" '["pneuma"] 6'
check "a server-side host (u3010 says r2d2) is overwritten" "$(jq -r '.open[] | select(.id=="u3010") | .host' <<<"$o2")" pneuma
check "each server checks its own token (r2d2's token at pneuma's server: exit 11)" \
  "$(env HOME="$T/home" XDG_RUNTIME_DIR="$T/run" QUEUE_TEST_URL_pneuma="${URL[pneuma]}" QUEUE_TEST_TOKEN_FILE_pneuma="${TOKEN[r2d2]}" "$PLUGIN/queue.sh" pneuma poll >/dev/null 2>&1; echo $?)" 11

echo "## 3. caches are separate"
o1=$(q r2d2 poll)
o2=$(q pneuma poll)
C=$T/run/pneuma-queue-test
check "poll-r2d2.json holds r2d2's last poll" "$(cmp -s <(printf '%s\n' "$o1") "$C/poll-r2d2.json" && echo same)" same
check "poll-pneuma.json holds pneuma's last poll" "$(cmp -s <(printf '%s\n' "$o2") "$C/poll-pneuma.json" && echo same)" same
check "r2d2 cached = r2d2's poll" "$(q r2d2 cached | cmp -s - <(printf '%s\n' "$o1") && echo same)" same
check "pneuma cached = pneuma's poll" "$(q pneuma cached | cmp -s - <(printf '%s\n' "$o2") && echo same)" same
stop pneuma
q pneuma poll >/dev/null 2>"$T/err"
rc=$?
check "pneuma's server stopped: pneuma poll exits 11 ($(tail -1 "$T/err"))" "$rc" 11
check "pneuma cached still its last good poll" "$(q pneuma cached | cmp -s - <(printf '%s\n' "$o2") && echo same)" same
check "r2d2 poll unaffected" "$(q r2d2 poll | open_ids)" '["u3001","u3002","u3003","u3004","u3005","u3006"]'
real pneuma
seed pneuma pneuma.json

echo "## 4. posts reach their own host's server only"
out=$(q pneuma post reject u3003)
check "pneuma reject u3003: exit 0, rejected on pneuma's server" "$? $out $(status pneuma u3003)" '0 {"status": "rejected"} rejected'
check "  and still open on r2d2's" "$(status r2d2 u3003)" open
out=$(q r2d2 post reject u3003)
check "r2d2 reject u3003: exit 0, rejected on r2d2's server" "$? $out $(status r2d2 u3003)" '0 {"status": "rejected"} rejected'
out=$(q pneuma post answer u3001 <<<'{"option":"Ember (recommended)","text":""}')
check "pneuma answer u3001 with pneuma's option: answered there" "$? $out $(jq -r '.status + " " + .answer.option' "${STORE[pneuma]}/u3001.json")" '0 {"status": "answered"} answered Ember (recommended)'
check "  and still open on r2d2's" "$(status r2d2 u3001)" open
out=$(q pneuma post run u3010 "$(sha r2d2.json u3003)")
check "pneuma run with another card's sha: exit 10, the server's error" "$? $out" '10 {"error":"command changed since it was shown"}'
out=$(q pneuma post run u3010 "$(sha pneuma.json u3010)")
check "pneuma run u3010: 202, started on pneuma's server" "$? $out $(grep -c '"event": "started", "id": "u3010"' "${STORE[pneuma]}/audit.jsonl")" '0 {"status": "approved"} 1'
for _ in $(seq 50); do [[ $(status pneuma u3010) != approved ]] && break; sleep 0.1; done
check "  it ended without starting (its cwd does not exist here)" "$(jq -c '[.status, .result.rc]' "${STORE[pneuma]}/u3010.json")" '["failed",null]'
out=$(q r2d2 post answer u3001 <<<'{"option":"Teal (recommended)","text":""}')
check "r2d2 answer u3001 with r2d2's option: answered there" "$? $out $(jq -r '.status + " " + .answer.option' "${STORE[r2d2]}/u3001.json")" '0 {"status": "answered"} answered Teal (recommended)'

echo "## 5. web opens each host's page"
q r2d2 web
q pneuma web
check "r2d2 web, then pneuma web" "$(tr '\n' '|' <"$T/web.log")" "http://127.0.0.1:8765/queue|http://127.0.0.1:8766/queue|"

echo "## 6. the override applies per host"
seed pneuma pneuma.json
check "only the pneuma override set: pneuma poll reaches its server" \
  "$(env HOME="$T/home" XDG_RUNTIME_DIR="$T/run" QUEUE_TEST_URL_pneuma="${URL[pneuma]}" QUEUE_TEST_TOKEN_FILE_pneuma="${TOKEN[pneuma]}" timeout 40 "$PLUGIN/queue.sh" pneuma poll | open_ids)" '["u3003","u3001","u3010"]'

# isolated <host> <port> <env args...>: queue.sh <host> poll with no test
# override, so it takes its real branch, in a private network namespace (no
# network, its own loopback) where a real dashboard listens on <port>, with
# its state, token and queue.sh's HOME under $T/ns. r2d2's branch reaches it
# through an ssh stub that runs the remote script locally.
NS=$T/ns
mkdir -p "$NS/home/.local/bin"
printf '#!/bin/bash\n# Test stub for ssh: ignores the options and host, runs the remote command here.\nexec bash -s\n' >"$NS/home/.local/bin/ssh"
chmod +x "$NS/home/.local/bin/ssh"
[[ $(env PATH="$NS/home/.local/bin:$PATH" bash -c 'command -v ssh') == "$NS/home/.local/bin/ssh" ]] || { echo "ABORT: the ssh stub is not first on PATH"; exit 1; }
isolated() {
  timeout 60 unshare -rn bash -c '
    ns=$1 host=$2 port=$3 tests=$4 plugin=$5; shift 5
    ip link set lo up
    (exec 3<>/dev/tcp/127.0.0.1/$port) 2>/dev/null && { echo "ABORT: port $port already open"; exit 1; }
    XDG_STATE_HOME=$ns/home/.local/state HQ_STATE_DIR=$ns/home/.local/state/hq HQ_CLAUDE_BIN=false \
      "$HOME/.local/bin/hq" dash serve --port "$port" >"$ns/server.log" 2>&1 </dev/null &
    srv=$!
    trap "kill $srv 2>/dev/null" EXIT
    trap "exit 1" TERM
    for _ in $(seq 100); do grep -q "^http://" "$ns/server.log" && break; sleep 0.1; done
    python3 -I "$tests/fixture.py" store "$tests/fixtures/pneuma.json" "$ns/home/.local/state/hq-dash/queue"
    out=$(env -u QUEUE_TEST_URL_$host -u QUEUE_TEST_TOKEN_FILE_$host HOME="$ns/home" XDG_RUNTIME_DIR="$ns/run" "$@" \
      timeout 40 "$plugin/queue.sh" "$host" poll 2>"$ns/err")
    rc=$?
    kill $srv && wait $srv
    trap - EXIT
    echo "$(jq -c "[.open[].id]" <<<"$out" 2>/dev/null) rc $rc $(tail -1 "$ns/err")"' _ "$NS" "$@" 2>&1
}

echo "## 7. pneuma's own call ignores an exported TOKEN"
check "no TOKEN in the environment: reaches the namespace's dashboard" "$(isolated pneuma 8766 "$TESTS" "$PLUGIN" env)" '["u3003","u3001","u3010"] rc 0 '
check "TOKEN=/nonexistent exported: still reads the token file" "$(isolated pneuma 8766 "$TESTS" "$PLUGIN" env TOKEN=/nonexistent)" '["u3003","u3001","u3010"] rc 0 '

echo "## 8. r2d2's remote call ignores a URL or TOKEN exported on r2d2"
check "nothing exported: reaches the dashboard through the ssh stub" "$(isolated r2d2 8765 "$TESTS" "$PLUGIN" env)" '["u3003","u3001","u3010"] rc 0 '
check "URL and TOKEN exported on r2d2: still the default URL and token file" "$(isolated r2d2 8765 "$TESTS" "$PLUGIN" env URL=http://127.0.0.1:9 TOKEN=/nonexistent)" '["u3003","u3001","u3010"] rc 0 '
finish "two hosts (queue.sh)"
