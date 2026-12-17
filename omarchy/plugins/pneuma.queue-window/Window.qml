import QtQuick
import Quickshell
import qs.Commons
import qs.Ui
import "../pneuma.queue"

// The queue as a desktop window, beside the bar panel (Panel.qml): the queue's
// cards (QueueView.qml), read and answered here under the window's own
// Guard.qml, with the panel's keys; the sessions and the asks are still read
// in the bar panel. Narrower than 800 px (a half-width tile), one pane at a
// time: the list, or the card Return opens from it.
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

  function open() {
    // A summon of the open window asks the compositor to raise it.
    Qt.callLater(function () { keys.Window.window.requestActivate(); keys.forceActiveFocus() })
  }

  // The host closing it (`shell hide`): the host already knows.
  function close() {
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
    onLostChanged: if (lost) root.lostNote = queueView.lockNote()
  }

  // Back on the queue section, or the legend put away: the card waits 400 ms again.
  onSectionChanged: { keys.forceActiveFocus(); if (section === 0) guard.shownAt = Date.now() }
  onLegendChanged: if (!legend) guard.shownAt = Date.now()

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
      // The reply field has the keys, or they are locked until Esc.
      blocked: queueView.fieldFocus || guard.lost
      // The window taking the keys back from another: the card waits 400 ms again.
      Window.onActiveChanged: if (Window.active && root.opened) guard.shownAt = Date.now()
      Keys.onEscapePressed: function (event) {
        if (guard.lost) guard.lost = false
        else event.accepted = false
      }
      onCloseRequested: {
        if (root.legend) root.legend = false
        else if (root.section === 0 && queueView.narrow && queueView.reading) queueView.reading = false
        else if (root.section === 0 && queueView.cards.length === 0 && guard.selectedId !== "") guard.selectedId = ""
        else root.requestClose()
      }
      onMoveRequested: function (dx, dy) {
        if (guard.typedOff) { guard.lost = true; return }
        if (root.legend) return
        if (dx !== 0) root.section = Math.max(0, Math.min(2, root.section + dx))
        else if (root.section === 0) queueView.move(dy)
      }
      onReturnRequested: if (!root.legend && root.section === 0) queueView.returnKey()
      onTabRequested: if (!root.legend && root.section === 0) queueView.write()
      onTextKey: function (text, modifiers) {
        if (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
        if (guard.typedOff) { guard.lost = true; return }
        if (text === root.held) return
        if (text === "?") { root.held = text; root.legend = !root.legend }
        else if (root.legend) return
        // As in the bar panel: the selected card's host's page, on the asks pneuma's, and the window goes.
        else if (text === "w") { (root.section === 0 ? queueView.queue : Store.queues[root.section === 2 ? 1 : 0]).web(); root.requestClose() }
        else if (text === "t") { root.held = text; Store.toggleTheme() }
        else if (root.section === 0) queueView.key(text)
      }
      Keys.onReleased: function (event) {
        queueView.released(event)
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
          visible: guard.lost && root.section === 0
          width: parent.width
          wrapMode: Text.Wrap
          text: root.lostNote + " Esc gives the keys back."
          color: tones.soapstone
          font.family: tones.serif
          font.pixelSize: Style.font.body
        }

        Text {
          visible: root.section !== 0
          width: parent.width
          wrapMode: Text.Wrap
          text: ["", "The sessions", "The asks"][root.section] + " are still read in the bar panel."
          color: tones.muted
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

      KeyLegend {
        anchors.fill: parent
        visible: root.legend
        ink: tones
        table: root.section !== 0 ? [
          ["h/l", "switch sections"],
          ["w", "open the web page"],
          ["t", "switch the look"],
          ["Esc", "close"]
        ] : (queueView.narrow && !queueView.reading ? [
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
        ]).concat([
          ["h/l", "switch sections"],
          ["w", "open the web page"],
          ["t", "switch the look"],
          ["Esc", queueView.narrow && queueView.reading ? "back to the list" : "close"]
        ])
      }
    }
  }
}
