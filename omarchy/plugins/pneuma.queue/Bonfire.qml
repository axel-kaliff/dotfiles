import QtQuick

// The bonfire at rest, for the panel's empty state: a slender coiled sword
// thrust into a low heap of ash and bones, lit from below by a small fire.
// The art is drawn in a 360x300 scene (assets/bonfire-*.svg share that
// viewBox, so layers stack without offsets). Unlit it is one cold, still
// picture. It moves only while `running`, stepped at 20 fps like the panel's
// embers.
Item {
  id: root

  property bool lit: true
  property bool running: false

  implicitWidth: implicitHeight * 1.2
  implicitHeight: 260

  readonly property real u: height / 300
  readonly property real dpr: Math.ceil(Screen.devicePixelRatio)
  readonly property real fireX: width / 2

  // Irregular flicker: `heat` wanders, `t` drives each tongue's sway.
  property real heat: 0.8
  property real heatTarget: 0.8
  property real t: 0

  Timer {
    interval: 50
    repeat: true
    running: root.running && root.lit
    onTriggered: {
      if (Math.random() < 0.15) root.heatTarget = 0.6 + Math.random() * 0.4
      root.heat += (root.heatTarget - root.heat) * 0.3
      root.t += 0.05
    }
  }

  component Layer: Image {
    anchors.fill: parent
    sourceSize: Qt.size(width * root.dpr, height * root.dpr)
    asynchronous: true
  }

  // One tongue of flame: [x offset, base y, height, shape, mirrored, phase], in scene units.
  component Tongue: Image {
    required property var modelData
    readonly property real h: root.u * modelData[2]
    readonly property real ph: modelData[5]
    x: root.fireX + root.u * modelData[0] - width / 2
    y: root.u * modelData[1] - height * 0.96
    width: h * 0.6
    height: h
    source: "assets/bonfire-flame-" + modelData[3] + ".svg"
    sourceSize: Qt.size(width * root.dpr, height * root.dpr)
    mirror: modelData[4]
    opacity: (0.62 + 0.38 * root.heat) * (0.82 + 0.18 * Math.sin(root.t * 9.1 + ph * 3))
    transform: [
      Scale {
        origin.x: width / 2
        origin.y: height * 0.96
        xScale: 1 + 0.06 * Math.sin(root.t * 6.3 + ph * 2)
        yScale: 0.9 + 0.13 * Math.sin(root.t * 5.2 + ph) + 0.07 * Math.sin(root.t * 12.7 + ph * 5) + 0.1 * (root.heat - 0.8)
      },
      Rotation {
        origin.x: width / 2
        origin.y: height * 0.96
        angle: 5 * Math.sin(root.t * 3.7 + ph * 4) + 2.5 * Math.sin(root.t * 8.9 + ph)
      }
    ]
  }

  Layer {
    visible: !root.lit
    source: "assets/bonfire-cold.svg"
  }

  Item {
    anchors.fill: parent
    visible: root.lit

    Image {
      x: -120 * root.u
      y: 60 * root.u
      width: 600 * root.u
      height: 300 * root.u
      source: "assets/bonfire-glow.svg"
      sourceSize: Qt.size(width / 2, height / 2)
      opacity: 0.55 + 0.45 * root.heat
    }

    Layer { source: "assets/bonfire-heap.svg" }

    Repeater {
      model: [[-9, 260, 60, "a", false, 0.0], [8, 259, 50, "c", true, 2.1], [0, 258, 40, "b", true, 3.7]]
      Tongue {}
    }

    Layer { source: "assets/bonfire-sword.svg" }
    Layer {
      source: "assets/bonfire-sword-heat.svg"
      opacity: 0.7 + 0.3 * root.heat
    }

    Layer { source: "assets/bonfire-front.svg" }

    Repeater {
      model: [[-3, 272, 46, "b", false, 4.4], [-15, 273, 28, "c", false, 1.3], [12, 272, 34, "a", true, 3.2], [5, 274, 24, "b", true, 5.6]]
      Tongue {}
    }

    // A few fine sparks.
    Motes {
      anchors.fill: parent
      running: root.running && root.lit
      sources: ["assets/mote-yellow.svg"]
      count: 12
      box: Qt.rect(root.fireX - root.u * 12, root.u * 215, root.u * 24, root.u * 25)
      rate: 3
      life: 2600
      lifeVariation: 900
      size: root.u * 2.6
      endSize: root.u * 1
      speed: root.u * 34
      speedVariation: root.u * 12
      spread: 30
      drift: root.u * 9
      peak: 0.9
    }
  }
}
