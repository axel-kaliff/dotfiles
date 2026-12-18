import QtQuick
import Quickshell
import Quickshell.Io

// The open cards of one host's hq queue, its recent runs, sessions, plan
// usage and asks, polled through queue.sh; the three posts that settle a card,
// the post of an ask, new or again, a message to a session, its interrupt and
// its cancel, and on request one session's last answer or one whole ask.
// Panel.qml shows them; BarWidget.qml shows the count of open cards, in which
// an ask never counts.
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
  // The user's asks, {id, title, asked, answered, answers} (queue.sh poll); none
  // from a dashboard from before them.
  property var asks: []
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

  // o on a session: the drop-down terminal on its tab, 200 ms on, once the bar
  // panel closing with it has let go of the keyboard.
  function terminal(id, name) { terminalTimer.argv = [script, host, "terminal", id, name]; terminalTimer.restart() }
  Timer { id: terminalTimer; property var argv: []; interval: 200; onTriggered: Quickshell.execDetached(argv) }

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
      asks = Array.isArray(next.asks) ? next.asks : []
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

  // One fetch at a time: each requester's latest key asked for meanwhile is
  // fetched in turn; who names the requester.
  property var answersWanted: ({})
  function fetchAnswer(key, who) {
    answersWanted[who] = key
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
      for (var w in root.answersWanted) if (root.answersWanted[w] === key) delete root.answersWanted[w]
      var reply = null
      try { reply = JSON.parse(fetchOut.text) } catch (e) {}
      if (code === 0 && reply)
        root.answerFetched(key, true, reply)
      else
        root.answerFetched(key, false, code === 10 && reply ? reply.error : fetchErr.text.trim().split("\n").pop() || "queue API error")
      for (var next in root.answersWanted) { root.fetchAnswer(root.answersWanted[next], next); break }
    }
  }

  // The ask post in flight: "new" for a new ask, else the id asked again; ""
  // when none. One at a time.
  property string asking: ""
  property string askPayload: ""
  // An ask post's outcome: again is "" for a new ask, else the id asked again;
  // ok and the ask's id, or the message, and unsure when the ask may have
  // reached the dashboard all the same (no reply in time, no connection).
  signal askPosted(string again, bool ok, bool unsure, string message)
  // A new ask with its text and request id (again ""), or the ask again.
  function ask(again, text, request) {
    if (asking !== "") return
    asking = again || "new"
    askPayload = again ? "" : JSON.stringify({ text: text, request: request })
    asker.command = again ? [script, host, "ask", again] : [script, host, "ask"]
    asker.running = true
  }

  Process {
    id: asker
    stdinEnabled: true
    stdout: StdioCollector { id: askOut }
    stderr: StdioCollector { id: askErr }
    onStarted: if (root.askPayload !== "") write(root.askPayload + "\n")
    onExited: function (code) {
      var again = root.asking === "new" ? "" : root.asking
      root.asking = ""
      var reply = null
      try { reply = JSON.parse(askOut.text) } catch (e) {}
      if (code === 0) root.askPosted(again, true, false, reply ? reply.id : "")
      else if (code === 10) root.askPosted(again, false, false, reply && reply.error ? reply.error : "request refused")
      else if (code === 11) root.askPosted(again, false, true, "Couldn't reach " + root.host + ", so it may not have been sent")
      else root.askPosted(again, false, false, askErr.text.trim() || "not sent")
      // Each good poll retries an unsure ask (Store.settleUnsure): the next one on time, not one at once.
      if (code !== 11) root.refresh()
    }
  }

  // The answer of fetchAsk(id): ok and the whole ask {text, asked, answers},
  // or not ok and the reason.
  signal askFetched(string id, bool ok, var reply)
  // One fetch at a time: each requester's latest ask asked for meanwhile is
  // fetched in turn; who names the requester.
  property var asksWanted: ({})
  function fetchAsk(id, who) {
    asksWanted[who] = id
    if (askFetcher.running) return
    askFetcher.command = [script, host, "asked", id]
    askFetcher.running = true
  }

  Process {
    id: askFetcher
    stdout: StdioCollector { id: askFetchOut }
    stderr: StdioCollector { id: askFetchErr }
    onExited: function (code) {
      var id = command[3]
      for (var w in root.asksWanted) if (root.asksWanted[w] === id) delete root.asksWanted[w]
      var reply = null
      try { reply = JSON.parse(askFetchOut.text) } catch (e) {}
      if (code === 0 && reply)
        root.askFetched(id, true, reply)
      else
        root.askFetched(id, false, code === 10 && reply ? reply.error : askFetchErr.text.trim().split("\n").pop() || "queue API error")
      for (var next in root.asksWanted) { root.fetchAsk(root.asksWanted[next], next); break }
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
