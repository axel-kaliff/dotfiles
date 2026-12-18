# Shared by the suites (source me): real hq dashboards on temp state and a temp
# HOME, the fake for fault states, queue.sh pointed at them, and checks. Every
# server started here listens on 127.0.0.1, on a port the kernel picks, and is
# killed by its PID when the suite exits; none reads or writes the user's queue
# store, token, ledger, Claude login or session state.
set -uo pipefail
TESTS=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PLUGIN=$(dirname "$TESTS")
[[ -x $HOME/.local/bin/hq ]] || { echo "ABORT: these tests start hq's dashboard; $HOME/.local/bin/hq is missing"; exit 1; }
T=$(mktemp -d "${TMPDIR:-/tmp}/pneuma-queue-tests.XXXXXX") || exit 1
# Per server name: its URL, token file, the dir its fixtures go to, its kind and PID.
declare -A URL TOKEN STORE KIND PID
PIDS=()
PASSES=0 FAILS=0

cleanup() {
  local pid
  for pid in "${PIDS[@]}"; do kill "$pid" 2>/dev/null && wait "$pid" 2>/dev/null; done
  rm -r -- "$T"
}
trap cleanup EXIT

# queue.sh's HOME: its token-file default lands here, and its PATH finds these
# stubs first: xdg-open logs the URL, ssh refuses (a call meant for r2d2 never
# leaves), omarchy-notification-send logs one line per notice, each argument in brackets.
mkdir -p "$T/home/.local/bin" "$T/run"
printf '#!/bin/sh\necho "$*" >>"%s/web.log"\n' "$T" >"$T/home/.local/bin/xdg-open"
printf '#!/bin/sh\necho "ssh stub: refused" >&2\nexit 255\n' >"$T/home/.local/bin/ssh"
printf '#!/bin/sh\nfor a in "$@"; do printf "[%%s]" "$a"; done >>"%s/notify.log"\necho >>"%s/notify.log"\n' "$T" "$T" >"$T/home/.local/bin/omarchy-notification-send"
chmod +x "$T/home/.local/bin/xdg-open" "$T/home/.local/bin/ssh" "$T/home/.local/bin/omarchy-notification-send"

check() { # check <description> <actual> <expected>
  if [[ $2 == "$3" ]]; then
    PASSES=$((PASSES + 1)); echo "  PASS  $1 ($2)"
  else
    FAILS=$((FAILS + 1)); echo "  FAIL  $1 (got '$2', want '$3')"
  fi
}

# finish <suite>: its last line; exits 1 on any FAIL.
finish() { echo "## end of $1: $PASSES PASS, $FAILS FAIL"; exit $((FAILS > 0)); }

# listening <log>: the URL a server printed once it listens.
listening() {
  local url
  for _ in $(seq 100); do
    url=$(grep -m1 -oE '^http://127\.0\.0\.1:[0-9]+' "$1") && { echo "$url"; return; }
    sleep 0.1
  done
  return 1
}

