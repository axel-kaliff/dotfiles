import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Effects
import Quickshell
import qs.Commons
import qs.Ui

// The queue's cards in one view: the list (open cards, then RUNS), the card
// shown beside it with its reply field and buttons, and the bonfire while
// nothing waits. Every view of the queue (the bar panel, the queue window)
// shows the cards through this file, so a card is accepted, rejected or
// answered by the code here alone, under the view's own Guard.qml.
// One key, a, settles the selected card: a question sends its marked option,
// or with none marked and no answer written its recommended one, as Send answer
// and Enter do; a command, gate or robot command runs, as its Accept button
// does. r or a digit marks an option; marking alone sends nothing.
// Under the cards, RUNS lists the commands running and those ended in the
// last 24 h, with their output; a run takes no keys but j/k, w and Esc.
Item {
  id: root

  // What the user is looking at in this view and what may act on it.
  required property Guard guard
  // This view in the other views' line: "Being answered in <name>".
  required property string name
  // The view's key catcher, which takes the keys back from the reply field.
  required property Item keys
  property Tones ink
  // Whether the queue is the view's tab shown.
  property bool current: true
  // A line under the bonfire's keys, for keys only the view has.
  property string restHint: ""
  // Too narrow for two panes: one at a time, the list or the card Return
  // opened from it.
  property bool narrow: false
  // In the narrow layout, whether the card shows rather than the list.
  property bool reading: false
  // A switch of layout keeps the card open only under the reply field's keys.
  onNarrowChanged: { reading = fieldFocus; guard.shownAt = Date.now() }

  // The Web button: the view goes, as w closes it.
  signal closeRequested()
  // A send settled: the view's herald says so.
  signal heralded(string words)
  // The reply field's claim ran out (120 s without a key).
  signal claimExpired()

  readonly property bool opened: guard.opened
  // r2d2's queue and pneuma's (Queue.qml), shared with every other view.
  readonly property var queues: Store.queues
  readonly property var cards: Store.cards
  readonly property var runs: Store.runs
  // Open cards, then runs: one list for the view and for j/k.
  readonly property var entries: cards.concat(runs)

  readonly property int sel: indexOfId(guard.selectedId)
  readonly property var entry: sel >= 0 ? entries[sel] : null
  // Told apart by their own fields, not by index, which can lag a poll by a binding.
  readonly property var card: entry !== null && entry.result === undefined ? entry : null
  readonly property var run: entry !== null && entry.result !== undefined ? entry : null
  readonly property bool isQuestion: card !== null && card.kind === "question"
  readonly property bool isRobot: card !== null && card.risk === "robot"
  // The selected entry's own queue, r2d2's while nothing is selected: it
  // sends, goes stale and opens its web page apart from the other.
  readonly property var queue: queues.filter(function (q) { return q.host === (root.entry ? root.entry.host : "r2d2") })[0] || null
  readonly property bool live: queue !== null && !queue.stale && queue.sending === ""
  readonly property bool pending: queue !== null && queue.sending !== ""
  // The post in flight to the selected entry's host is this view's own.
  readonly property bool ownPending: pending && sent[queue.host + "/" + queue.sending] === true
  // The reply field and the option marks: on unless this view's own post is in
  // flight or another view holds the card.
  readonly property bool typing: queue !== null && !queue.stale && !ownPending && !heldElsewhere
  readonly property bool fieldFocus: replyField.activeFocus

  // ------------------------------------------------------------- claims
  function viewName() { return name }
  // The card the reply field has the keys on; its active focus ends when the
  // window loses the keys.
  readonly property string typingKey: replyField.activeFocus && card !== null ? keyOf(card) : ""
  // The cards this view holds: none while closed; the reply field's card, and
  // the cards of this view's own posts in flight.
  readonly property var holding: !opened ? [] : (typingKey !== "" ? [typingKey] : []).concat(queues
    .filter(function (q) { return q.sending !== "" && sent[q.host + "/" + q.sending] === true })
    .map(function (q) { return q.host + "/" + q.sending }))
  onHoldingChanged: Store.hold(root, holding)
  // The view that holds the selected card, if any.
  readonly property var holder: card !== null ? Store.claims[keyOf(card)] || null : null
  readonly property bool heldElsewhere: holder !== null && holder !== root
  // The card shown on the queue tab being taken in another view locks this
  // view's keys, as lost does; Esc lifts the lock, not the claim.
  onHeldElsewhereChanged: {
    if (heldElsewhere && opened && current) guard.lost = true
    // The other view let the card go: its draft may have moved on.
    if (!heldElsewhere && !replyField.activeFocus) replyField.text = Store.drafts[guard.selectedId] || ""
  }
  onOpenedChanged: if (opened && !replyField.activeFocus) replyField.text = Store.drafts[guard.selectedId] || ""
  // 120 s without a key in the reply field ends its claim: the keys go back to
  // the view, locked, so a late key acts on nothing.
  onTypingKeyChanged: if (typingKey !== "") claimTimer.restart(); else claimTimer.stop()
  Timer { id: claimTimer; interval: 120000; onTriggered: { root.focusKeys(); root.guard.lost = true; root.claimExpired() } }
  // Every queue has answered once, fresh or stale.
  readonly property bool heard: queues.length > 0 && queues.every(function (q) { return q.stale || q.loaded })
  readonly property var staleQueues: Store.staleQueues

  readonly property bool emptyState: entries.length === 0 && heard
  readonly property bool anyRunning: runs.some(function (r) { return r.status === "approved" })

  property string error: ""
  property string note: ""
  // This view's posts by card: true while in flight, "refused" until the card
  // is sent again or found settled. The other views hear the same outcomes,
  // and act on none that is not theirs.
  property var sent: ({})
  property double now: Date.now()
  // The card a send just settled, so its row burns away rather than fades.
  property string burnId: ""

  // Failed runs the user has selected, which lose their dot.
  property var viewed: ({})
  // The opacity of a running row's mark, stepped by a slow timer.
  property real pulse: 1

  function keyOf(e) { return guard.keyOf(e) }
  function indexOfId(id) { return guard.indexOfId(id) }
  function select(i) { guard.select(i) }

  function move(step) { select(sel < 0 ? 0 : Math.max(0, Math.min(entries.length - 1, sel + step))) }

  // The lock's notice on the queue tab.
  function lockNote() { return queue && queue.stale ? "Can't reach " + queue.host + "." : heldElsewhere ? "The card is being answered elsewhere." : "The card changed. Read it again." }

  // The list draws from `rows`, kept in step with `entries` by id, so a new card
  // rises in, an accepted one moves down into RUNS, and a settled one leaves
  // through the view's transitions.
  ListModel { id: rows }

  function syncRows() {
    var keys = entries.map(keyOf)
    for (var i = rows.count - 1; i >= 0; i--) if (keys.indexOf(rows.get(i).key) < 0) rows.remove(i)
    for (var j = 0; j < entries.length; j++) {
      var c = entries[j]
      // The live queue sends created: null for gates; a ListModel cannot hold null.
      var row = { key: keys[j], host: c.host, cid: c.id, title: c.title, kind: c.kind, risk: c.risk, created: c.created || "", origin: c.origin || "",
                  section: j < cards.length ? "" : "runs", status: j < cards.length ? "" : c.status,
                  since: c.result ? c.result.at : c.approved || "",
                  rc: c.result && c.result.rc !== null ? String(c.result.rc) : "" }
      var at = -1
      for (var k = j; k < rows.count; k++) if (rows.get(k).key === row.key) { at = k; break }
      if (at < 0) rows.insert(j, row)
      else { if (at !== j) rows.move(at, j, 1); rows.set(j, row) }
    }
  }

  // A poll or a send sets cards and runs one after the other: sync once for both.
  function resync() { syncRows(); guard.reselect(); markViewed() }
  onEntriesChanged: Qt.callLater(resync)
  Component.onCompleted: resync()
  Component.onDestruction: Store.hold(root, [])
  Connections {
    target: root.guard
    function onSelectedIdChanged() {
      // Whatever moved the selection while the reply field had the keys (a poll,
      // a click), the field, hidden or on another card, must not keep them, and
      // the view takes none until the lock is lifted (lost).
      if (replyField.focus) { root.keys.forceActiveFocus(); root.guard.lost = true }
      root.markViewed()
      root.error = ""
      replyField.text = Store.drafts[root.guard.selectedId] || ""
      list.positionViewAtIndex(Math.max(0, root.indexOfId(root.guard.selectedId)), ListView.Contain)
      // Each card shows from its top, the robot plate in view.
      flick.contentY = 0
    }
  }

  function markViewed() {
    var e = entries[indexOfId(guard.selectedId)]
    if (!e || e.status !== "failed" || viewed[keyOf(e)]) return
    var next = Object.assign({}, viewed)
    next[keyOf(e)] = true
    viewed = next
  }

  function say(text) { note = text; noteTimer.restart() }

  Timer { id: noteTimer; interval: 6000; onTriggered: root.note = "" }
  // The reply field gives the keys back before its answer goes, by Return or
  // by Send answer, so the card that comes next is no swap under it; the
  // ask field does the same, and the message field gives them back once its
  // message is posted.
  function handBack() { guard.typedOff = true; guard.typedTimer.restart(); keys.forceActiveFocus() }
  // The keys to the view, from a field that must not keep them.
  function focusKeys() { keys.forceActiveFocus() }
  // Each second while a queue is unreachable, for the countdown to its next try.
  Timer { interval: root.staleQueues.length > 0 ? 1000 : 30000; running: root.opened; repeat: true; onTriggered: root.now = Date.now() }
  // A selected running command counts its seconds.
  Timer {
    interval: 1000; repeat: true; triggeredOnStart: true
    running: root.opened && root.run !== null && root.run.status === "approved"
    onTriggered: root.now = Date.now()
  }
  // Running rows pulse like a pending button, stepped rather than at the display rate.
  Timer {
    interval: 100; repeat: true
    running: root.opened && root.anyRunning
    onTriggered: root.pulse = 0.45 + 0.2 * (1 + Math.cos(Date.now() / 1100 * Math.PI))
  }

  // A server timestamp (2026-12-10T21:00:05.123456+01:00) in ms.
  function stamp(t) { return Store.stamp(t) }

  function clock(t) { return Qt.formatTime(new Date(stamp(t)), "HH:mm") }

  // A time in ms as HH:mm, with its date (12-10 14:05) when it is not from today,
  // and its year (2025-12-10 14:05) when not from this year.
  function dayClock(ms) {
    var day = new Date(ms).toDateString() === new Date(now).toDateString()
    var year = new Date(ms).getFullYear() === new Date(now).getFullYear()
    return (day ? "" : Qt.formatDate(new Date(ms), year ? "MM-dd" : "yyyy-MM-dd") + " ") + Qt.formatTime(new Date(ms), "HH:mm")
  }

  function rcText(rc) { return rc === null ? "did not start" : "rc " + rc }

  function runCaption(status, rc, since) {
    if (status === "approved") return ["running " + age(since)]
    return [status === "failed" && rc === "" ? "did not start" : "rc " + rc, age(since)]
  }

  function runStatus(r) {
    if (r.status === "approved") {
      var s = Math.max(0, Math.floor((now - stamp(r.approved)) / 1000))
      var took = s < 60 ? s + "s" : s < 3600 ? Math.floor(s / 60) + "m " + s % 60 + "s" : Math.floor(s / 3600) + "h " + Math.floor(s % 3600 / 60) + "m"
      return "Running since " + clock(r.approved) + "  ·  " + took
    }
    if (r.result.rc === null) return "FAILED  ·  did not start"
    return r.status.toUpperCase() + "  ·  rc " + r.result.rc + "  ·  " + clock(r.result.at)
  }

  function age(created) {
    if (!created) return ""
    var minutes = Math.max(0, Math.floor((now - stamp(created)) / 60000))
    return minutes < 60 ? minutes + "m" : minutes < 1440 ? Math.floor(minutes / 60) + "h" : Math.floor(minutes / 1440) + "d"
  }

  // A host's link in words: CONNECTING until it is first heard from, then, while
  // it cannot be reached, when it last was and the seconds to the next try.
  function linkPhrase(q) {
    if (q.stale && q.reason === "dashboard too old") return q.host.toUpperCase() + " DASHBOARD TOO OLD"
    var wait = Math.ceil((q.nextTryAt - now) / 1000)
    return q.host.toUpperCase() + (q.lastGoodAt === 0 ? " CONNECTING" : " LAST SEEN " + dayClock(q.lastGoodAt))
      + (!q.stale ? "" : wait > 0 ? " · RETRYING IN " + wait + " S" : " · RETRYING NOW")
  }

  // --------------------------------------------------------------- actions

  function choose(i) {
    if (!isQuestion || !typing || i < 0 || i >= card.options.length) return
    guard.chosen = i
    guard.chosenText = card.options[i]
    error = ""
    var item = optionRepeater.itemAt(i)
    if (item) {
      var y = item.mapToItem(column, 0, 0).y
      if (y < flick.contentY) flick.contentY = y
      else if (y + item.height > flick.contentY + flick.height) flick.contentY = y + item.height - flick.height
    }
  }

  function chooseRecommended() {
    if (!isQuestion) return
    var r = queue.recIndex(card)
    if (r < 0) say("No recommended option")
    else choose(r)
  }

  // The option a question's send carries: the marked one, else, with no answer
  // written, the recommended one; -1 for none.
  readonly property int sendIndex: !isQuestion ? -1 : guard.chosen >= 0 ? guard.chosen : replyField.text === "" ? queue.recIndex(card) : -1

  function sendAnswer() {
    var text = replyField.text
    if (sendIndex < 0 && text === "") {
      error = "choose an option or write an answer"
      shake.restart()
      return
    }
    error = ""
    if (replyField.focus) handBack()
    queue.doing = "answer"
    sent[keyOf(card)] = true
    queue.send("answer", card.id, JSON.stringify({ option: sendIndex >= 0 ? card.options[sendIndex] : "", text: text }), "")
  }

  function reject() {
    // The status line already says where the card is being answered.
    if (heldElsewhere) { error = ""; shake.restart(); return }
    if (card && pending && !ownPending) { say("A post from another panel is on its way to " + queue.host + "; send again once it lands"); return }
    if (!card || !live) return
    if (isQuestion) { say("Questions are answered, not rejected"); return }
    // accept()'s guards: the card shown 400 ms, and not changed since.
    if (guard.tooEarly()) return
    if (guard.changed) { say("The card changed. Read it again."); return }
    if (!guard.armed) { guard.armed = true; guard.armTimer.restart(); return }
    guard.armed = false
    queue.doing = "reject"
    sent[keyOf(card)] = true
    queue.send("reject", card.id, "", "")
  }

  function accept() {
    if (!card) return
    // The status line already says why sending is off.
    if (queue.stale || heldElsewhere) { error = ""; shake.restart(); return }
    if (pending && !ownPending) { say("A post from another panel is on its way to " + queue.host + "; send again once it lands"); return }
    if (!live || guard.tooEarly()) return
    if (guard.changed) { say("The card changed. Read it again."); return }
    if (isQuestion) { sendAnswer(); return }
    error = ""
    queue.doing = "accept"
    queue.runRisk = card.risk
    sent[keyOf(card)] = true
    queue.send("run", card.id, "", guard.shownSha)
  }

  function openLink(link) {
    if (/^https:\/\//.test(link)) Quickshell.execDetached(["xdg-open", link])
  }

  // ------------------------------------------------------------------ keys
  // The queue tab's own keys, after the view's (? and the legend, w, t).

  function key(text) {
    // In the narrow list no key acts on a card; a held a still counts as held.
    var shown = !narrow || reading
    if (text === "a") { if (!guard.aHeld) { guard.aHeld = true; if (shown) accept() } }
    else if (!shown) return
    else if (text >= "1" && text <= "9") choose(Number(text) - 1)
    else if (text === "r") chooseRecommended()
    else if (text === "d") reject()
    else if (text === "/") write()
  }

  // Return on a question sends, once per press. In the narrow list it only
  // opens the entry selected, whose 400 ms start then, and the press held
  // sends nothing in the card.
  function returnKey() {
    if (narrow && !reading) { if (entry !== null) { select(sel); reading = true; guard.enterHeld = true } }
    else if (isQuestion && !guard.enterHeld) { guard.enterHeld = true; accept() }
  }

  // Tab and /: the reply field takes the keys.
  function write() { if (isQuestion && typing && (!narrow || reading)) replyField.forceActiveFocus() }

  function released(event) {
    // Only d straight after d rejects: any other key, or a held d repeating, disarms.
    if (event.text !== "d" || event.isAutoRepeat) guard.armed = false
    if (event.text === "a" && !event.isAutoRepeat) guard.aHeld = false
    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !event.isAutoRepeat) guard.enterHeld = false
  }

  Instantiator {
    model: root.queues
    delegate: Connections {
      required property var modelData
      target: modelData
      function onPosted(ok, id, route, message) {
        if (root.guard.typedOff) root.guard.typedTimer.restart()
        var host = modelData.host
        var key = root.keyOf({ host: host, id: id })
        if (root.sent[key] !== true) return
        delete root.sent[key]
        if (!ok) {
          if (modelData.refused === id) root.sent[key] = "refused"
          root.error = (message.indexOf(modelData.host) < 0 ? modelData.host + " " : "") + id + ": " + message
          shake.restart()
          return
        }
        root.error = ""
        root.burnId = key
        root.guard.ownSettled = key
        root.heralded(route === "answer" ? "Answer sent to " + host : route === "run" ? "Running " + id + " on " + host + "  ·  " + modelData.runRisk : "Rejected on " + host)
        if (route === "answer") delete Store.drafts[key]
        if (route === "run") root.say("Started " + id + " on " + host + "; its output shows under RUNS when it ends")
        if (route === "reject") root.say("Rejected " + id + " on " + host)
      }
      function onSettledElsewhere(id) {
        var key = root.keyOf({ host: modelData.host, id: id })
        if (root.sent[key] !== "refused") return
        delete root.sent[key]
        root.say(id + " was already settled elsewhere on " + modelData.host)
      }
      function onLastGoodAtChanged() { for (var k in root.sent) if (root.sent[k] === "refused" && k.indexOf(modelData.host + "/") === 0) delete root.sent[k] }
      // A try that starts or is scheduled restarts the countdown from now.
      function onNextTryAtChanged() { root.now = Date.now() }
    }
  }

  // ----------------------------------------------------------------- view

  Row {
    visible: root.current && !root.emptyState
    anchors.fill: parent
    spacing: 0

    // ---- list
    Item {
      id: listPane
      objectName: "list"
      visible: !root.narrow || !root.reading
      // Each pane is cached as a texture, so the embers moving behind do not
      // redraw it every frame, and a pulsing row redraws the list alone.
      layer.enabled: true
      width: root.narrow ? parent.width : Math.round(parent.width * 0.31)
      height: parent.height

      Column {
        x: Style.space(12)
        y: Style.space(12)
        spacing: Style.space(6)
        Repeater {
          model: !root.heard && root.entries.length === 0 ? 3 : 0
          Rectangle {
            width: listPane.width - Style.space(20)
            height: Style.space(50)
            radius: root.ink.radius
            color: root.ink.alpha(root.ink.surface, 0.8)
            border.width: 1
            border.color: root.ink.alpha(root.ink.border, 0.35)
          }
        }
      }

      ListView {
        id: list
        anchors.fill: parent
        anchors.margins: Style.space(10)
        anchors.leftMargin: Style.space(12)
        clip: true
        model: rows
        spacing: Style.space(6)
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: Scroll { ink: root.ink }

        section.property: "section"
        section.delegate: Item {
          required property string section
          width: list.width - Style.space(10)
          height: section === "" ? 0 : Style.space(34)
          Text {
            visible: parent.section !== ""
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Style.space(8)
            text: "RUNS"
            color: root.ink.ash
            font.family: root.ink.serif
            font.pixelSize: Style.font.caption
            font.letterSpacing: 4
            Kanji { ink: root.ink; anchors.left: parent.right; anchors.leftMargin: Style.space(4); anchors.baseline: parent.baseline; text: "実行"; color: root.ink.ash }
          }
        }

        add: Transition {
          NumberAnimation { property: "rise"; from: 0; to: 1; duration: 360; easing.type: Easing.OutCubic }
          NumberAnimation { property: "shown"; from: 0; to: 1; duration: 360 }
        }
        // A settled card burns on top while its neighbours wait, then they close the gap.
        remove: Transition {
          PropertyAction { property: "z"; value: 1 }
          NumberAnimation { property: "burn"; from: 0; to: 1; duration: 460; easing.type: Easing.InQuad }
        }
        displaced: Transition {
          SequentialAnimation {
            PauseAnimation { duration: 200 }
            NumberAnimation { property: "y"; duration: 300; easing.type: Easing.OutCubic }
          }
          NumberAnimation { properties: "rise,shown"; to: 1; duration: 360 }
        }
        move: Transition {
          NumberAnimation { property: "y"; duration: 300; easing.type: Easing.OutCubic }
          NumberAnimation { properties: "rise,shown"; to: 1; duration: 360 }
        }

        delegate: Item {
          id: row
          required property string key
          required property string host
          required property string cid
          required property string title
          required property string kind
          required property string risk
          required property string created
          required property string origin
          required property string section
          required property string status
          required property string since
          required property string rc
          readonly property bool selected: key === root.guard.selectedId
          readonly property bool isRun: section !== ""
          readonly property color edge: status === "approved" ? root.ink.live
            : status === "done" ? root.ink.alpha(root.ink.ok, 0.45)
            : status === "failed" ? root.ink.bloodLight
            : root.ink.kind({ kind: kind, risk: risk })
          readonly property real mark: status === "approved" ? root.pulse : 1
          property real rise: 1
          property real shown: 1
          property real burn: 0

          width: list.width - Style.space(10)
          height: Style.space(50)
          // A row of a host that cannot be reached is its last-seen state: dimmed.
          opacity: shown * (1 - burn) * (root.staleQueues.some(function (q) { return q.host === row.host }) ? 0.6 : 1)
          transform: [
            Translate { y: (1 - row.rise) * Style.space(12) },
            Scale { origin.y: row.height / 2; yScale: 1 - 0.75 * row.burn }
          ]

          RectangularShadow {
            anchors.fill: plate
            visible: row.selected
            radius: root.ink.radius
            blur: Style.space(12)
            color: root.ink.alpha(root.ink.focus, 0.32)
          }

          Rectangle {
            id: plate
            anchors.fill: parent
            radius: root.ink.radius
            color: row.selected || rowHover.hovered ? root.ink.raised : root.ink.surface
            border.width: 1
            border.color: row.selected ? root.ink.focus : root.ink.alpha(root.ink.border, 0.6)

            Rectangle {
              x: 1; y: 1
              width: root.ink.eva ? 6 : 3
              height: parent.height - 2
              color: row.edge
              opacity: row.mark
            }

            // A failed run the user has not selected yet.
            Text {
              id: dot
              visible: row.status === "failed" && !row.selected && !root.viewed[row.key]
              anchors.right: parent.right
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              text: "●"
              color: root.ink.bloodLight
              font.pixelSize: Style.font.caption
            }

            Column {
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(13)
              anchors.rightMargin: dot.visible ? Style.space(22) : Style.space(8)
              spacing: Style.space(3)

              Text {
                width: parent.width
                text: row.title
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: row.selected ? root.ink.text : row.isRun ? root.ink.muted : root.ink.alpha(root.ink.text, 0.88)
                font.family: root.ink.serif
                font.pixelSize: Style.font.title
              }
              Row {
                width: parent.width
                spacing: Style.space(6)
                Diamond {
                  ink: root.ink
                  visible: row.status !== "done"
                  anchors.verticalCenter: parent.verticalCenter
                  tint: row.edge
                  size: Style.space(5)
                  opacity: row.mark
                }
                Text {
                  visible: row.status === "done"
                  anchors.verticalCenter: parent.verticalCenter
                  text: "✓"
                  color: root.ink.alpha(root.ink.ok, 0.7)
                  font.pixelSize: Style.font.caption
                }
                Pill {
                  id: hostPill
                  anchors.verticalCenter: parent.verticalCenter
                  text: row.host
                  tint: row.host === "pneuma" ? root.ink.local : root.ink.muted
                  ink: root.ink
                }
                Text {
                  width: parent.width - Style.space(17) - hostPill.width
                  anchors.verticalCenter: parent.verticalCenter
                  text: [row.cid].concat(row.isRun ? root.runCaption(row.status, row.rc, row.since)
                    : [root.age(row.created), row.origin]).filter(Boolean).join("  ·  ")
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  color: root.ink.ash
                  font.family: root.ink.mono
                  font.pixelSize: Style.font.caption
                }
              }
            }

            // The ember flash of a card that a send just settled.
            Rectangle {
              anchors.fill: parent
              radius: root.ink.radius
              visible: row.key === root.burnId && row.burn > 0
              opacity: row.burn < 0.3 ? row.burn / 0.3 : (1 - row.burn) / 0.7
              gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: root.ink.soapstone }
                GradientStop { position: 0.45; color: root.ink.alpha(root.ink.ember, 0.8) }
                GradientStop { position: 1; color: root.ink.alpha(root.ink.blood, 0.2) }
              }
            }
          }

          HoverHandler { id: rowHover }
          TapHandler { onTapped: { root.select(root.indexOfId(row.key)); if (root.narrow) root.reading = true } }
        }
      }
    }

    Rectangle {
      visible: !root.narrow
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
      objectName: "card"
      visible: !root.narrow || root.reading
      layer.enabled: true
      width: root.narrow ? parent.width : parent.width - listPane.width - 1
      height: parent.height

      Flickable {
        id: flick
        visible: root.entry !== null
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: footer.top
        anchors.leftMargin: Style.space(18)
        anchors.topMargin: Style.space(14)
        anchors.bottomMargin: Style.space(8)
        clip: true
        contentHeight: column.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: Scroll { ink: root.ink }

        Column {
          id: column
          width: flick.width - Style.space(18)
          spacing: Style.space(10)

          Row {
            spacing: Style.space(8)
            Diamond { ink: root.ink; anchors.verticalCenter: parent.verticalCenter; tint: root.ink.kind(root.entry); size: Style.space(6) }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: root.entry ? root.entry.id : ""
              textFormat: Text.PlainText
              color: root.ink.ash
              font.family: root.ink.mono
              font.pixelSize: Style.font.caption
            }
            Pill {
              anchors.verticalCenter: parent.verticalCenter
              text: root.entry ? root.entry.host : ""
              tint: root.entry && root.entry.host === "pneuma" ? root.ink.local : root.ink.muted
              ink: root.ink
            }
            Pill {
              anchors.verticalCenter: parent.verticalCenter
              text: root.entry ? (root.entry.risk || root.entry.kind) : ""
              tint: root.ink.kind(root.entry)
              ink: root.ink
            }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: root.entry ? [root.age(root.entry.created), root.entry.origin].filter(Boolean).join("  ·  ") : ""
              textFormat: Text.PlainText
              color: root.ink.ash
              font.family: root.ink.mono
              font.pixelSize: Style.font.caption
            }
          }

          // At most 3 lines, so the robot plate under it is always in view
          // without scrolling.
          Text {
            width: parent.width
            text: root.entry ? root.entry.title : ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            color: root.ink.text
            font.family: root.ink.serif
            font.pixelSize: Style.font.heading + 3
          }

          ReceiptView { width: parent.width; panel: root; ink: root.ink }

          TextEdit {
            visible: text !== ""
            width: parent.width
            readOnly: true
            selectByMouse: true
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            text: root.card ? (root.isQuestion ? root.card.body : root.card.why) : ""
            color: root.ink.alpha(root.ink.text, 0.9)
            selectionColor: root.ink.alpha(root.ink.gold, 0.35)
            font.family: root.ink.serif
            font.pixelSize: Style.font.title
          }

          Repeater {
            model: root.card ? root.card.links : []
            Text {
              required property string modelData
              width: column.width
              text: modelData
              textFormat: Text.PlainText
              wrapMode: Text.WrapAnywhere
              color: /^https:\/\//.test(modelData) ? root.ink.gold : root.ink.muted
              font.family: root.ink.mono
              font.pixelSize: Style.font.bodySmall
              font.underline: /^https:\/\//.test(modelData)
              TapHandler { onTapped: root.openLink(modelData) }
            }
          }

          Repeater {
            id: optionRepeater
            model: root.isQuestion ? root.card.options : []

            Rectangle {
              required property string modelData
              required property int index
              readonly property bool picked: index === root.guard.chosen
              width: column.width
              height: optionRow.implicitHeight + Style.space(16)
              radius: root.ink.radius
              color: picked || optionHover.hovered ? root.ink.raised : root.ink.surface
              border.width: 1
              border.color: picked ? root.ink.alpha(root.ink.ok, 0.75) : root.ink.alpha(root.ink.border, 0.6)

              Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                visible: parent.picked
                gradient: Gradient {
                  orientation: Gradient.Horizontal
                  GradientStop { position: 0; color: root.ink.alpha(root.ink.ok, 0.24) }
                  GradientStop { position: 0.75; color: root.ink.alpha(root.ink.ok, 0) }
                }
              }
              Rectangle {
                x: 1; y: 1
                width: root.ink.eva ? 6 : 3
                height: parent.height - 2
                visible: parent.picked
                color: root.ink.ok
              }

              Row {
                id: optionRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(14)
                anchors.rightMargin: Style.space(10)
                spacing: Style.space(10)

                Text {
                  id: optionNumber
                  width: Style.space(12)
                  text: index + 1
                  color: parent.parent.picked ? root.ink.brightGold : root.ink.muted
                  font.family: root.ink.serif
                  font.pixelSize: Style.font.title
                }
                Text {
                  width: parent.width - optionNumber.width - (tag.visible ? tag.width + parent.spacing : 0) - parent.spacing
                  text: modelData
                  textFormat: Text.PlainText
                  wrapMode: Text.Wrap
                  color: root.ink.text
                  font.family: root.ink.serif
                  font.pixelSize: Style.font.title
                }
                Pill {
                  id: tag
                  visible: index === root.queue.recIndex(root.card)
                  text: "recommended"
                  tint: root.ink.soapstone
                  ink: root.ink
                }
              }

              HoverHandler { id: optionHover }
              TapHandler { onTapped: root.choose(index) }
            }
          }

          Text {
            visible: root.entry !== null && !root.isQuestion
            text: "Runs in"
            color: root.ink.ash
            font.family: root.ink.serif
            font.pixelSize: Style.font.caption
            font.letterSpacing: 2
            font.capitalization: Font.AllUppercase
          }
          Text {
            visible: root.entry !== null && !root.isQuestion
            width: parent.width
            text: root.entry ? root.entry.cwd : ""
            textFormat: Text.PlainText
            wrapMode: Text.WrapAnywhere
            color: root.ink.text
            font.family: root.ink.mono
            font.pixelSize: Style.font.body
          }
          Rectangle {
            visible: root.entry !== null && !root.isQuestion
            width: parent.width
            height: Math.min(commandText.implicitHeight + Style.space(16), Style.space(180))
            radius: root.ink.radius
            color: root.ink.alpha("#000000", 0.45)
            border.width: 1
            border.color: root.ink.alpha(root.ink.border, 0.8)

            Flickable {
              id: commandFlick
              anchors.fill: parent
              anchors.margins: Style.space(8)
              clip: true
              contentHeight: commandText.implicitHeight
              boundsBehavior: Flickable.StopAtBounds
              QQC.ScrollBar.vertical: Scroll { ink: root.ink }

              TextEdit {
                id: commandText
                width: commandFlick.width - Style.space(10)
                readOnly: true
                selectByMouse: true
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.WrapAnywhere
                text: root.entry ? root.entry.command : ""
                color: root.ink.text
                selectionColor: root.ink.alpha(root.ink.gold, 0.35)
                font.family: root.ink.mono
                font.pixelSize: Style.font.body
              }
            }
          }
          Text {
            visible: root.card !== null && !root.isQuestion
            text: "sha256 " + (root.card ? root.card.sha256.slice(0, 12) : "")
            color: root.ink.ash
            font.family: root.ink.mono
            font.pixelSize: Style.font.caption
          }

          // ---- a run: its status, then its output, scrolled to the end
          Text {
            visible: root.run !== null
            width: parent.width
            text: root.run ? root.runStatus(root.run) : ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: !root.run ? root.ink.ash : root.run.status === "approved" ? (root.ink.eva ? root.ink.live : root.ink.soapstone)
              : root.run.status === "done" ? root.ink.ok : root.ink.bloodLight
            font.family: root.ink.serif
            font.pixelSize: Style.font.body
            font.letterSpacing: 2
          }
          Text {
            visible: root.run !== null && root.run.result !== null && root.run.result.cut
            text: "earlier output cut"
            color: root.ink.ash
            font.family: root.ink.mono
            font.pixelSize: Style.font.caption
          }
          Rectangle {
            visible: root.run !== null && root.run.result !== null
            width: parent.width
            height: Math.max(Style.space(120), Math.min(outText.implicitHeight + Style.space(16), flick.height - y))
            radius: root.ink.radius
            color: root.ink.alpha("#000000", 0.45)
            border.width: 1
            border.color: root.ink.alpha(root.run && root.run.status === "failed" ? root.ink.bloodLight : root.ink.border, 0.8)

            Flickable {
              id: outFlick
              anchors.fill: parent
              anchors.margins: Style.space(8)
              clip: true
              contentHeight: outText.implicitHeight
              boundsBehavior: Flickable.StopAtBounds
              QQC.ScrollBar.vertical: Scroll { ink: root.ink }
              function toEnd() { contentY = Math.max(0, contentHeight - height) }
              onContentHeightChanged: toEnd()

              TextEdit {
                id: outText
                width: outFlick.width - Style.space(10)
                readOnly: true
                selectByMouse: true
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                text: root.run && root.run.result ? root.run.result.output || "(no output)" : ""
                color: root.run && root.run.result && root.run.result.output ? root.ink.text : root.ink.ash
                selectionColor: root.ink.alpha(root.ink.gold, 0.35)
                font.family: root.ink.mono
                font.pixelSize: Style.font.bodySmall
                onTextChanged: Qt.callLater(outFlick.toEnd)
              }
            }
          }
        }
      }

      // ---- footer
      Column {
        id: footer
        visible: root.entry !== null
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: Style.space(18)
        anchors.rightMargin: Style.space(18)
        anchors.bottomMargin: Style.space(14)
        spacing: Style.space(8)

        TextField {
          id: replyField
          visible: root.isQuestion
          width: parent.width
          enabled: root.typing
          placeholderText: "Your answer (optional)"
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
            border.color: replyField.activeFocus ? root.ink.focus : root.ink.alpha(root.ink.border, 0.9)
          }
          onTextChanged: Store.drafts[root.guard.selectedId] = text
          // Another view may have written on the card's draft since.
          onActiveFocusChanged: if (activeFocus) text = Store.drafts[root.guard.selectedId] || ""
          // Return sends only from the field shown on a question, never on a
          // command card. It gives the keys back to the view first, where its
          // release ends enterHeld, so the card that comes next is no swap
          // under the field; a held Return is told by isAutoRepeat.
          Keys.onPressed: function (event) {
            claimTimer.restart()
            if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return
            event.accepted = true
            if (root.pending && !root.ownPending) { root.accept(); return }
            if (event.isAutoRepeat || !root.isQuestion || !visible) return
            root.guard.enterHeld = true
            root.handBack()
            root.accept()
          }
          Keys.onEscapePressed: root.keys.forceActiveFocus()
          // Turned off under the user's typing (the host went stale): the keys
          // go back to the view, locked, so the rest of the sentence acts on nothing.
          onEnabledChanged: if (!enabled && focus) { root.focusKeys(); root.guard.lost = true }
        }

        Text {
          id: status
          visible: text !== ""
          width: parent.width
          wrapMode: Text.Wrap
          text: root.guard.early ? "Read the card first: nothing is sent in its first 0.4 s."
            : root.error !== "" ? root.error
            : root.queue && root.queue.stale ? "Can't reach the queue on " + root.queue.host + " (" + root.queue.reason + "); sending is off until it reconnects"
            : root.heldElsewhere ? "Being answered in " + root.holder.viewName()
            : root.note
          textFormat: Text.PlainText
          color: root.guard.early ? root.ink.soapstone : root.error !== "" ? root.ink.bloodLight : root.queue && root.queue.stale || root.heldElsewhere ? root.ink.soapstone : root.ink.muted
          font.family: root.ink.serif
          font.pixelSize: Style.font.body
          transform: Translate { id: shakeShift }

          // A refusal shakes the line it is written on.
          SequentialAnimation {
            id: shake
            NumberAnimation { target: shakeShift; property: "x"; to: 5; duration: 50 }
            NumberAnimation { target: shakeShift; property: "x"; to: -5; duration: 70 }
            NumberAnimation { target: shakeShift; property: "x"; to: 5; duration: 70 }
            NumberAnimation { target: shakeShift; property: "x"; to: -5; duration: 60 }
            NumberAnimation { target: shakeShift; property: "x"; to: 0; duration: 50 }
          }
        }

        Row {
          spacing: Style.space(8)
          EmberButton {
            visible: root.card !== null && !root.isQuestion
            enabled: !root.heldElsewhere && (root.live || root.ownPending)
            pending: root.ownPending && root.queue.doing === "accept"
            text: pending ? "Sending..." : root.isRobot ? "Accept (moves the robot)" : "Accept"
            tone: root.ink.kind(root.card)
            strong: true
            ink: root.ink
            onClicked: root.accept()
          }
          EmberButton {
            visible: root.isQuestion
            enabled: !root.heldElsewhere && (root.live || root.ownPending)
            pending: root.ownPending && root.queue.doing === "answer"
            text: pending ? "Sending..." : root.sendIndex >= 0 ? "Send answer (" + (root.sendIndex + 1) + ")" : "Send answer"
            tone: root.ink.gold
            strong: true
            ink: root.ink
            onClicked: root.accept()
          }
          EmberButton {
            visible: root.card !== null && !root.isQuestion
            enabled: !root.heldElsewhere && (root.live || root.ownPending)
            pending: root.ownPending && root.queue.doing === "reject"
            text: pending ? "Sending..." : root.guard.armed ? "Click again to reject" : "Reject"
            tone: root.ink.bloodLight
            strong: root.guard.armed
            ink: root.ink
            onClicked: root.reject()
          }
          EmberButton {
            text: "Web"
            tone: root.ink.muted
            ink: root.ink
            onClicked: { root.queue.web(); root.closeRequested() }
          }
        }

        Text {
          width: parent.width
          wrapMode: Text.Wrap
          text: root.run !== null ? "w web  ·  j/k move  ·  Esc " + (root.narrow || root.cards.length === 0 ? "back" : "close") + "  ·  ? keys"
            : root.isQuestion ? "a or Enter send  ·  1-9 or r mark  ·  / write  ·  w web  ·  Esc " + (root.narrow ? "back" : "close") + "  ·  ? keys"
            : root.isRobot ? "a accept (moves the robot, runs on " + root.card.host + ")  ·  d d reject  ·  w web  ·  Esc " + (root.narrow ? "back" : "close") + "  ·  ? keys"
            : root.card ? "a accept (runs it now on " + root.card.host + ")  ·  d d reject  ·  w web  ·  Esc " + (root.narrow ? "back" : "close") + "  ·  ? keys" : ""
          color: root.ink.ash
          font.family: root.ink.mono
          font.pixelSize: Style.font.caption
        }
      }
    }
  }

  // ---- no card open, or unreachable: the bonfire, lit while the queue rests;
  // over the whole body, or beside the runs while none is selected
  Column {
    id: rest
    visible: root.current && root.entry === null && root.cards.length === 0 && root.heard && (!root.narrow || root.emptyState)
    x: root.emptyState ? (parent.width - width) / 2 : detail.x + (detail.width - width) / 2
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(12)

    Bonfire {
      visible: !root.ink.eva
      anchors.horizontalCenter: parent.horizontalCenter
      implicitHeight: Math.min(Style.space(380), root.height - Style.space(110))
      lit: root.staleQueues.length === 0
      running: root.opened && rest.visible && !root.ink.eva
    }
    HexField {
      visible: root.ink.eva
      anchors.horizontalCenter: parent.horizontalCenter
      implicitHeight: Math.min(Style.space(380), root.height - Style.space(110))
      lit: root.staleQueues.length === 0
      running: root.opened && rest.visible && root.ink.eva
    }
    Row {
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(10)
      Text {
        text: root.staleQueues.length > 0 ? "CAN'T REACH THE QUEUE" : root.ink.eva ? "STANDBY" : "NOTHING TO DECIDE"
        color: root.staleQueues.length > 0 ? root.ink.bloodLight : root.ink.ok
        font.family: root.ink.serif
        font.pixelSize: Style.font.heading + 2
        font.letterSpacing: 6
      }
      Kanji { ink: root.ink; visible: root.ink.eva && root.staleQueues.length === 0; anchors.verticalCenter: parent.verticalCenter; text: "待機"; color: root.ink.ok }
    }
    Text {
      visible: root.staleQueues.length > 0
      anchors.horizontalCenter: parent.horizontalCenter
      text: root.staleQueues.map(function (q) { return root.linkPhrase(q) }).join("     ")
      color: root.ink.bloodLight
      font.family: root.ink.serif
      font.pixelSize: Style.font.caption
      font.letterSpacing: 2
    }
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: root.staleQueues.map(function (q) { return q.host + ": " + q.reason + "  ·  " }).join("") + (root.runs.length > 0 ? "j/k runs  ·  " : "") + "w web page  ·  t theme  ·  Esc close  ·  ? keys"
      textFormat: Text.PlainText
      color: root.ink.ash
      font.family: root.ink.mono
      font.pixelSize: Style.font.caption
    }
    Text {
      visible: text !== ""
      anchors.horizontalCenter: parent.horizontalCenter
      text: root.restHint
      color: root.ink.muted
      font.family: root.ink.serif
      font.pixelSize: Style.font.body
    }
  }
}
