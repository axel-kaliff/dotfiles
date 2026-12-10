import QtQuick
import QtQuick.Controls as QQC
import qs.Commons
import qs.Ui

// What approve-and-run shows before it posts: the card's cwd, full command and
// short hash, and a field that must read exactly "run". Run is enabled by
// nothing else.
Item {
  id: root

  property var card: null
  property bool sending: false
  property string error: ""
  property color foreground: Color.foreground
  property color urgent: Color.urgent
  property color tint: Color.foreground
  property string fontFamily: Style.font.family

  readonly property string command: card ? card.command : ""
  readonly property bool fieldFocused: field.activeFocus
  readonly property bool ready: field.text === "run" && !sending
  readonly property color dim: Qt.darker(foreground, 1.55)

  signal confirmed()
  signal cancelled()

  function focusField() { field.forceActiveFocus() }

  Column {
    anchors.fill: parent
    spacing: Style.space(8)

    Row {
      spacing: Style.space(8)
      Text {
        text: "Run on r2d2"
        color: root.urgent
        font.family: root.fontFamily
        font.pixelSize: Style.font.heading
        font.bold: true
      }
      Pill {
        anchors.verticalCenter: parent.verticalCenter
        text: root.card ? root.card.risk : ""
        tint: root.tint
        fontFamily: root.fontFamily
      }
    }

    Text {
      text: root.card ? root.card.title : ""
      width: parent.width
      wrapMode: Text.Wrap
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
    }

    Text {
      text: "RUNS IN"
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
    }
    Text {
      text: root.card ? root.card.cwd : ""
      width: parent.width
      wrapMode: Text.WrapAnywhere
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
    }

    Rectangle {
      width: parent.width
      height: Math.min(commandText.implicitHeight + Style.space(12), Style.space(210))
      radius: Style.cornerRadius
      color: "transparent"
      border.width: 1
      border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.3)

      Flickable {
        id: commandFlick
        anchors.fill: parent
        anchors.margins: Style.space(6)
        clip: true
        contentHeight: commandText.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AlwaysOn }

        TextEdit {
          id: commandText
          width: commandFlick.width - Style.space(10)
          readOnly: true
          selectByMouse: true
          textFormat: TextEdit.PlainText
          wrapMode: TextEdit.WrapAnywhere
          text: root.command
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
        }
      }
    }

    Text {
      readonly property int bytes: encodeURIComponent(root.command).replace(/%[0-9A-F]{2}/g, "x").length
      text: root.command.split("\n").length + " lines · " + bytes + " bytes · sha256 "
        + (root.card ? root.card.sha256.slice(0, 12) : "")
      color: root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
    }

    Text {
      text: "Type run to execute"
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
    }

    TextField {
      id: field
      width: parent.width
      enabled: !root.sending
      font.family: root.fontFamily
      Keys.onEscapePressed: root.cancelled()
      onAccepted: if (root.ready) root.confirmed()
    }

    Text {
      visible: root.error !== ""
      width: parent.width
      wrapMode: Text.Wrap
      text: root.error
      color: root.urgent
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
    }

    Row {
      spacing: Style.space(8)
      Button {
        text: root.sending ? "Running..." : "Run"
        foreground: root.urgent
        bordered: true
        enabled: root.ready
        opacity: enabled ? 1 : 0.4
        onClicked: if (root.ready) root.confirmed()
      }
      Button {
        text: "Cancel"
        bordered: true
        onClicked: root.cancelled()
      }
    }
  }
}
