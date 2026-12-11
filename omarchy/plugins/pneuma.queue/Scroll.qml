import QtQuick
import QtQuick.Controls as QQC

// The panel's thin scrollbar in the look's focus colour, shown only when there
// is more to scroll to.
QQC.ScrollBar {
  id: scroll
  property Tones ink
  contentItem: Rectangle {
    implicitWidth: 3
    radius: 1.5
    color: scroll.ink.focus
    opacity: scroll.size >= 1 ? 0 : scroll.active ? 0.7 : 0.3
    Behavior on opacity { NumberAnimation { duration: 200 } }
  }
}
