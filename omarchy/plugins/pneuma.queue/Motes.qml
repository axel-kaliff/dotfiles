import QtQuick

// Rising particles stepped by one 20 fps timer, in place of QtQuick.Particles,
// which redraws its window at the display rate. A mote starts in `box`, rises
// at `speed` (give or take `speedVariation`) within `spread` degrees of straight
// up, wanders sideways by up to `drift` px/s², scales from its start size to
// `endSize`, fades in and out, and over its life steps through `sources`, one
// sprite per stage, so a list of sprites is a colour ramp. Mote state lives in
// plain JS objects and each tick writes only x, y, scale and opacity, so a tick
// evaluates no bindings.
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
  readonly property int sprite: 32
  property var motes: []

  Timer {
    interval: 50
    repeat: true
    running: root.running
    onTriggered: root.step()
  }

  function spawn(s) {
    var a = (Math.random() - 0.5) * spread * Math.PI / 180
    var v = speed + (Math.random() - 0.5) * 2 * speedVariation
    s.cx = box.x + Math.random() * box.width
    s.cy = box.y + Math.random() * box.height
    s.vx = v * Math.sin(a)
    s.vy = -v * Math.cos(a)
    s.start = size + (Math.random() - 0.5) * 2 * sizeVariation
    s.span = life + (Math.random() - 0.5) * 2 * lifeVariation
    s.age = 0
  }

  function step() {
    if (motes.length !== count) motes = Array.from({ length: count }, function () { return { age: 0, span: 0, stage: -1 } })
    var due = emitting ? Math.floor(rate * dt + Math.random()) : 0
    for (var i = 0; i < count; i++) {
      var s = motes[i]
      var m = pool.itemAt(i)
      if (s.age < s.span) {
        s.vx += (Math.random() - 0.5) * 2 * drift * dt
        s.cx += s.vx * dt
        s.cy += s.vy * dt
        s.age += dt * 1000
      } else if (due > 0) {
        spawn(s)
        due--
      } else {
        if (m.visible) m.visible = false
        continue
      }
      var f = Math.min(1, s.age / s.span)
      var stage = Math.min(sources.length - 1, Math.floor(f * sources.length))
      if (stage !== s.stage) { m.source = sources[stage]; s.stage = stage }
      m.x = s.cx - sprite / 2
      m.y = s.cy - sprite / 2
      m.scale = s.start * (1 + (endSize / size - 1) * f) / sprite
      m.opacity = peak * Math.min(1, f / 0.15, (1 - f) / 0.3)
      if (!m.visible) m.visible = true
    }
  }

  Repeater {
    id: pool
    model: root.count
    Image {
      visible: false
      width: root.sprite
      height: root.sprite
      sourceSize: Qt.size(root.sprite, root.sprite)
    }
  }
}
