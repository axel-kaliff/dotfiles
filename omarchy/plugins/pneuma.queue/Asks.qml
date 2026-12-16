import QtQuick
import QtQuick.Controls as QQC
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// The panel's asks tab (Panel.qml): the field where the user types a task or
// a question for pneuma's super-O, and the asks pneuma's dashboard keeps,
// newest activity first. Return reads the selected ask: its text, then one
// answer under a rail; [ and ] step through its answers, r r asks it again.
// An ask is never a card. The asks' texts and answers come from the
// dashboard: plain text only.
Item {
  id: root

  // Panel.qml, for its queues, clock, keys and time helpers.
  property var panel
  property Tones ink

  // pneuma's queue (Queue.qml): asks go to pneuma's super-O only.
  readonly property var queue: panel.queues.filter(function (q) { return q.host === "pneuma" })[0] || null
  readonly property bool usable: queue !== null && !queue.stale
  readonly property bool fieldFocus: field.activeFocus

  // A server time in ms, its fraction kept: a re-ask can come in the second of an answer.
  function stamp(t) { var f = /\.\d+/.exec(t); return panel.stamp(t) + (f ? Number(f[0]) * 1000 : 0) }
  // A row's newest activity: its last ask or its last answer.
  function activity(a) { return Math.max(stamp(a.asked), a.answered !== "" ? stamp(a.answered) : 0) }
  // Waiting for an answer: none yet, or asked again since the last.
  function waiting(a) { return a.answered === "" || stamp(a.asked) > stamp(a.answered) }
  function answers(n) { return n === 1 ? "1 answer" : n + " answers" }
  function meta(a) { return panel.dayClock(stamp(a.asked)) + "  ·  " + (a.answers === 0 ? "waiting" : answers(a.answers) + (waiting(a) ? "  ·  waiting" : "")) }

  readonly property var rows: (queue ? queue.asks.slice() : []).sort(function (a, b) {
    return root.activity(b) - root.activity(a) || Number(b.id.slice(1)) - Number(a.id.slice(1))
  })

  // --------------------------------------------------------------- unread

  // The answers read, {"<ask id>": "<newest answer's time>"}, beside the look
  // file and shared with the other monitors' panels. Ask ids and times only.
  FileView {
    id: readFile
    path: Quickshell.env("HOME") + "/.local/state/pneuma/asks-read.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
  }
  // A file that does not hold an object counts as nothing read; the next read writes it anew.
  readonly property var seen: {
    try { var read = JSON.parse(readFile.text()) } catch (e) { return {} }
    return read !== null && typeof read === "object" && !Array.isArray(read) ? read : {}
  }
  function unread(a) { return a.answered !== "" && seen[a.id] !== a.answered }
  readonly property bool anyUnread: rows.some(unread)
  // Stores the answer's time, dropping the asks pneuma no longer lists; while
  // pneuma has not been heard from (no good poll, no cache) every mark stays.
  function markRead(id, at) {
    var next = {}
    var listed = rows.map(function (a) { return a.id })
    Object.keys(seen).forEach(function (k) {
      if (root.queue.lastGoodAt === 0 || listed.indexOf(k) >= 0) next[k] = root.seen[k]
    })
    next[id] = at
    readFile.setText(JSON.stringify(next))
  }

  // ------------------------------------------------------------ selection

  property string selectedId: ""
  property int lastIndex: 0
  readonly property int sel: rows.map(function (a) { return a.id }).indexOf(selectedId)
  readonly property var ask: sel >= 0 ? rows[sel] : null
  // Set when a poll put another ask under the selection (the selected one left
  // the list, or the first came into an empty one): Return and r r act on it
  // only once the user selects it (j/k, a click) or reopens the panel.
  property bool changed: false
  // When the selection was last shown: the first r of r r arms only 400 ms on.
  property double shownAt: 0
  // The ask the first r armed, for 2 s: the second r asks it again.
  property string armed: ""

  Timer { id: armTimer; interval: 2000; onTriggered: root.armed = "" }

  function show() { shownAt = Date.now(); armed = "" }
  function sayChanged() { panel.say("The ask changed. Read it again.") }

  // A user's selection (j/k, a click): the keys are the panel's again.
  function select(i) {
    if (i < 0 || i >= rows.length) return
    if (field.activeFocus) panel.focusKeys()
    panel.lost = false
    panel.typedOff = false
    changed = false
    place(i)
  }
  function place(i) {
    lastIndex = i
    selectedId = rows[i].id
    show()
    list.positionViewAtIndex(i, ListView.Contain)
  }
  // j/k: the next or previous ask, or a line in the reader.
  function move(step) {
    if (readingId !== "") scrollTo(readView.contentY + step * metrics.lineSpacing)
    else if (rows.length > 0) select(sel < 0 ? 0 : Math.max(0, Math.min(rows.length - 1, sel + step)))
  }
  // A new list keeps the selected ask wherever it moved, and fetches it again
  // when it is open, shown, and the list shows a newer answer than the
  // reader's. One that left hands the selection to the ask in its place, a
  // changed ask, and closes its reader.
  function keep() {
    if (sel >= 0) {
      lastIndex = sel
      list.positionViewAtIndex(sel, ListView.Contain)
      if (record !== null && visible) {
        var last = record.answers[record.answers.length - 1]
        if (ask.answered !== (last ? last.at : "")) queue.fetchAsk(readingId, String(root))
      }
      return
    }
    if (readingId !== "") { closeReader(); if (panel.opened && visible) sayChanged() }
    selectedId = ""
    if (rows.length === 0) return
    changed = true
    place(Math.min(lastIndex, rows.length - 1))
  }
  onRowsChanged: Qt.callLater(keep)
  onVisibleChanged: if (visible && record !== null) keep()

  // r, on a press that is not a held repeat (Panel.qml's rHeld): the first
  // arms on an ask selected at least 400 ms, the second straight after asks
  // that ask again. Any other key, a selection change or 2 s disarm.
  function reask() {
    if (!ask) return
    if (changed) { armed = ""; sayChanged(); return }
    if (armed === "") {
      if (Date.now() - shownAt >= 400) { armed = ask.id; armTimer.restart() }
      return
    }
    var id = armed
    armed = ""
    if (!usable) return
    if (queue.asking !== "") { error = "An ask is on its way to pneuma; r r again once it lands"; return }
    if (unsure !== null) { error = "The last ask may have reached pneuma; r r again once its list shows whether it did"; return }
    error = ""
    posting = true
    queue.ask(id, "")
  }

  // --------------------------------------------------------------- sending

  property string error: ""
  // Whether the ask in flight is this panel's, not another monitor's.
  property bool posting: false
  // The new ask in flight's text, so its success clears only an unchanged
  // field, and the ids of the asks listed when it began.
  property string sentText: ""
  property var sentIds: []
  // A new ask whose post may have reached pneuma all the same (no reply in
  // time, no connection), {title, listed, polls}: Return and r r send nothing
  // until the list shows it or two good polls have not.
  property var unsure: null

  // UTF-8 bytes, as the dashboard counts them.
  function bytes(s) {
    var n = 0
    for (var i = 0; i < s.length; i++) {
      var c = s.charCodeAt(i)
      if (c < 0x80) n += 1
      else if (c < 0x800) n += 2
      else if (c >= 0xd800 && c < 0xdc00 && (s.charCodeAt(i + 1) & 0xfc00) === 0xdc00) { n += 4; i++ }
      else n += 3
    }
    return n
  }
  readonly property int textBytes: bytes(field.text)
  readonly property int requestBytes: bytes(JSON.stringify({ text: field.text }))
  // The row the dashboard makes of a text: its first line, trimmed, at most 80 characters.
  function title(text) { return Array.from(text.trim().split("\n")[0]).slice(0, 80).join("") }

  function send() {
    if (!usable) return
    error = ""
    if (queue.asking !== "") { error = "An ask is on its way to pneuma; Return sends once it lands"; return }
    if (unsure !== null) { error = "The last ask may have reached pneuma; Return sends once its list shows whether it did"; return }
    if (!/\S/.test(field.text)) { error = "an ask needs text"; return }
    if (textBytes > 8000) { error = "not sent: the text is " + textBytes + " bytes, over the limit of 8000"; return }
    if (requestBytes > 8192) { error = "not sent: the request is " + requestBytes + " bytes, over the limit of 8192 (JSON escaping counts)"; return }
    // A held Return sends once: the key catcher, which has the keys after the send, takes its release.
    panel.enterHeld = true
    panel.handBack()
    sentText = field.text
    sentIds = queue.asks.map(function (a) { return a.id })
    posting = true
    queue.ask("", sentText)
  }

  // Queue.qml's askPosted, through Panel.qml.
  function posted(again, ok, maybe, message) {
    posting = false
    if (again !== "") {
      if (!ok) error = again + ": " + message
      else if (readingId === again) queue.fetchAsk(again, String(root))
      return
    }
    if (ok) { if (field.text === sentText) field.text = ""; return }
    if (!maybe) { error = message; return }
    error = message + "; Return sends again once pneuma's list shows whether it did"
    unsure = { title: title(sentText), listed: sentIds, polls: 0 }
  }

  // Each good poll settles an unsure ask: on the list (its title, on an ask
  // not listed when the post began), or, after two polls without it, the
  // second of which began after the post failed, not sent.
  Connections {
    target: root.queue
    function onLastGoodAtChanged() {
      if (root.unsure === null) return
      var u = root.unsure
      var row = root.queue.asks.filter(function (a) { return a.title === u.title && u.listed.indexOf(a.id) < 0 })[0]
      if (!row && ++u.polls < 2) return
      root.unsure = null
      root.error = ""
      if (row && field.text === root.sentText) field.text = ""
      root.panel.say(row ? "pneuma got the ask: " + row.id : "pneuma did not get the ask; Return sends it")
    }
  }

  // n: the field, with the keys, over a closed reader.
  function focusField() {
    closeReader()
    if (field.enabled) field.forceActiveFocus()
  }

  // --------------------------------------------------------------- reader

  // The ask open in the reader, its record {text, asked, answers} once
  // fetched, or why the fetch failed, and the answer shown (an index into
  // answers). The question and the answer shown both come from that record.
  property string readingId: ""
  property var record: null
  property string failure: ""
  property int version: -1

  // Return: opens the selected ask, or fetches it again after a failure.
  function read() {
    if (readingId === "") {
      if (!ask) return
      if (changed) { sayChanged(); return }
      readingId = ask.id
    } else if (failure === "") return
    failure = ""
    queue.fetchAsk(readingId, String(root))
  }
  function fetched(id, ok, r) {
    if (id !== readingId) return
    if (!ok) { failure = r; return }
    record = r
    version = r.answers.length - 1
    if (version >= 0) markRead(id, r.answers[version].at)
  }
  function closeReader() { readingId = ""; record = null; failure = ""; version = -1 }
  function scrollTo(y) { readView.contentY = Math.max(0, Math.min(readView.contentHeight - readView.height, y)) }
  // Space and b: a page down or up, keeping one line.
  function turn(step) { scrollTo(readView.contentY + step * (readView.height - metrics.lineSpacing)) }
  // The reader's letters: [ and ] the older and newer answer, b, g and G the
  // page up, the top and the end, y copies the answer shown.
  function key(text) {
    if (readingId === "") return
    if ((text === "[" || text === "]") && version >= 0) { version = Math.max(0, Math.min(record.answers.length - 1, version + (text === "[" ? -1 : 1))); scrollTo(0) }
    else if (text === "b") turn(-1)
    else if (text === "g") scrollTo(0)
    else if (text === "G") scrollTo(readView.contentHeight)
    else if (text === "y") { answerText.selectAll(); answerText.copy(); answerText.deselect() }
  }
  // An answer's rail: which of how many, when, and the re-ask it answers, the
  // last ask after the answer before it.
  function rail(r, v) {
    var from = stamp(v > 0 ? r.answers[v - 1].at : r.asked[0])
    var at = stamp(r.answers[v].at)
    var again = r.asked.slice(1).filter(function (t) { return root.stamp(t) > from && root.stamp(t) <= at }).pop()
    return "answer " + (v + 1) + "/" + r.answers.length + " · " + panel.dayClock(at) + (again ? " · re-asked " + panel.dayClock(stamp(again)) : "")
  }
  // The record's last ask, when no answer has come since.
  function waitingSince(r) {
    var last = r.asked[r.asked.length - 1]
    return r.answers.length === 0 || stamp(last) > stamp(r.answers[r.answers.length - 1].at) ? last : ""
  }

  FontMetrics { id: metrics; font: answerText.font }

  // ----------------------------------------------------------------- view

  readonly property string status: queue === null ? ""
    : error !== "" ? error
    : !usable ? "Can't reach the queue on pneuma (" + queue.reason + "); asking is off until it reconnects"
    : posting && queue.asking === "new" ? "Sending the ask to pneuma..."
    : posting && queue.asking !== "" ? "Asking " + queue.asking + " again..."
    : armed !== "" ? "r again asks " + armed + " again"
    : panel.note

  // ---- the field, its limits, and the asks
  Column {
    id: form
    visible: root.readingId === ""
    x: Style.space(18)
    y: Style.space(14)
    width: parent.width - Style.space(36)
    spacing: Style.space(6)

    TextField {
      id: field
      width: parent.width
      enabled: root.usable
      placeholderText: "A task or a question for pneuma  ·  Return sends it"
      font.family: root.ink.serif
      font.pixelSize: Style.font.title
      color: root.ink.text
      placeholderTextColor: root.ink.ash
      selectionColor: root.ink.alpha(root.ink.gold, 0.35)
      selectedTextColor: root.ink.text
      background: Rectangle {
        radius: root.ink.radius
        color: root.ink.alpha("#000000", 0.4)
        border.width: 1
        border.color: field.activeFocus ? root.ink.focus : root.ink.alpha(root.ink.border, 0.9)
      }
      onTextChanged: root.error = ""
      // The n that gave the field the keys, held, types nothing until released.
      Keys.onPressed: function (event) {
        if (event.text === "n" && event.isAutoRepeat && root.panel.nHeld) { event.accepted = true; return }
        if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return
        event.accepted = true
        if (!event.isAutoRepeat) root.send()
      }
      Keys.onReleased: function (event) { if (event.text === "n" && !event.isAutoRepeat) root.panel.nHeld = false }
      Keys.onEscapePressed: root.panel.focusKeys()
      // Disabled under the user's typing (pneuma went stale): the keys go back
      // to the panel, locked, so the rest of the sentence acts on nothing.
      onEnabledChanged: if (!enabled && focus) { root.panel.focusKeys(); root.panel.lost = true }
    }
    Text {
      text: "text " + root.textBytes + " of 8000 bytes  ·  request " + root.requestBytes + " of 8192 bytes"
      color: root.textBytes > 8000 || root.requestBytes > 8192 ? root.ink.bloodLight : root.ink.ash
      font.family: root.ink.mono
      font.pixelSize: Style.font.caption
    }
  }

  ListView {
    id: list
    visible: root.readingId === "" && root.rows.length > 0
    anchors.top: form.bottom
    anchors.topMargin: Style.space(10)
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: statusLine.top
    anchors.leftMargin: Style.space(12)
    anchors.rightMargin: Style.space(10)
    anchors.bottomMargin: Style.space(8)
    clip: true
    model: root.rows
    boundsBehavior: Flickable.StopAtBounds
    QQC.ScrollBar.vertical: Scroll { ink: root.ink }

    delegate: Rectangle {
      id: row
      required property var modelData
      required property int index
      readonly property string askId: modelData.id
      readonly property bool selected: askId === root.selectedId
      width: list.width - Style.space(10)
      height: Style.space(28)
      radius: root.ink.radius
      color: selected || rowHover.hovered ? root.ink.raised : "transparent"
      border.width: selected ? 1 : 0
      border.color: root.ink.focus

      Text {
        visible: root.unread(row.modelData)
        x: Style.space(6)
        anchors.verticalCenter: parent.verticalCenter
        text: "●"
        color: root.ink.gold
        font.pixelSize: Style.font.caption - 3
      }
      Text {
        x: Style.space(20)
        width: parent.width - x - rowMeta.implicitWidth - Style.space(18)
        anchors.verticalCenter: parent.verticalCenter
        text: row.modelData.title
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: row.selected ? root.ink.text : root.ink.alpha(root.ink.text, 0.88)
        font.family: root.ink.serif
        font.pixelSize: Style.font.body
      }
      Text {
        id: rowMeta
        anchors.right: parent.right
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        text: root.meta(row.modelData)
        textFormat: Text.PlainText
        color: root.waiting(row.modelData) ? root.ink.soapstone : root.ink.ash
        font.family: root.ink.mono
        font.pixelSize: Style.font.caption
      }

      HoverHandler { id: rowHover }
      TapHandler {
        onTapped: root.select(row.index)
        onDoubleTapped: root.read()
      }
    }
  }

  Text {
    visible: root.readingId === "" && root.rows.length === 0
    anchors.top: form.bottom
    anchors.topMargin: Style.space(24)
    anchors.horizontalCenter: parent.horizontalCenter
    text: "No asks yet  ·  type one above"
    color: root.ink.ash
    font.family: root.ink.serif
    font.pixelSize: Style.font.body
  }

  // ---- the reader, over the field and the list
  Item {
    visible: root.readingId !== ""
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: statusLine.top
    anchors.leftMargin: Style.space(18)
    anchors.rightMargin: Style.space(18)
    anchors.topMargin: Style.space(14)
    anchors.bottomMargin: Style.space(8)

    Item {
      id: readHead
      width: parent.width
      height: readName.implicitHeight
      Row {
        spacing: Style.space(10)
        Rectangle {
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(6)
          height: width
          rotation: root.ink.eva ? 0 : 45
          antialiasing: true
          color: root.ink.gold
        }
        Text {
          id: readName
          text: root.readingId
          textFormat: Text.PlainText
          color: root.ink.text
          font.family: root.ink.serif
          font.pixelSize: Style.font.heading + 3
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: root.record ? "asked " + root.panel.dayClock(root.stamp(root.record.asked[0])) : ""
          color: root.ink.ash
          font.family: root.ink.mono
          font.pixelSize: Style.font.caption
        }
      }
      Text {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: root.record && root.waitingSince(root.record) !== "" ? "waiting since " + root.panel.dayClock(root.stamp(root.waitingSince(root.record))) : ""
        color: root.ink.soapstone
        font.family: root.ink.mono
        font.pixelSize: Style.font.caption
      }
    }
    Rectangle {
      id: readRule
      y: readHead.height + Style.space(8)
      width: parent.width
      height: 1
      color: root.ink.alpha(root.ink.border, 0.8)
    }

    Flickable {
      id: readView
      y: readRule.y + Style.space(9)
      width: parent.width
      height: parent.height - y
      clip: true
      contentHeight: readColumn.implicitHeight
      boundsBehavior: Flickable.StopAtBounds
      QQC.ScrollBar.vertical: Scroll { ink: root.ink }

      Column {
        id: readColumn
        width: readView.width - Style.space(10)
        spacing: Style.space(10)
        Text {
          width: parent.width
          text: root.record ? root.record.text : ""
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: root.ink.text
          font.family: root.ink.serif
          font.pixelSize: Style.font.title
        }
        Text {
          text: root.record === null ? "" : root.version >= 0 ? root.rail(root.record, root.version) : "no answer yet"
          color: root.ink.gold
          font.family: root.ink.mono
          font.pixelSize: Style.font.caption
          font.letterSpacing: 1
        }
        TextEdit {
          id: answerText
          visible: text !== ""
          width: parent.width
          readOnly: true
          selectByMouse: true
          textFormat: TextEdit.PlainText
          wrapMode: TextEdit.Wrap
          text: root.record && root.version >= 0 ? root.record.answers[root.version].text : ""
          color: root.ink.text
          selectionColor: root.ink.alpha(root.ink.gold, 0.35)
          font.family: root.ink.mono
          font.pixelSize: Style.font.body
        }
      }
    }
    Text {
      visible: root.record === null
      anchors.centerIn: readView
      width: readView.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
      text: root.failure !== "" ? root.failure + "  ·  Return retries" : "FETCHING"
      textFormat: Text.PlainText
      color: root.failure !== "" ? root.ink.bloodLight : root.ink.ash
      font.family: root.ink.serif
      font.pixelSize: Style.font.body
      font.letterSpacing: root.failure !== "" ? 0 : 4
    }
  }

  // ---- why sending is off, what is on its way, or the last note; then the keys
  Text {
    id: statusLine
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: keyLine.top
    anchors.leftMargin: Style.space(18)
    anchors.rightMargin: Style.space(18)
    anchors.bottomMargin: Style.space(6)
    height: Style.font.body * 1.4
    text: root.status
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: root.error !== "" || !root.usable ? root.ink.bloodLight : root.ink.soapstone
    font.family: root.ink.serif
    font.pixelSize: Style.font.body
  }
  Text {
    id: keyLine
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.leftMargin: Style.space(18)
    anchors.bottomMargin: Style.space(10)
    wrapMode: Text.Wrap
    text: root.readingId !== "" ? "[ ] older/newer answer  ·  r r ask again  ·  j/k line  ·  Space/b page  ·  g/G top/end  ·  y copy  ·  Esc back  ·  ? keys"
      : "n write  ·  Return read  ·  r r ask again  ·  j/k move  ·  h/l tabs  ·  w web  ·  t theme  ·  Esc close  ·  ? keys"
    color: root.ink.ash
    font.family: root.ink.mono
    font.pixelSize: Style.font.caption
  }
}
