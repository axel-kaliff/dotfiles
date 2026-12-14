#!/bin/bash
# What stays private: a canary in an answer's second line, and another in a
# session's ask and answer title and a card's title and body, show in no
# desktop notice and no stderr of poll or answer, and the answer's lands in no
# file under the cache dir; a message's canaries show in no stderr of post send
# or poll and no notice, and in the cache only the one in its first 200
# characters, as its title; no file of the plugin's tree holds a session UUID
# other than the fixtures' made-up ones, or a path under someone's home directory.
source "$(dirname "$0")/lib.sh"
fake r2d2
seed r2d2 sessions.json
SAID=canary-ask-3f9e1c ANSWERED=canary-answer-8b2d47
K1=00000000-0000-4000-8000-000000000001
vary r2d2 sessions.json --arg c "$SAID" '.sessions[1].ask += " " + $c | .sessions[0].answer.title += " " + $c
  | .items[0].title += " " + $c | .items[0].body += " " + $c'
answer_file r2d2 $K1 "Sample answer title"$'\n'"The second line, $ANSWERED."
echo "## Privacy: queue.sh against the fake (${URL[r2d2]})"

leaks() { grep -c -e "$SAID" -e "$ANSWERED" "$@"; }
# A file of the last reply's keys already there, so the cards are announced too
# (the first poll after a boot records them without a notice).
mkdir -p "$T/run/pneuma-queue-test" && echo '[]' >"$T/run/pneuma-queue-test/notified-r2d2.json"
o=$(q r2d2 poll 2>"$T/err")
check "poll: exit 0, the ask canary in its reply" "$? $(grep -c "$SAID" <<<"$o")" "0 1"
check "  its stderr holds neither canary" "$(leaks "$T/err")" 0
check "  its six notices hold neither" "$(grep -c . "$T/notify.log") $(leaks "$T/notify.log")" "6 0"
check "  no file under the cache dir holds the answer's" "$(grep -rl "$ANSWERED" "$T/run" | wc -l)" 0
o=$(q r2d2 answer $K1 2>"$T/err")
check "answer: exit 0, the answer canary in its reply" "$? $(grep -c "$ANSWERED" <<<"$o")" "0 1"
check "  its stderr holds neither canary" "$(leaks "$T/err")" 0
check "  no file under the cache dir holds the answer's" "$(grep -rl "$ANSWERED" "$T/run" | wc -l)" 0

# A message with one canary in its first 200 characters, the title the poll
# reply may carry, and one past them.
NEAR=canary-near-27c4e1 FAR=canary-far-90b3d2
MESSAGE="Sample message, $NEAR. $(printf 'x%.0s' $(seq 200)) $FAR."
o=$(q r2d2 post send $K1 <<<"$(jq -cn --arg text "$MESSAGE" '{id: "00000000-0000-4000-8000-00000000a001", text: $text}')" 2>"$T/err")
check "post send: exit 0, its stderr holds neither message canary" "$? $(grep -c -e $NEAR -e $FAR "$T/err")" "0 0"
check "  no file under the cache dir holds either" "$(grep -rl -e $NEAR -e $FAR "$T/run" | wc -l)" 0
n=$(grep -c . "$T/notify.log")
o=$(q r2d2 poll 2>"$T/err")
check "poll: the message's first 200 characters as its title" "$? $(jq -r --arg m "$MESSAGE" '.sessions[0].sent.title == $m[:200]' <<<"$o")" "0 true"
check "  its stderr and notices hold neither canary" "$(grep -c -e $NEAR -e $FAR "$T/err") $(tail -n +$((n + 1)) "$T/notify.log" | grep -c -e $NEAR -e $FAR)" "0 0"
check "  the cache holds the near one in that title only, the far one nowhere" \
  "$(jq -c 'del(.sessions[].sent.title)' "$T/run/pneuma-queue-test/poll-r2d2.json" | grep -c $NEAR) $(grep -rl $FAR "$T/run" | wc -l)" "0 0"

echo "## The plugin's files (tracked, and new ones not ignored)"
# tree <pattern>: its matches in those files; when git cannot list them, a line
# saying so, which fails both checks below.
tree() {
  git -C "$PLUGIN" ls-files -z --cached --others --exclude-standard | (cd "$PLUGIN" && xargs -0 grep -HnoIE "$@")
  ((PIPESTATUS[0] == 0)) || echo "git could not list the plugin's files"
}
check "no UUID but 00000000-0000-4000-8000-<12 hex>" \
  "$(tree '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}' | grep -viE ':00000000-0000-4000-8000-[0-9a-f]{12}$')" ""
check "no path under a home directory (Homebrew's /home/linuxbrew aside)" \
  "$(tree '(^|[^A-Za-z0-9_}$.-])(/var/home|/home|/Users)/[A-Za-z0-9._-]+' | grep -v '/home/linuxbrew$')" ""
finish "privacy"
