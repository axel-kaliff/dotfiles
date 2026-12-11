import QtQuick
import Quickshell
import Quickshell.Io

// The open cards of one host's hq queue, its recent runs, sessions and plan
// usage, polled through queue.sh; the three posts that settle a card, one
// session's last answer on request, and a message to a session, its interrupt
// and its cancel. Panel.qml shows them; BarWidget.qml shows
// the count of open cards.
Item {
  id: root
  visible: false

  // r2d2 or pneuma: the queue.sh host.
  property string host
  readonly property string script: Qt.resolvedUrl("queue.sh").toString().replace("file://", "")
  property bool panelOpen: false
  onPanelOpenChanged: if (panelOpen) refresh()

  property var cards: []
  readonly property int count: cards.length
  // Running commands, then those ended in the last 24 h, newest first (queue.sh poll).
  property var runs: []
  // The dashboard's sessions that are live or answered in the last 24 h, each
  // with its host, and its plan usage per account (queue.sh poll).
  property var sessions: []
  property var quota: []
  // Why the dashboard's last session listing failed, "" when it did not; the
  // sessions are then the ones it listed last.
  property string sessionsError: ""
  // The ETag of the reply shown; the next poll sends it, and an unchanged queue
  // comes back as {"unchanged":true}.
  property string etag: ""
  // The answer of fetchAnswer(key): ok and the reply {key, at, text, cut}, or
  // not ok and the reason.
  signal answerFetched(string key, bool ok, var reply)
  // Ids of runs seen running, so that each end is announced once.
  property var watching: ({})
  signal runsEnded(var ended)
  property bool stale: false
  property string reason: ""
  property bool loaded: false
  property int failures: 0
  // When the next poll starts (ms since the epoch; the current one's start while
  // it runs): 5 s after a good poll with the panel open, 20 s closed, and 2, 5,
  // 10, 20, 30, then 60 s after the 1st, 2nd, ... failure in a row.
  property double nextTryAt: 0
  // When a poll last got the queue (ms since the epoch); after a restart, until
  // one does, when one last confirmed the cached view; 0 before either.
  property double lastGoodAt: 0

  // The card being posted, "" when none; one post at a time.
  property string sending: ""
  // What the panel's post in flight came from (accept, answer or reject), for
  // its buttons, and a run's risk, for its herald.
  property string doing: ""
  property string runRisk: ""
  // A post's outcome: ok, the card, the route and the message to show.
  signal posted(bool ok, string id, string route, string message)
  // A refused post's card, once a refresh shows it is no longer open.
  signal settledElsewhere(string id)
  property string refused: ""

  function recIndex(card) {
    var options = card ? card.options : []
    for (var i = 0; i < options.length; i++)
      if (/recommend/i.test(options[i])) return i
    return -1
  }

  function remove(id) {
    cards = cards.filter(function (c) { return c.id !== id })
  }

  function web() { Quickshell.execDetached([script, host, "web"]) }

  function refresh() {
    if (poll.running) return
    nextTryAt = Date.now()
    poll.running = true
  }

  function schedule() {
    timer.interval = failures > 0 ? [2000, 5000, 10000, 20000, 30000, 60000][Math.min(failures, 6) - 1] : panelOpen ? 5000 : 20000
    timer.restart()
    nextTryAt = Date.now() + timer.interval
  }

  function send(route, id, payload, sha) {
    if (sending !== "") return
    sending = id
    postRoute = route
    postPayload = payload
    poster.command = sha ? [script, host, "post", route, id, sha] : [script, host, "post", route, id]
    poster.running = true
  }

  property string postRoute: ""
  property string postPayload: ""

  // The message post in flight (its message id), "" when none: one at a time,
  // apart from the card posts. Its outcome: ok, else the dashboard's reason or
  // that it may not have been sent (a send's same id can go again). The text
  // goes on stdin only.
  property string messaging: ""
  signal messagePosted(string id, bool ok, string message)
  function sendMessage(key, id, text) { postMessage(["send", key], id, JSON.stringify({ id: id, text: text })) }
  function sendNow(id) { postMessage(["now", id], id, "") }
  function sendCancel(id) { postMessage(["cancel", id], id, "") }
  function postMessage(args, id, payload) {
    if (messaging !== "") return
    messaging = id
    messageRoute = args[0]
    messagePayload = payload
    messenger.command = [script, host, "post"].concat(args)
    messenger.running = true
  }
  property string messageRoute: ""
  property string messagePayload: ""

  function applyOpen(text) {
    var next
    try { next = JSON.parse(text) } catch (e) { return false }
    if (!next) return false
    if (next.unchanged !== true) {
      if (!Array.isArray(next.open) || !Array.isArray(next.runs) || !Array.isArray(next.sessions) || !Array.isArray(next.quota)) return false
      cards = next.open
      runs = next.runs
      sessions = next.sessions
      quota = next.quota
      sessionsError = next.sessionsError || ""
      etag = next.etag
      var ended = next.runs.filter(function (r) {
        if (r.status === "approved") { root.watching[r.id] = true; return false }
        if (!root.watching[r.id]) return false
        delete root.watching[r.id]
        return true
      })
      if (ended.length > 0) runsEnded(ended)
    }
    stale = false
    failures = 0
    loaded = true
    if (refused !== "") {
      var gone = !cards.some(function (c) { return c.id === root.refused })
      var id = refused
      refused = ""
      if (gone) settledElsewhere(id)
    }
    return true
  }

  function fail(why) {
    stale = true
    reason = why
    failures++
  }

  // One fetch at a time: a key asked for meanwhile is fetched when it ends.
  property string answerWanted: ""
  function fetchAnswer(key) {
    answerWanted = key
    if (fetcher.running) return
    fetcher.command = [script, host, "answer", key]
    fetcher.running = true
  }

  Process {
    id: fetcher
    stdout: StdioCollector { id: fetchOut }
    stderr: StdioCollector { id: fetchErr }
    onExited: function (code) {
      var key = command[3]
      var reply = null
      try { reply = JSON.parse(fetchOut.text) } catch (e) {}
      if (code === 0 && reply)
        root.answerFetched(key, true, reply)
      else
        root.answerFetched(key, false, code === 10 && reply ? reply.error : fetchErr.text.trim().split("\n").pop() || "queue API error")
      if (root.answerWanted !== key) root.fetchAnswer(root.answerWanted)
    }
  }

  Process {
    id: poll
    command: root.etag !== "" ? [root.script, root.host, "poll", root.etag] : [root.script, root.host, "poll"]
    stdout: StdioCollector { id: pollOut }
    stderr: StdioCollector { id: pollErr }
    onExited: function (code) {
      if (code === 0 && root.applyOpen(pollOut.text))
        root.lastGoodAt = Date.now()
      else
        root.fail(pollErr.text.trim().split("\n").pop() || "queue API error")
      root.schedule()
    }
  }

  // What the last good poll saw, so a restarted shell shows it marked stale
  // rather than an empty queue; it is not a failed poll.
  Process {
    id: cached
    command: [root.script, root.host, "cached"]
    running: true
    stdout: StdioCollector { id: cachedOut }
    onExited: {
      if (root.loaded || cachedOut.text.trim() === "") return
      // A poll that failed before the cache was read keeps its count and reason.
      var failures = root.failures, reason = root.reason
      if (!root.applyOpen(cachedOut.text)) return
      root.stale = true
      root.failures = failures
      root.reason = failures > 0 ? reason : "not refreshed yet"
      root.lastGoodAt = JSON.parse(cachedOut.text).seen
    }
  }

  Process {
    id: poster
    stdinEnabled: true
    stdout: StdioCollector { id: sendOut }
    stderr: StdioCollector { id: sendErr }
    onStarted: if (root.postPayload !== "") write(root.postPayload + "\n")
    onExited: function (code) {
      var id = root.sending
      var route = root.postRoute
      root.sending = ""
      var message = ""
      if (code === 0) {
        // A run shows as running at once; the next poll confirms it.
        var c = root.cards.filter(function (x) { return x.id === id })[0]
        if (route === "run" && c) {
          root.watching[id] = true
          root.runs = [{ id: id, host: root.host, kind: c.kind, title: c.title, risk: c.risk, cwd: c.cwd, command: c.command,
                         status: "approved", approved: new Date().toISOString(), result: null }].concat(root.runs)
        }
        root.remove(id)
      } else if (code === 10) {
        try { message = JSON.parse(sendOut.text).error } catch (e) { message = "request refused" }
        root.refused = id
      } else if (code === 11) {
        message = "Couldn't reach " + root.host + ", so this may not have been sent. Check the web page."
      } else {
        message = sendErr.text.trim() || "not sent"
      }
      root.posted(code === 0, id, route, message)
      root.refresh()
    }
  }

  Process {
    id: messenger
    stdinEnabled: true
    stdout: StdioCollector { id: messageOut }
    stderr: StdioCollector { id: messageErr }
    onStarted: if (root.messagePayload !== "") write(root.messagePayload + "\n")
    onExited: function (code) {
      var id = root.messaging
      root.messaging = ""
      root.messagePayload = ""
      var message = ""
      if (code === 10) {
        try { message = JSON.parse(messageOut.text).error } catch (e) { message = "request refused" }
      } else if (code === 11) message = "may not have been sent" + (root.messageRoute === "send" ? " · Return sends again" : "")
      else if (code !== 0) message = messageErr.text.trim() || "not sent"
      root.messagePosted(id, code === 0, message)
      root.refresh()
    }
  }

  // Restarted by schedule() as each poll ends; the first poll starts at once.
  Timer {
    id: timer
    interval: 20000
    running: true
    repeat: true
    onTriggered: root.refresh()
  }
  Component.onCompleted: refresh()
}
