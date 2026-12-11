import QtQuick

// The sword's stand-in in the eva look (Tones.qml): a hexagon, a grey outline
// while nothing waits, solid amber over a pre-baked glow with a decision open
// (`lit`), blinking at 1 Hz while `animated`. `badge` marks a queue that
// cannot be reached. Sword.qml has the same four properties.
Item {
  id: root

  property bool lit: false
  property bool animated: false
  property bool badge: false
  property real length: 26

  width: length
  height: length

  readonly property real dpr: Math.ceil(Screen.devicePixelRatio * 3)
  property real blink: 1

  Timer {
    interval: 500
    repeat: true
    running: root.animated && root.visible
    onTriggered: root.blink = root.blink < 1 ? 1 : 0.55
  }

  Item {
    anchors.fill: parent
    opacity: !root.lit ? 0.85 : root.animated ? root.blink : 1

    Image {
      visible: root.lit
      anchors.centerIn: parent
      width: root.length * 1.6
      height: width
      source: "assets/eva-glow.svg"
      sourceSize: Qt.size(width, height)
    }
    Image {
      anchors.fill: parent
      source: root.lit ? "assets/eva-hex-lit.svg" : "assets/eva-hex-cold.svg"
      sourceSize.height: height * root.dpr
      fillMode: Image.PreserveAspectFit
    }
  }

  Rectangle {
    visible: root.badge
    x: root.width - width + 1; y: root.height - height + 1
    width: root.height * 0.3; height: width
    radius: width / 2
    color: "#14161c"
    border.width: 1.2
    border.color: "#b0b0b0"
  }
}
