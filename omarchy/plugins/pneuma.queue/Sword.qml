import QtQuick
import QtQuick.Effects
import QtQuick.Particles

// The queue's coiled sword planted point down in its bonfire. Grey and still
// when the fire is out; with a decision waiting (`lit`, `animated`) the mound
// glows, the lower blade heats and flames and embers rise from the mound.
// `badge` marks a queue that cannot be reached.
Item {
  id: root

  property bool lit: false
  property bool animated: false
  property bool badge: false

  // The art is 4:5; `length` is its height, and the root is wider to hold the lean.
  property real length: 26
  readonly property real scale3: Math.ceil(Screen.devicePixelRatio * 3)

  readonly property real artWidth: length * 0.8

  width: length * 1.0
  height: length

  Image {
    id: swordSource
    visible: false
    source: "assets/sword.svg"
    width: root.artWidth
    height: root.length
    sourceSize: Qt.size(width * root.scale3, height * root.scale3)
  }

  Image {
    id: heatSource
    visible: false
    source: "assets/sword-heat.svg"
    width: root.artWidth
    height: root.length
    sourceSize: swordSource.sourceSize
  }

  Image {
    id: moundSource
    visible: false
    source: "assets/mound.svg"
    width: root.artWidth
    height: root.length
    sourceSize: swordSource.sourceSize
  }

  // Leaning 30 degrees, hilt to the upper left, the point staying in the mound.
  Item {
    x: root.width - root.artWidth
    width: root.artWidth
    height: root.length
    transform: Rotation { origin.x: root.artWidth * 0.5; origin.y: root.length * 0.88; angle: -30 }

    MultiEffect {
      anchors.fill: parent
      source: swordSource
      saturation: root.lit ? 0.9 : -1
      brightness: root.lit ? 0 : 0.25
      opacity: root.lit ? 1 : 0.85
      Behavior on saturation { NumberAnimation { duration: 300 } }
      Behavior on brightness { NumberAnimation { duration: 300 } }
      Behavior on opacity { NumberAnimation { duration: 300 } }
    }

    MultiEffect {
      anchors.fill: parent
      source: heatSource
      opacity: root.lit ? glow : 0
      property real glow: 0.85
      Behavior on opacity { enabled: !root.animated; NumberAnimation { duration: 300 } }

      SequentialAnimation on glow {
        running: root.animated
        loops: Animation.Infinite
        NumberAnimation { to: 1.0; duration: 800; easing.type: Easing.InOutSine }
        NumberAnimation { to: 0.7; duration: 800; easing.type: Easing.InOutSine }
      }
    }
  }

  MultiEffect {
    x: root.width - root.artWidth
    width: root.artWidth
    height: root.length
    source: moundSource
    saturation: root.lit ? 0.9 : -1
    brightness: root.lit ? 0.1 : 0.2
    opacity: root.lit ? 1 : 0.85
    colorization: root.lit ? 0.3 : 0
    colorizationColor: "#f27a22"
    Behavior on saturation { NumberAnimation { duration: 300 } }
    Behavior on brightness { NumberAnimation { duration: 300 } }
    Behavior on opacity { NumberAnimation { duration: 300 } }
    Behavior on colorization { NumberAnimation { duration: 300 } }
  }

  ParticleSystem {
    id: fire
    running: root.animated
    visible: root.animated

    Emitter {
      system: fire
      group: "flame"
      x: root.width - root.artWidth * 0.85; y: root.height * 0.8
      width: root.artWidth * 0.7; height: 2
      emitRate: 14
      lifeSpan: 600
      lifeSpanVariation: 200
      size: root.height * 0.22
      sizeVariation: root.height * 0.05
      endSize: 1
      velocity: AngleDirection { angle: -90; angleVariation: 18; magnitude: root.height * 0.4; magnitudeVariation: 3 }
    }

    Emitter {
      system: fire
      group: "ember"
      x: root.width - root.artWidth * 0.7; y: root.height * 0.78
      width: root.artWidth * 0.4; height: 2
      emitRate: 3
      lifeSpan: 1100
      lifeSpanVariation: 300
      size: 1.6
      endSize: 1
      velocity: AngleDirection { angle: -90; angleVariation: 30; magnitude: root.height * 0.3; magnitudeVariation: 3 }
    }

    ImageParticle {
      system: fire
      groups: ["flame"]
      source: "assets/flame.png"
      colorVariation: 0.15
      entryEffect: ImageParticle.None
    }

    ImageParticle {
      system: fire
      groups: ["ember"]
      source: "assets/flame.png"
      color: "#ffd27a"
      entryEffect: ImageParticle.None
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
