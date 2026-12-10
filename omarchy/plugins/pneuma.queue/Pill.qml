import QtQuick
import qs.Commons

// A small outlined tag: a risk, or "recommended".
Rectangle {
  id: root

  property string text: ""
  property color tint: Color.foreground
  property string fontFamily: Style.font.family

  implicitWidth: label.implicitWidth + Style.space(12)
  implicitHeight: label.implicitHeight + Style.space(4)
  radius: height / 2
  color: Qt.rgba(tint.r, tint.g, tint.b, 0.16)
  border.width: 1
  border.color: Qt.rgba(tint.r, tint.g, tint.b, 0.6)

  Text {
    id: label
    anchors.centerIn: parent
    text: root.text
    color: root.tint
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
    font.bold: true
  }
}
