# Shared by the panel suites (source me; run.sh sets W, NEST, NSIG and PLUGIN).
# r2d2's fake is $W/fake on 18765, pneuma's $W/fake2 on 18766; the harness
# quickshell runs in the nested compositor with both hosts pointed at them.
S=${W:?run the suites through run.sh}
H=$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")" && pwd)
Q=$W/omarchy/shell
R=$W/results.md
P=$S/fake2
# selectedId is host/id; an r2d2 key reads as its bare id, as the single-host tests expect.
st() { $H/ipc.sh state | python3 -c "import json,sys; d=json.load(sys.stdin); v=d.get('$1'); print(v[5:] if '$1' == 'selectedId' and isinstance(v, str) and v.startswith('r2d2/') else v)"; }
hst() { $H/ipc.sh hostState "$1" | python3 -c "import json,sys; d=json.load(sys.stdin); print(d.get('$2'))"; }
k() { $H/key.sh "$@"; }
mode() { echo "$1" > $S/fake/mode; }
load() { curl -s -m 5 "http://127.0.0.1:18765/ctl/load?f=$1" >/dev/null; }
npost() { grep -c . $S/fake/posts.log; }
mark() { MARK=$(npost); }
since() { tail -n +$((MARK + 1)) $S/fake/posts.log; }
log() { echo "$*" | tee -a $R; }
check() { # check <desc> <actual> <expected>
  if [[ "$2" == "$3" ]]; then log "  PASS  $1 ($2)"; else log "  FAIL  $1 (got '$2', want '$3')"; fi; }
