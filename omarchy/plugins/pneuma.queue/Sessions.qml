import QtQuick
import QtQuick.Controls as QQC
import Quickshell
import qs.Commons

// The sessions of a view, the panel's tab (Panel.qml) or the window's section:
// both hosts' Claude Code sessions in one list, grouped by what they need from
// the user, the selected one's detail beside it, and each host's plan usage
// per account on the bottom line. Return opens the selected session's last
// answer in the reader; m gives the message field the keys, and its own Return
// sends. A session's name, ask and answer come from the session: plain text,
// but for the window's reader, which renders an answer's markdown inert.
Item {
  id: root

  // The view's card view (QueueView.qml), for its clock, notice, keys and
  // Guard.qml; the messages' state is the Store's, shared with every view.
  required property QueueView cardView
  property Tones ink
  readonly property Guard guard: cardView.guard
  // The window's reader renders an answer's markdown (AnswerText.qml); R shows it as written.
  property bool markdown: false
  // Too narrow for two panes (the window in a half-width tile): one at a
  // time, the list or the session Return opened from it.
  property bool narrow: false
  property bool inSession: false
  readonly property bool listOnly: narrow && (!inSession || session === null)
  // A switch of layout keeps the session open only under the field's keys or the reader.
  onNarrowChanged: inSession = fieldFocus || reading !== null
  // The message field's claim ran out (120 s without a key).
  signal claimExpired()
  // A view opens on no changed session, and closes its reader and a first i.
  Connections {
    target: root.guard
    function onOpenedChanged() {
      if (root.guard.opened) root.changed = false
      else { root.cutArmed = ""; root.closeReader() }
    }
  }
  Instantiator {
    model: Store.queues
    delegate: Connections {
      required property var modelData
      target: modelData
      function onAnswerFetched(key, ok, reply) { root.fetched(modelData.host, key, ok, reply) }
    }
  }
  // A post settled and its session's draft is now `text`: the field shows it,
  // and gives the keys back once this view's message went.
  Connections {
    target: Store
    function onMessageSettled(view, key, text) {
      if (key !== root.selectedKey) return
      var focused = field.activeFocus
      field.text = text
      if (focused) field.cursorPosition = field.length
      if (view === root && text === "" && focused) root.cardView.handBack()
    }
  }

  // ---- claims: a session's message is written in one view at a time (Store.hold)
  function viewName() { return cardView.name }
  // Under "session:", so no claim of a session can be a card's ("host/id").
  function claimOf(k) { return "session:" + k }
  readonly property string typingKey: field.activeFocus && session !== null ? claimOf(keyOf(session)) : ""
  // The sessions this view holds: none while closed; the field's session, and
  // the sessions of this view's own message posts in flight.
  readonly property var holding: !guard.opened ? [] : (typingKey !== "" ? [typingKey] : []).concat(Store.queues
    .filter(function (q) { return q.messaging !== "" && root.own(q.messaging) })
    .map(function (q) { return root.claimOf(Store.asked[q.messaging].key) }))
  onHoldingChanged: Store.hold(root, holding)
  Component.onDestruction: Store.hold(root, [])
  // The view that holds the selected session, if any.
  readonly property var holder: session !== null ? Store.claims[claimOf(keyOf(session))] || null : null
  readonly property bool heldElsewhere: holder !== null && holder !== root
  // The other view let the session go: its draft may have moved on.
  onHeldElsewhereChanged: if (!heldElsewhere && !field.activeFocus) field.text = Store.messageDrafts[selectedKey] ? Store.messageDrafts[selectedKey].text : ""
  // 120 s without a key in the field ends its claim: the keys go back to the
  // view, locked, so a late key acts on nothing.
  onTypingKeyChanged: if (typingKey !== "") claimTimer.restart(); else claimTimer.stop()
  Timer { id: claimTimer; interval: 120000; onTriggered: { root.cardView.focusKeys(); root.guard.lost = true; root.claimExpired() } }

  // The collector's display states: the word a row shows, its group (an index
  // into `groups`) and its colour.
  readonly property var states: ({
    prompt: { word: "PROMPT", group: 0, tone: "bloodLight" },
    input: { word: "BLOCKED", group: 0, tone: "soapstone" },
    limited: { word: "LIMIT", group: 0, tone: "soapstone" },
    failed: { word: "FAILED", group: 0, tone: "bloodLight" },
    stale: { word: "STALLED", group: 0, tone: "soapstone" },
    working: { word: "working", group: 1, tone: "live" },
    idle: { word: "idle", group: 2, tone: "muted" },
    done: { word: "done", group: 3, tone: "ash" },
    stopped: { word: "stopped", group: 3, tone: "ash" }
  })
  readonly property var groups: ["NEEDS YOU", "WORKING", "IDLE", "FINISHED"]
  // A row's group: a failed or stalled session needs the user only while it is
  // a super or sub orchestrator; any other is FINISHED, keeping its word.
  function group(s) {
    var gone = (s.state === "failed" || s.state === "stale") && s.role !== "super" && s.role !== "sub"
    return gone ? 3 : states[s.state].group
  }

  // Both hosts' sessions by group: NEEDS YOU waiting longest first, WORKING and
  // IDLE by name, FINISHED unread first, then newest answer first, then by name.
  readonly property var rows: Store.sessions().sort(function (a, b) {
    var g = root.group(a), h = root.group(b)
    if (g !== h) return g - h
    if (g === 0) return Store.stamp(a.since) - Store.stamp(b.since)
    if (g === 3) return (root.unread(b) - root.unread(a)) || (root.answerTime(b) - root.answerTime(a))
      || root.label(a).localeCompare(root.label(b))
    return root.label(a).localeCompare(root.label(b))
  })
  readonly property int needYou: rows.filter(function (s) { return root.group(s) === 0 }).length
  // Each host's accounts, r2d2's first, each with its host.
  readonly property var quota: Store.queues.reduce(function (all, q) {
    return all.concat(q.quota.map(function (a) { return Object.assign({ host: q.host }, a) }))
  }, [])
  // Why a host's dashboard could not list its sessions, one line per host.
  readonly property string listErrors: Store.queues.filter(function (q) { return q.sessionsError !== "" })
    .map(function (q) { return q.host + ": sessions not listed (" + q.sessionsError + "); these are the last listed" }).join("     ")

  function label(s) { return s.name || s.id }
  function keyOf(s) { return s.host + "/" + s.key }
  function answerTime(s) { return s.answer ? Store.stamp(s.answer.at) : 0 }
  function stale(s) { return Store.staleQueues.some(function (q) { return q.host === s.host }) }
  // Tokens of the last request in thousands, — before the first captured turn.
  function context(s) { return s.context === null ? "—" : Math.round(s.context / 1000) + "k" }
  // An answer's size: bytes under 1 KB, else KB to a tenth.
  function size(bytes) { return bytes < 1024 ? bytes + " B" : (bytes / 1024).toFixed(1) + " KB" }
  // A reset time: its clock today, else its weekday and clock.
  function resets(t) {
    var d = new Date(Store.stamp(t))
    var day = d.toDateString() === new Date(cardView.now).toDateString()
    return (day ? "" : ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][d.getDay()] + " ") + Qt.formatTime(d, "HH:mm")
  }

  // A row's state word: a session waiting at the usage limit names its reset.
  function word(s) { return s.state === "limited" && s.waitUntil ? "WAITS " + resets(s.waitUntil) : states[s.state].word }
  // What a wait at the usage limit means for the session.
  function waitLine(s) {
    if (s.state !== "limited" || s.terminal !== false) return ""
    if (!s.waitUntil) return "At the usage limit. No reset time known: it will not resume by itself."
    return "At the usage limit" + (s.since ? " since " + cardView.clock(s.since) : "") + ". Resumes by itself after " + resets(s.waitUntil) + "."
  }

  // -------------------------------------------------------------- message

  // A message goes to a background session not at the usage limit, on a host
  // whose dashboard takes messages (its rows carry `terminal`); while the host
  // cannot be reached the field shows but is off. Only the field's own Return
  // sends, so no key of the panel can.
  function hasField(s) { return s !== null && s.terminal === false && s.state !== "limited" }
  function canSend(s) { return hasField(s) && !stale(s) }
  function queueOf(s) { return Store.queues.filter(function (q) { return q.host === s.host })[0] }
  readonly property bool fieldFocus: field.activeFocus
  // The drafts, posts in flight, sent texts and notes are the Store's (Store.qml).
  function noteOf(s) { var n = Store.notes[keyOf(s)]; return n && n.sent === Store.sentOf(s) ? n.text : "" }
  // The message a first i armed, for 2 s: a second i cuts the session's turn.
  property string cutArmed: ""
  Timer { id: cutTimer; interval: 2000; onTriggered: root.cutArmed = "" }
  // A session a poll put under the selection, not the user: x, i i, m and
  // Return send nothing to it until j/k, a click on another row or reopening
  // the panel.
  property bool changed: false
  function sayChanged() { cardView.say("The session changed. Read it again.") }

  // The dashboard refuses a text over 6000 bytes in UTF-8, and a body over 8192
  // bytes: the text JSON-escaped, as queue.sh's jq writes it, and 100 bytes of
  // id, key and braces.
  function bodyBytes(t) { return bytes(JSON.stringify(t)) - 2 + 100 }
  function tooLong(t) { return bytes(t) > 6000 || bodyBytes(t) > 8192 }
  // The text's size in UTF-8, as the dashboard counts it.
  function bytes(t) {
    var n = 0
    for (var i = 0; i < t.length; i++) {
      var c = t.charCodeAt(i)
      if (c < 0x80) n += 1
      else if (c < 0x800) n += 2
      else if (c >= 0xd800 && c < 0xdc00) { n += 4; i++ }
      else n += 3
    }
    return n
  }
  // A random (version 4) UUID, a message's id.
  function uuid() {
    var h = ""
    for (var i = 0; i < 32; i++) h += Math.floor(Math.random() * 16).toString(16)
    return h.slice(0, 8) + "-" + h.slice(8, 12) + "-4" + h.slice(13, 16) + "-" + "89ab"[Math.floor(Math.random() * 4)] + h.slice(17, 20) + "-" + h.slice(20)
  }
  // Whether the session's prompt cache has likely expired: its last turn over an hour ago.
  function cold(s) { return s.answer !== null && cardView.now - Store.stamp(s.answer.at) > 3600000 }
  // What a message would cost: whom it wakes, and the cache it reads or writes again.
  function cost(s) {
    var head = "wakes " + label(s) + " only · "
    if (s.answer === null) return head + "no turn captured yet · cost unknown"
    var m = Math.max(0, Math.floor((cardView.now - Store.stamp(s.answer.at)) / 60000))
    var ago = (m < 60 ? m + " m" : m < 1440 ? Math.floor(m / 60) + " h" : Math.floor(m / 1440) + " d") + " ago"
    if (!cold(s)) return head + "WARM, last turn " + ago + " · " + context(s) + " tokens read from cache"
    return head + "COLD, last turn " + ago + " · rewrites " + context(s) + " tokens" + (s.coldUsd !== null ? " ≈ $" + s.coldUsd.toFixed(2) + " at list price" : "")
  }

  // m: the field takes the keys, where it shows, its cursor at the end; a
  // message that failed gives its text back to an empty field, when its whole
  // text is known.
  function focusField() {
    if (changed) { sayChanged(); return }
    if (!canSend(session) || !fieldView.visible || heldElsewhere) return
    var m = session.sent
    if (m && m.state === "failed" && field.text === "") {
      if (m.id in Store.texts) field.text = Store.texts[m.id]
      else Store.note(keyOf(session), Store.titleOnly)
    }
    field.cursorPosition = field.length
    field.forceActiveFocus()
  }
  // The field's Return: one message, unless the session changed, another view
  // holds it, it is empty or too long, or one is in flight to that host.
  function send() {
    if (changed) { sayChanged(); return }
    if (heldElsewhere) return
    var s = session, text = field.text
    if (canSend(s) && queueOf(s).messaging !== "" && !own(queueOf(s).messaging)) { cardView.say("Another message is on its way to " + s.host + "; Return sends once it lands"); return }
    if (!canSend(s) || queueOf(s).messaging !== "" || text.trim() === "" || tooLong(text)) return
    var k = keyOf(s), d = Store.messageDrafts[k]
    var id = d && d.id !== "" ? d.id : uuid()
    Store.messageDrafts[k] = { text: text, id: id }
    Store.note(k, "")
    Store.asked[id] = { key: k, route: "send", text: text, view: root }
    queueOf(s).sendMessage(s.key, id, text)
  }
  // Whether the message post in flight under `id` is this view's.
  function own(id) { var p = Store.asked[id]; return p !== undefined && p.view === root }
  // The selected session's queued message: i, then i within 2 s, sends it now;
  // x cancels it. Neither acts on anything else, nor while another view holds it.
  function queued() {
    var s = session
    return s !== null && s.sent && s.sent.state === "queued" && !stale(s) && queueOf(s).messaging === "" && !heldElsewhere ? s : null
  }
  function interrupt() {
    if (changed) { sayChanged(); return }
    var s = queued()
    if (!s) return
    if (cutArmed !== s.sent.id) { cutArmed = s.sent.id; cutTimer.restart(); return }
    cutArmed = ""
    Store.note(keyOf(s), "")
    Store.asked[s.sent.id] = { key: keyOf(s), route: "now", view: root }
    queueOf(s).sendNow(s.sent.id)
  }
  function cancel() {
    if (changed) { sayChanged(); return }
    var s = queued()
    if (!s) return
    Store.note(keyOf(s), "")
    Store.asked[s.sent.id] = { key: keyOf(s), route: "cancel", text: Store.texts[s.sent.id], view: root }
    queueOf(s).sendCancel(s.sent.id)
  }
  // Whether the session's message is being posted.
  function sending(s) {
    var q = queueOf(s), p = Store.asked[q.messaging]
    return q.messaging !== "" && own(q.messaging) && p.route === "send" && p.key === keyOf(s)
  }
  // The row's mark where the unread dot goes: the message in flight, waiting, delivered or failed.
  function glyph(s) {
    if (sending(s)) return "…"
    var state = s.sent ? s.sent.state : ""
    return state === "queued" || state === "delivering" ? "→" : state === "delivered" ? "✓" : state === "failed" ? "✗" : ""
  }
  // The line under the session's message: its post in flight, why its post
  // failed, what a second i cuts, or its state.
  function stateLine(s) {
    if (sending(s)) return "SENDING"
    if (noteOf(s)) return noteOf(s)
    var m = s.sent
    if (!m) return ""
    if (cutArmed === m.id) return "i again: cuts its turn" + (/^a background command runs/.test(m.detail) ? "; 1 background command keeps running unheard" : "")
    if (m.state === "queued") return "QUEUED · " + (m.detail ? m.detail + " · " : "") + "i i interrupt · x cancel"
    if (m.state === "delivering") return "DELIVERING"
    if (m.state === "delivered") return "DELIVERED · waiting for the answer"
    if (m.state === "answered") return "ANSWERED " + cardView.dayClock(Store.stamp(s.answer.at))
    if (m.state === "failed") return "NOT DELIVERED: " + m.detail + " · m to edit and resend"
    return ""
  }
  function lineTone(s) {
    if (noteOf(s) || (s.sent && s.sent.state === "failed" && !sending(s))) return root.ink.bloodLight
    return s.sent && cutArmed === s.sent.id ? root.ink.soapstone : root.ink.muted
  }
  // The question as sent: YOU, its time and its first 200 characters.
  function you(s) { return s.sent && s.sent.state !== "cancelled" ? "YOU " + cardView.clock(s.sent.at) + "  " + s.sent.title : "" }
  // The reader shows the answer to the session's message: answered, and the
  // answer fetched is its newest.
  readonly property bool answerShown: session !== null && reply !== null && !!session.sent && session.sent.state === "answered"
    && session.answer !== null && reply.at === session.answer.at

  // --------------------------------------------------------------- unread

  // The answers read are the Store's (Store.qml).
  function unread(s) { return s.answer !== null && Store.seen[keyOf(s)] !== s.answer.at }

  // ------------------------------------------------------------ selection

  property string selectedKey: ""
  // The field shows the selected session's own draft; a first i is disarmed.
  onSelectedKeyChanged: {
    cutArmed = ""
    field.text = Store.messageDrafts[selectedKey] ? Store.messageDrafts[selectedKey].text : ""
  }
  property int lastIndex: 0
  readonly property int sel: rows.map(function (s) { return root.keyOf(s) }).indexOf(selectedKey)
  readonly property var session: sel >= 0 ? rows[sel] : null

  // A user's selection (j/k, a click): the keys are the panel's, unlocked,
  // and the session is no changed one.
  function select(i) {
    cardView.focusKeys()
    guard.lost = false
    guard.typedOff = false
    changed = false
    place(i)
  }
  function place(i) {
    lastIndex = i
    selectedKey = keyOf(rows[i])
    list.positionViewAtIndex(i, ListView.Contain)
  }
  // j/k: the next or previous session, or a line in the reader.
  function move(step) {
    if (reading !== null) scrollTo(answerView.contentY + step * lineHeight)
    else if (rows.length > 0) select(Math.max(0, Math.min(rows.length - 1, sel + step)))
  }
  // A new list keeps the selected session, or the place of one that left it,
  // in view. The session in that place is a changed one, and the reader, open
  // on the one that left, closes.
  function keep() {
    if (sel >= 0) list.positionViewAtIndex(sel, ListView.Contain)
    else if (rows.length > 0) {
      place(Math.min(lastIndex, rows.length - 1))
      changed = true
      closeReader()
      if (guard.opened && visible) sayChanged()
    }
  }
  onRowsChanged: Qt.callLater(keep)

  // --------------------------------------------------------------- reader

  // The session open in the reader, its answer {key, at, text, cut} once
  // fetched, or why the fetch failed. The text goes when the reader closes.
  property var reading: null
  property var reply: null
  property string failure: ""
  readonly property real lineHeight: answerText.lineCount > 0 ? answerText.contentHeight / answerText.lineCount : 0
  // The answer as written, what y copies.
  readonly property string answer: reply ? reply.text + (reply.cut ? "\n[cut at 64 KiB; the full text is in the session]" : "") : ""

  // Return: in the narrow list opens the selected session, else reads its answer.
  function returnKey() {
    if (!listOnly) read()
    else if (session !== null) inSession = true
  }

  // Return: opens the selected session's answer, or fetches it again after a failure.
  function read() {
    if (reading === null) {
      if (changed) { sayChanged(); return }
      if (!session || !session.answer) return
      reading = session
      Store.markRead(session)
    } else if (failure === "") return
    failure = ""
    Store.queues.filter(function (q) { return q.host === root.reading.host })[0].fetchAnswer(reading.key, String(root))
  }
  function fetched(host, key, ok, r) {
    if (reading === null || reading.host !== host || reading.key !== key) return
    if (ok) reply = r
    else failure = r
  }
  function closeReader() { reading = null; reply = null; failure = "" }
  function scrollTo(y) { answerView.contentY = Math.max(0, Math.min(answerView.contentHeight - answerView.height, y)) }
  // Space and b: a page down or up, keeping one line.
  function turn(step) { scrollTo(answerView.contentY + step * (answerView.height - lineHeight)) }
  // m gives the message field the keys; the reader's letters: b, g and G the
  // top and the end, y copies the whole text as written, R (markdown) shows
  // it as written or rendered. The narrow list takes none.
  // o: the drop-down terminal on the selected session's tab; whether there was one.
  // Not on a done, stopped or failed session: the board would resume it (claude attach).
  function terminal() {
    var s = chosen()
    if (s === null) return false
    if (s.state === "done" || s.state === "stopped" || s.state === "failed") { cardView.say(label(s) + " is not running; o opens only a running session"); return false }
    queueOf(s).terminal(s.id, label(s))
    return true
  }
  // The selected session if the user chose it; else null, saying so when a poll put it under the selection.
  function chosen() {
    if (changed) { sayChanged(); return null }
    return session
  }
  function key(text) {
    if (listOnly) return
    if (text === "m") focusField()
    else if (text === "i") interrupt()
    if (reading === null) return
    if (text === "b") turn(-1)
    else if (text === "g") scrollTo(0)
    else if (text === "G") scrollTo(answerView.contentHeight)
    else if (text === "y" && root.reply !== null) Quickshell.clipboardText = answer
    else if (text === "R" && markdown) answerText.toggleRaw()
  }

  // ----------------------------------------------------------------- view

  Item {
    id: top
    width: parent.width
    height: parent.height - (strip.visible ? strip.height : 0)

    // ---- list
    Item {
      id: listPane
      objectName: "sessionList"
      visible: root.rows.length > 0 && root.reading === null && (!root.narrow || root.listOnly)
      // Cached as a texture, as the card list is, so the embers do not redraw it.
      layer.enabled: true
      width: root.narrow ? parent.width : Math.round(parent.width * 0.5)
      height: parent.height

      ListView {
        id: list
        anchors.fill: parent
        anchors.margins: Style.space(10)
        anchors.leftMargin: Style.space(12)
        clip: true
        model: root.rows
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: Scroll { ink: root.ink }

        delegate: Column {
          id: row
          required property var modelData
          required property int index
          readonly property string rowKey: root.keyOf(modelData)
          readonly property var look: root.states[modelData.state]
          readonly property int group: root.group(modelData)
          readonly property bool selected: rowKey === root.selectedKey
          // Selected with an answer: the chip that reads it stands in for the
          // cells, all of which the detail beside the list shows.
          readonly property bool offers: selected && modelData.answer !== null && !root.narrow
          width: list.width - Style.space(10)

          // A group's name above its first row, so it scrolls with its rows.
          Text {
            visible: row.index === 0 || root.group(root.rows[row.index - 1]) !== row.group
            height: Style.space(24)
            verticalAlignment: Text.AlignBottom
            bottomPadding: Style.space(5)
            text: root.groups[row.group]
            color: root.ink.ash
            font.family: root.ink.serif
            font.pixelSize: Style.font.caption
            font.letterSpacing: 4

            // Once per group, at the right end of its name's line.
            Text {
              x: row.width - width - Style.space(6)
              anchors.baseline: parent.baseline
              text: root.narrow ? "Return opens a session" : "Return reads a session's full answer"
              color: root.ink.muted
              font.family: root.ink.serif
              font.pixelSize: Style.font.caption
            }
          }

          Rectangle {
            width: parent.width
            height: Style.space(26)
            radius: root.ink.radius
            color: row.selected || rowHover.hovered ? root.ink.raised : "transparent"
            border.width: row.selected ? 1 : 0
            border.color: root.ink.focus
            // A row of a host that cannot be reached is its last-seen state: dimmed.
            opacity: root.stale(row.modelData) ? 0.6 : 1

            Rectangle {
              visible: row.group === 0
              x: 1; y: 1
              width: root.ink.eva ? 6 : 3
              height: parent.height - 2
              color: root.ink[row.look.tone]
            }
            Dot { visible: root.glyph(row.modelData) === "" && root.unread(row.modelData); x: Style.space(6) }
            Text {
              visible: text !== ""
              x: Style.space(4)
              anchors.verticalCenter: parent.verticalCenter
              text: root.glyph(row.modelData)
              color: text === "✗" ? root.ink.bloodLight : root.ink.gold
              font.pixelSize: Style.font.caption - 1
            }

            Row {
              anchors.fill: parent
              anchors.leftMargin: Style.space(12)
              anchors.rightMargin: Style.space(6)
              spacing: Style.space(6)

              Text {
                width: parent.width - Style.space(230) - 5 * parent.spacing
                anchors.verticalCenter: parent.verticalCenter
                text: root.label(row.modelData)
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                color: row.selected ? root.ink.text : root.ink.alpha(root.ink.text, 0.88)
                font.family: root.ink.serif
                font.pixelSize: Style.font.body
              }
              Cell { visible: !row.offers; width: Style.space(34); text: row.modelData.terminal === true ? "term" : row.modelData.role || "·" }
              Cell {
                visible: !row.offers
                width: Style.space(96)
                text: root.word(row.modelData) + (root.stale(row.modelData) ? "?" : "")
                color: root.ink[row.look.tone]
              }
              Cell {
                visible: !row.offers
                width: Style.space(28)
                horizontalAlignment: Text.AlignRight
                text: root.cardView.age(row.group === 0 ? row.modelData.since : row.modelData.started)
              }
              Cell { visible: !row.offers; width: Style.space(32); horizontalAlignment: Text.AlignRight; text: root.context(row.modelData) }
              Cell {
                visible: !row.offers
                width: Style.space(40)
                horizontalAlignment: Text.AlignRight
                text: row.modelData.host
                color: row.modelData.host === "pneuma" ? root.ink.local : root.ink.muted
              }
            }

            // Return, or a click here, reads the answer.
            Rectangle {
              visible: row.offers
              anchors.right: parent.right
              anchors.rightMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              width: chip.implicitWidth + Style.space(12)
              height: chip.implicitHeight + Style.space(4)
              radius: root.ink.radius
              color: root.ink.alpha(root.ink.focus, 0.12)
              border.width: 1
              border.color: root.ink.alpha(root.ink.focus, 0.6)

              Text {
                id: chip
                anchors.centerIn: parent
                text: row.modelData.answer ? "Return  read answer · " + root.size(row.modelData.answer.bytes) : ""
                textFormat: Text.PlainText
                color: root.ink.focus
                font.family: root.ink.mono
                font.pixelSize: Style.font.caption
              }
              TapHandler { onTapped: root.read() }
            }

            HoverHandler { id: rowHover }
            // A tap on the chip reaches this handler too. On the row already
            // selected a click keeps a changed session changed: it may be aimed
            // at the one that left. The second tap of a double click reads. In
            // the narrow list a click opens the session.
            TapHandler {
              onSingleTapped: { var keep = row.selected && root.changed; root.select(row.index); root.changed = keep; if (root.narrow) root.inSession = true }
              onDoubleTapped: root.read()
            }
          }
        }
      }
    }

    Rectangle {
      visible: listPane.visible && !root.narrow
      x: listPane.width
      width: 1
      height: parent.height
      gradient: Gradient {
        GradientStop { position: 0; color: root.ink.alpha(root.ink.border, 0.2) }
        GradientStop { position: 0.5; color: root.ink.border }
        GradientStop { position: 1; color: root.ink.alpha(root.ink.border, 0.2) }
      }
    }

    // ---- detail
    Item {
      id: detail
      objectName: "sessionDetail"
      visible: root.session !== null && root.reading === null && !root.listOnly
      layer.enabled: true
      x: root.narrow ? 0 : listPane.width + 1
      width: parent.width - x
      height: parent.height

      Column {
        x: Style.space(18)
        y: Style.space(14)
        width: parent.width - Style.space(36)
        spacing: Style.space(10)

        Item {
          width: parent.width
          height: name.implicitHeight
          Row {
            spacing: Style.space(8)
            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(6)
              height: width
              rotation: root.ink.eva ? 0 : 45
              antialiasing: true
              color: root.session ? root.ink[root.states[root.session.state].tone] : root.ink.gold
            }
            Text {
              id: name
              width: Math.min(implicitWidth, detail.width - Style.space(60) - meta.implicitWidth)
              text: root.session ? root.label(root.session) : ""
              textFormat: Text.PlainText
              elide: Text.ElideRight
              color: root.ink.text
              font.family: root.ink.serif
              font.pixelSize: Style.font.heading + 3
            }
          }
          Text {
            id: meta
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.session ? [root.session.role, root.session.host, root.session.id].filter(Boolean).join("  ·  ") : ""
            textFormat: Text.PlainText
            color: root.ink.ash
            font.family: root.ink.mono
            font.pixelSize: Style.font.caption
          }
        }

        // The state and how long it has lasted, which prompt, the age, the context.
        Flow {
          width: parent.width
          spacing: Style.space(16)
          Text {
            text: root.session ? root.word(root.session) + (root.stale(root.session) ? "?" : "")
              + (root.group(root.session) === 0 ? " " + root.cardView.age(root.session.since) : "") : ""
            color: root.session ? root.ink[root.states[root.session.state].tone] : root.ink.ash
            font.family: root.ink.serif
            font.pixelSize: Style.font.body
            font.letterSpacing: 2
          }
          Text {
            visible: text !== ""
            text: root.session && root.session.waitingFor ? root.session.waitingFor : ""
            textFormat: Text.PlainText
            color: root.ink.soapstone
            font.family: root.ink.serif
            font.pixelSize: Style.font.body
          }
          Text {
            text: root.session ? "started " + root.cardView.age(root.session.started) + " ago" : ""
            color: root.ink.muted
            font.family: root.ink.serif
            font.pixelSize: Style.font.body
          }
          Text {
            text: root.session ? "context " + root.context(root.session) : ""
            color: root.ink.muted
            font.family: root.ink.serif
            font.pixelSize: Style.font.body
          }
        }

        Text {
          visible: text !== ""
          width: parent.width
          text: root.session && root.session.ask ? "Waiting for: " + root.session.ask : ""
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: root.ink.text
          font.family: root.ink.serif
          font.pixelSize: Style.font.title
        }

        Text {
          visible: text !== ""
          width: parent.width
          text: root.session ? root.waitLine(root.session) : ""
          wrapMode: Text.Wrap
          color: root.ink.soapstone
          font.family: root.ink.serif
          font.pixelSize: Style.font.title
        }

        // ---- the message sent last, and where it is
        Text {
          visible: text !== ""
          width: parent.width
          text: root.session ? root.you(root.session) : ""
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          maximumLineCount: 3
          elide: Text.ElideRight
          color: root.ink.text
          font.family: root.ink.serif
          font.pixelSize: Style.font.body
        }
        Text {
          visible: text !== ""
          width: parent.width
          text: root.session ? root.stateLine(root.session) : ""
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: root.session ? root.lineTone(root.session) : root.ink.muted
          font.family: root.ink.serif
          font.pixelSize: Style.font.body
          font.letterSpacing: 1
        }
        // The panel's notice (say), as the queue tab shows it under a card.
        Text {
          visible: text !== ""
          width: parent.width
          text: root.cardView.note
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: root.ink.muted
          font.family: root.ink.serif
          font.pixelSize: Style.font.body
        }

        Item { width: 1; height: Style.space(6) }

        Row {
          visible: root.session !== null && root.session.answer !== null
          spacing: Style.space(10)
          Text {
            text: root.session && root.session.answer ? "LAST ANSWER  " + root.cardView.dayClock(Store.stamp(root.session.answer.at)) : ""
            color: root.ink.ash
            font.family: root.ink.serif
            font.pixelSize: Style.font.caption
            font.letterSpacing: 2
          }
          Dot { visible: root.session !== null && root.unread(root.session) }
        }
        Text {
          visible: text !== ""
          width: parent.width
          text: root.session && root.session.answer ? root.session.answer.title : ""
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: root.ink.alpha(root.ink.text, 0.9)
          font.family: root.ink.serif
          font.pixelSize: Style.font.title
        }
      }

      // ---- a message to the session: why it cannot take one, or the field
      // and what a message would cost; above the key hints, or in the reader
      // between the answer and its key line
      Column {
        id: messageBox
        parent: root.reading !== null ? reader : detail
        visible: root.session !== null && root.session.terminal !== undefined
        x: root.reading !== null ? 0 : Style.space(18)
        y: parent.height - height - (root.reading !== null ? readFoot.height + Style.space(17)
          : keyLine.height + Style.space(20) + (readHint.visible ? readHint.height + Style.space(6) : 0))
        width: parent.width - 2 * x
        spacing: Style.space(6)

        Text {
          visible: root.session !== null && root.session.terminal === true
          text: "TERMINAL SESSION · type in its terminal"
          color: root.ink.ash
          font.family: root.ink.serif
          font.pixelSize: Style.font.body
          font.letterSpacing: 2
        }
        Text {
          visible: root.session !== null && root.session.terminal === false && root.session.state === "limited"
          text: !visible ? "" : "at the usage limit" + (root.session.waitUntil ? " until " + root.resets(root.session.waitUntil) : "")
          color: root.ink.ash
          font.family: root.ink.serif
          font.pixelSize: Style.font.body
          font.letterSpacing: 2
        }
        // Where its message is being written, while another view's field has it.
        Text {
          visible: root.heldElsewhere
          width: parent.width
          text: visible ? "Being written in " + root.holder.viewName() : ""
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: root.ink.soapstone
          font.family: root.ink.serif
          font.pixelSize: Style.font.body
        }
        // One to four lines, then it scrolls.
        Flickable {
          id: fieldView
          visible: root.hasField(root.session)
          width: parent.width
          height: Math.min(field.implicitHeight, field.topPadding + field.bottomPadding + 4 * fieldLine.lineSpacing)
          FontMetrics { id: fieldLine; font: field.font }

          QQC.TextArea.flickable: QQC.TextArea {
            id: field
            enabled: root.canSend(root.session) && !root.heldElsewhere
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            font.family: root.ink.serif
            font.pixelSize: Style.font.title
            color: root.ink.text
            selectionColor: root.ink.alpha(root.ink.gold, 0.35)
            selectedTextColor: root.ink.text
            background: Rectangle {
              radius: root.ink.radius
              color: root.ink.alpha("#000000", 0.4)
              border.width: 1
              border.color: field.activeFocus ? root.ink.focus : root.ink.alpha(root.ink.border, 0.9)
            }
            // The empty field's line, in plain text: a placeholderText would
            // render the session's name as styled text.
            Text {
              objectName: "fieldHint"
              visible: field.length === 0 && field.preeditText === ""
              x: field.leftPadding
              y: field.topPadding
              width: field.width - field.leftPadding - field.rightPadding
              text: !root.session ? "" : root.stale(root.session) ? "Can't reach " + root.session.host + "; sending is off until it reconnects"
                : "Message " + root.label(root.session)
              textFormat: Text.PlainText
              elide: Text.ElideRight
              font: field.font
              color: root.ink.ash
            }
            // A changed text is a new message: its draft drops the id.
            onTextChanged: {
              var k = root.selectedKey, d = Store.messageDrafts[k]
              if (text === "") delete Store.messageDrafts[k]
              else Store.messageDrafts[k] = { text: text, id: d && d.text === text ? d.id : "" }
            }
            // Return sends, Shift+Return starts a line; neither reaches the panel.
            // While its message is posted the field takes no key but Esc, so the
            // rest of the sentence acts on nothing.
            Keys.onPressed: function (event) {
              claimTimer.restart()
              if (root.sending(root.session)) { event.accepted = true; return }
              if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return
              event.accepted = true
              if (event.modifiers & Qt.ShiftModifier) insert(cursorPosition, "\n")
              else if (!event.isAutoRepeat) root.send()
            }
            Keys.onEscapePressed: root.cardView.focusKeys()
            // Whatever takes the keys from the field (a tab, a closed panel, the
            // field hidden or off) gives them to the panel. Turned off under the
            // user's typing (its session gone, at the limit or its host out of
            // reach), the field keeps its focus and would take the keys again
            // when it turns on, for whichever session is selected then: the
            // panel takes them locked instead (lost), and the rest of the typing
            // acts on nothing.
            onActiveFocusChanged: if (!activeFocus) {
              if (focus) root.guard.lost = true
              Qt.callLater(function () { if (!field.activeFocus || root.guard.lost) root.cardView.focusKeys() })
            }
          }
        }
        Row {
          visible: fieldView.visible
          width: parent.width
          spacing: Style.space(12)
          Text {
            width: parent.width - (count.visible ? count.width + parent.spacing : 0)
            text: root.hasField(root.session) ? root.cost(root.session) : ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: root.hasField(root.session) && root.cold(root.session) ? root.ink.bloodLight : root.ink.muted
            font.family: root.ink.mono
            font.pixelSize: Style.font.caption
          }
          Text {
            id: count
            visible: field.text !== ""
            text: root.bytes(field.text) + " / 6000 bytes" + (root.bodyBytes(field.text) > 8192 ? ", " + root.bodyBytes(field.text) + " / 8192 as sent" : "")
            color: root.tooLong(field.text) ? root.ink.bloodLight : root.ink.ash
            font.family: root.ink.mono
            font.pixelSize: Style.font.caption
          }
        }
        Text {
          visible: fieldView.visible && root.session.state === "working"
          text: "in a turn: the message waits for its end"
          color: root.ink.muted
          font.family: root.ink.mono
          font.pixelSize: Style.font.caption
        }
      }

      Text {
        id: readHint
        visible: root.session !== null && root.session.answer !== null
        // Return in the message field sends: blank while it has the keys.
        opacity: root.fieldFocus ? 0 : 1
        anchors.left: keyLine.left
        anchors.bottom: keyLine.top
        anchors.bottomMargin: Style.space(6)
        text: "Return reads the full answer"
        color: root.ink.text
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
        text: root.fieldFocus ? "Return send  ·  Shift+Return new line  ·  Esc keys"
          : (root.canSend(root.session) && !root.heldElsewhere ? "m message  ·  " : "") + "j/k move  ·  h/l tabs  ·  w web  ·  t theme  ·  Esc " + (root.narrow ? "back" : "close") + "  ·  ? keys"
        color: root.ink.ash
        font.family: root.ink.mono
        font.pixelSize: Style.font.caption
      }
    }

    // ---- the answer reader, over both panes
    Item {
      id: reader
      visible: root.reading !== null
      anchors.fill: parent
      anchors.leftMargin: Style.space(18)
      anchors.rightMargin: Style.space(18)
      anchors.topMargin: Style.space(14)
      anchors.bottomMargin: Style.space(10)

      Item {
        id: readHead
        width: parent.width
        height: readName.implicitHeight
        Row {
          spacing: Style.space(8)
          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(6)
            height: width
            rotation: root.ink.eva ? 0 : 45
            antialiasing: true
            color: root.reading ? root.ink[root.states[root.reading.state].tone] : root.ink.gold
          }
          Text {
            id: readName
            width: Math.min(implicitWidth, readHead.width - readWhere.implicitWidth - readMeta.implicitWidth - Style.space(60))
            text: root.reading ? root.label(root.reading) : ""
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.ink.text
            font.family: root.ink.serif
            font.pixelSize: Style.font.heading + 3
          }
          Text {
            id: readWhere
            anchors.verticalCenter: parent.verticalCenter
            text: root.reading ? [root.reading.role, root.reading.host].filter(Boolean).join("  ·  ") : ""
            textFormat: Text.PlainText
            color: root.ink.ash
            font.family: root.ink.mono
            font.pixelSize: Style.font.caption
          }
        }
        // The answer's time and size, and the lines in view.
        Text {
          id: readMeta
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: root.reply ? root.cardView.dayClock(Store.stamp(root.reply.at)) + " · " + (root.reply.text.length / 1024).toFixed(1) + " KB · line "
            + (Math.round(answerView.contentY / root.lineHeight) + 1) + "-"
            + Math.min(answerText.lineCount, Math.round((answerView.contentY + answerView.height) / root.lineHeight)) + " of " + answerText.lineCount : ""
          color: root.ink.ash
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

      // The message sent last: the question, then ANSWER, or its state and the
      // answer before it, dimmed.
      Column {
        id: question
        visible: root.session !== null && root.you(root.session) !== ""
        y: readRule.y + Style.space(9)
        width: parent.width
        spacing: Style.space(4)
        Text {
          width: parent.width
          text: root.session ? root.you(root.session) : ""
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          maximumLineCount: 3
          elide: Text.ElideRight
          color: root.ink.text
          font.family: root.ink.serif
          font.pixelSize: Style.font.body
        }
        Text {
          visible: text !== ""
          width: parent.width
          text: !root.session ? "" : root.answerShown ? "ANSWER " + root.cardView.dayClock(Store.stamp(root.reply.at)) : root.stateLine(root.session)
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: root.answerShown || !root.session ? root.ink.ash : root.lineTone(root.session)
          font.family: root.ink.serif
          font.pixelSize: Style.font.caption
          font.letterSpacing: 2
        }
        Text {
          visible: !root.answerShown && root.reply !== null
          text: root.reply ? "EARLIER ANSWER " + root.cardView.dayClock(Store.stamp(root.reply.at)) : ""
          color: root.ink.ash
          font.family: root.ink.serif
          font.pixelSize: Style.font.caption
          font.letterSpacing: 2
        }
      }

      Flickable {
        id: answerView
        y: question.visible ? question.y + question.height + Style.space(9) : readRule.y + Style.space(9)
        width: parent.width
        height: (messageBox.visible ? messageBox.y : footRule.y) - y - Style.space(8)
        opacity: question.visible && !root.answerShown ? 0.6 : 1
        clip: true
        contentHeight: answerText.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: Scroll { ink: root.ink }

        AnswerText {
          id: answerText
          width: answerView.width - Style.space(10)
          ink: root.ink
          answer: root.answer
          markdown: root.markdown
        }
      }
      Text {
        visible: root.reply === null
        anchors.centerIn: answerView
        width: answerView.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: root.failure !== "" ? root.failure + "  ·  Return retries" : "FETCHING"
        textFormat: Text.PlainText
        color: root.failure !== "" ? root.ink.bloodLight : root.ink.ash
        font.family: root.ink.serif
        font.pixelSize: Style.font.body
        font.letterSpacing: root.failure !== "" ? 0 : 4
      }

      Rectangle {
        id: footRule
        y: parent.height - readFoot.height - Style.space(8)
        width: parent.width
        height: 1
        color: root.ink.alpha(root.ink.border, 0.8)
      }
      Text {
        id: readFoot
        anchors.bottom: parent.bottom
        text: root.fieldFocus ? "Return send  ·  Shift+Return new line  ·  Esc keys"
          : (root.canSend(root.session) && !root.heldElsewhere ? "m message  ·  " : "") + "j/k line  ·  Space/b page  ·  g/G top/end  ·  y copy all  ·  "
            + (root.markdown ? (answerText.raw ? "R rendered  ·  " : "R as written  ·  ") : "") + "Esc back  ·  ? keys"
        color: root.ink.ash
        font.family: root.ink.mono
        font.pixelSize: Style.font.caption
      }
    }

    // ---- no session on either host: the bonfire, above the quota strip
    Column {
      visible: root.cardView.heard && root.rows.length === 0 && root.reading === null
      anchors.centerIn: parent
      spacing: Style.space(12)

      Bonfire {
        visible: !root.ink.eva
        anchors.horizontalCenter: parent.horizontalCenter
        implicitHeight: Math.min(Style.space(380), top.height - Style.space(110))
        lit: Store.staleQueues.length === 0
        running: root.guard.opened && root.visible && parent.visible && !root.ink.eva
      }
      HexField {
        visible: root.ink.eva
        anchors.horizontalCenter: parent.horizontalCenter
        implicitHeight: Math.min(Style.space(380), top.height - Style.space(110))
        lit: Store.staleQueues.length === 0
        running: root.guard.opened && root.visible && parent.visible && root.ink.eva
      }
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(10)
        Text {
          text: root.ink.eva ? "STANDBY" : "NO SESSIONS"
          color: root.ink.ok
          font.family: root.ink.serif
          font.pixelSize: Style.font.heading + 2
          font.letterSpacing: 6
        }
        Text {
          visible: root.ink.eva
          anchors.verticalCenter: parent.verticalCenter
          text: "待機"
          color: root.ink.ok
          font.family: "Noto Serif CJK JP"
          font.pixelSize: Style.font.caption
          font.weight: Font.Bold
        }
      }
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: "h/l tabs  ·  w web page  ·  t theme  ·  Esc close  ·  ? keys"
        color: root.ink.ash
        font.family: root.ink.mono
        font.pixelSize: Style.font.caption
      }
    }
  }

  // ---- the bottom line: why a listing failed, and each account's plan usage
  Column {
    id: strip
    anchors.bottom: parent.bottom
    width: parent.width
    leftPadding: Style.space(16)
    rightPadding: Style.space(16)
    bottomPadding: Style.space(10)
    spacing: Style.space(4)
    visible: root.quota.length > 0 || root.listErrors !== "" || stripNote.text !== ""

    Rectangle {
      width: parent.width - Style.space(32)
      height: 1
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: "transparent" }
        GradientStop { position: 0.5; color: root.ink.border }
        GradientStop { position: 1; color: "transparent" }
      }
    }
    Item { width: 1; height: Style.space(2) }
    Text {
      visible: text !== ""
      width: parent.width - Style.space(32)
      text: root.listErrors
      textFormat: Text.PlainText
      elide: Text.ElideRight
      color: root.ink.soapstone
      font.family: root.ink.serif
      font.pixelSize: Style.font.caption
    }
    // The panel's notice (say) while the reader or the narrow list hides the detail that shows it.
    Text {
      id: stripNote
      objectName: "sessionNote"
      visible: text !== ""
      width: parent.width - Style.space(32)
      text: detail.visible ? "" : root.cardView.note
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      color: root.ink.muted
      font.family: root.ink.serif
      font.pixelSize: Style.font.caption
    }
    Repeater {
      model: root.quota
      Row {
        id: account
        required property var modelData
        spacing: Style.space(14)
        Cell { width: Style.space(96); text: account.modelData.host + " " + account.modelData.account; color: root.ink.muted; elide: Text.ElideRight }
        Meter { label: "5h"; use: account.modelData.fiveHour; failing: account.modelData.error !== null }
        Meter { label: "7d"; use: account.modelData.sevenDay; failing: account.modelData.error !== null }
        Cell {
          visible: account.modelData.error !== null
          text: [account.modelData.at ? "as of " + root.cardView.dayClock(Store.stamp(account.modelData.at)) : "", account.modelData.error].filter(Boolean).join(" · ")
          color: root.ink.ash
        }
      }
    }
  }

  // A small caption in the mono face, as the card rows' second line.
  component Cell: Text {
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    color: root.ink.ash
    font.family: root.ink.mono
    font.pixelSize: Style.font.caption
  }

  // An unread answer's mark.
  component Dot: Text {
    anchors.verticalCenter: parent.verticalCenter
    text: "●"
    color: root.ink.gold
    font.pixelSize: Style.font.caption - 3
  }

  // One window's use: a meter, its percent and when it resets; — before a good
  // read, "reset due" once its reset time has passed. Grey while reads fail,
  // the alarm tone from 90 %.
  component Meter: Row {
    id: meter
    property string label
    property var use
    property bool failing
    readonly property bool due: use !== null && Store.stamp(use.resetsAt) <= root.cardView.now
    readonly property bool shown: use !== null && !due
    readonly property color tint: failing ? root.ink.ash : use !== null && use.used >= 90 ? root.ink.bloodLight : root.ink.gold
    // Fixed, so the lines' meters stand in columns.
    width: Style.space(200)
    spacing: Style.space(6)
    Cell { text: meter.label }
    Cell { visible: !meter.shown; text: meter.due ? "reset due" : "—" }
    Rectangle {
      visible: meter.shown
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(64)
      height: Style.space(5)
      color: root.ink.alpha(meter.tint, 0.2)
      Rectangle {
        width: meter.shown ? parent.width * Math.min(100, meter.use.used) / 100 : 0
        height: parent.height
        color: meter.tint
      }
    }
    Cell { visible: meter.shown; text: meter.shown ? Math.floor(meter.use.used) + " %" : ""; color: meter.tint }
    Cell { visible: meter.shown; text: meter.shown ? "resets " + root.resets(meter.use.resetsAt) : "" }
  }
}
