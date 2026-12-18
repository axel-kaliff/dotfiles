import QtQuick
import Quickshell
import qs.Commons
import qs.Ui
import "../pneuma.queue"

// The queue as a desktop window, beside the bar panel (Panel.qml): the queue's
// cards (QueueView.qml), the sessions (Sessions.qml) and the asks (Asks.qml),
// their answers' markdown rendered, read, answered, messaged and asked here
// under the window's own Guard.qml, with the panel's keys.
// Narrower than 800 px (a half-width tile), one pane at a time: the list, or
// the card or session Return opens from it.
// The shell loads it as a panel plugin: `omarchy-shell shell summon|toggle
// pneuma.queue-window` opens it (the bar's middle click, e in the bar panel,
// the Queue launcher entry); a summon of the open window raises it; Esc, the
// compositor's close and `shell hide` close it, and the shell unloads it.
Item {
  id: root

  property var shell
  property bool closingFromHost: false
  property int section: 0
  property bool legend: false
  // The key held down, so its repeats toggle nothing (? and t).
  property string held: ""
  // Whether this window is one of the Store's open views (the 5 s poll).
  property bool counted: false
  readonly property bool opened: window.visible
  // The queue section's cards, for the tests in tests/ui.
  property alias queueView: queueView
  // The lock's notice (the guard's lost).
  property string lostNote: ""

  function count(on) {
    if (on === counted) return
    counted = on
    Store.viewsOpen += on ? 1 : -1
  }

  // A notice's item missing from the list on hand, {payload, host, name}: its
  // host polls once more before the window says it is gone. A key, a field
  // taking the keys or the window closing drops it, so the poll's landing never
  // moves a selection or the keys the user has moved on with.
  property var looking: null
  function lookedAgain(q, good) {
    var l = looking
    if (l === null || l.host !== q.host) return
    looking = null
    if (good) open(l.payload, true)
    else queueView.say(l.name + " is not listed; " + l.host + " did not answer.")
  }
  Instantiator {
    model: Store.queues
    delegate: Connections {
      required property var modelData
      target: modelData
      function onLastGoodAtChanged() { root.lookedAgain(modelData, true) }
      function onFailuresChanged() { if (modelData.failures > 0) root.lookedAgain(modelData, false) }
    }
  }

  // polled: the host has polled since the notice's click.
  function open(payload, polled) {
    // A summon of the open window asks the compositor to raise it.
    Qt.callLater(function () { keys.Window.window.requestActivate(); keys.forceActiveFocus() })
    // A notice's click (queue.sh notify) names a host and a card, session or ask:
    // its section shows with it selected, and nothing more. Any other payload is
    // ignored; an item no longer listed is said so.
    var p
    try { p = JSON.parse(payload) } catch (e) { return }
    if (p === null || typeof p !== "object") return
    if (p.kind === "sessions") { root.legend = false; root.section = 1; return }
    function checked(v, re) { return typeof v === "string" && re.test(v) }
    var to = p.kind === "card" && checked(p.id, /^[ug][0-9]{1,9}$/) ? { section: 0, keys: queueView.entries.map(guard.keyOf), view: queueView, id: p.id, name: p.id }
      : p.kind === "session" && checked(p.key, /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/)
        ? { section: 1, keys: sessionsView.rows.map(sessionsView.keyOf), view: sessionsView, id: p.key, name: "That session" }
      : p.kind === "ask" && checked(p.id, /^q[0-9]{1,9}$/) ? { section: 2, keys: asksView.rows.map(asksView.keyOf), view: asksView, id: p.id, name: p.id }
      : null
    if (to === null || (p.host !== "r2d2" && p.host !== "pneuma")) return
    root.legend = false
    root.section = to.section
    var i = to.keys.indexOf(p.host + "/" + to.id)
    // A reader left open on another item would show it while the keys act on this one.
    if (i >= 0) { if (to.view !== queueView) to.view.closeReader(); to.view.select(i) }
    else if (polled) queueView.say(to.name + " is no longer listed.")
    else {
      looking = { payload: payload, host: p.host, name: to.name }
      Store.queues.filter(function (q) { return q.host === p.host })[0].refresh()
    }
  }

  // The host closing it (`shell hide`): the host already knows.
  function close() {
    looking = null
    closingFromHost = true
    window.visible = false
    closingFromHost = false
  }

  // The user closing it (Esc, w, the compositor's close): tell the host.
  function requestClose() { shell.hide("pneuma.queue-window") }

  Component.onCompleted: { count(window.visible); Qt.callLater(function () { guard.show() }) }
  Component.onDestruction: count(false)

  Tones { id: tones; eva: Store.eva }

  // What the user is looking at in the window and what may act on it.
  Guard {
    id: guard
    opened: root.opened
    entries: queueView.entries
    card: queueView.card
    onRevised: queueView.say("The card changed. Read it again.")
    onLostChanged: if (lost) root.lostNote = root.section === 1 ? "The session changed." : root.section === 2 ? "The ask changed. Read it again." : queueView.lockNote()
  }

  // Back on the queue section, or the legend put away: the card waits 400 ms
  // again; so does the selected ask's r r.
  onSectionChanged: { keys.forceActiveFocus(); if (section === 0) guard.shownAt = Date.now(); if (section === 2) asksView.show() }
  onLegendChanged: if (!legend) { guard.shownAt = Date.now(); asksView.show() }

  FloatingWindow {
    id: window
    title: "Queue"
    implicitWidth: 1100
    implicitHeight: 760
    minimumSize: Qt.size(480, 320)
    color: tones.bg

    onVisibleChanged: {
      root.count(visible)
      if (!visible && !root.closingFromHost) root.requestClose()
    }

    PanelKeyCatcher {
      id: keys
      anchors.fill: parent
      // The reply or message field has the keys, or they are locked until Esc.
      blocked: queueView.fieldFocus || sessionsView.fieldFocus || asksView.fieldFocus || guard.lost
      onBlockedChanged: if (blocked) root.looking = null
      // The window taking the keys back from another: the card waits 400 ms again.
      Window.onActiveChanged: { if (Window.active && root.opened) guard.shownAt = Date.now(); if (!Window.active) sessionsView.cutArmed = "" }
      Keys.onEscapePressed: function (event) {
        if (guard.lost) guard.lost = false
        else event.accepted = false
      }
      // Esc goes back a step: the legend, the reader, the narrow session or card, then the window.
      onCloseRequested: {
        if (root.legend) root.legend = false
        else if (root.section === 1 && sessionsView.reading !== null) sessionsView.closeReader()
        else if (root.section === 2 && asksView.readingKey !== "") asksView.closeReader()
        else if (root.section === 1 && sessionsView.narrow && sessionsView.inSession) sessionsView.inSession = false
        else if (root.section === 0 && queueView.narrow && queueView.reading) queueView.reading = false
        else if (root.section === 0 && queueView.cards.length === 0 && guard.selectedId !== "") guard.selectedId = ""
        else root.requestClose()
      }
      onMoveRequested: function (dx, dy) {
        root.looking = null
        if (guard.typedOff) { guard.lost = true; return }
        if (root.legend) return
        if (dx !== 0) root.section = Math.max(0, Math.min(2, root.section + dx))
        else if (root.section === 0) queueView.move(dy)
        else if (root.section === 1) sessionsView.move(dy)
        else asksView.move(dy)
      }
      onReturnRequested: {
        root.looking = null
        if (root.legend) return
        if (root.section === 0) queueView.returnKey()
        else if (root.section === 1 && guard.typedOff) guard.lost = true
        else if (root.section === 1) sessionsView.returnKey()
        // As in the bar panel: the asks read once per press, and not straight after the field's send.
        else if (!guard.enterHeld && !guard.typedOff) { guard.enterHeld = true; asksView.read() }
      }
      // As in the bar panel: Space pages the reader down; x (and Delete) cancels the session's queued message.
      Keys.onSpacePressed: function (event) {
        if (guard.lost || guard.typedOff || root.legend) event.accepted = false
        else if (root.section === 1 && sessionsView.reading !== null) sessionsView.turn(1)
        else if (root.section === 2 && asksView.readingKey !== "") asksView.turn(1)
        else event.accepted = false
      }
      onDeleteRequested: {
        if (guard.typedOff) guard.lost = true
        else if (!root.legend && root.held !== "?" && root.section === 1 && !sessionsView.listOnly) sessionsView.cancel()
      }
      onTabRequested: if (!root.legend && root.section === 0) queueView.write()
      onTextKey: function (text, modifiers) {
        root.looking = null
        if (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
        if (guard.typedOff) { guard.lost = true; return }
        if (text === root.held) return
        if (text === "?") { root.held = text; root.legend = !root.legend }
        else if (root.legend) return
        // As in the bar panel: the selected card's or session's host's page, on the asks pneuma's, and the window goes.
        else if (text === "w") {
          (root.section === 0 ? queueView.queue : root.section === 1 && sessionsView.session ? sessionsView.queueOf(sessionsView.session)
            : Store.queues[root.section === 2 ? 1 : 0]).web()
          root.requestClose()
        }
        else if (text === "t") { root.held = text; Store.toggleTheme() }
        // As in the bar panel: n, in any section, the asks' field with the keys; f on a session or an ask, the field starting an ask about it.
        else if (text === "n") { guard.nHeld = true; root.section = 2; asksView.focusField() }
        else if (text === "f" && root.section === 1) {
          var s = sessionsView.chosen()
          if (s !== null && asksView.addressable(s.host)) { root.section = 2; asksView.followUp(sessionsView.label(s)) }
        }
        // o on a session: the drop-down terminal on its tab; the window stays.
        else if (text === "o" && root.section === 1) sessionsView.terminal()
        else if (root.section === 0) queueView.key(text)
        else if (root.section === 1) sessionsView.key(text)
        else if (text !== "r") asksView.key(text)
        else if (!guard.rHeld) { guard.rHeld = true; asksView.reask() }
      }
      Keys.onReleased: function (event) {
        queueView.released(event)
        // As d d, i i, which arms an interrupt in the sessions; only r straight after r asks again.
        if (event.text !== "i" || event.isAutoRepeat) sessionsView.cutArmed = ""
        if (event.text !== "r") asksView.armed = ""
        if (event.text === "r" && !event.isAutoRepeat) guard.rHeld = false
        if (event.text === "n" && !event.isAutoRepeat) guard.nHeld = false
        if (!event.isAutoRepeat && event.key !== Qt.Key_Shift) root.held = ""
      }

      Column {
        id: head
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.space(24)
        spacing: Style.space(14)

        Flow {
          width: parent.width
          spacing: Style.space(16)
          Repeater {
            model: ["QUEUE", "SESSIONS", "ASKS"]
            Row {
              id: name
              required property string modelData
              required property int index
              spacing: Style.space(8)
              Text {
                text: name.modelData
                color: root.section === name.index ? tones.gold : tones.ash
                font.family: tones.serif
                font.pixelSize: Style.font.subtitle
                font.letterSpacing: 4
              }
              Text {
                visible: name.index === 0
                text: tones.eva ? String(Store.count).padStart(2, "0") : Store.count
                color: Store.count > 0 ? tones.soapstone : tones.ash
                font.family: tones.serif
                font.pixelSize: Style.font.subtitle
              }
            }
          }
        }

        Repeater {
          model: Store.staleQueues
          Text {
            required property var modelData
            width: parent.width
            wrapMode: Text.Wrap
            text: "Can't reach the queue on " + modelData.host + " (" + modelData.reason + ")"
            color: tones.soapstone
            font.family: tones.serif
            font.pixelSize: Style.font.body
          }
        }

        // The lock on the keys, and how to lift it.
        Text {
          visible: guard.lost
          width: parent.width
          wrapMode: Text.Wrap
          text: root.lostNote + " Esc gives the keys back."
          color: tones.soapstone
          font.family: tones.serif
          font.pixelSize: Style.font.body
        }
      }

      QueueView {
        id: queueView
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: head.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin: Style.space(8)
        guard: guard
        name: "the window"
        keys: keys
        ink: tones
        current: root.section === 0
        narrow: window.width < 800
        onCloseRequested: root.requestClose()
        onHeralded: function (words) { queueView.say(words) }
        onClaimExpired: root.lostNote = "The answer sat 120 s without a key."
      }

      Sessions {
        id: sessionsView
        visible: root.section === 1
        anchors.fill: queueView
        cardView: queueView
        ink: tones
        markdown: true
        narrow: window.width < 800
        onClaimExpired: root.lostNote = "The message sat 120 s without a key."
        // Made over a list, it opens on its first session.
        Component.onCompleted: if (rows.length > 0) place(0)
      }

      Asks {
        id: asksView
        visible: root.section === 2
        anchors.fill: queueView
        cardView: queueView
        ink: tones
        markdown: true
        onHeralded: function (words) { queueView.say(words) }
        onOpenCard: function (index) { root.section = 0; queueView.select(index) }
        // Made over a list, it opens on its first ask.
        Component.onCompleted: if (rows.length > 0) place(0)
      }

      KeyLegend {
        anchors.fill: parent
        visible: root.legend
        ink: tones
        table: (root.section === 2 ? [
          ["n", "write an ask (Return sends it)"],
          ["f", "write an ask about the selected ask"],
          ["Return", "read the selected ask (after a failure: retry)"],
          ["r r", "ask the selected ask again"],
          ["j/k", "move; in the reader, a line"],
          ["[  ]", "the reader's older/newer answer"],
          ["Space/b", "a page down/up in the reader"],
          ["g/G", "the reader's top/end"],
          ["y", "copy the answer shown as written"],
          ["R", "show the answer as written, or rendered"],
          ["click an address", "copy it"]
        ] : root.section === 1 ? (sessionsView.listOnly ? [
          ["j/k", "move through the sessions"],
          ["Return", "open the session"]
        ] : [
          ["Return", "read the full answer (after a failure: retry)"],
          ["j/k", "move; in the reader, a line"],
          ["Space/b", "a page down/up in the reader"],
          ["g/G", "the reader's top/end"],
          ["y", "copy the whole answer as written"],
          ["R", "show the answer as written, or rendered"],
          ["click an address", "copy it"],
          ["m", "write a message to the session"],
          ["i i", "send its queued message now, cutting its turn"],
          ["x", "cancel its queued message"],
          ["f", "write an ask about the session"],
          ["o", "open it in the drop-down terminal"]
        ]) : (queueView.narrow && !queueView.reading ? [
          ["j/k", "move through the cards and runs"],
          ["Return", "open the card"]
        ] : [
          ["a", "accept: run the command, or send the answer"],
          ["r", "mark the recommended option"],
          ["1-9", "mark an option"],
          ["d d", "reject the command"],
          ["/  Tab", "write an answer"],
          ["Return", "send the answer"],
          ["j/k", "move through the cards and runs"]
        ])).concat([
          ["h/l", "switch sections"],
          ["w", "open the web page"],
          ["t", "switch the look"],
          ["Esc", root.section === 2 ? "close the reader, else the window" : root.section === 1 ? (sessionsView.listOnly ? "close" : sessionsView.narrow ? "close the reader, else back to the list" : "close the reader, else the window")
            : root.section === 0 && queueView.narrow && queueView.reading ? "back to the list" : "close"]
        ])
      }
    }
  }
}
