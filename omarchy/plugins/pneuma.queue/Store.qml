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

  // ---- the sessions' messages (Sessions.qml), one state for every view

  // The drafts by "host/key", {text, id}, in memory only. The id is made at the
  // first send and kept while the text stays the same, so a send that may not
  // have arrived goes again under it and makes no second message.
  property var messageDrafts: ({})
  // The message posts in flight, by message id: {key: host/key, route, text, view}.
  property var asked: ({})
  // Each sent message's text by id, to give back on x or after a failure; memory only.
  property var texts: ({})
  // Why a session's last message post failed, by host/key, {text, sent}: shown
  // while a poll shows its message as `sent` (its id and state) was when the
  // note was made, or as given.
  property var notes: ({})
  function sentOf(s) { return s && s.sent ? s.sent.id + " " + s.sent.state : "" }
  function note(k, text, sent) {
    var next = Object.assign({}, notes)
    next[k] = { text: text, sent: sent !== undefined ? sent : sentOf(sessions().filter(function (r) { return r.host + "/" + r.key === k })[0]) }
    notes = next
  }
  // Said when a message's whole text is not known here, only its title.
  readonly property string titleOnly: "only the first 200 characters are known; write it again"
  function sessions() { return queues.reduce(function (all, q) { return all.concat(q.sessions) }, []) }

  // A post of `view`'s settled and the session `key`'s draft is now `text`.
  signal messageSettled(var view, string key, string text)
  // A message post's outcome: why it failed; a sent draft goes; a cancelled
  // message's text goes back to its draft, when its whole text is known.
  function posted(id, ok, message) {
    var p = asked[id]
    if (p === undefined) return
    delete asked[id]
    note(p.key, ok ? "" : message)
    if (!ok) return
    if (p.route === "send") {
      texts[id] = p.text
      if (!messageDrafts[p.key] || messageDrafts[p.key].id !== id) return
      delete messageDrafts[p.key]
      messageSettled(p.view, p.key, "")
    } else if (p.route === "cancel") {
      if (p.text === undefined) { note(p.key, titleOnly, id + " cancelled"); return }
      var d = messageDrafts[p.key]
      messageDrafts[p.key] = { text: d ? p.text + "\n" + d.text : p.text, id: "" }
      messageSettled(p.view, p.key, messageDrafts[p.key].text)
    }
  }
  Connections { target: r2d2; function onMessagePosted(id, ok, message) { root.posted(id, ok, message) } }
  Connections { target: pneuma; function onMessagePosted(id, ok, message) { root.posted(id, ok, message) } }

  // The answers read, {"<host>/<key>": "<answer at>"}, beside the look file and
  // shared with every view. Session ids and times only.
  FileView {
    id: readFile
    path: Quickshell.env("HOME") + "/.local/state/pneuma/queue-read.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
  }
  // A file that does not hold an object counts as nothing read; the next read writes it anew.
  readonly property var seen: {
    try { var read = JSON.parse(readFile.text()) } catch (e) { return {} }
    return read !== null && typeof read === "object" && !Array.isArray(read) ? read : {}
  }
  // Stores the answer's time, dropping the sessions neither host lists any more;
  // a host not heard from yet (no good poll, no cache) keeps its marks.
  function markRead(s) {
    var next = {}
    var listed = sessions().map(function (r) { return r.host + "/" + r.key })
    Object.keys(seen).forEach(function (k) {
      var unheard = root.queues.some(function (q) { return q.lastGoodAt === 0 && k.indexOf(q.host + "/") === 0 })
      if (unheard || listed.indexOf(k) >= 0) next[k] = root.seen[k]
    })
    next[s.host + "/" + s.key] = s.answer.at
    readFile.setText(JSON.stringify(next))
  }

  // ---- the asks (Asks.qml): one field for every view, written in one at a
  // time under the claim "ask", which no card's "host/id" and no "session:" can equal

  // The field's text, in memory only.
  property string askDraft: ""
  // The ask post in flight, {view, host, again, text, title, request}, or null.
  property var askPost: null
  // A new ask whose post may have reached its host all the same (no reply in
  // time, no connection), {view, host, text, title, request}: Checking
  // delivery, and no view sends until a retry with its request id settles it.
  property var askUnsure: null
  // A post of `view`'s settled: again is the ask re-asked, "" for a new one.
  signal askSettled(var view, string host, string again, bool ok, bool maybe, string message)
  // The unsure ask settled: delivered as `id`, or "" and why when it was not sent.
  signal askUnsureSettled(var view, string host, string id, string message)

  // 32 lowercase hex, drawn once per new ask: the dashboard returns the first
  // ask for a request id it holds, so a retry never makes a second one.
  function requestId() {
    var s = ""
    for (var i = 0; i < 32; i++) s += Math.floor(Math.random() * 16).toString(16)
    return s
  }
  function ask(view, queue, again, text, title) {
    askPost = { view: view, host: queue.host, again: again, text: text, title: title, request: again ? "" : requestId() }
    queue.ask(again, text, askPost.request)
  }
  // A sent ask empties the field only while it holds the text sent.
  function askPosted(host, again, ok, maybe, message) {
    var p = askPost
    if (p === null || p.host !== host) return
    askPost = null
    if (askUnsure !== null && askUnsure.request === p.request) {
      if (maybe) return
      askUnsure = null
      if (ok && askDraft === p.text) askDraft = ""
      askUnsureSettled(p.view, host, ok ? message : "", ok ? "" : message)
      return
    }
    if (again === "" && ok && askDraft === p.text) askDraft = ""
    if (again === "" && maybe) askUnsure = { view: p.view, host: host, text: p.text, title: p.title, request: p.request }
    askSettled(p.view, host, again, ok, maybe, message)
  }
  // Each good poll of its host retries the unsure ask with its request id:
  // the id it got, a refusal, or no reply again and the next poll retries.
  function settleUnsure(q) {
    var u = askUnsure
    if (u === null || u.host !== q.host || askPost !== null || q.asking !== "") return
    askPost = { view: u.view, host: u.host, again: "", text: u.text, title: u.title, request: u.request }
    q.ask("", u.text, u.request)
  }
  Connections {
    target: pneuma
    function onAskPosted(again, ok, unsure, message) { root.askPosted("pneuma", again, ok, unsure, message) }
    function onLastGoodAtChanged() { root.settleUnsure(pneuma) }
  }

  // The asks' answers read, {"<ask id>": "<newest answer's time>"} for
  // pneuma's (as before r2d2's were listed) and {"r2d2/<ask id>": ...} for
  // r2d2's, beside the look file and shared with every view. Ask ids and times only.
  function askFileKey(host, id) { return host === "pneuma" ? id : host + "/" + id }
  FileView {
    id: askReadFile
    path: Quickshell.env("HOME") + "/.local/state/pneuma/asks-read.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
  }
  // A file that does not hold an object counts as nothing read; the next read writes it anew.
  readonly property var askSeen: {
    try { var read = JSON.parse(askReadFile.text()) } catch (e) { return {} }
    return read !== null && typeof read === "object" && !Array.isArray(read) ? read : {}
  }
  // Stores the answer's time, dropping the asks their host no longer lists; a
  // host not heard from yet (no good poll, no cache) keeps its marks.
  function markAskRead(host, id, at) {
    var next = {}
    var listed = queues.reduce(function (all, q) { return all.concat(q.asks.map(function (a) { return root.askFileKey(q.host, a.id) })) }, [])
    Object.keys(askSeen).forEach(function (k) {
      var unheard = root.queues.some(function (q) { return q.lastGoodAt === 0 && root.askFileKey(q.host, "") === k.slice(0, k.indexOf("/") + 1) })
      if (unheard || listed.indexOf(k) >= 0) next[k] = root.askSeen[k]
    })
    next[askFileKey(host, id)] = at
    askReadFile.setText(JSON.stringify(next))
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
