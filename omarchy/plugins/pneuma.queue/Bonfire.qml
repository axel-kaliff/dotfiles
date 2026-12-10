import QtQuick

// The bonfire at rest, drawn large for the panel's empty state from the bar
// icon's art: the coiled sword planted in its ash-and-bone mound, a living
// fire (white-yellow at the core to deep red at the tips), embers and smoke.
// Unlit it is the same scene grey and still. It moves only while `running`,
// stepped at 20 fps like the panel's embers.
Item {
  id: root

  property bool lit: true
  property bool running: false

  implicitWidth: implicitHeight * 1.2
  implicitHeight: 260

  readonly property real u: height / 100
  readonly property real dpr: Math.ceil(Screen.devicePixelRatio)
  readonly property real tipX: width / 2 + u * 3
  readonly property real tipY: u * 82
  readonly property real base: u * 79

  // Irregular flicker, stepped by the timer like the bar icon's.
  property real heat: 0.8
  property real heatTarget: 0.8
  property var licks: [1, 1, 1]

  Timer {
    interval: 50
    repeat: true
    running: root.running && root.lit
    onTriggered: {
      if (Math.random() < 0.18) root.heatTarget = 0.55 + Math.random() * 0.45
      root.heat += (root.heatTarget - root.heat) * 0.35 + (Math.random() - 0.5) * 0.05
      root.licks = root.licks.map(function (v) { return v + (0.8 + Math.random() * 0.38 - v) * 0.55 })
    }
  }

  Image {
    visible: root.lit
    x: root.tipX - width / 2
    y: root.base - height * 0.55
    width: root.width * 1.05
    height: width * 0.5
    source: "assets/glow.svg"
    sourceSize: Qt.size(width * root.dpr, height * root.dpr)
    opacity: 0.3 + 0.45 * root.heat
  }

  Motes {
    anchors.fill: parent
    visible: root.lit
    running: root.running && root.lit
    sources: ["assets/mote-smoke.svg"]
    count: 14
    box: Qt.rect(root.tipX - root.u * 7, root.u * 44, root.u * 14, root.u * 8)
    rate: 2.5
    life: 3600
    lifeVariation: 600
    size: root.u * 10
    endSize: root.u * 30
    speed: root.u * 9
    speedVariation: root.u * 3
    spread: 28
    peak: 0.2
  }

  Image {
    readonly property real h: root.u * 80
    x: root.tipX - width / 2
    y: root.tipY - h * 0.989
    width: h * 14 / 46.5
    height: h
    source: root.lit ? "assets/sword.svg" : "assets/sword-grey.svg"
    sourceSize: Qt.size(width * root.dpr * 2, height * root.dpr * 2)
    transform: Rotation { origin.x: root.u * 80 * 7 / 46.5; origin.y: root.u * 80 * 0.989; angle: -9 }
    opacity: root.lit ? 1 : 0.6

    Image {
      anchors.fill: parent
      visible: root.lit
      source: "assets/sword-heat.svg"
      sourceSize: parent.sourceSize
      opacity: 0.5 + 0.5 * root.heat
    }
  }

  Image {
    x: root.tipX - width / 2
    y: root.height - height
    width: root.u * 92
    height: width * 12.5 / 36
    source: root.lit ? "assets/mound.svg" : "assets/mound-grey.svg"
    sourceSize: Qt.size(width * root.dpr * 2, height * root.dpr * 2)
    opacity: root.lit ? 1 : 0.6
  }

  Repeater {
    model: root.lit ? [[-8, 30, 0], [0, 42, 1], [8, 27, 2]] : []
    Image {
      required property var modelData
      readonly property real h: root.u * modelData[1]
      x: root.tipX + root.u * modelData[0] - width / 2
      y: root.base + root.u * 2 - height
      width: h * 0.45
      height: h * root.licks[modelData[2]]
      source: "assets/flame.svg"
      sourceSize: Qt.size(h * 0.45 * root.dpr * 2, h * root.dpr * 2)
      opacity: 0.55 + 0.4 * root.heat
    }
  }

  // Many small flames, white-yellow where they start to red where they die.
  Motes {
    anchors.fill: parent
    visible: root.lit
    running: root.running && root.lit
    sources: ["assets/mote-core.svg", "assets/mote-yellow.svg", "assets/mote-orange.svg", "assets/mote-red.svg"]
    count: 70
    box: Qt.rect(root.tipX - root.u * 11, root.base - root.u * 4, root.u * 22, root.u * 5)
    rate: 60
    life: 850
    lifeVariation: 250
    size: root.u * 13
    sizeVariation: root.u * 4
    endSize: root.u * 4
    speed: root.u * 30
    speedVariation: root.u * 8
    spread: 20
    drift: root.u * 4
    peak: 0.5
  }

  Motes {
    anchors.fill: parent
    visible: root.lit
    running: root.running && root.lit
    sources: ["assets/mote-yellow.svg"]
    count: 16
    box: Qt.rect(root.tipX - root.u * 10, root.base - root.u * 6, root.u * 20, root.u * 4)
    rate: 5
    life: 2300
    lifeVariation: 600
    size: root.u * 1.6
    endSize: root.u * 0.7
    speed: root.u * 24
    speedVariation: root.u * 8
    spread: 44
    drift: root.u * 5
  }
}
