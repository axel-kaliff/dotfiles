import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.Commons
import qs.Ui

// The open cards of the hq queues on r2d2 and on this machine (pneuma), as
// one list, oldest first, answered from the keyboard (QueueView.qml), with
// the sessions (Sessions.qml) and the asks (Asks.qml) on their own tabs.
// Store.qml owns the data (Queue.qml), Guard.qml what may act on the selected
// card, BarWidget.qml the button to anchor against.
// The look is the web page's bonfire (Tones.qml): embers rise from a warm glow
// behind the cards while the panel is open. t switches to the second look, eva:
// flat black lit in many hues, a hex field in place of the bonfire.
Panel {
  id: root
  moduleName: "pneuma.queue"
  manageIpc: false

  property var anchorItem: null
  // r2d2's queue and pneuma's (Queue.qml), shared with the other monitors' panels.
  readonly property var queues: Store.queues
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  readonly property var cards: Store.cards

  Tones { id: tones; eva: root.hostWidget ? root.hostWidget.eva : false }

  // ------------------------------------------------------------ selection

  // What the user is looking at and what may act on it (Guard.qml).
  Guard {
    id: guard
    opened: root.opened
    entries: queueView.entries
    card: queueView.card
    onRevised: root.say("The card changed. Read it again.")
  }
  property alias selectedId: guard.selectedId
  property alias chosen: guard.chosen
  property alias armed: guard.armed
  property alias shownAt: guard.shownAt
  property alias changed: guard.changed
  property alias early: guard.early
  property alias lost: guard.lost
  property alias typedOff: guard.typedOff
  property alias aHeld: guard.aHeld
  property alias enterHeld: guard.enterHeld
  property alias tHeld: guard.tHeld
  property alias rHeld: guard.rHeld
  property alias nHeld: guard.nHeld
  property alias legendHeld: guard.legendHeld
  property alias swallowed: guard.swallowed
  property alias repeating: guard.repeating

  // The queue tab's cards (QueueView.qml), for the tests in tests/ui.
  property alias queueView: queueView
  // Every queue has answered once, fresh or stale.
  readonly property bool heard: queueView.heard
  readonly property var staleQueues: Store.staleQueues
  // The queues the header has words for: not reached, or never heard from yet.
  readonly property var linkQueues: queues.filter(function (q) { return q.stale || q.lastGoodAt === 0 })

  // The tab shown: 0 the cards, 1 the sessions (Sessions.qml), 2 the asks
  // (Asks.qml). h/l switch it.
  property int tab: 0
  // Sessions that need the user, on both hosts: the tab's count and the bar's tooltip.
  readonly property int needYou: sessionsView.needYou
  // The queue whose web page w opens: on the sessions tab the selected session's host, on the asks tab pneuma.
  readonly property var webQueue: tab === 1 && sessionsView.session
    ? queues.filter(function (q) { return q.host === sessionsView.session.host })[0] : tab === 2 ? asksView.queue : queueView.queue

  property alias note: queueView.note
  property alias now: queueView.now

  // The lock's notice, for the tab whose field lost the keys.
  property string lostNote: ""
  onLostChanged: if (lost) lostNote = tab === 1 ? "The session changed." : tab === 2 ? "The ask changed. Read it again." : queueView.lockNote()
  // The key legend (KeyLegend.qml) over the body, toggled by ?: while it shows,
  // the panel takes no key but ? and Esc, which put it away.
  property bool legend: false

  // Ended runs announced while the panel was closed, for the next open.
  property var unheralded: []

  Component.onDestruction: if (opened) Store.viewsOpen -= 1
  onOpenedChanged: {
    Store.viewsOpen += opened ? 1 : -1
    // The rate changes only with the first panel to open; each opens on a fresh list.
    if (opened) queues.forEach(function (q) { q.refresh() })
    // Closing the panel lifts the keys' lock.
    lost = false
    typedOff = false
    if (opened) {
      // An open card brings the panel up on the queue tab, else on the tab used last.
      if (cards.length > 0) tab = 0
      if (cards.length === 0) selectedId = ""
      guard.show()
      sessionsView.changed = false
      asksView.changed = false
      asksView.show()
      announce(unheralded.filter(function (r) { return Date.now() - root.stamp(r.result.at) < 60000 }))
      unheralded = []
    } else { armed = false; aHeld = false; tHeld = false; rHeld = false; nHeld = false; enterHeld = false; legend = false; legendHeld = false; swallowed = false; sessionsView.cutArmed = ""; sessionsView.closeReader(); asksView.closeReader(); focusKeys() }
  }
  // A switch gives the keys back to the panel, so a hidden field cannot keep
  // them; back on the queue tab the card waits 400 ms again, and a changed
  // card stays changed; on the asks tab the selected ask waits 400 ms for r r.
  onTabChanged: {
    keyCatcher.forceActiveFocus()
    if (tab === 0) shownAt = Date.now()
    if (tab === 2) asksView.show()
  }
  // The legend hid the card: put away, it waits 400 ms again, as after a switch.
  onLegendChanged: if (!legend) { shownAt = Date.now(); asksView.show() }

  function announce(ended) {
    if (ended.length === 0) return
    herald.show(ended.map(function (r) {
      return r.status === "done" ? "Done " + r.id + " on " + r.host : "Failed " + r.id + " on " + r.host + "  ·  " + queueView.rcText(r.result.rc)
    }).join("     "), ended.some(function (r) { return r.status === "failed" }) ? tones.bloodLight : tones.brightGold)
  }

  function say(text) { queueView.say(text) }
  function handBack() { queueView.handBack() }
  function focusKeys() { queueView.focusKeys() }

  // A server timestamp (2026-12-10T21:00:05.123456+01:00) in ms.
  function stamp(t) { return Store.stamp(t) }
  function clock(t) { return queueView.clock(t) }
  function dayClock(ms) { return queueView.dayClock(ms) }
  function age(created) { return queueView.age(created) }

  Instantiator {
    model: root.queues
    delegate: Connections {
      required property var modelData
      target: modelData
      function onAnswerFetched(key, ok, reply) { sessionsView.fetched(modelData.host, key, ok, reply) }
      function onMessagePosted(id, ok, message) { sessionsView.posted(id, ok, message) }
      function onAskPosted(again, ok, unsure, message) {
        if (root.typedOff) guard.typedTimer.restart()
        if (!asksView.posting) return
        if (ok) herald.show(again !== "" ? "Asked " + again + " again on pneuma" : "Ask sent to pneuma")
        asksView.posted(again, ok, unsure, message)
      }
      function onAskFetched(id, ok, reply) { asksView.fetched(id, ok, reply) }
      function onRunsEnded(ended) {
        if (root.opened) root.announce(ended)
        else root.unheralded = root.unheralded.concat(ended)
      }
    }
  }

  // ----------------------------------------------------------------- view

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    padding: 0
    borderSpec: Border.flat(tones.border, 1)
    contentWidth: panel.fittedContentWidth(Style.space(760), 0.9 * panel.screenW)
    contentHeight: panel.fittedContentHeight(Style.space(520), 0.7 * panel.screenH)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: queueView.fieldFocus || sessionsView.fieldFocus || asksView.fieldFocus || root.lost
      // The panel taking the keys back from another window: the card waits 400 ms
      // again, as after a tab switch, and a changed card stays changed.
      Window.onActiveChanged: if (Window.active && root.opened) root.shownAt = Date.now()
      Keys.onReleased: function (event) {
        // d d, a and Return (QueueView.qml).
        queueView.released(event)
        // As d d, i i, which arms an interrupt on the sessions tab.
        if (event.text !== "i" || event.isAutoRepeat) sessionsView.cutArmed = ""
        // Only r straight after r asks again: any other key disarms.
        if (event.text !== "r") asksView.armed = ""
        if (event.text === "t" && !event.isAutoRepeat) root.tHeld = false
        if (event.text === "r" && !event.isAutoRepeat) root.rHeld = false
        if (event.text === "n" && !event.isAutoRepeat) root.nHeld = false
        // Any real release but Shift's ends a held ?: its Shift can come up first, and then the key's release reads as / or +.
        if (!event.isAutoRepeat && event.key !== Qt.Key_Shift) root.legendHeld = false
        root.repeating = event.isAutoRepeat
      }
      // Esc first puts the key legend away, then closes the tab's reader; with
      // no card open it first puts a selected run away for the bonfire.
      onCloseRequested: {
        if (root.legend) root.legend = false
        else if (root.tab === 1 && sessionsView.reading !== null) sessionsView.closeReader()
        else if (root.tab === 2 && asksView.readingId !== "") asksView.closeReader()
        else if (root.tab === 0 && root.cards.length === 0 && root.selectedId !== "") root.selectedId = ""
        else root.close()
      }
      // h/l (Left/Right) switch tabs; j/k move in the tab shown.
      onMoveRequested: function (dx, dy) {
        if (root.typedOff) { root.lost = true; return }
        if (root.legend) return
        if (dx !== 0) root.tab = Math.max(0, Math.min(2, root.tab + dx))
        else if (root.tab === 1) sessionsView.move(dy)
        else if (root.tab === 2) asksView.move(dy)
        else queueView.move(dy)
      }
      // On the asks tab Return reads, once per press, and not straight after the field's send.
      onReturnRequested: {
        if (root.tab === 1 && root.typedOff) { root.lost = true; return }
        if (root.legend || root.legendHeld || (root.swallowed && root.repeating)) { root.swallowed = true; return }
        root.swallowed = false
        if (root.tab === 1) sessionsView.read()
        else if (root.tab === 2) { if (!root.enterHeld && !root.typedOff) { root.enterHeld = true; asksView.read() } }
        else queueView.returnKey()
      }
      // While the keys are locked, Esc only lifts the lock.
      Keys.onEscapePressed: function (event) {
        if (root.lost) root.lost = false
        else event.accepted = false
      }
      // Space pages a reader down, unless the keys are locked or just given
      // back from a send; elsewhere it is the catcher's.
      Keys.onSpacePressed: function (event) {
        if (root.lost || root.typedOff || root.legend) event.accepted = false
        else if (root.tab === 1 && sessionsView.reading !== null) sessionsView.turn(1)
        else if (root.tab === 2 && asksView.readingId !== "") asksView.turn(1)
        else event.accepted = false
      }
      onTabRequested: if (!root.legend && root.tab === 0) queueView.write()
      // x (and Delete) cancels the selected session's queued message, on the sessions tab only.
      onDeleteRequested: { if (root.typedOff) root.lost = true; else if (root.legend || root.legendHeld || (root.swallowed && root.repeating)) root.swallowed = true; else { root.swallowed = false; if (root.tab === 1) sessionsView.cancel() } }
      onTextKey: function (text, modifiers) {
        if (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
        if (root.typedOff) { root.lost = true; return }
        if (text === "?") { if (!root.legendHeld) { root.legendHeld = true; root.legend = !root.legend }; return }
        if (root.legend || root.legendHeld || (root.swallowed && root.repeating)) { root.swallowed = true; return }
        root.swallowed = false
        // n, on any tab: the asks tab, its field with the keys.
        if (text === "n") { root.nHeld = true; root.tab = 2; asksView.focusField(); return }
        // e, on any tab: the queue window, in the panel's place.
        if (text === "e") { Store.openWindow(); root.close(); return }
        // The queue's keys act on the queue tab only, the readers' on their tabs; w and t on all.
        if (root.tab === 1 && text !== "w" && text !== "t") { sessionsView.key(text); return }
        if (root.tab === 2 && text !== "w" && text !== "t") {
          if (text !== "r") asksView.key(text)
          else if (!root.rHeld) { root.rHeld = true; asksView.reask() }
          return
        }
        if (text === "w") { root.webQueue.web(); root.close() }
        else if (text === "t") { if (!root.tHeld) { root.tHeld = true; Store.toggleTheme() } }
        else queueView.key(text)
      }

      // ---- smoulder: a warm glow from below and embers drifting up, behind everything
      Rectangle {
        id: hearth
        anchors.fill: parent
        radius: Math.max(0, Style.cornerRadius - 1)
        color: tones.bg
        clip: true

        Shape {
          visible: !tones.eva
          anchors.fill: parent
          ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
              centerX: hearth.width / 2; centerY: hearth.height * 1.32
              centerRadius: hearth.height * 0.95
              focalX: centerX; focalY: centerY
              GradientStop { position: 0; color: tones.alpha(tones.ember, 0.22) }
              GradientStop { position: 0.45; color: tones.alpha(tones.smoulder, 0.85) }
              GradientStop { position: 1; color: tones.alpha(tones.smoulder, 0) }
            }
            PathRectangle { width: hearth.width; height: hearth.height }
          }
        }

        Motes {
          visible: !tones.eva
          anchors.fill: parent
          running: root.opened && !tones.eva
          sources: ["assets/mote-orange.svg"]
          count: 60
          box: Qt.rect(width * 0.04, height - 6, width * 0.92, 6)
          rate: 6
          life: 7000
          lifeVariation: 2500
          size: Style.space(4)
          sizeVariation: Style.space(2)
          endSize: Style.space(1.5)
          speed: Style.space(22)
          speedVariation: Style.space(10)
          spread: 10
          drift: Style.space(5)
          peak: 0.6
        }
      }

      // ---- header: the title, the count, and the herald's place
      Item {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: Style.space(42)

        Row {
          anchors.left: parent.left
          anchors.leftMargin: Style.space(16)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(10)

          Diamond { ink: tones; anchors.verticalCenter: parent.verticalCenter; tint: tones.gold; size: Style.space(7) }
          // Three tabs, the shown one in gold: the queue and its open cards, the
          // sessions and those that need the user (! when a host could not list
          // them), the asks and a dot while one has an answer not read.
          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "QUEUE"
            color: root.tab === 0 ? tones.gold : tones.ash
            font.family: tones.serif
            font.pixelSize: Style.font.subtitle
            font.letterSpacing: 4
            TapHandler { onTapped: root.tab = 0 }
          }
          Kanji { ink: tones; visible: tones.eva && root.tab === 0; anchors.verticalCenter: parent.verticalCenter; text: "待ち行列"; color: tones.live }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: tones.eva ? String(root.cards.length).padStart(2, "0") : root.cards.length
            color: root.cards.length > 0 ? tones.soapstone : tones.ash
            font.family: tones.serif
            font.pixelSize: Style.font.subtitle
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: Style.space(12)
            text: "SESSIONS"
            color: root.tab === 1 ? tones.gold : tones.ash
            font.family: tones.serif
            font.pixelSize: Style.font.subtitle
            font.letterSpacing: 4
            TapHandler { onTapped: root.tab = 1 }
          }
          Kanji { ink: tones; visible: tones.eva && root.tab === 1; anchors.verticalCenter: parent.verticalCenter; text: "セッション"; color: tones.live }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: (tones.eva ? String(root.needYou).padStart(2, "0") : root.needYou)
              + (root.queues.some(function (q) { return q.sessionsError !== "" }) ? " !" : "")
            color: root.needYou > 0 ? tones.soapstone : tones.ash
            font.family: tones.serif
            font.pixelSize: Style.font.subtitle
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: Style.space(12)
            text: "ASKS"
            color: root.tab === 2 ? tones.gold : tones.ash
            font.family: tones.serif
            font.pixelSize: Style.font.subtitle
            font.letterSpacing: 4
            TapHandler { onTapped: root.tab = 2 }
          }
          Kanji { ink: tones; visible: tones.eva && root.tab === 2; anchors.verticalCenter: parent.verticalCenter; text: "問い"; color: tones.live }
          Text {
            visible: asksView.anyUnread
            anchors.verticalCenter: parent.verticalCenter
            text: "●"
            color: tones.gold
            font.pixelSize: Style.font.caption - 3
          }
          Text {
            visible: text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.linkQueues.map(function (q) { return "·  " + queueView.linkPhrase(q) }).join("  ")
            color: tones.bloodLight
            font.family: tones.serif
            font.pixelSize: Style.font.caption
            font.letterSpacing: 2
          }
          // While the keys are locked: in the header, on any tab and over any list.
          Text {
            visible: root.lost
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: Style.space(12)
            text: root.lostNote
            color: tones.bloodLight
            font.family: tones.serif
            font.pixelSize: Style.font.caption
            font.letterSpacing: 2
          }
        }

        // A short gold caption after a send, the web page's herald: it takes
        // no clicks and nothing waits for it.
        Item {
          id: herald
          anchors.centerIn: parent
          width: parent.width * 0.5
          height: parent.height
          opacity: 0
          visible: opacity > 0
          property string text: ""
          property color tint: tones.brightGold
          property real spread: 2

          function show(words, tone = tones.brightGold) { text = words; tint = tone; heraldRun.restart() }

          Rectangle {
            anchors.centerIn: parent
            width: parent.width
            height: parent.height * 0.7
            gradient: Gradient {
              orientation: Gradient.Horizontal
              GradientStop { position: 0; color: "transparent" }
              GradientStop { position: 0.5; color: tones.alpha(herald.tint, 0.14) }
              GradientStop { position: 1; color: "transparent" }
            }
          }
          Text {
            anchors.centerIn: parent
            text: herald.text
            textFormat: Text.PlainText
            color: herald.tint
            font.family: tones.serif
            font.pixelSize: Style.font.title
            font.letterSpacing: herald.spread
            font.capitalization: Font.AllUppercase
          }

          ParallelAnimation {
            id: heraldRun
            NumberAnimation { target: herald; property: "spread"; from: 2; to: 7; duration: 1500; easing.type: Easing.OutCubic }
            SequentialAnimation {
              NumberAnimation { target: herald; property: "opacity"; from: 0; to: 1; duration: 200 }
              PauseAnimation { duration: 850 }
              NumberAnimation { target: herald; property: "opacity"; to: 0; duration: 450 }
            }
          }
        }

        Rectangle {
          anchors.bottom: parent.bottom
          width: parent.width
          height: 1
          gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: tones.border }
            GradientStop { position: 1; color: "transparent" }
          }
        }
        // The queue's mix at a glance, eva only: a tick per waiting card, in list
        // order, in its kind's colour.
        Row {
          anchors.bottom: parent.bottom
          anchors.right: parent.right
          anchors.rightMargin: Style.space(16)
          spacing: 2
          Repeater {
            model: tones.eva && root.opened ? root.cards : 0
            Rectangle { required property var modelData; width: 3; height: 3; color: tones.kind(modelData) }
          }
        }
      }

      Item {
        id: body
        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        QueueView {
          id: queueView
          anchors.fill: parent
          guard: guard
          name: "the panel on " + (panel.screen ? panel.screen.name : "")
          keys: keyCatcher
          ink: tones
          current: root.tab === 0
          restHint: "n writes an ask for pneuma: a task or a question"
          onCloseRequested: root.close()
          onHeralded: function (words) { herald.show(words) }
          onClaimExpired: root.lostNote = "The answer sat 120 s without a key."
        }

        Sessions {
          id: sessionsView
          visible: root.tab === 1
          anchors.fill: parent
          panel: root
          ink: tones
        }

        Asks {
          id: asksView
          visible: root.tab === 2
          anchors.fill: parent
          panel: root
          ink: tones
        }

        KeyLegend {
          visible: root.legend
          anchors.fill: parent
          tab: root.tab
          ink: tones
        }
      }
    }
  }
}
