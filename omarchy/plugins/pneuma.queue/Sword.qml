import QtQuick

// The queue's coiled sword planted point down in its ash-and-bone mound. Grey
// and still when the fire is out. With a decision waiting (`lit`) it is in
// colour; while `animated` a soft ember glow under the mound, the heated blade
// and two flame tongues flicker irregularly and a spark rises now and then.
// Every layer is a pre-baked image (the grey art too) and one ~14 fps timer
// drives the motion, so no effect re-renders per frame. `badge` marks a queue
// that cannot be reached.
Item {
  id: root

  property bool lit: false
  property bool animated: false
  property bool badge: false
  property real length: 26

  width: length
  height: length

  readonly property real dpr: Math.ceil(Screen.devicePixelRatio * 3)
  // Where the blade's point enters the mound, and the mound's crest.
  readonly property real tipX: length * 0.6
  readonly property real tipY: length * 0.8
  readonly property real crest: length * 0.76

  // Flicker state, stepped by the timer: `heat` wanders toward a target that
  // jumps at random moments, so the brightness never settles into a pulse.
  property real heat: 0.8
  property real heatTarget: 0.8
  property real lickA: 1
  property real lickB: 1
  property var sparks: [{ x: 0, y: 0, life: 0 }, { x: 0, y: 0, life: 0 }]

  function step() {
    if (Math.random() < 0.22) heatTarget = 0.5 + Math.random() * 0.5
    heat = Math.max(0.4, Math.min(1, heat + (heatTarget - heat) * 0.45 + (Math.random() - 0.5) * 0.08))
    lickA = 0.78 + Math.random() * 0.34
    lickB = 0.72 + Math.random() * 0.4
    sparks = sparks.map(function (s) {
      if (s.life > 0) return { x: s.x + (Math.random() - 0.5) * 0.6, y: s.y - root.length * 0.045, life: s.life - 1 }
      if (Math.random() < 0.07) return { x: root.tipX + (Math.random() - 0.5) * root.length * 0.3, y: root.crest, life: 11 }
      return s
    })
  }

  Timer {
    interval: 70
    repeat: true
    running: root.animated && root.visible
    onTriggered: root.step()
  }

  // Lit-only layers fade in, so waking reads as ignition.
  property real glowIn: lit ? 1 : 0
  Behavior on glowIn { NumberAnimation { duration: 400 } }

  Image {
    visible: root.glowIn > 0
    x: root.tipX - width / 2
    y: root.crest - height * 0.6
    width: root.length * 1.05
    height: width / 2
    source: "assets/glow.svg"
    sourceSize: Qt.size(width * root.dpr, height * root.dpr)
    opacity: root.glowIn * (0.2 + 0.6 * root.heat)
  }

  Image {
    id: sword
    readonly property real h: root.length * 0.86
    x: root.tipX - width / 2
    y: root.tipY - h * 0.989
    width: h * 14 / 46.5
    height: h
    source: root.lit ? "assets/sword.svg" : "assets/sword-grey.svg"
    sourceSize: Qt.size(width * root.dpr, height * root.dpr)
    opacity: root.lit ? 1 : 0.85
    // Leaning 30 degrees, hilt to the upper left, about the point.
    transform: Rotation { origin.x: sword.width / 2; origin.y: sword.h * 0.989; angle: -30 }

    Image {
      anchors.fill: parent
      visible: root.glowIn > 0
      source: "assets/sword-heat.svg"
      sourceSize: parent.sourceSize
      opacity: root.glowIn * (0.45 + 0.55 * root.heat)
    }
  }

  Image {
    x: root.length * 0.16
    y: root.length - height
    width: root.length * 0.84
    height: width * 12.5 / 36
    source: root.lit ? "assets/mound.svg" : "assets/mound-grey.svg"
    sourceSize: Qt.size(width * root.dpr, height * root.dpr)
    opacity: root.lit ? 1 : 0.85
  }

  Repeater {
    model: [[-0.13, 0.36, 0.04], [0.1, 0.28, 0.05]]
    Image {
      required property var modelData
      required property int index
      readonly property real h: root.length * modelData[1]
      visible: root.glowIn > 0
      x: root.tipX + root.length * modelData[0] - width / 2
      y: root.crest + root.length * modelData[2] - height
      width: h * 0.45
      height: h * (index === 0 ? root.lickA : root.lickB)
      source: "assets/flame.svg"
      sourceSize: Qt.size(h * 0.45 * root.dpr, h * root.dpr)
      opacity: root.glowIn * (0.62 + 0.38 * root.heat)
    }
  }

  Repeater {
    model: root.animated ? root.sparks.length : 0
    Rectangle {
      required property int index
      readonly property var spark: root.sparks[index]
      visible: spark.life > 0
      x: spark.x
      y: spark.y
      width: Math.max(1, root.length * 0.06)
      height: width
      radius: width / 2
      color: "#ffd27a"
      opacity: spark.life / 11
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