# refake <fixture|stop> [r2d2|pneuma]: (re)starts one fake on its port, or stops it.
refake() {
  local dir=$S/fake port=18765
  [[ ${2:-r2d2} == pneuma ]] && dir=$P port=18766
  [[ -f $dir/pid ]] && kill "$(cat "$dir/pid")" 2>/dev/null && rm "$dir/pid"
  [[ $1 == stop ]] && { sleep 0.3; return; }
  setsid python3 -I "$H/../fake_queue.py" "$dir" "$port" >"$dir/server.log" 2>&1 </dev/null &
  echo $! >"$dir/pid"
  for _ in $(seq 50); do grep -q '^http://' "$dir/server.log" && break; sleep 0.1; done
  curl -s -m 5 "http://127.0.0.1:$port/ctl/load?f=$1" >/dev/null
}
stopq() { [[ -f $W/qs.pid ]] && kill "$(cat "$W/qs.pid")" 2>/dev/null && rm "$W/qs.pid"; }
restart() {
  stopq; sleep 0.5
  env -u DISPLAY WAYLAND_DISPLAY="$NEST" HYPRLAND_INSTANCE_SIGNATURE="$NSIG" \
    QUEUE_TEST_URL=http://127.0.0.1:18765 QUEUE_TEST_TOKEN_FILE=$S/fake/token \
    QUEUE_TEST_URL_r2d2=http://127.0.0.1:18765 QUEUE_TEST_TOKEN_FILE_r2d2=$S/fake/token \
    QUEUE_TEST_URL_pneuma=http://127.0.0.1:18766 QUEUE_TEST_TOKEN_FILE_pneuma=$P/token \
    HOME=$W/home PATH=$W/home/.local/bin:$PATH QTEST_PLUGIN="$PLUGIN" QTEST_OUTPUT=QLAPTOP \
    setsid quickshell -p "$Q" >>$W/logs/harness.log 2>&1 </dev/null &
  echo $! >"$W/qs.pid"
  for _ in $(seq 40); do [[ $(st loaded 2>/dev/null) == True ]] && break; sleep 0.25; done
}
openp() { $H/ipc.sh open; for _ in $(seq 20); do [[ $($H/ipc.sh focus) == true ]] && break; sleep 0.1; done; }
# sel <host/id or id>: a bare id is r2d2's.
sel() { local key=$1; [[ $key == */* ]] || key=r2d2/$key; [[ $($H/ipc.sh select "$key") == ok ]] || log "  FAIL  select $key: not on the list"; sleep 0.15; }
# vclick <x> <y> [click|middle|move|wheel <dy>]: a pointer event on the nested output (logical 1536x960).
vclick() { WAYLAND_DISPLAY=$NEST VCLICK_LW=1536 VCLICK_LH=960 $W/vclick QLAPTOP "$@"; }
click() { # click <button text>
  local xy; xy=$($H/ipc.sh where "$1"); [[ $xy == none ]] && { echo "no '$1' on screen"; return 1; }
  vclick $xy click; sleep 0.3; }
# dbl <label>: a double click on the item showing that text.
dbl() { local xy; xy=$($H/ipc.sh where "$1"); vclick $xy click; sleep 0.1; vclick $xy click; sleep 0.5; }
qlog() { WAYLAND_DISPLAY=$NEST qs log -p $Q 2>/dev/null | grep -E "WARN|ERROR|TypeError|ReferenceError" | grep -v "portal\|qt.qpa" ; }
# text <prefix>: the first shown text that starts with it, "none" without one.
text() { $H/ipc.sh textInfo "$1" | python3 -c 'import json,sys; s=sys.stdin.read().strip(); print("none" if s == "none" else json.loads(s)["text"])'; }
# like <regex> <text>: "yes" when the whole text matches, else "no: <text>".
like() { python3 -c 'import re,sys; print("yes" if re.fullmatch(sys.argv[1], sys.argv[2]) else "no: " + sys.argv[2])' "$1" "$2"; }
# dayclock <time>: as QueueView.dayClock writes it: HH:MM, after MM-DD when not today, after YYYY-MM-DD when not this year.
dayclock() { python3 -c '
import datetime, sys
t = datetime.datetime.fromisoformat(sys.argv[1]).astimezone()
n = datetime.datetime.now().astimezone()
print(("" if t.date() == n.date() else t.strftime("%m-%d " if t.year == n.year else "%Y-%m-%d ")) + t.strftime("%H:%M"))' "$1"; }
# The empty state's word in the panel's current look.
idleword() { [[ $($H/ipc.sh theme | python3 -c 'import json,sys; print(json.load(sys.stdin).get("panel"))') == True ]] && echo STANDBY || echo 'NOTHING TO DECIDE'; }
pmode() { echo "$1" > $P/mode; }
pload() { curl -s -m 5 "http://127.0.0.1:18766/ctl/load?f=$1" >/dev/null; }
pnpost() { grep -c . $P/posts.log; }
pmark() { PMARK=$(pnpost); }
psince() { tail -n +$((PMARK + 1)) $P/posts.log; }
# Aborts unless the harness has every test override (per host and the old
# pair) and both ports are this run's fakes, so no test reaches a real queue.
guard() {
  local henv v dir
  [[ -f $W/qs.pid ]] || { echo "ABORT: no harness"; exit 1; }
  henv=$(tr '\0' '\n' </proc/$(cat $W/qs.pid)/environ)
  for v in QUEUE_TEST_URL=http://127.0.0.1:18765 QUEUE_TEST_TOKEN_FILE=$S/fake/token \
    QUEUE_TEST_URL_r2d2=http://127.0.0.1:18765 QUEUE_TEST_TOKEN_FILE_r2d2=$S/fake/token \
    QUEUE_TEST_URL_pneuma=http://127.0.0.1:18766 QUEUE_TEST_TOKEN_FILE_pneuma=$P/token HOME=$W/home; do
    grep -qxF "$v" <<<"$henv" || { echo "ABORT: harness lacks $v"; exit 1; }
  done
  for dir in $S/fake $P; do
    tr "\\0" " " </proc/$(cat $dir/pid)/cmdline 2>/dev/null | grep -q "fake_queue.py $dir " || { echo "ABORT: $dir's fake is not running"; exit 1; }
  done
}
# pfirst: pneuma's sample sessions listed, alone, before a suite loads both
# hosts'. The sessions view selects the first row of the first list to arrive
# and keeps it when the other's comes; pneuma's first row leads the merged
# list, so the selection starts there whichever host's poll ends first.
pfirst() {
  mode ok; pmode ok; load fixture_empty.json; pload fixture_sessions_pneuma.json; $H/ipc.sh refresh
  for _ in $(seq 60); do [[ $($H/ipc.sh sessions | jq '.names | length') == 2 ]] && break; sleep 0.25; done
}
