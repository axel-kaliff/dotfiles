import QtQuick
import qs.Commons

// A caps serif label on a 2 px plate tinted by `tone`. `strong` fills the
// plate; `pending` (waiting on the server) pulses it.
Rectangle {
  id: root

  property string text: ""
  property color tone: "#c9a55a"
  property bool strong: false
  property bool pending: false
  property Tones ink

  signal clicked()

  implicitWidth: label.implicitWidth + Style.space(26)
  implicitHeight: label.implicitHeight + Style.space(12)
  radius: ink.radius
  // In the eva look a strong plate is solid while it can be pressed, and
  // hovering dims it instead.
  readonly property bool solid: strong && ink.eva && enabled && !pending
  readonly property real lift: mouse.pressed ? 0.2 : mouse.containsMouse ? 0.1 : 0
  color: ink.alpha(tone, solid ? 1 - lift : (strong ? 0.3 : 0.05) + lift)
  border.width: 1
  border.color: ink.alpha(tone, strong ? 0.9 : 0.55)
  opacity: !enabled ? 0.35 : pending ? pulse : 1

  property real pulse: 0.85
  SequentialAnimation on pulse {
    running: root.pending
    loops: Animation.Infinite
    NumberAnimation { to: 0.45; duration: 550; easing.type: Easing.InOutSine }
    NumberAnimation { to: 0.85; duration: 550; easing.type: Easing.InOutSine }
  }

  Text {
    id: label
    anchors.centerIn: parent
    text: root.text
    textFormat: Text.PlainText
    color: root.solid ? root.ink.bg : root.strong ? root.ink.text : root.tone
    font.family: root.ink.serif
    font.pixelSize: Style.font.bodySmall
    font.letterSpacing: 2
    font.capitalization: Font.AllUppercase
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.clicked()
  }
}
