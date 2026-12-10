import QtQuick
import QtQuick.Effects
import QtQuick.Particles

// The queue's sword. Grey and still at rest; coloured with a heated blade and
// rising flames while a decision waits (`lit`, `animated`). `badge` marks a
// queue that cannot be reached.
Item {
  id: root

  property bool lit: false
  property bool animated: false
  property bool badge: false

  property real length: 16
  readonly property real scale3: Math.ceil(Screen.devicePixelRatio * 3)

  width: length
  height: length

  Image {
    id: bladeSource
    visible: false
    source: "assets/sword.svg"
    width: root.length * 48 / 112
    height: root.length
    sourceSize: Qt.size(width * root.scale3, height * root.scale3)
  }

  Image {
    id: heatSource
    visible: false
    source: "assets/sword-heat.svg"
    width: bladeSource.width
    height: bladeSource.height
    sourceSize: bladeSource.sourceSize
  }

  Item {
    id: art
    anchors.centerIn: parent
    width: bladeSource.width
    height: bladeSource.height
    rotation: 45

    MultiEffect {
      anchors.fill: parent
      source: bladeSource
      saturation: root.lit ? 0.9 : -1
      opacity: root.lit ? 1 : 0.75
      Behavior on saturation { NumberAnimation { duration: 300 } }
      Behavior on opacity { NumberAnimation { duration: 300 } }
    }

    MultiEffect {
      id: heat
      anchors.fill: parent
      source: heatSource
      opacity: root.lit ? 0.85 : 0
      Behavior on opacity { NumberAnimation { duration: 300 } }

      SequentialAnimation on opacity {
        running: root.animated
        loops: Animation.Infinite
        NumberAnimation { from: 0.7; to: 1.0; duration: 900; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1.0; to: 0.7; duration: 900; easing.type: Easing.InOutSine }
      }
    }
  }

  ParticleSystem {
    id: flames
    running: root.animated
    visible: root.animated

    Emitter {
      system: flames
      x: 11; y: 2
      width: 3; height: 3
      emitRate: 18
      lifeSpan: 560
      lifeSpanVariation: 160
      size: 4.5
      sizeVariation: 1.5
      endSize: 0.5
      velocity: AngleDirection { angle: -90; angleVariation: 30; magnitude: 9; magnitudeVariation: 3 }
    }

    ImageParticle {
      system: flames
      source: "assets/flame.png"
      colorVariation: 0.15
      entryEffect: ImageParticle.None
    }
  }

  Rectangle {
    visible: root.badge
    x: 10; y: 10; width: 6; height: 6
    radius: 3
    color: "transparent"
    border.width: 1.2
    border.color: "#b0b0b0"
  }
}
