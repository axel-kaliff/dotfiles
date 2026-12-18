import QtQuick
import QtQuick.Controls as QQC
import Quickshell
import qs.Commons
import qs.Ui

// The asks (the panel's tab, the window's third section): the field where the
// user types a task or a question for pneuma's super-O, and both hosts' asks,
// newest activity first, the host on each row. Return reads the selected ask:
// its text, then one answer under a rail; [ and ] step through its answers,
// r r asks it again, f starts an ask about it. An ask is never a card. The
// asks' texts and answers come from the dashboards: untrusted text, plain, or
// in the window (markdown) rendered inert (AnswerText.qml).
Item {
  id: root

  // The view's card view (QueueView.qml), for its clock, notice, keys and
  // Guard.qml; the field, the post in flight and the read marks are the
  // Store's, shared with every view.
  required property QueueView cardView
  property Tones ink
  property bool markdown: false
  readonly property Guard guard: cardView.guard

  // The host the field's asks go to: pneuma's super-O only, until r2d2's O reads its asks.
  readonly property string toHost: "pneuma"
  function queueOf(host) { return Store.queues.filter(function (q) { return q.host === host })[0] || null }
  readonly property var queue: queueOf(toHost)
  readonly property bool usable: queue !== null && !queue.stale
  readonly property bool fieldFocus: field.activeFocus

  // An ask post's success, for the view's herald.
  signal heralded(string words)
  Connections {
    target: Store
    function onAskSettled(view, host, again, ok, maybe, message) {
      if (view !== root) return
      if (ok) root.heralded(again !== "" ? "Asked " + again + " again on " + host : "Ask sent to " + host)
      root.posted(host, again, ok, maybe, message)
    }
    function onAskUnsureSettled(view, host, id, message) {
      if (view !== root) return
      root.error = id !== "" ? "" : "Not sent: " + message
      if (id !== "") root.cardView.say(host + " got the ask: " + id)
    }
    // Every view's field shows the one text.
    function onAskDraftChanged() { if (field.text !== Store.askDraft) field.text = Store.askDraft }
  }
  Instantiator {
    model: Store.queues
    delegate: Connections {
      required property var modelData
      target: modelData
      function onAskFetched(id, ok, reply) { root.fetched(modelData.host, id, ok, reply) }
      // Every ask post's landing, an unsure ask's retry too, restarts the typed-on second.
      function onAskPosted() { if (root.guard.typedOff) root.guard.typedTimer.restart() }
    }
  }

  // ---- the claim: the field is written in one view at a time (Store.hold)
  function viewName() { return cardView.name }
  // Whether the ask in flight is this view's.
  readonly property bool posting: Store.askPost !== null && Store.askPost.view === root
  // Held while this view is open and its field has the keys or its post is in flight.
  readonly property var holding: guard.opened && (field.activeFocus || posting) ? ["ask"] : []
  onHoldingChanged: Store.hold(root, holding)
  Component.onDestruction: Store.hold(root, [])
  readonly property var holder: Store.claims["ask"] || null
  readonly property bool heldElsewhere: holder !== null && holder !== root
  function keyOf(a) { return a.host + "/" + a.id }
  // A key's host and ask id.
  function split(key) { var i = key.indexOf("/"); return { host: key.slice(0, i), id: key.slice(i + 1) } }

  // A server time in ms, its fraction kept: a re-ask can come in the second of an answer.
  function stamp(t) { var f = /\.\d+/.exec(t); return Store.stamp(t) + (f ? Number(f[0]) * 1000 : 0) }
  // A row's newest activity: its last ask or its last answer.
  function activity(a) { return Math.max(stamp(a.asked), a.answered !== "" ? stamp(a.answered) : 0) }
  // Waiting for an answer: none yet, or asked again since the last.
  function waiting(a) { return a.answered === "" || stamp(a.asked) > stamp(a.answered) }
  function answers(n) { return n === 1 ? "1 answer" : n + " answers" }
  function meta(a) { return cardView.dayClock(stamp(a.asked)) + "  ·  " + (a.answers === 0 ? "waiting" : answers(a.answers) + (waiting(a) ? "  ·  waiting" : "")) }
  // The receipt under one of pneuma's asks: Answered, else the O's status line
  // as it wrote it, else Saved q<n>; r2d2's asks have none.
  function receipt(a) { return a.host !== toHost ? "" : !waiting(a) ? "Answered" : a.status !== "" ? a.status : "Saved " + a.id }
  // The first card id a receipt names, or "".
  function cardId(line) { var m = /\b([ug][0-9]{1,9})\b/.exec(line); return m ? m[1] : "" }
  // Return in the reader on a receipt naming a listed card: the window or the
  // panel shows the queue with the card at `index` selected.
  signal openCard(int index)

  // Both hosts' asks, each with its host; of one time and number, pneuma's first.
  readonly property var rows: Store.queues.reduce(function (all, q) {
    return all.concat(q.asks.map(function (a) { return Object.assign({}, a, { host: q.host }) }))
  }, []).sort(function (a, b) {
    return root.activity(b) - root.activity(a) || Number(b.id.slice(1)) - Number(a.id.slice(1))
      || (a.host === b.host ? 0 : a.host === "pneuma" ? -1 : 1)
  })

  // --------------------------------------------------------------- unread

  // The answers read are the Store's (Store.qml).
  function unread(a) { return a.answered !== "" && Store.askSeen[Store.askFileKey(a.host, a.id)] !== a.answered }
  readonly property bool anyUnread: rows.some(unread)

  // ------------------------------------------------------------ selection

  // Asks are keyed by host and id (keyOf): each host numbers its own.
  property string selectedKey: ""
  property int lastIndex: 0
  readonly property int sel: rows.map(keyOf).indexOf(selectedKey)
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
  function sayChanged() { cardView.say("The ask changed. Read it again.") }

  // A user's selection (j/k, a click): the keys are the view's again.
  function select(i) {
    if (i < 0 || i >= rows.length) return
    if (field.activeFocus) cardView.focusKeys()
    guard.lost = false
    guard.typedOff = false
    changed = false
    place(i)
  }
  function place(i) {
    lastIndex = i
    selectedKey = keyOf(rows[i])
    show()
    list.positionViewAtIndex(i, ListView.Contain)
  }
  // j/k: the next or previous ask, or a line in the reader.
  function move(step) {
    if (readingKey !== "") scrollTo(readView.contentY + step * metrics.lineSpacing)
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
        var r = split(readingKey)
        if (ask.answered !== (last ? last.at : "")) queueOf(r.host).fetchAsk(r.id, String(root))
      }
      return
    }
    if (readingKey !== "") { closeReader(); if (guard.opened && visible) sayChanged() }
    selectedKey = ""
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
      if (!addressable(ask.host)) return
      if (Date.now() - shownAt >= 400) { armed = keyOf(ask); armTimer.restart() }
      return
    }
    var a = split(armed), q = queueOf(a.host)
    armed = ""
    if (q === null || q.stale) return
    if (q.asking !== "") { error = "An ask is on its way to " + q.host + "; r r again once it lands"; return }
    if (Store.askUnsure !== null) { error = "Checking delivery of the last ask to " + Store.askUnsure.host + "; r r again once it is settled"; return }
    error = ""
    Store.ask(root, q, a.id, "", "")
  }

  // --------------------------------------------------------------- sending

  property string error: ""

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
  // The request id is 32 hex, so any one stands for it.
  readonly property int requestBytes: bytes(JSON.stringify({ text: field.text, request: "0123456789abcdef0123456789abcdef" }))
  // The row the dashboard makes of a text: its first line, trimmed, at most 80 characters.
  function title(text) { return Array.from(text.trim().split("\n")[0]).slice(0, 80).join("") }

  function send() {
    if (!usable || heldElsewhere) return
    error = ""
    if (queue.asking !== "") { error = "An ask is on its way to pneuma; Return sends once it lands"; return }
    if (Store.askUnsure !== null) { error = "Checking delivery of the last ask to " + Store.askUnsure.host + "; Return sends once it is settled"; return }
    if (!/\S/.test(field.text)) { error = "an ask needs text"; return }
    if (textBytes > 8000) { error = "not sent: the text is " + textBytes + " bytes, over the limit of 8000"; return }
    if (requestBytes > 8192) { error = "not sent: the request is " + requestBytes + " bytes, over the limit of 8192 (JSON escaping counts)"; return }
    // A held Return sends once: the key catcher, which has the keys after the send, takes its release.
    guard.enterHeld = true
    Store.ask(root, queue, "", field.text, title(field.text))
    cardView.handBack()
  }

  // Store.qml's askSettled, for a post of this view's.
  function posted(host, again, ok, maybe, message) {
    if (again !== "") {
      if (!ok) error = again + ": " + message
      else if (readingKey === host + "/" + again) queueOf(host).fetchAsk(again, String(root))
      return
    }
    // No reply: the status says Checking delivery until a retry settles it.
    if (ok || maybe) return
    error = message
  }

  // n: the field, with the keys, over a closed reader.
  function focusField() {
    closeReader()
    if (field.enabled) field.forceActiveFocus()
  }
  // Whether the field can address an ask to `host`; if not, says why.
  function addressable(host) {
    if (host === toHost) return true
    cardView.say("Asks to r2d2 come later.")
    return false
  }
  // f: the field, with the keys, starting "About <about>: " in place of any
  // such start; it sends nothing.
  function followUp(about) {
    focusField()
    if (!field.activeFocus) return
    field.text = "About " + about + ": " + field.text.replace(/^About [^:\n]*: /, "")
    field.cursorPosition = field.length
  }

  // --------------------------------------------------------------- reader

  // The ask open in the reader, its record {text, asked, answers} once
  // fetched, or why the fetch failed, and the answer shown (an index into
  // answers). The question and the answer shown both come from that record.
  property string readingKey: ""
  readonly property var readingRow: rows.filter(function (a) { return root.keyOf(a) === root.readingKey })[0] || null
  readonly property string readingReceipt: readingRow ? receipt(readingRow) : ""
  // The card that receipt names, as its index in pneuma's listed cards, or -1.
  readonly property int readingCard: cardId(readingReceipt) === "" ? -1 : cardView.entries.map(guard.keyOf).indexOf(toHost + "/" + cardId(readingReceipt))
  property var record: null
  property string failure: ""
  property int version: -1

  // Return: opens the selected ask, fetches it again after a failure, or opens
  // the card its receipt names.
  function read() {
    if (readingKey === "") {
      if (!ask) return
      if (changed) { sayChanged(); return }
      readingKey = keyOf(ask)
    } else if (failure === "") {
      if (readReceipt.visible && readingCard >= 0) openCard(readingCard)
      return
    }
    failure = ""
    var r = split(readingKey)
    queueOf(r.host).fetchAsk(r.id, String(root))
  }
  function fetched(host, id, ok, r) {
    if (host + "/" + id !== readingKey) return
    if (!ok) { failure = r; return }
    record = r
    version = r.answers.length - 1
    if (version >= 0) Store.markAskRead(host, id, r.answers[version].at)
  }
  function closeReader() { readingKey = ""; record = null; failure = ""; version = -1 }
  function scrollTo(y) { readView.contentY = Math.max(0, Math.min(readView.contentHeight - readView.height, y)) }
  // Space and b: a page down or up, keeping one line.
  function turn(step) { scrollTo(readView.contentY + step * (readView.height - metrics.lineSpacing)) }
  // f starts an ask about the selected ask; the reader's letters: [ and ] the
  // older and newer answer, b, g and G the page up, the top and the end, y
  // copies the answer shown as written, R (markdown) shows it as written or rendered.
  function key(text) {
    if (text === "f" && ask) {
      if (changed) sayChanged()
      else if (addressable(ask.host)) followUp(ask.id)
      return
    }
    if (readingKey === "") return
    if ((text === "[" || text === "]") && version >= 0) { version = Math.max(0, Math.min(record.answers.length - 1, version + (text === "[" ? -1 : 1))); scrollTo(0) }
    else if (text === "b") turn(-1)
    else if (text === "g") scrollTo(0)
    else if (text === "G") scrollTo(readView.contentHeight)
    else if (text === "y" && answerText.answer !== "") Quickshell.clipboardText = answerText.answer
    else if (text === "R" && markdown) answerText.toggleRaw()
  }
  // An answer's rail: which of how many, when, and the re-ask it answers, the
  // last ask after the answer before it.
  function rail(r, v) {
    var from = stamp(v > 0 ? r.answers[v - 1].at : r.asked[0])
    var at = stamp(r.answers[v].at)
    var again = r.asked.slice(1).filter(function (t) { return root.stamp(t) > from && root.stamp(t) <= at }).pop()
    return "answer " + (v + 1) + "/" + r.answers.length + " · " + cardView.dayClock(at) + (again ? " · re-asked " + cardView.dayClock(stamp(again)) : "")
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
    : Store.askUnsure !== null ? "Checking delivery: " + Store.askUnsure.title + " · each good poll of " + Store.askUnsure.host + " asks with the same request id"
    : !usable ? "Can't reach the queue on pneuma (" + queue.reason + "); asking is off until it reconnects"
    : heldElsewhere ? "Being written in " + holder.viewName()
    : posting && Store.askPost.again === "" ? "Sending the ask to " + Store.askPost.host + "..."
    : posting ? "Asking " + Store.askPost.again + " again..."
    : armed !== "" ? "r again asks " + split(armed).id + " again"
    : cardView.note

  // ---- the field, its limits, and the asks
  Column {
    id: form
    visible: root.readingKey === ""
    x: Style.space(18)
    y: Style.space(14)
    width: parent.width - Style.space(36)
    spacing: Style.space(6)

    // The field takes several lines: it grows to six, then scrolls.
    Rectangle {
      id: fieldFrame
      width: parent.width
      height: Math.min(field.implicitHeight, field.topPadding + field.bottomPadding + 6 * fieldMetrics.lineSpacing)
      radius: root.ink.radius
      color: root.ink.alpha("#000000", 0.4)
      border.width: 1
      border.color: field.activeFocus ? root.ink.focus : root.ink.alpha(root.ink.border, 0.9)
      FontMetrics { id: fieldMetrics; font: field.font }
      QQC.ScrollView {
        id: scroller
        anchors.fill: parent
        QQC.TextArea {
          id: field
          objectName: "askField"
          enabled: root.usable && !root.heldElsewhere
          rightPadding: toLabel.width + Style.space(20)
          wrapMode: TextEdit.Wrap
          placeholderText: "A task or a question for pneuma  ·  Return sends it, Shift+Return a new line"
          Component.onCompleted: text = Store.askDraft
          font.family: root.ink.serif
          font.pixelSize: Style.font.title
          color: root.ink.text
          placeholderTextColor: root.ink.ash
          selectionColor: root.ink.alpha(root.ink.gold, 0.35)
          selectedTextColor: root.ink.text
          background: null
          onTextChanged: { root.error = ""; Store.askDraft = text }
          // The n that gave the field the keys, held, types nothing until released.
          Keys.onPressed: function (event) {
            if (event.text === "n" && event.isAutoRepeat && root.guard.nHeld) { event.accepted = true; return }
            if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return
            if (event.modifiers & Qt.ShiftModifier) return
            event.accepted = true
            if (!event.isAutoRepeat) root.send()
          }
          Keys.onReleased: function (event) { if (event.text === "n" && !event.isAutoRepeat) root.guard.nHeld = false }
          Keys.onEscapePressed: root.cardView.focusKeys()
          // As the one-line field did: Tab types nothing into an ask.
          Keys.onTabPressed: function (event) { event.accepted = true }
          Keys.onBacktabPressed: function (event) { event.accepted = true }
          // Disabled under the user's typing (pneuma went stale): the keys go back
          // to the view, locked, so the rest of the sentence acts on nothing. The
          // field keeps its focus in the scroller, a focus scope, once the keys go back.
          onEnabledChanged: if (!enabled && focus && scroller.focus) { root.cardView.focusKeys(); root.guard.lost = true }
        }
      }
      // The frame names, in full, the orchestrator the field's asks go to.
      Text {
        id: toLabel
        anchors.right: parent.right
        anchors.rightMargin: Style.space(10)
        anchors.top: parent.top
        anchors.topMargin: field.topPadding
        text: "Ask pneuma-O"
        color: root.ink.gold
        font.family: root.ink.mono
        font.pixelSize: Style.font.caption
      }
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
    visible: root.readingKey === "" && root.rows.length > 0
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
      readonly property string askKey: root.keyOf(modelData)
      readonly property bool selected: askKey === root.selectedKey
      readonly property string receipt: root.receipt(modelData)
      // A row with a receipt lifts its first line to make room for it.
      readonly property real lift: receipt !== "" ? -Style.space(8) : 0
      width: list.width - Style.space(10)
      height: receipt !== "" ? Style.space(44) : Style.space(28)
      radius: root.ink.radius
      color: selected || rowHover.hovered ? root.ink.raised : "transparent"
      border.width: selected ? 1 : 0
      border.color: root.ink.focus

      Text {
        visible: root.unread(row.modelData)
        x: Style.space(6)
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: row.lift
        text: "●"
        color: root.ink.gold
        font.pixelSize: Style.font.caption - 3
      }
      Text {
        x: Style.space(20)
        width: parent.width - x - rowMeta.implicitWidth - rowHost.implicitWidth - Style.space(30)
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: row.lift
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
        anchors.verticalCenterOffset: row.lift
        text: root.meta(row.modelData)
        textFormat: Text.PlainText
        color: root.waiting(row.modelData) ? root.ink.soapstone : root.ink.ash
        font.family: root.ink.mono
        font.pixelSize: Style.font.caption
      }
      Text {
        id: rowHost
        anchors.right: rowMeta.left
        anchors.rightMargin: Style.space(12)
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: row.lift
        text: row.modelData.host
        textFormat: Text.PlainText
        color: root.ink.ash
        font.family: root.ink.mono
        font.pixelSize: Style.font.caption
      }
      Text {
        id: rowReceipt
        visible: row.receipt !== ""
        x: Style.space(20)
        width: parent.width - x - Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: Style.space(10)
        text: row.receipt
        textFormat: Text.PlainText
        elide: Text.ElideRight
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
    visible: root.readingKey === "" && root.rows.length === 0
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
    visible: root.readingKey !== ""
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
          text: root.split(root.readingKey).id
          textFormat: Text.PlainText
          color: root.ink.text
          font.family: root.ink.serif
          font.pixelSize: Style.font.heading + 3
        }
        Text {
          anchors.verticalCenter: parent.verticalCenter
          text: root.record ? "asked " + root.cardView.dayClock(root.stamp(root.record.asked[0])) : ""
          color: root.ink.ash
          font.family: root.ink.mono
          font.pixelSize: Style.font.caption
        }
      }
      Text {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: root.record && root.waitingSince(root.record) !== "" ? "waiting since " + root.cardView.dayClock(root.stamp(root.waitingSince(root.record))) : ""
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
        AnswerText {
          id: answerText
          visible: text !== ""
          width: parent.width
          ink: root.ink
          answer: root.record && root.version >= 0 ? root.record.answers[root.version].text : ""
          markdown: root.markdown
        }
        // Where the ask stands, under all it holds: its receipt, and the card it names.
        Text {
          id: readReceipt
          visible: text !== "" && root.record !== null
          width: parent.width
          text: root.readingReceipt + (root.readingCard >= 0 ? "  ·  Return opens " + root.cardId(root.readingReceipt) : "")
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: root.ink.soapstone
          font.family: root.ink.mono
          font.pixelSize: Style.font.caption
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
    text: root.readingKey !== "" ? "[ ] older/newer answer  ·  r r ask again  ·  j/k line  ·  Space/b page  ·  g/G top/end  ·  y copy  ·  Esc back  ·  ? keys"
      : "n write  ·  Return read  ·  r r ask again  ·  j/k move  ·  h/l tabs  ·  w web  ·  t theme  ·  Esc close  ·  ? keys"
    color: root.ink.ash
    font.family: root.ink.mono
    font.pixelSize: Style.font.caption
  }
}
