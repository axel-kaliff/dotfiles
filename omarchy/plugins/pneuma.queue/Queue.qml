import QtQuick
import Quickshell
import Quickshell.Io

// The open cards of the hq queue, polled through queue.sh, and the three posts
// that settle one. Panel.qml shows them; BarWidget.qml shows the count.
Item {
  id: root
  visible: false

  readonly property string script: Qt.resolvedUrl("queue.sh").toString().replace("file://", "")
  property bool panelOpen: false
  onPanelOpenChanged: if (panelOpen) refresh()

  property var cards: []
  readonly property int count: cards.length
  property bool stale: false
  property double staleSince: 0
  property string reason: ""
  property bool loaded: false
  property int failures: 0

  // The card being posted, "" when none; one post at a time.
  property string sending: ""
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

  function web() { Quickshell.execDetached([script, "web"]) }

  function refresh() {
    if (!poll.running) poll.running = true
  }

  function send(route, id, payload, sha) {
    if (sending !== "") return
    sending = id
    postRoute = route
    postPayload = payload
    poster.command = sha ? [script, "post", route, id, sha] : [script, "post", route, id]
    poster.running = true
  }

  property string postRoute: ""
  property string postPayload: ""

  function applyOpen(text) {
    var next
    try { next = JSON.parse(text) } catch (e) { return false }
    if (!Array.isArray(next)) return false
    cards = next
    stale = false
    failures = 0
    loaded = true
    if (refused !== "") {
      var gone = !next.some(function (c) { return c.id === root.refused })
      var id = refused
      refused = ""
      if (gone) settledElsewhere(id)
    }
    return true
  }

  function fail(why) {
    if (!stale) staleSince = Date.now()
    stale = true
    reason = why
    failures++
  }

  Process {
    id: poll
    command: [root.script, "open"]
    stdout: StdioCollector { id: pollOut }
    stderr: StdioCollector { id: pollErr }
    onExited: function (code) {
      if (code !== 0 || !root.applyOpen(pollOut.text))
        root.fail(pollErr.text.trim().split("\n").pop() || "queue API error")
    }
  }

  // What the last good poll saw, so a restarted shell shows it marked stale
  // rather than an empty queue.
  Process {
    id: cached
    command: [root.script, "cached"]
    running: true
    stdout: StdioCollector { id: cachedOut }
    onExited: {
      if (root.loaded || cachedOut.text.trim() === "") return
      if (root.applyOpen(cachedOut.text)) root.fail("not refreshed yet")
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
        root.remove(id)
      } else if (code === 10) {
        try { message = JSON.parse(sendOut.text).error } catch (e) { message = "request refused" }
        root.refused = id
      } else if (code === 11) {
        message = "Couldn't reach r2d2, so this may not have been sent. Check the web page."
      } else {
        message = sendErr.text.trim() || "not sent"
      }
      root.posted(code === 0, id, route, message)
      root.refresh()
    }
  }

  Timer {
    interval: root.panelOpen ? 5000 : Math.min(20000 * Math.pow(2, Math.max(0, root.failures - 2)), 120000)
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }
}