# started <name> <dir>: records the server started last; aborts if it did not
# listen, or listens on a live dashboard's port.
started() {
  local url
  PIDS+=("$!"); PID[$1]=$!
  url=$(listening "$2/server.log") || { echo "ABORT: $1 did not start"; cat "$2/server.log"; exit 1; }
  [[ ${url##*:} != 876[56] ]] || { echo "ABORT: $1 is on a live dashboard port"; exit 1; }
  URL[$1]=$url
}

# hq_code: the paths under HOME the installed hq runs from, one a line, read
# from its wrapper and never by running it: the code dir of a wrapper that runs
# "$HOME/<code>/bin/hq", or the $HOME/<file>.py a wrapper runs and the
# Path.home() / "<code>" that file puts on sys.path. Fails when neither is found.
hq_code() {
  local w=$HOME/.local/bin/hq py code
  code=$(sed -n 's|.*"\$HOME/\([^"]*\)/bin/hq".*|\1|p' "$w")
  [[ -n $code ]] && { echo "$code"; return; }
  py=$(sed -n 's|.*\$HOME/\([^"[:space:]]*\.py\).*|\1|p' "$w")
  [[ -n $py && -f $HOME/$py ]] || return 1
  code=$(sed -n 's|.*sys\.path\.insert(0, str(Path\.home() / "\([^"]*\)")).*|\1|p' "$HOME/$py")
  [[ -n $code ]] || return 1
  printf '%s\n%s\n' "$py" "$code"
}

# real <name> [<rows>]: the installed hq dashboard on the temp state dir
# $T/<name>: its token, queue store and audit under XDG_STATE_HOME, its ledger
# in HQ_STATE_DIR; HQ_CLAUDE_BIN=false keeps its session list from running
# claude, or with <rows> (a file of `claude agents --json` rows) a stub that
# lists them and logs any other call to $T/<name>/claude.log, so a message to
# one of them is never delivered. Its HOME is $T/<name>/home, so its plan-usage
# reader finds no login and asks no usage endpoint, and it reads none of the
# user's session state; the only links there are what the installed hq runs
# from under HOME (hq_code).
real() {
  local dir=$T/$1 links p claude=false hq=$HOME/.local/bin/hq
  links=$(hq_code) || { echo "ABORT: $HOME/.local/bin/hq runs neither \"\$HOME/<code>/bin/hq\" nor a \$HOME/<file>.py that puts Path.home() / \"<code>\" on sys.path"; exit 1; }
  while IFS= read -r p; do
    mkdir -p "$dir/home/$(dirname "$p")"
    ln -sfn "$HOME/$p" "$dir/home/$p"
  done <<<"$links"
  if [[ -n ${2:-} ]]; then
    claude=$dir/claude
    printf '#!/bin/sh\n[ "$1" = agents ] && exec cat %q\necho "$*" >>%q\n' "$2" "$dir/claude.log" >"$claude"
    chmod +x "$claude"
  fi
  HOME=$dir/home XDG_STATE_HOME=$dir/state HQ_STATE_DIR=$dir/state/hq HQ_CLAUDE_BIN=$claude \
    "$hq" dash serve --port 0 >"$dir/server.log" 2>&1 </dev/null &
  started "$1" "$dir"
  KIND[$1]=real TOKEN[$1]=$dir/state/hq-dash/token STORE[$1]=$dir/state/hq-dash/queue
}

# fake <name>: fake_queue.py on the temp state dir $T/<name>, with its own token.
fake() {
  local dir=$T/$1
  mkdir -p "$dir"
  (umask 077 && head -c 32 /dev/urandom | base64 | tr -d '/+=\n' >"$dir/token")
  python3 -I "$TESTS/fake_queue.py" "$dir" >"$dir/server.log" 2>&1 </dev/null &
  started "$1" "$dir"
  KIND[$1]=fake TOKEN[$1]=$dir/token STORE[$1]=$dir
}

# stop <name>: kills that server now.
stop() { kill "${PID[$1]}" && wait "${PID[$1]}" 2>/dev/null; }

# seed <name> <fixture>: that server's queue holds the fixture's cards (fixtures/<fixture>).
seed() {
  if [[ ${KIND[$1]} == real ]]; then
    python3 -I "$TESTS/fixture.py" store "$TESTS/fixtures/$2" "${STORE[$1]}"
  else
    python3 -I "$TESTS/fixture.py" fake "$TESTS/fixtures/$2" "${STORE[$1]}/$2"
    curl -fsS -m 5 -o /dev/null "${URL[$1]}/ctl/load?f=$2"
  fi
}

# vary <name> <fixture> <jq args...>: that fake's queue becomes the fixture, as
# seeded, changed by the jq filter.
vary() {
  jq "${@:3}" "${STORE[$1]}/$2" >"${STORE[$1]}/varied.json" &&
    curl -fsS -m 5 -o /dev/null "${URL[$1]}/ctl/load?f=varied.json"
}

# answer_file <name> <key> <text>: that server holds <text> as session <key>'s
# last answer, in the file hq's Stop hook writes.
answer_file() {
  local dir=$T/$1/answers
  [[ ${KIND[$1]} == real ]] && dir=$T/$1/state/hq/answers
  (umask 077 && mkdir -p "$dir" &&
    jq -n --arg text "$3" '{at: (now | todateiso8601), text: $text, cut: false, context: 61234}' >"$dir/$2.json")
}

# q <host> <args...>: queue.sh with each host's remote half on the server of
# that name, or on a closed port when this suite started none.
q() {
  env HOME="$T/home" XDG_RUNTIME_DIR="$T/run" PATH="$T/home/.local/bin:$PATH" \
    QUEUE_TEST_URL_r2d2="${URL[r2d2]:-http://127.0.0.1:9}" QUEUE_TEST_TOKEN_FILE_r2d2="${TOKEN[r2d2]:-/dev/null}" \
    QUEUE_TEST_URL_pneuma="${URL[pneuma]:-http://127.0.0.1:9}" QUEUE_TEST_TOKEN_FILE_pneuma="${TOKEN[pneuma]:-/dev/null}" \
    timeout 40 "$PLUGIN/queue.sh" "$@"
}

# status <name> <id>: a card's status in a real server's store.
status() { jq -r .status "${STORE[$1]}/$2.json"; }
# sha <fixture> <id>: a card's sha256 in a fixture.
sha() { jq -r --arg id "$2" '.items[] | select(.id == $id) | .sha256' "$TESTS/fixtures/$1"; }
