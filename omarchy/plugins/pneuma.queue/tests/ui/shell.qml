import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Ui

// Test harness: a stub bar hosting the real pneuma.queue BarWidget on one
// output of the nested test compositor, and on a second one when store.sh or twoview.sh names it.
ShellRoot {
  id: shell

  readonly property string pluginDir: Quickshell.env("QTEST_PLUGIN")
  readonly property var outputs: [Quickshell.env("QTEST_OUTPUT") || "QLAPTOP", Quickshell.env("QTEST_OUTPUT2")]
  // The bar every call below reads and drives: the first, or the second.
  property string output: outputs[0]
  // Set by dropSecond: the second bar, and its panel, are destroyed, as when a monitor goes away.
  property bool secondGone: false

  // The queue window plugin, the bar plugin's sibling folder, loaded as the
  // Omarchy shell loads a panel plugin (shell.qml summon/hide/toggle/
  // isPluginOpen/deliverIfLoaded and its per-plugin Loader): active while
  // summoned, loaded asynchronously, given `shell`, then open(payload) per summon.
  readonly property string windowId: "pneuma.queue-window"
  property var openPanelIds: ({})
  property var pendingPayloads: []
  // Each closed() of the window, for window-close-views.
  property int windowClosed: 0
  property Loader windowLoader: Loader {
    source: "file://" + shell.pluginDir.replace(/\/[^\/]+\/?$/, "") + "/" + shell.windowId + "/Window.qml"
    active: shell.openPanelIds[shell.windowId] === true
    asynchronous: true
    onLoaded: {
      if ("shell" in item) item.shell = hostApi
      var fw = shell.floating()
      if (fw) fw.closed.connect(function () { shell.windowClosed++ })
      shell.deliver()
    }
  }
  function summonPanel(id, payloadJson) {
    if (id !== windowId) return false
    var next = {}
    for (var k in openPanelIds) next[k] = openPanelIds[k]
    next[id] = true
    openPanelIds = next
    pendingPayloads = pendingPayloads.concat([payloadJson || ""])
    deliver()
    return true
  }
  function deliver() {
    var item = windowLoader.item
    if (!item) return
    var queue = pendingPayloads
    pendingPayloads = []
    queue.forEach(function (p) { item.open(p) })
  }
  function hidePanel(id) {
    if (id !== windowId) return false
    if (windowLoader.item) windowLoader.item.close(null)
    var next = {}
    for (var k in openPanelIds) if (k !== id) next[k] = openPanelIds[k]
    openPanelIds = next
    return true
  }
  function isPanelOpen(id) { return openPanelIds[id] === true }
  // The FloatingWindow of the loaded window plugin.
  function floating() { return findChild(windowLoader.item, function (c) { return c.minimumSize !== undefined && c.title !== undefined }) }
  // What the window plugin's `shell` holds in the real shell (pluginShellFor), cut to the calls it makes.
  QtObject {
    id: hostApi
    function hide(id) { return shell.hidePanel(id) }
  }
  // `omarchy-shell shell ...` (OMARCHY_PATH=$W/omarchy) reaches this target.
  IpcHandler {
    target: "shell"
    function ping(): string { return "qtest-harness " + Quickshell.env("HOME") }
    function summon(id: string, payloadJson: string): string { return shell.summonPanel(id, payloadJson) ? "ok" : "unknown" }
    function hide(id: string): void { shell.hidePanel(id) }
    function toggle(id: string, payloadJson: string): void { if (shell.isPanelOpen(id)) shell.hidePanel(id); else shell.summonPanel(id, payloadJson) }
  }
  // The Store singleton as the plugins see it: an object whose URL is in the
  // bar plugin's folder resolves `Store` as BarWidget.qml does.
  property var storeTap: null
  function store() {
    if (!storeTap) storeTap = Qt.createQmlObject("import QtQuick\nQtObject { readonly property var store: Store }", shell, "file://" + pluginDir + "/qtest-store-tap.qml")
    return storeTap.store
  }

  Variants {
    id: bars
    model: shell.outputs.filter(function (o, i) { return o && !(i === 1 && shell.secondGone) })

    PanelWindow {
      id: barWindow
      required property string modelData
      readonly property var widget: widgetLoader.item
      screen: Quickshell.screens.find(function (s) { return s.name === barWindow.modelData }) || null
      anchors { top: true; left: true; right: true }
      implicitHeight: Style.bar.sizeHorizontal
      color: Color.bar.background
      WlrLayershell.namespace: "qtest-bar"

      QtObject {
        id: barApi
        property color foreground: Color.bar.text
        property color barForeground: Color.bar.text
        property color background: Color.bar.background
        property color urgent: Color.bar.active
        property string fontFamily: Style.font.family
        property string position: "top"
        property bool vertical: false
        property int barSize: Style.bar.sizeHorizontal
        property bool foregroundAnimationEnabled: true
        property var activePopout: null
        property var clickTargets: []
        property var cards: ({})
        function barSizeFor(name) { return barSize }
        function showTooltip(target, text) {}
        function hideTooltip(target) {}
        function registerClickTarget(t) { clickTargets = clickTargets.concat([t]) }
        function unregisterClickTarget(t) { clickTargets = clickTargets.filter(function (x) { return x !== t }) }
        function requestPopout(owner) { activePopout = owner }
        function releasePopout(owner) { if (activePopout === owner) activePopout = null }
        function notePopoutCard(card) {}
        function popoutCardFor(owner) { return null }
        function switchPanelFrom(owner, d) { return false }
        function targetBelongsToWindow(t, w) { return true }
        function moduleWidgets(id) { return widgetLoader.item ? [widgetLoader.item] : [] }
      }

      Rectangle {
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        width: 180; height: 10; radius: 5
        color: Qt.rgba(1, 1, 1, 0.08)
      }

      Loader {
        id: widgetLoader
        anchors.right: parent.right
        anchors.rightMargin: Style.space(90)
        anchors.verticalCenter: parent.verticalCenter
        source: "file://" + shell.pluginDir + "/BarWidget.qml"
        // The look the widget had when it was created: false here means a Dark Souls first frame.
        onLoaded: { item.bar = barApi; shell.firstEva = item.eva === true }
      }
    }
  }

  function findChild(object, test) {
    if (!object) return null
    var kids = object.data || []
    for (var i = 0; i < kids.length; i++) if (kids[i] && test(kids[i])) return kids[i]
    return null
  }
  function widget() { var bar = bars.instances.filter(function (b) { return b.modelData === output })[0]; return bar ? bar.widget : null }
  function panel() {
    var loader = findChild(widget(), function (c) { return c.item !== undefined && c.item && c.item.aHeld !== undefined })
    return loader ? loader.item : null
  }
  // A host's queue (r2d2 by default); a plugin from before hosts has one queue, taken as r2d2's.
  function queue(host) { return queues().filter(function (q) { return (q.host || "r2d2") === (host || "r2d2") })[0] || null }
  function queues() { return widget() ? widget().queues : [] }
  function topItem() {
    var w = shell.keyWindow()
    var top = w ? w.focusTarget : null
    while (top && top.parent) top = top.parent
    return top
  }
  // The sessions tab (Sessions.qml), and its answer reader's TextEdit.
  function sessionsView() {
    var view = null
    function find(item) {
      if (view || !item) return
      if (item.needYou !== undefined && item.ink !== undefined) { view = item; return }
      var kids = item.children || []
      for (var i = 0; i < kids.length; i++) find(kids[i])
    }
    find(topItem())
    return view
  }
  // The asks tab (Asks.qml), and its field.
  function asksView() {
    var view = null
    function find(item) {
      if (view || !item) return
      if (item.reask !== undefined && item.ink !== undefined) { view = item; return }
      var kids = item.children || []
      for (var i = 0; i < kids.length; i++) find(kids[i])
    }
    find(topItem())
    return view
  }
  function askField(view) {
    var field = null
    function find(item) {
      if (field || !item) return
      if (item.placeholderText !== undefined && item.echoMode !== undefined) { field = item; return }
      var kids = item.children || []
      for (var i = 0; i < kids.length; i++) find(kids[i])
    }
    find(view)
    return field
  }
  function answerEdit(view) {
    var edit = null
    function find(item) {
      if (edit || !item) return
      if (item.selectAll !== undefined && item.textFormat !== undefined && item.placeholderText === undefined) { edit = item; return }
      var kids = item.children || []
      for (var i = 0; i < kids.length; i++) find(kids[i])
    }
    find(view || sessionsView())
    return edit
  }
  // An ask's key (host/id) as the tests name it: pneuma's by its id alone, as st() names r2d2's cards.
  function askId(key) { return key.replace(/^pneuma\//, "") }
  function askKey(id) { return id.indexOf("/") < 0 ? "pneuma/" + id : id }
  // Whether the card calls (state, select, acceptNow, the item walks) aim at the
  // queue window rather than the panel (useWin).
  property bool win: false
  function host() { return win ? windowLoader.item : panel() }
  // The shown view's card view (QueueView.qml).
  function view() { var h = host(); return h && h.queueView ? h.queueView : null }
  function isPill(item) { return item.ink !== undefined && item.tint !== undefined && item.text !== undefined }
  function keyWindow() {
    if (win) {
      var fw = floating()
      return fw ? { focusTarget: catcher(fw.contentItem) } : null
    }
    var p = panel()
    return findChild(p, function (c) { return c.focusTarget !== undefined && c.contentItem !== undefined })
  }
  // The window's key catcher (PanelKeyCatcher.qml).
  function catcher(item) {
    if (!item) return null
    if (item.returnRequested !== undefined && item.blocked !== undefined) return item
    var kids = item.children || []
    for (var i = 0; i < kids.length; i++) { var c = catcher(kids[i]); if (c) return c }
    return null
  }

  // Each a the panel's key catcher passes on, logged after the panel handled it.
  property var hooked: null
  property var aLog: []
  property bool firstEva: false
  property var hookedRuns: null
  property var endedLog: []
  property var hookedEarly: null
  property var earlyLog: []
  property var hookedRead: null
  property double readT0: 0
  property int readMs: -1

  IpcHandler {
    target: "qtest"

    function hookKeys(): void {
      var w = shell.keyWindow(); var c = w ? w.focusTarget : null; var v = shell.view()
      if (!c || !v || shell.hooked === c) return
      shell.hooked = c
      var g = v.guard
      c.textKey.connect(function (text) {
        if (text !== "a") return
        var q = shell.queue(); var t = Date.now()
        var l = shell.aLog
        l.push({ t: t, sinceShown: t - g.shownAt, sending: q.sending, sel: g.selectedId })
        shell.aLog = l
      })
    }
    function aLog(): string { return JSON.stringify(shell.aLog) }
    // Each change of the panel's early-act line from now on (a fresh log per call).
    function hookEarly(): void {
      var v = shell.view(); var p = v ? v.guard : null
      shell.earlyLog = []
      if (!p || shell.hookedEarly === p) return
      shell.hookedEarly = p
      p.earlyChanged.connect(function () { shell.earlyLog = shell.earlyLog.concat([p.early]) })
    }
    function earlyLog(): string { return JSON.stringify(shell.earlyLog) }
    // Each runsEnded the queue emits, by id and status.
    function hookRuns(): void {
      var q = shell.queue()
      if (!q || shell.hookedRuns === q) return
      shell.hookedRuns = q
      q.runsEnded.connect(function (ended) {
        var l = shell.endedLog
        l.push(ended.map(function (r) { return r.id + ":" + r.status }).join(" "))
        shell.endedLog = l
      })
    }
    function endedLog(): string { return JSON.stringify(shell.endedLog) }
    // The output box of the selected run: its scroll and wrap.
    function outBox(top: string): string {
      var v = shell.view()
      var out = v && v.run && v.run.result ? (v.run.result.output || "(no output)") : null
      var w = shell.keyWindow()
      var root = w ? w.focusTarget : null
      while (root && root.parent) root = root.parent
      var found = null
      function walk(item) {
        if (found || !item || !item.visible) return
        if (item.text === out && item.lineCount !== undefined && item.selectByMouse !== undefined) { found = item; return }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      if (out !== null) walk(root)
      if (!found) return "none"
      var f = found.parent.parent
      if (top !== "keep") f.contentY = Number(top)
      return JSON.stringify({ contentY: Math.round(f.contentY), contentHeight: Math.round(f.contentHeight), height: Math.round(f.height),
        atEnd: Math.abs(f.contentY - Math.max(0, f.contentHeight - f.height)) < 1, lineCount: found.lineCount,
        contentWidth: Math.round(found.contentWidth), width: Math.round(found.width), boxWidth: Math.round(f.width),
        plain: found.text === out, textLength: found.text.length,
        centre: (function () { var pt = f.mapToItem(null, f.width / 2, f.height / 2); return Math.round(pt.x) + " " + Math.round(pt.y) })() })
    }
    // The empty-state art of the current look (Bonfire, or HexField in eva): shown,
    // animating, lit, and the x of its centre in the window.
    function bonfire(): string {
      var w = shell.keyWindow()
      var top = w ? w.focusTarget : null
      while (top && top.parent) top = top.parent
      var found = null
      var eva = shell.widget() && shell.widget().eva === true
      function walk(item) {
        if (found || !item) return
        if (item.lit !== undefined && item.running !== undefined && (eva ? item.cells !== undefined : item.heat !== undefined)) { found = item; return }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(top)
      if (!found) return "none"
      var pt = found.mapToItem(top, found.width / 2, 0)
      return JSON.stringify({ visible: found.visible, running: found.running, lit: found.lit, x: Math.round(pt.x) })
    }
    // How many visible items show exactly `label`.
    function count(label: string): int {
      var w = shell.keyWindow()
      var top = w ? w.focusTarget : null
      while (top && top.parent) top = top.parent
      var n = 0
      function walk(item) {
        if (!item || !item.visible) return
        if (item.text === label && item.width > 0) n++
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(top)
      return n
    }
    // The bar's count label and its shown icon (sword, or hex in eva).
    function bar(): string {
      var out = {}
      function walk(item) {
        if (!item) return
        if (item.lit !== undefined && item.badge !== undefined) { if (item.visible) { out.lit = item.lit; out.animated = item.animated } }
        else if (item.font !== undefined && item.text !== undefined && item.visible) out.count = item.text
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(shell.widget())
      return JSON.stringify(out)
    }
    // The sword's stale badge and the bar button's tooltip.
    function badge(): string {
      var out = { tooltip: shell.widget().tooltip }
      function walk(item) {
        if (!item) return
        if (item.lit !== undefined && item.badge !== undefined && item.visible) out.badge = item.badge
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(shell.widget())
      return JSON.stringify(out)
    }

    // The look: the widget's eva, the panel's Tones.eva, and which bar icon shows.
    function theme(): string {
      var out = { widget: shell.widget() ? shell.widget().eva : null, first: shell.firstEva }
      var p = shell.panel()
      var t = p ? shell.findChild(p, function (c) { return c.serif !== undefined && c.alpha !== undefined }) : null
      out.panel = t ? t.eva : null
      function walk(item) {
        if (!item) return
        if (item.lit !== undefined && item.badge !== undefined && item.visible) out.icon = item.heat !== undefined ? "sword" : "hex"
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(shell.widget())
      return JSON.stringify(out)
    }
    // The list rows (cards and runs): how many, and the lowest fade-in (shown) and
    // rise any of them sits at; both end at 1 once a row has arrived.
    function fades(): string {
      var out = { n: 0, minShown: 1, minRise: 1 }
      function walk(item) {
        if (!item) return
        if (item.rise !== undefined && item.shown !== undefined && item.burn !== undefined) {
          out.n++
          out.minShown = Math.min(out.minShown, Math.round(item.shown * 1000) / 1000)
          out.minRise = Math.min(out.minRise, Math.round(item.rise * 1000) / 1000)
          return
        }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(shell.topItem())
      return JSON.stringify(out)
    }
    // For pixel comparisons only: stills every random or clock-driven drawing
    // (motes hidden, bonfire and bar sword pinned, the running-row pulse at 1).
    // Breaks those bindings until the next restart.
    function freeze(): string {
      var n = 0
      function walk(item) {
        if (!item) return
        if (item.motes !== undefined && item.sources !== undefined) { item.running = false; item.visible = false; n++; return }
        if (item.heatTarget !== undefined && item.t !== undefined) { item.running = false; item.heat = 0.8; item.heatTarget = 0.8; item.t = 0; n++ }
        if (item.lickA !== undefined) { item.animated = false; item.heat = 0.8; item.heatTarget = 0.8; item.lickA = 1; item.lickB = 1; item.sparks = [{ x: 0, y: 0, life: 0 }, { x: 0, y: 0, life: 0 }]; n++ }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(shell.topItem())
      walk(shell.widget())
      var v = shell.view()
      if (v) {
        (v.data || []).forEach(function (o) { if (o && o.interval === 100 && o.repeat !== undefined) { o.running = false; n++ } })
        v.pulse = 1
      }
      return String(n)
    }
    // The header's status strip: how many 3x3 ticks exist (shown or not).
    function ticks(): int {
      var n = 0
      function walk(item) {
        if (!item) return
        if (item.modelData !== undefined && item.width === 3 && item.height === 3) n++
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(shell.topItem())
      return n
    }
    function useBar(n: int): void { shell.output = shell.outputs[n - 1] }
    function dropSecond(): void { shell.secondGone = true }
    function open(): void { if (shell.widget()) shell.widget().open() }
    function close(): void { if (shell.widget()) shell.widget().close() }
    function refresh(): void { shell.queues().forEach(function (q) { q.refresh() }) }
    // One host's queue: its counts, state and the ids it holds.
    function hostState(host: string): string {
      var q = shell.queue(host)
      if (!q) return "{}"
      return JSON.stringify({ count: q.count, stale: q.stale, loaded: q.loaded, sending: q.sending, asking: q.asking, messaging: q.messaging, reason: q.reason, lastGoodAt: q.lastGoodAt,
        doing: q.doing, cards: q.cards.map(function (c) { return c.id }).join(","), runs: q.runs.map(function (r) { return r.id + ":" + r.status }).join(",") })
    }
    // Every list row now made: its key, host, the text of its pill, selected, dot, opacity.
    function rows(): string {
      var out = []
      function pillIn(item) {
        if (!item || !item.visible) return null
        if (shell.isPill(item)) return item.text
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) { var t = pillIn(kids[i]); if (t !== null) return t }
        return null
      }
      function dotIn(item) {
        if (!item) return false
        if (item.text === "●" && item.visible) return true
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) if (dotIn(kids[i])) return true
        return false
      }
      function walk(item) {
        if (!item) return
        if (item.cid !== undefined && item.key !== undefined && item.selected !== undefined) {
          out.push({ key: item.key, host: item.host, pill: pillIn(item), selected: item.selected, dot: dotIn(item), y: Math.round(item.y),
            opacity: Math.round(item.opacity * 100) / 100 })
          return
        }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(shell.topItem())
      out.sort(function (a, b) { return a.y - b.y })
      return JSON.stringify(out)
    }
    // The sessions tab (Sessions.qml): the names in list order, the selected key,
    // how many need the user; each row drawn: its group header ("" for none), its
    // texts left to right, its unread dot, its message's glyph, selected, opacity, and whether it lies
    // wholly inside the list's view; each quota line: its texts, and its meters' label, tint and
    // whether the bar shows.
    function sessions(): string {
      var view = shell.sessionsView(), list = null
      if (!view) return "{}"
      function texts(item, out) {
        if (!item || !item.visible) return out
        if (typeof item.text === "string" && item.text !== "" && item.width > 0) out.push(item.text)
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) texts(kids[i], out)
        return out
      }
      var rows = [], lines = []
      function walk(item) {
        if (!item) return
        if (item.positionViewAtIndex !== undefined && !list) list = item
        if (item.rowKey !== undefined) {
          var header = item.children[0], plate = item.children[1]
          var y = plate.mapToItem(list, 0, 0).y
          var t = texts(plate, [])
          var glyphs = ["●", "…", "→", "✓", "✗"]
          rows.push({ key: item.rowKey, header: header.visible ? header.text : "", texts: t.filter(function (x) { return glyphs.indexOf(x) < 0 }), dot: t.indexOf("●") >= 0,
            glyph: t.filter(function (x) { return glyphs.indexOf(x) > 0 })[0] || "", selected: item.selected,
            opacity: Math.round(plate.opacity * 100) / 100, y: Math.round(y), inView: y >= -0.5 && y + plate.height <= list.height + 0.5 })
          return
        }
        if (item.modelData && item.modelData.account !== undefined) {
          var meters = []
          ;(item.children || []).forEach(function (m) { if (m.use !== undefined) meters.push({ label: m.label, tint: String(m.tint), shown: m.shown }) })
          lines.push({ texts: texts(item, []), meters: meters })
          return
        }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(view)
      rows.sort(function (a, b) { return a.y - b.y })
      return JSON.stringify({ names: view.rows.map(function (s) { return view.label(s) }), sel: view.selectedKey, needYou: view.needYou,
        groups: view.rows.map(function (s) { return view.groups[view.group ? view.group(s) : view.states[s.state].group] }),
        words: view.rows.map(function (s) { return view.word(s) }),
        shown: view.visible, rows: rows, quota: lines })
    }
    // The sessions tab's message field: shown, on, holding the keys, its text,
    // the line shown while it is empty and whether that line is plain text, its
    // scroll and its centre on screen; and the byte count shown beside it
    // ({text, color}), or null.
    function field(): string {
      var view = shell.sessionsView(), f = null, hint = null, count = null
      if (!view) return "{}"
      function walk(item) {
        if (!item) return
        if (!f && item.placeholderText !== undefined && item.cursorPosition !== undefined) f = item
        if (item.objectName === "fieldHint") hint = item
        if (item.visible && typeof item.text === "string" && / \/ 6000 bytes/.test(item.text)) count = { text: item.text, color: String(item.color) }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(view)
      if (!f) return JSON.stringify({ shown: false })
      var flick = f.parent.parent, pt = flick.mapToItem(null, flick.width / 2, flick.height / 2)
      return JSON.stringify({ shown: f.visible, on: f.enabled, focus: f.activeFocus, text: f.text,
        placeholder: hint ? hint.text : f.placeholderText, plain: hint !== null && hint.textFormat === Text.PlainText, count: count,
        top: Math.round(flick.contentY), at: Math.round(pt.x) + " " + Math.round(pt.y) })
    }
    // The answer reader: open or not, its texts other than the answer's (header,
    // FETCHING or the failure, footer), the answer as shown, its selection, its
    // scroll (the top, the most the top can be, the line height and count) and
    // its opacity.
    function reader(): string {
      var view = shell.sessionsView(), edit = shell.answerEdit()
      if (!view || !edit) return "{}"
      var flick = edit.parent.parent
      function texts(item, out) {
        if (!item || !item.visible || item === edit) return out
        if (typeof item.text === "string" && item.text !== "" && item.width > 0) out.push(item.text)
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) texts(kids[i], out)
        return out
      }
      return JSON.stringify({ open: view.reading !== null, texts: texts(flick.parent, []), text: edit.text, selected: edit.selectedText,
        format: edit.textFormat === TextEdit.MarkdownText ? "markdown" : "plain",
        top: Math.round(flick.contentY), end: Math.round(Math.max(0, flick.contentHeight - flick.height)), page: Math.round(flick.height),
        line: edit.lineCount > 0 ? edit.contentHeight / edit.lineCount : 0, lines: edit.lineCount, opacity: Math.round(flick.opacity * 100) / 100 })
    }
    // The asks tab (Asks.qml): shown, the ids in list order, the selected id,
    // changed, armed, the ask read and its answer shown, any unread; each row
    // drawn, by y: its id, texts, dot and selected; the field's text, keys and
    // enabled; the other visible texts in order (the limits, the reader's, the
    // status and the key line).
    function asks(): string {
      var view = shell.asksView()
      if (!view) return "{}"
      var field = shell.askField(view), rows = [], texts = []
      function collect(item, out) {
        if (!item || !item.visible) return out
        if (typeof item.text === "string" && item.text !== "" && item.width > 0) out.push(item.text)
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) collect(kids[i], out)
        return out
      }
      function walk(item) {
        if (!item || !item.visible || item === field) return
        if (item.askKey !== undefined) {
          var t = collect(item, [])
          rows.push({ id: shell.askId(item.askKey), texts: t.filter(function (x) { return x !== "●" }), dot: t.indexOf("●") >= 0, selected: item.selected, y: Math.round(item.y) })
          return
        }
        if (typeof item.text === "string" && item.text !== "" && item.width > 0) texts.push(item.text)
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(view)
      rows.sort(function (a, b) { return a.y - b.y })
      var e = shell.answerEdit(view)
      return JSON.stringify({ shown: view.visible, ids: view.rows.map(function (a) { return shell.askId(view.keyOf(a)) }), sel: shell.askId(view.selectedKey), changed: view.changed,
        armed: shell.askId(view.armed), reading: shell.askId(view.readingKey), version: view.version, unread: view.anyUnread, rows: rows, texts: texts,
        field: { text: field.text, focus: field.activeFocus, enabled: field.enabled }, to: view.toHost,
        answer: e && e.visible ? { format: e.textFormat, text: e.getText(0, e.length) } : null })
    }
    // As a click on the ask's row (pneuma's by id, r2d2's as r2d2/<id>) does; one not on the list is refused.
    function askSelect(id: string): string {
      var view = shell.asksView()
      var i = view ? view.rows.map(function (a) { return view.keyOf(a) }).indexOf(shell.askKey(id)) : -1
      if (i >= 0) view.select(i)
      return i >= 0 ? "ok" : "missing"
    }
    // The ask field's Return, sent to the shown view's asks whether or not its field has the keys.
    function askSend(): void { shell.asksView().send() }
    // Puts text in the ask field, as a paste would, for texts too long to type.
    function askText(text: string): void { shell.askField(shell.asksView()).text = text }
    // A panel without the keys acts as its user would: a on the card shown; Esc,
    // a click on the session's (host/key) or the ask's row, then Return; Return
    // in the session's message field holding that text.
    function acceptNow(): void { var v = shell.view(); if (v) v.accept() }
    // Whether the card's reply field is on.
    function replyOn(): string {
      var f = null
      function walk(item) {
        if (f || !item) return
        if (item.placeholderText === "Your answer (optional)") { f = item; return }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(shell.topItem())
      return f ? String(f.enabled) : "none"
    }
    function readSession(key: string): string {
      var view = shell.sessionsView()
      var i = view ? view.rows.map(function (s) { return view.keyOf(s) }).indexOf(key) : -1
      if (i < 0) return "missing"
      view.closeReader(); view.select(i); view.read()
      return "ok"
    }
    // As j/k onto the session (host/key) does; one not on the list is refused.
    function selectSession(key: string): string {
      var view = shell.sessionsView()
      var i = view ? view.rows.map(function (s) { return view.keyOf(s) }).indexOf(key) : -1
      if (i >= 0) view.select(i)
      return i >= 0 ? "ok" : "missing"
    }
    // The sessions act as m or i would, x, or the message field's Return, on the selected session.
    function sessionAct(what: string): string {
      var view = shell.sessionsView()
      if (!view) return "none"
      if (what === "x") view.cancel()
      else if (what === "Return") view.send()
      else view.key(what)
      return "ok"
    }
    // The view whose message field holds the selected session, "" when none or this one.
    function sessionHolder(): string { var v = shell.sessionsView(); return v && v.heldElsewhere ? v.holder.viewName() : "" }
    // The sessions' panes shown: the list's and the detail's widths (0 when hidden), the reader open, the width,
    // and the notice the bottom strip shows ("" for none).
    function sessionPanes(): string {
      var v = shell.sessionsView()
      if (!v) return "{}"
      function shown(name) {
        var found = null
        function walk(item) {
          if (found || !item || !item.visible) return
          if (item.objectName === name) { found = item; return }
          var kids = item.children || []
          for (var i = 0; i < kids.length; i++) walk(kids[i])
        }
        walk(v)
        return found
      }
      var l = shown("sessionList"), d = shown("sessionDetail"), n = shown("sessionNote")
      return JSON.stringify({ list: l ? Math.round(l.width) : 0, detail: d ? Math.round(d.width) : 0, reader: v.reading !== null, width: Math.round(v.width), note: n ? n.text : "" })
    }
    // The reader's text as shown (a markdown answer's `text` is Qt's markdown of it, not what shows).
    function readerShown(): string { var e = shell.answerEdit(); return e ? e.getText(0, e.length) : "" }
    // In the reader, the first place its text shows `sub`: there, the scene point and the link (href, "" for none).
    function readerLink(sub: string): string {
      var e = shell.answerEdit()
      var i = e ? e.getText(0, e.length).indexOf(sub) : -1
      if (i < 0) return "none"
      var r = e.positionToRectangle(i + 1), x = r.x + 2, y = r.y + r.height / 2
      var p = e.mapToItem(null, x, y)
      return JSON.stringify({ at: Math.round(p.x) + " " + Math.round(p.y), href: e.linkAt(x, y) })
    }
    function readAsk(id: string): string {
      var view = shell.asksView()
      var i = view ? view.rows.map(function (a) { return view.keyOf(a) }).indexOf(shell.askKey(id)) : -1
      if (i < 0) return "missing"
      view.closeReader(); view.select(i); view.read()
      return "ok"
    }
    function messageNow(key: string, text: string): string {
      var view = shell.sessionsView(), f = null
      var i = view ? view.rows.map(function (s) { return view.keyOf(s) }).indexOf(key) : -1
      if (i < 0) return "missing"
      function walk(item) {
        if (f || !item) return
        if (item.placeholderText !== undefined && item.cursorPosition !== undefined) { f = item; return }
        var kids = item.children || []
        for (var k = 0; k < kids.length; k++) walk(kids[k])
      }
      view.select(i); walk(view); f.text = text; view.send()
      return "ok"
    }
    // From Return to the reader's text laid out (its height read), in ms: hookRead()
    // before the key, readMs() once the text shows.
    function hookRead(): void {
      var w = shell.keyWindow(); var c = w ? w.focusTarget : null
      var e = shell.answerEdit()
      if (!c || !e || shell.hookedRead === e) return
      shell.hookedRead = e
      c.returnRequested.connect(function () { shell.readT0 = Date.now(); shell.readMs = -1 })
      e.textChanged.connect(function () { if (e.text !== "" && shell.readMs < 0 && e.contentHeight > 0) shell.readMs = Date.now() - shell.readT0 })
    }
    function readMs(): int { return shell.readMs }
    // The texts of the visible pills outside the list rows: the detail header's (and "recommended").
    function detailPills(): string {
      var out = []
      function walk(item) {
        if (!item || !item.visible || item.cid !== undefined) return
        if (shell.isPill(item)) { out.push(item.text); return }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(shell.topItem())
      return JSON.stringify(out)
    }
    // The tint of the first visible pill showing exactly `label`, or "none".
    function pillTint(label: string): string {
      var found = null
      function walk(item) {
        if (found || !item || !item.visible) return
        if (shell.isPill(item) && item.text === label) { found = item; return }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(shell.topItem())
      return found ? String(found.tint) : "none"
    }
    // A colour token of the panel's current look (Tones.qml), e.g. ok, soapstone, bloodLight.
    function tone(name: string): string {
      var p = shell.host()
      var t = p ? shell.findChild(p, function (c) { return c.serif !== undefined && c.alpha !== undefined }) : null
      return t ? String(t[name]) : "none"
    }
    // The first visible text item whose text starts with `prefix`: its text, format,
    // colour, opacity, wrap and fit in its column, and where it sits among the column's visible
    // items next to the robot warning plate (-1 when there is none).
    function textInfo(prefix: string): string {
      var found = null
      function walk(item) {
        if (found || !item || !item.visible) return
        if (typeof item.text === "string" && item.textFormat !== undefined && item.text.indexOf(prefix) === 0 && item.width > 0) { found = item; return }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(shell.topItem())
      if (!found) return "none"
      function holds(item, label) {
        if (!item) return false
        if (item.text === label) return true
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) if (holds(kids[i], label)) return true
        return false
      }
      var shown = (found.parent.children || []).filter(function (c) { return c.visible && c.height > 0 })
      var plate = -1
      for (var i = 0; i < shown.length; i++) if (holds(shown[i], "ACCEPTING THIS MOVES THE ROBOT")) plate = i
      return JSON.stringify({ text: found.text, format: found.textFormat, color: String(found.color), opacity: found.opacity, lines: found.lineCount,
        width: Math.round(found.width), contentWidth: Math.round(found.contentWidth), x: Math.round(found.x),
        columnWidth: Math.round(found.parent.width), index: shown.indexOf(found), plate: plate })
    }
    // The robot warning plate: its visible texts in order, each text's left and
    // right edge inside the plate against the plate's width, and whether the
    // plate lies wholly in its scroll view's visible area; "none" when hidden.
    function plate(): string {
      var found = null
      function walk(item) {
        if (found || !item || !item.visible) return
        if (item.text === "ACCEPTING THIS MOVES THE ROBOT" && item.width > 0) { found = item; return }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(shell.topItem())
      if (!found) return "none"
      var box = found
      while (box.parent && box.border === undefined) box = box.parent
      var texts = [], left = box.width, right = 0
      function each(item) {
        if (!item || !item.visible) return
        if (typeof item.text === "string" && item.text !== "" && item.width > 0) {
          var p = item.mapToItem(box, 0, 0)
          texts.push(item.text); left = Math.min(left, p.x); right = Math.max(right, p.x + item.width)
        }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) each(kids[i])
      }
      each(box)
      var view = box
      while (view.parent && view.contentY === undefined) view = view.parent
      var top = box.mapToItem(view, 0, 0).y
      return JSON.stringify({ texts: texts, left: Math.round(left), right: Math.round(right), width: Math.round(box.width),
        inView: top >= 0 && top + box.height <= view.height })
    }
    // "true" only while the harness panel is open and its window holds keyboard focus.
    function focus(): string {
      var w = shell.keyWindow()
      var p = shell.host()
      var top = w ? w.focusTarget : null
      while (top && top.parent) top = top.parent
      return String(!!(p && p.opened && top && top.activeFocus))
    }
    // The deepest item holding active focus in the panel window.
    function focusItem(): string {
      var w = shell.keyWindow()
      var top = w ? w.focusTarget : null
      while (top && top.parent) top = top.parent
      var deepest = null
      function walk(item) {
        if (!item) return
        if (item.activeFocus) deepest = item
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(top)
      return String(deepest)
    }
    // As a click on the row does; an id not on the list is refused.
    function select(id: string): string { var v = shell.view(); var i = v ? v.indexOfId(id) : -1; if (i >= 0) v.select(i); return i >= 0 ? "ok" : "missing" }
    // Centre of the first visible item whose `text` equals `label`, in output logical coordinates.
    function where(label: string): string {
      var w = shell.keyWindow()
      var top = w ? w.focusTarget : null
      while (top && top.parent) top = top.parent
      var found = null
      function walk(item) {
        if (found || !item || !item.visible) return
        if (item.text === label && item.width > 0) { found = item; return }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(top)
      if (!found) return "none"
      var pt = found.mapToItem(null, found.width / 2, found.height / 2)
      return Math.round(pt.x) + " " + Math.round(pt.y)
    }
    // The queue window: loader status, summoned, open, shown, title, minimum and
    // current size, whether Qt holds it active, its section and legend, closed() count, the Store's open views, and each
    // visible text with whether it is cut (wider than its box, or past the
    // window's right or bottom edge). Inside a scrolling view (a clipping
    // Flickable: the list, the card) a text scrolled wholly out of view is
    // skipped, and one partly in view is cut only across.
    function win(): string {
      var l = shell.windowLoader, fw = shell.floating(), item = l.item
      var qw = fw && fw.contentItem ? fw.contentItem.Window.window : null
      var texts = []
      function walk(it, view) {
        if (!it || !it.visible) return
        if (it.clip && it.contentY !== undefined) view = it
        if (typeof it.text === "string" && it.text !== "" && it.textFormat !== undefined) {
          var p = it.mapToItem(fw.contentItem, 0, 0)
          var v = view ? it.mapToItem(view, 0, 0) : null
          if (v && (v.y + it.height <= 0 || v.y >= view.height)) return
          texts.push({ text: it.text, cut: it.contentWidth > it.width + 1 || p.x + it.width > fw.width + 1 || (!view && p.y + it.height > fw.height + 1) || p.x < 0 })
        }
        var kids = it.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i], view)
      }
      if (fw && fw.visible) walk(fw.contentItem, null)
      return JSON.stringify({ status: ["null", "ready", "loading", "error"][l.status], summoned: shell.openPanelIds[shell.windowId] === true,
        visible: fw ? fw.visible : null, title: fw ? fw.title : null,
        min: fw ? [fw.minimumSize.width, fw.minimumSize.height] : null, size: fw ? [fw.width, fw.height] : null,
        active: qw ? qw.active : null,
        section: item ? item.section : null, legend: item ? item.legend : null,
        closed: shell.windowClosed, views: shell.store().viewsOpen, texts: texts })
    }
    // "true" only while the window is active and an item in it has focus.
    function winFocus(): string {
      var fw = shell.floating()
      var qw = fw && fw.contentItem ? fw.contentItem.Window.window : null
      return String(!!(qw && qw.active && qw.activeFocusItem))
    }
    // The Store's open views (panels and windows).
    function views(): int { return shell.store().viewsOpen }
    // Aim the card calls at the queue window (true) or the panel (false).
    function useWin(on: bool): void { shell.win = on }
    // The Store's claims, each "host/id <view name>", sorted.
    function claims(): string {
      var c = shell.store().claims
      return JSON.stringify(Object.keys(c).sort().map(function (k) { return k + " " + c[k].viewName() }))
    }
    // Forget every half-typed answer and message, so an id starts with none typed by the ids before it.
    function dropDrafts(): void { shell.store().drafts = {}; shell.store().messageDrafts = {}; shell.store().askDraft = "" }
    // The text in the shown view's reply field, or "none" without one.
    function replyText(): string {
      var f = null
      function walk(item) {
        if (f || !item) return
        if (item.placeholderText === "Your answer (optional)") { f = item; return }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) walk(kids[i])
      }
      walk(shell.topItem())
      return f ? f.text : "none"
    }
    // The card view's panes shown: the list's and the card's widths (0 when
    // hidden), against the view's width.
    function panes(): string {
      var v = shell.view()
      function shown(name) {
        var found = null
        function walk(item) {
          if (found || !item || !item.visible) return
          if (item.objectName === name) { found = item; return }
          var kids = item.children || []
          for (var i = 0; i < kids.length; i++) walk(kids[i])
        }
        walk(v)
        return found ? Math.round(found.width) : 0
      }
      return JSON.stringify({ list: v ? shown("list") : 0, card: v ? shown("card") : 0, width: v ? Math.round(v.width) : 0 })
    }
    // Centre of the bar's queue button, in output logical coordinates.
    function barButton(): string {
      var w = shell.widget()
      var pt = w.mapToItem(null, w.width / 2, w.height / 2)
      return Math.round(pt.x) + " " + Math.round(pt.y)
    }
    function state(): string {
      var p = shell.host()
      var v = shell.view()
      var q = shell.queue()
      if (!p || !q || !v) return "{}"
      var g = v.guard
      return JSON.stringify({
        opened: p.opened, armed: g.armed, chosen: g.chosen, changed: g.changed, aHeld: g.aHeld, enterHeld: g.enterHeld, shownAt: g.shownAt, doing: p.doing, draft: shell.store().drafts[g.selectedId] || "",
        runs: q.runs.length, run: v.run ? v.run.id : "", runStatus: v.run ? v.run.status : "", entries: v.entries.length,
        viewed: Object.keys(v.viewed).join(","),
        runIds: q.runs.map(function (r) { return r.id + ":" + r.status }).join(","),
        runLine: v.run ? v.runStatus(v.run) : "",
        error: v.error, note: v.note, selectedId: g.selectedId, sel: v.sel,
        cards: v.cards.length, host: v.entry ? v.entry.host || "" : "", title: v.entry ? v.entry.title : "",
        keys: v.entries.map(function (e) { return v.keyOf(e) }).join(","),
        count: q.count, stale: q.stale, loaded: q.loaded, sending: q.sending, reason: q.reason,
        emptyState: v.emptyState, live: v.live, focus: focus(), tab: ["queue", "sessions", "asks"][shell.win ? p.section : p.tab], lost: g.lost,
        holder: v.holder ? v.holder.viewName() : "", early: g.early
      })
    }
  }
}
