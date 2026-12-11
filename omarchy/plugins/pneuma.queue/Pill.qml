import QtQuick
import qs.Commons

// A small caps tag on a 2 px plate: a risk, a kind, or "recommended".
Rectangle {
  id: root

  property string text: ""
  property color tint: "#c9a55a"
  property Tones ink

  implicitWidth: label.implicitWidth + Style.space(12)
  implicitHeight: label.implicitHeight + Style.space(4)
  radius: ink.radius
  color: ink.alpha(tint, 0.12)
  border.width: 1
  border.color: ink.alpha(tint, 0.6)

  Text {
    id: label
    anchors.centerIn: parent
    text: root.text
    textFormat: Text.PlainText
    color: root.tint
    font.family: root.ink.serif
    font.pixelSize: Style.font.caption
    font.letterSpacing: 1.5
    font.capitalization: Font.AllUppercase
  }
}
