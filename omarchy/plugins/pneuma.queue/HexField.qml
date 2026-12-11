import QtQuick

// The bonfire's stand-in in the eva look: a field of 19 hexagon cells (rings
// of 1, 6 and 12), amber cells flaring at random and fading while `lit` and
// `running`; vermilion and still when the queue cannot be reached. One 4 Hz
// timer writes each cell's opacity, as Motes.qml does, so a tick evaluates no
// bindings. Bonfire.qml has the same interface.
Item {
  id: root

  property bool lit: true
  property bool running: false

  implicitWidth: implicitHeight * 5 * Math.sqrt(3) / 8
  implicitHeight: 260

  // A cell's centre-to-corner size: the field is 8 of them tall.
  readonly property real s: height / 8
  readonly property real dpr: Math.ceil(Screen.devicePixelRatio)
  // Axial coordinates [q, r] within two steps of the centre.
  readonly property var cells: {
    var out = []
    for (var q = -2; q <= 2; q++)
      for (var r = Math.max(-2, -q - 2); r <= Math.min(2, 2 - q); r++) out.push([q, r])
    return out
  }
  property var levels: cells.map(function () { return 0 })

  function shade() {
    for (var i = 0; i < grid.count; i++) grid.itemAt(i).opacity = lit ? 0.1 + 0.8 * levels[i] : 0.5
  }
  onLitChanged: shade()

  Timer {
    interval: 250
    repeat: true
    running: root.running && root.lit
    onTriggered: {
      for (var i = 0; i < root.levels.length; i++) root.levels[i] *= 0.7
      for (var n = 0; n < 2; n++) root.levels[Math.floor(Math.random() * root.levels.length)] = 1
      root.shade()
    }
  }

  Repeater {
    id: grid
    model: root.cells
    Image {
      required property var modelData
      width: root.s * Math.sqrt(3) * 0.92
      height: root.s * 2 * 0.92
      x: root.width / 2 + root.s * Math.sqrt(3) * (modelData[0] + modelData[1] / 2) - width / 2
      y: root.height / 2 + root.s * 1.5 * modelData[1] - height / 2
      source: root.lit ? "assets/eva-hex-lit.svg" : "assets/eva-hex-alert.svg"
      sourceSize: Qt.size(width * root.dpr, height * root.dpr)
      opacity: root.lit ? 0.1 : 0.5
    }
  }
}
