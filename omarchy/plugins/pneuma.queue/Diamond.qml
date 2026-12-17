import QtQuick

// A small rotated square, the page's marker before an id.
Rectangle {
  property Tones ink
  property real size: 6
  property color tint: "#c9a55a"
  width: size
  height: size
  rotation: ink.eva ? 0 : 45
  color: tint
  antialiasing: true
}
