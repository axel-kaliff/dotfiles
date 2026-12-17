import QtQuick
import Quickshell
import qs.Commons
import qs.Ui
import "../pneuma.queue"

// The queue as a desktop window, beside the bar panel (Panel.qml). For now the
// frame only: the three sections, the queue's count, the hosts that cannot be
// reached, and that each section is still read in the bar panel.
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

  function count(on) {
    if (on === counted) return
    counted = on
    Store.viewsOpen += on ? 1 : -1
  }

  function open(payloadJson) {
    closingFromHost = false
    window.visible = true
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

  Component.onCompleted: count(window.visible)
  Component.onDestruction: count(false)

  Tones { id: tones; eva: Store.eva }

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
    onClosed: root.requestClose()

    PanelKeyCatcher {
      id: keys
      anchors.fill: parent
      onCloseRequested: { if (root.legend) root.legend = false; else root.requestClose() }
      onMoveRequested: function (dx, dy) { if (!root.legend && dx !== 0) root.section = Math.max(0, Math.min(2, root.section + dx)) }
      onTextKey: function (text, modifiers) {
        if (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
        if (text === root.held) return
        if (text === "?") { root.held = text; root.legend = !root.legend }
        else if (root.legend) return
        // As in the bar panel: r2d2's page, on the asks pneuma's, and the window goes.
        else if (text === "w") { Store.queues[root.section === 2 ? 1 : 0].web(); root.requestClose() }
        else if (text === "t") { root.held = text; Store.toggleTheme() }
      }
      Keys.onReleased: function (event) { if (!event.isAutoRepeat && event.key !== Qt.Key_Shift) root.held = "" }

      Column {
        anchors.fill: parent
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

        Text {
          width: parent.width
          wrapMode: Text.Wrap
          text: ["The queue's cards", "The sessions", "The asks"][root.section] + " are still read in the bar panel."
          color: tones.muted
          font.family: tones.serif
          font.pixelSize: Style.font.body
        }
      }

      KeyLegend {
        anchors.fill: parent
        visible: root.legend
        ink: tones
        table: [
          ["h/l", "switch sections"],
          ["w", "open the web page"],
          ["t", "switch the look"],
          ["Esc", "close"]
        ]
      }
    }
  }
}
