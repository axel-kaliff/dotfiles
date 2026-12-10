import QtQuick

// Rising particles stepped by one 20 fps timer, in place of QtQuick.Particles,
// which redraws its window at the display rate. A mote starts in `box`, rises
// at `speed` (give or take `speedVariation`) within `spread` degrees of straight
// up, wanders sideways by up to `drift` px/s², scales from its start size to
// `endSize`, fades in and out, and over its life steps through `sources`, one
// sprite per stage, so a list of sprites is a colour ramp.
Item {
  id: root

  property bool running: false
  property bool emitting: true
  property var sources: []
  property int count: 40
  property real rate: 6
  property real life: 1000
  property real lifeVariation: 0
  property real size: 8
  property real sizeVariation: 0
  property real endSize: 8
  property real speed: 20
  property real speedVariation: 0
  property real spread: 0
  property real drift: 0
  property real peak: 1
  property rect box

  readonly property real dt: 0.05

  Timer {
    interval: 50
    repeat: true
    running: root.running
    onTriggered: {
      var due = root.emitting ? Math.floor(root.rate * root.dt + Math.random()) : 0
      for (var i = 0; i < pool.count; i++) {
        var m = pool.itemAt(i)
        if (m.age < m.span) m.advance()
        else if (due > 0) { m.spawn(); due-- }
      }
    }
  }

  Repeater {
    id: pool
    model: root.count

    Image {
      property real age: 0
      property real span: 0
      property real cx: 0
      property real cy: 0
      property real vx: 0
      property real vy: 0
      property real start: 0
      readonly property real f: span > 0 ? Math.min(1, age / span) : 1

      visible: f < 1
      width: start * (1 + (root.endSize / root.size - 1) * f)
      height: width
      x: cx - width / 2
      y: cy - height / 2
      opacity: root.peak * Math.min(1, f / 0.15, (1 - f) / 0.3)
      source: root.sources[Math.min(root.sources.length - 1, Math.floor(f * root.sources.length))]
      sourceSize: Qt.size(32, 32)

      function spawn() {
        var a = (Math.random() - 0.5) * root.spread * Math.PI / 180
        var v = root.speed + (Math.random() - 0.5) * 2 * root.speedVariation
        cx = root.box.x + Math.random() * root.box.width
        cy = root.box.y + Math.random() * root.box.height
        vx = v * Math.sin(a)
        vy = -v * Math.cos(a)
        start = root.size + (Math.random() - 0.5) * 2 * root.sizeVariation
        span = root.life + (Math.random() - 0.5) * 2 * root.lifeVariation
        age = 0
      }

      function advance() {
        vx += (Math.random() - 0.5) * 2 * root.drift * root.dt
        cx += vx * root.dt
        cy += vy * root.dt
        age += root.dt * 1000
      }
    }
  }
}
