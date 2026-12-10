import QtQuick
import QtQuick.Controls as QQC
import qs.Commons
import qs.Ui

// What approve-and-run shows before it posts: the card's cwd, full command and
// short hash, and a field that must read exactly "run". Run is enabled by
// nothing else. Darker and stiller than the card view, with a blood edge, so it
// never reads as a routine click.
Item {
  id: root

  property var card: null
  property bool sending: false
  property string error: ""
  property Tones ink

  readonly property string command: card ? card.command : ""
  readonly property bool fieldFocused: field.activeFocus
  readonly property bool ready: field.text === "run" && !sending

  signal confirmed()
  signal cancelled()

  function focusField() { field.forceActiveFocus() }
  function shake() { shakeRun.restart() }

  Rectangle {
    anchors.fill: parent
    radius: 2
    color: ink.alpha("#050403", 0.92)
    border.width: 1
    border.color: ink.alpha(ink.blood, 0.55)

    Rectangle {
      x: 1; y: 1
      width: Style.space(90)
      height: parent.height - 2
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: ink.alpha(ink.blood, 0.2) }
        GradientStop { position: 1; color: ink.alpha(ink.blood, 0) }
      }
    }
    Rectangle {
      x: 1; y: 1
      width: 3
      height: parent.height - 2
      color: ink.blood
    }
  }

  Column {
    anchors.fill: parent
    anchors.leftMargin: Style.space(22)
    anchors.rightMargin: Style.space(16)
    anchors.topMargin: Style.space(16)
    spacing: Style.space(9)

    Row {
      spacing: Style.space(12)
      Text {
        // A gate says what running it does; anything else runs a command.
        text: root.card && root.card.kind === "gate"
          && ({ "push": "Push to the remote", "github-write": "Write to GitHub" })[root.card.risk] || "Run on r2d2"
        color: ink.bloodLight
        font.family: ink.serif
        font.pixelSize: Style.font.heading + 3
        font.letterSpacing: 4
        font.capitalization: Font.AllUppercase
      }
      Pill {
        anchors.verticalCenter: parent.verticalCenter
        text: root.card ? root.card.risk : ""
        tint: ink.kind(root.card)
        ink: root.ink
      }
    }

    Text {
      text: root.card ? root.card.title : ""
      width: parent.width
      wrapMode: Text.Wrap
      color: ink.text
      font.family: ink.serif
      font.pixelSize: Style.font.title
    }

    Text {
      text: "Runs in"
      color: ink.ash
      font.family: ink.serif
      font.pixelSize: Style.font.caption
      font.letterSpacing: 2
      font.capitalization: Font.AllUppercase
    }
    Text {
      text: root.card ? root.card.cwd : ""
      width: parent.width
      wrapMode: Text.WrapAnywhere
      color: ink.text
      font.family: ink.mono
      font.pixelSize: Style.font.body
    }

    Rectangle {
      width: parent.width
      height: Math.min(commandText.implicitHeight + Style.space(16), Style.space(160))
      radius: 2
      color: ink.alpha("#000000", 0.6)
      border.width: 1
      border.color: ink.alpha(ink.blood, 0.6)

      Flickable {
        id: commandFlick
        anchors.fill: parent
        anchors.margins: Style.space(8)
        clip: true
        contentHeight: commandText.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: QQC.ScrollBar {
          policy: QQC.ScrollBar.AlwaysOn
          contentItem: Rectangle { implicitWidth: 3; radius: 1.5; color: ink.alpha(ink.bloodLight, 0.6) }
        }

        TextEdit {
          id: commandText
          width: commandFlick.width - Style.space(10)
          readOnly: true
          selectByMouse: true
          textFormat: TextEdit.PlainText
          wrapMode: TextEdit.WrapAnywhere
          text: root.command
          color: ink.text
          selectionColor: ink.alpha(ink.bloodLight, 0.35)
          font.family: ink.mono
          font.pixelSize: Style.font.body
        }
      }
    }

    Text {
      readonly property int bytes: encodeURIComponent(root.command).replace(/%[0-9A-F]{2}/g, "x").length
      text: root.command.split("\n").length + " lines  ·  " + bytes + " bytes  ·  sha256 "
        + (root.card ? root.card.sha256.slice(0, 12) : "")
      color: ink.ash
      font.family: ink.mono
      font.pixelSize: Style.font.caption
    }

    Row {
      spacing: Style.space(7)
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: "Type"
        color: ink.muted
        font.family: ink.serif
        font.pixelSize: Style.font.title
      }
      Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: runWord.implicitWidth + Style.space(12)
        height: runWord.implicitHeight + Style.space(4)
        radius: 2
        color: ink.alpha(ink.blood, 0.25)
        border.width: 1
        border.color: ink.alpha(ink.bloodLight, 0.6)
        Text {
          id: runWord
          anchors.centerIn: parent
          text: "run"
          color: ink.bloodLight
          font.family: ink.mono
          font.pixelSize: Style.font.body
          font.bold: true
        }
      }
      Text {
        anchors.verticalCenter: parent.verticalCenter
        text: "to execute"
        color: ink.muted
        font.family: ink.serif
        font.pixelSize: Style.font.title
      }
    }

    TextField {
      id: field
      width: parent.width
      enabled: !root.sending
      font.family: ink.mono
      font.pixelSize: Style.font.title
      color: ink.text
      selectionColor: ink.alpha(ink.bloodLight, 0.35)
      selectedTextColor: ink.text
      background: Rectangle {
        radius: 2
        color: ink.alpha("#000000", 0.5)
        border.width: 1
        border.color: field.activeFocus ? ink.bloodLight : ink.alpha(ink.blood, 0.6)
      }
      Keys.onEscapePressed: root.cancelled()
      onAccepted: if (root.ready) root.confirmed()
    }

    Text {
      visible: root.error !== ""
      width: parent.width
      wrapMode: Text.Wrap
      text: root.error
      color: ink.bloodLight
      font.family: ink.serif
      font.pixelSize: Style.font.body
      transform: Translate { id: shakeShift }

      SequentialAnimation {
        id: shakeRun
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
        text: root.sending ? "Running..." : "Run"
        tone: ink.bloodLight
        strong: root.ready
        pending: root.sending
        enabled: root.ready || root.sending
        ink: root.ink
        onClicked: if (root.ready) root.confirmed()
      }
      EmberButton {
        text: "Cancel"
        tone: ink.muted
        ink: root.ink
        onClicked: root.cancelled()
      }
    }
  }
}
