pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The hq queues of r2d2 and of this machine, one poller and one post path per
// host for the whole shell, however many bars, panels and windows show them.
Singleton {
  id: root

  // Open panels and queue windows: while there is one, both hosts are polled each 5 s, else each 20 s.
  property int viewsOpen: 0

  // The look, Dark Souls or eva (Tones.qml), kept across restarts and shared
  // by every bar, panel and window; t in a panel or the window switches it.
  FileView {
    id: themeFile
    path: Quickshell.env("HOME") + "/.local/state/pneuma/queue.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    // Loaded before the first frame, so an eva bar never starts as Dark Souls.
    Component.onCompleted: waitForJob()
    JsonAdapter { id: saved; property bool eva: false }
  }
  readonly property bool eva: saved.eva
  function toggleTheme() { saved.eva = !saved.eva; themeFile.writeAdapter() }

  // The queue window (pneuma.queue-window): a bar plugin's `shell` may summon
  // only its own id, so the bar and the panel ask through omarchy-shell.
  function openWindow() { Quickshell.execDetached(["omarchy-shell", "-q", "shell", "summon", "pneuma.queue-window"]) }

  // The claims: "host/id" -> the card view (QueueView.qml) that holds the card. A card can
  // be read in every view and answered only in the one that holds it.
  property var claims: ({})

  // Half-typed answers by "host/id", in memory only: they outlive a closed
  // panel or window, not the shell.
  property var drafts: ({})

  // Sets the cards `view` holds to `keys`, skipping any card another view holds.
  function hold(view, keys) {
    var next = {}
    for (var k in claims) if (claims[k] !== view) next[k] = claims[k]
    keys.forEach(function (key) { if (!(key in next)) next[key] = view })
    claims = next
  }

  readonly property var queues: [r2d2, pneuma]
  readonly property int count: r2d2.count + pneuma.count
  readonly property var staleQueues: queues.filter(function (q) { return q.stale })

  // Both queues' open cards, oldest first, and their runs, running first, then newest.
  readonly property var cards: merged("cards", function (a, b) { return when(a.created) < when(b.created) })
  readonly property var runs: merged("runs", function (a, b) {
    return a.status === "approved" ? b.status !== "approved" || when(a.approved) > when(b.approved)
      : b.status !== "approved" && when(a.result.at) > when(b.result.at)
  })

  // Each queue's list is in order already: merge them, a tie keeping the
  // earlier queue's entry first.
  function merged(field, before) {
    return queues.reduce(function (a, q) {
      var b = q[field], out = [], i = 0, j = 0
      while (i < a.length && j < b.length) out.push(before(b[j], a[i]) ? b[j++] : a[i++])
      return out.concat(a.slice(i), b.slice(j))
    }, [])
  }

  function when(t) { return t ? stamp(t) : -Infinity }

  // A server timestamp (2026-12-10T21:00:05.123456+01:00) in ms.
  function stamp(t) { return Date.parse(String(t).replace(/\.\d+/, "")) }

  // A time in strict ISO 8601 form (2026-12-11T13:05:42Z,
  // 2026-12-10T21:00:05.123456+01:00) in ms; NaN for anything else, an
  // impossible date or hour included, whose fields do not read back the same.
  function isoTime(t) {
    var m = typeof t === "string" && /^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(\.\d+)?(Z|([+-])(\d\d):(\d\d))$/.exec(t)
    var ms = m ? stamp(t) : NaN
    if (isNaN(ms)) return NaN
    var offset = m[3] === "Z" ? 0 : (m[4] === "-" ? -1 : 1) * (Number(m[5]) * 60 + Number(m[6])) * 60000
    return new Date(ms + offset).toISOString().slice(0, 19) === m[1] ? ms : NaN
  }

  // Whether a card has a recorded dry-run pass: its receipt from queue.sh is
  // {at, none}, with none null and at a real time in strict ISO 8601 form at
  // most 5 minutes ahead of this clock.
  function dryPassed(card) { return Boolean(card && card.dry) && card.dry.none === null && isoTime(card.dry.at) <= Date.now() + 300000 }

  Queue {
    id: r2d2
    host: "r2d2"
    panelOpen: root.viewsOpen > 0
  }

  Queue {
    id: pneuma
    host: "pneuma"
    panelOpen: root.viewsOpen > 0
  }
}
