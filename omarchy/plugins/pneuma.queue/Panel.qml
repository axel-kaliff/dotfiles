import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import qs.Commons
import qs.Ui

// The open cards of the hq queue, oldest first, answered from the keyboard.
// One key, a (or the Accept button), accepts the selected card: a question
// sends its recommended option, a command or gate runs. r or a digit then
// Enter sends a chosen option; choosing alone sends nothing. Robot commands
// run only on the web page.
// BarWidget.qml owns the data (Queue.qml) and the button to anchor against.
// The look is the web page's bonfire (Tones.qml): embers rise from a warm glow
// behind the cards while the panel is open.
Panel {
  id: root
  moduleName: "pneuma.queue"
  manageIpc: false

  property var anchorItem: null
  property var queue: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  readonly property var cards: queue ? queue.cards : []

  Tones { id: tones }

  // ------------------------------------------------------------ selection

  property string selectedId: ""
  property int lastIndex: 0
  readonly property int sel: indexOfId(selectedId)
  readonly property var card: sel >= 0 ? cards[sel] : null
  readonly property bool isQuestion: card !== null && card.kind === "question"
  readonly property bool isRobot: card !== null && card.risk === "robot"
  readonly property bool runnable: card !== null && !isQuestion && !isRobot
  readonly property bool live: queue !== null && !queue.stale && queue.sending === ""
  readonly property bool pending: queue !== null && queue.sending !== ""

  readonly property bool emptyState: cards.length === 0 && queue !== null && (queue.stale || queue.loaded)

  property int chosen: -1
  property string chosenText: ""
  property bool armed: false
  property string error: ""
  property string note: ""
  property var drafts: ({})
  property double now: Date.now()
  // The card a send just settled, so its row burns away rather than fades.
  property string burnId: ""
  // What the send in flight came from (accept, answer or reject), for its button.
  property string doing: ""
  property string runRisk: ""

  // The card as it was last shown: a accepts only that version, and only from
  // 400 ms after it appeared, so a stray or repeated key cannot accept the card
  // that slides in after a send.
  property string shownId: ""
  property string shownSha: ""
  property double shownAt: 0
  property bool changed: false
  // Set by a press of a and cleared by its real release, so a held key accepts once.
  property bool aHeld: false

  function show() {
    var c = cards[indexOfId(selectedId)]
    shownId = selectedId
    shownSha = c ? c.sha256 || "" : ""
    shownAt = Date.now()
    changed = false
  }

  function indexOfId(id) {
    for (var i = 0; i < cards.length; i++) if (cards[i].id === id) return i
    return -1
  }

  function reselect() {
    var i = indexOfId(selectedId)
    if (i < 0) i = Math.min(lastIndex, cards.length - 1)
    if (i >= 0) lastIndex = i
    selectedId = i >= 0 ? cards[i].id : ""
  }

  function select(i) {
    if (i >= 0 && i < cards.length) { lastIndex = i; selectedId = cards[i].id }
  }

  function move(step) { select(Math.max(0, Math.min(cards.length - 1, (sel < 0 ? 0 : sel) + step))) }

  // The list draws from `rows`, kept in step with `cards` by id, so a new card
  // rises in and a settled one leaves through the view's transitions.
  ListModel { id: rows }

  function syncRows() {
    var ids = cards.map(function (c) { return c.id })
    for (var i = rows.count - 1; i >= 0; i--) if (ids.indexOf(rows.get(i).cid) < 0) rows.remove(i)
    for (var j = 0; j < cards.length; j++) {
      var c = cards[j]
      // The live queue sends created: null for gates; a ListModel cannot hold null.
      var row = { cid: c.id, title: c.title, kind: c.kind, risk: c.risk, created: c.created || "", origin: c.origin }
      var at = -1
      for (var k = j; k < rows.count; k++) if (rows.get(k).cid === c.id) { at = k; break }
      if (at < 0) rows.insert(j, row)
      else { if (at !== j) rows.move(at, j, 1); rows.set(j, row) }
    }
  }

  onCardsChanged: { syncRows(); reselect() }
  Component.onCompleted: { syncRows(); reselect() }
  onSelectedIdChanged: {
    show()
    chosen = -1
    armed = false
    error = ""
    replyField.text = drafts[selectedId] || ""
    list.positionViewAtIndex(Math.max(0, indexOfId(selectedId)), ListView.Contain)
  }
  onOpenedChanged: {
    if (opened) show()
    else { armed = false; aHeld = false }
  }

  // A card that changed on the server while shown must be shown again (selected
  // again, or the panel reopened) before a accepts it.
  onCardChanged: {
    if (opened && card && card.id === shownId && (card.sha256 || "") !== shownSha && !changed) {
      changed = true
      say("The card changed. Read it again.")
    }
    if (chosen >= 0 && (!card || card.options[chosen] !== chosenText)) chosen = -1
  }

  function say(text) { note = text; noteTimer.restart() }

  Timer { id: noteTimer; interval: 6000; onTriggered: root.note = "" }
  Timer { id: armTimer; interval: 2000; onTriggered: root.armed = false }
  Timer { interval: 30000; running: root.opened; repeat: true; onTriggered: root.now = Date.now() }

  function age(created) {
    if (!created) return ""
    var minutes = Math.max(0, Math.floor((now - Date.parse(String(created).replace(/\.\d+/, ""))) / 60000))
    return minutes < 60 ? minutes + "m" : minutes < 1440 ? Math.floor(minutes / 60) + "h" : Math.floor(minutes / 1440) + "d"
  }

  function stalePhrase() {
    var minutes = Math.floor((now - queue.staleSince) / 60000)
    return "STALE " + (minutes < 1 ? "<1m" : minutes + "m")
  }

  // --------------------------------------------------------------- actions

  function choose(i) {
    if (!isQuestion || !live || i < 0 || i >= card.options.length) return
    chosen = i
    chosenText = card.options[i]
    error = ""
    var item = optionRepeater.itemAt(i)
    if (item) {
      var y = item.mapToItem(column, 0, 0).y
      if (y < flick.contentY) flick.contentY = y
      else if (y + item.height > flick.contentY + flick.height) flick.contentY = y + item.height - flick.height
    }
  }

  function chooseRecommended() {
    if (!isQuestion) return
    var r = queue.recIndex(card)
    if (r < 0) say("No recommended option")
    else choose(r)
  }

  function sendAnswer() {
    if (!isQuestion || !live) return
    var text = replyField.text
    if (chosen < 0 && text === "") {
      error = "choose an option or write an answer"
      shake.restart()
      return
    }
    error = ""
    doing = "answer"
    queue.send("answer", card.id, JSON.stringify({ option: chosen >= 0 ? chosenText : "", text: text }), "")
  }

  function reject() {
    if (!card || !live) return
    if (isQuestion) { say("Questions are answered, not rejected"); return }
    if (!armed) { armed = true; armTimer.restart(); return }
    armed = false
    doing = "reject"
    queue.send("reject", card.id, "", "")
  }

  readonly property bool acceptable: isQuestion ? queue.recIndex(card) >= 0 : runnable

  function accept() {
    if (!card) return
    if (isRobot) { say("Run is web-only for robot commands"); return }
    // The status line already says why sending is off.
    if (queue.stale) { error = ""; shake.restart(); return }
    if (!live || Date.now() - shownAt < 400) return
    if (changed) { say("The card changed. Read it again."); return }
    if (isQuestion && !acceptable) { say("No recommended option"); return }
    error = ""
    doing = "accept"
    if (isQuestion) {
      queue.send("answer", card.id, JSON.stringify({ option: card.options[queue.recIndex(card)], text: "" }), "")
    } else {
      runRisk = card.risk
      queue.send("run", card.id, "", shownSha)
    }
  }

  function openLink(link) {
    if (/^https:\/\//.test(link)) Quickshell.execDetached(["xdg-open", link])
  }

  Connections {
    target: root.queue
    function onPosted(ok, id, route, message) {
      if (!ok) {
        root.error = message
        shake.restart()
        return
      }
      root.error = ""
      root.burnId = id
      herald.show(route === "answer" ? "Answer sent" : route === "run" ? "Running " + id + "  ·  " + root.runRisk : "Rejected")
      if (route === "answer") delete root.drafts[id]
      if (route === "run") root.say("Started " + id + " on r2d2; output on the web page")
      if (route === "reject") root.say("Rejected " + id)
    }
    function onSettledElsewhere(id) { root.say(id + " was already settled elsewhere") }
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
      blocked: replyField.activeFocus
      Keys.onReleased: function (event) {
        // Only d straight after d rejects: any other key, or a held d repeating, disarms.
        if (event.text !== "d" || event.isAutoRepeat) root.armed = false
        if (event.text === "a" && !event.isAutoRepeat) root.aHeld = false
      }
      onCloseRequested: root.close()
      onMoveRequested: function (dx, dy) { if (dy !== 0) root.move(dy) }
      onReturnRequested: if (root.isQuestion) root.sendAnswer()
      onTabRequested: if (root.isQuestion && root.live) replyField.forceActiveFocus()
      onTextKey: function (text, modifiers) {
        if (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
        if (text === "a") { if (!root.aHeld) { root.aHeld = true; root.accept() } }
        else if (text >= "1" && text <= "9") root.choose(Number(text) - 1)
        else if (text === "r") root.chooseRecommended()
        else if (text === "d") root.reject()
        else if (text === "w") { root.queue.web(); root.close() }
        else if (text === "/" && root.isQuestion && root.live) replyField.forceActiveFocus()
      }

      // ---- smoulder: a warm glow from below and embers drifting up, behind everything
      Rectangle {
        id: hearth
        anchors.fill: parent
        radius: Math.max(0, Style.cornerRadius - 1)
        color: tones.bg
        clip: true

        Shape {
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
          anchors.fill: parent
          running: root.opened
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

          Diamond { anchors.verticalCenter: parent.verticalCenter; tint: tones.gold; size: Style.space(7) }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "QUEUE"
            color: tones.gold
            font.family: tones.serif
            font.pixelSize: Style.font.subtitle
            font.letterSpacing: 4
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.cards.length
            color: root.cards.length > 0 ? tones.soapstone : tones.ash
            font.family: tones.serif
            font.pixelSize: Style.font.subtitle
          }
          Text {
            visible: root.queue !== null && root.queue.stale && root.queue.loaded
            anchors.verticalCenter: parent.verticalCenter
            text: "·  " + (root.queue ? root.stalePhrase() : "")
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
          property real spread: 2

          function show(words) { text = words; heraldRun.restart() }

          Rectangle {
            anchors.centerIn: parent
            width: parent.width
            height: parent.height * 0.7
            gradient: Gradient {
              orientation: Gradient.Horizontal
              GradientStop { position: 0; color: "transparent" }
              GradientStop { position: 0.5; color: tones.alpha(tones.gold, 0.14) }
              GradientStop { position: 1; color: "transparent" }
            }
          }
          Text {
            anchors.centerIn: parent
            text: herald.text
            color: tones.brightGold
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
      }

      Item {
        id: body
        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        Row {
          visible: !root.emptyState
          anchors.fill: parent
          spacing: 0
          // Cached as a texture, so the embers moving behind it do not redraw every card each frame.
          layer.enabled: true

          // ---- list
          Item {
            id: listPane
            width: Math.round(parent.width * 0.31)
            height: parent.height

            Column {
              x: Style.space(12)
              y: Style.space(12)
              spacing: Style.space(6)
              Repeater {
                model: root.queue && !root.queue.loaded && !root.queue.stale ? 3 : 0
                Rectangle {
                  width: listPane.width - Style.space(20)
                  height: Style.space(50)
                  radius: 2
                  color: tones.alpha(tones.surface, 0.8)
                  border.width: 1
                  border.color: tones.alpha(tones.border, 0.35)
                }
              }
            }

            ListView {
              id: list
              anchors.fill: parent
              anchors.margins: Style.space(10)
              anchors.leftMargin: Style.space(12)
              clip: true
              model: rows
              spacing: Style.space(6)
              boundsBehavior: Flickable.StopAtBounds
              QQC.ScrollBar.vertical: Scroll {}

              add: Transition {
                NumberAnimation { property: "rise"; from: 0; to: 1; duration: 360; easing.type: Easing.OutCubic }
                NumberAnimation { property: "shown"; from: 0; to: 1; duration: 360 }
              }
              // A settled card burns on top while its neighbours wait, then they close the gap.
              remove: Transition {
                PropertyAction { property: "z"; value: 1 }
                NumberAnimation { property: "burn"; from: 0; to: 1; duration: 460; easing.type: Easing.InQuad }
              }
              displaced: Transition {
                SequentialAnimation {
                  PauseAnimation { duration: 200 }
                  NumberAnimation { property: "y"; duration: 300; easing.type: Easing.OutCubic }
                }
              }

              delegate: Item {
                id: row
                required property string cid
                required property string title
                required property string kind
                required property string risk
                required property string created
                required property string origin
                readonly property bool selected: cid === root.selectedId
                readonly property color edge: tones.kind({ kind: kind, risk: risk })
                property real rise: 1
                property real shown: 1
                property real burn: 0

                width: list.width - Style.space(10)
                height: Style.space(50)
                opacity: shown * (1 - burn)
                transform: [
                  Translate { y: (1 - row.rise) * Style.space(12) },
                  Scale { origin.y: row.height / 2; yScale: 1 - 0.75 * row.burn }
                ]

                RectangularShadow {
                  anchors.fill: plate
                  visible: row.selected
                  radius: 2
                  blur: Style.space(12)
                  color: tones.alpha(tones.gold, 0.32)
                }

                Rectangle {
                  id: plate
                  anchors.fill: parent
                  radius: 2
                  color: row.selected || rowHover.hovered ? tones.raised : tones.surface
                  border.width: 1
                  border.color: row.selected ? tones.gold : tones.alpha(tones.border, 0.6)

                  Rectangle {
                    x: 1; y: 1
                    width: 3
                    height: parent.height - 2
                    color: row.edge
                  }

                  Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Style.space(13)
                    anchors.rightMargin: Style.space(8)
                    spacing: Style.space(3)

                    Text {
                      width: parent.width
                      text: row.title
                      textFormat: Text.PlainText
                      elide: Text.ElideRight
                      color: row.selected ? tones.text : tones.alpha(tones.text, 0.88)
                      font.family: tones.serif
                      font.pixelSize: Style.font.title
                    }
                    Row {
                      width: parent.width
                      spacing: Style.space(6)
                      Diamond { anchors.verticalCenter: parent.verticalCenter; tint: row.edge; size: Style.space(5) }
                      Text {
                        width: parent.width - Style.space(11)
                        anchors.verticalCenter: parent.verticalCenter
                        text: [row.cid, root.age(row.created), row.origin].filter(Boolean).join("  ·  ")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: tones.ash
                        font.family: tones.mono
                        font.pixelSize: Style.font.caption
                      }
                    }
                  }

                  // The ember flash of a card that a send just settled.
                  Rectangle {
                    anchors.fill: parent
                    radius: 2
                    visible: row.cid === root.burnId && row.burn > 0
                    opacity: row.burn < 0.3 ? row.burn / 0.3 : (1 - row.burn) / 0.7
                    gradient: Gradient {
                      orientation: Gradient.Horizontal
                      GradientStop { position: 0; color: tones.soapstone }
                      GradientStop { position: 0.45; color: tones.alpha(tones.ember, 0.8) }
                      GradientStop { position: 1; color: tones.alpha(tones.blood, 0.2) }
                    }
                  }
                }

                HoverHandler { id: rowHover }
                TapHandler { onTapped: root.select(root.indexOfId(row.cid)) }
              }
            }
          }

          Rectangle {
            width: 1
            height: parent.height
            gradient: Gradient {
              GradientStop { position: 0; color: tones.alpha(tones.border, 0.2) }
              GradientStop { position: 0.5; color: tones.border }
              GradientStop { position: 1; color: tones.alpha(tones.border, 0.2) }
            }
          }

          // ---- detail
          Item {
            id: detail
            width: parent.width - listPane.width - 1
            height: parent.height

            Flickable {
              id: flick
              visible: root.card !== null
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.bottom: footer.top
              anchors.leftMargin: Style.space(18)
              anchors.topMargin: Style.space(14)
              anchors.bottomMargin: Style.space(8)
              clip: true
              contentHeight: column.implicitHeight
              boundsBehavior: Flickable.StopAtBounds
              QQC.ScrollBar.vertical: Scroll {}

              Column {
                id: column
                width: flick.width - Style.space(18)
                spacing: Style.space(10)

                Row {
                  spacing: Style.space(8)
                  Diamond { anchors.verticalCenter: parent.verticalCenter; tint: tones.kind(root.card); size: Style.space(6) }
                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.card ? root.card.id : ""
                    color: tones.ash
                    font.family: tones.mono
                    font.pixelSize: Style.font.caption
                  }
                  Pill {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.card ? (root.card.risk || root.card.kind) : ""
                    tint: tones.kind(root.card)
                    ink: tones
                  }
                  Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.card ? [root.age(root.card.created), root.card.origin].filter(Boolean).join("  ·  ") : ""
                    color: tones.ash
                    font.family: tones.mono
                    font.pixelSize: Style.font.caption
                  }
                }

                Text {
                  width: parent.width
                  text: root.card ? root.card.title : ""
                  textFormat: Text.PlainText
                  wrapMode: Text.Wrap
                  color: tones.text
                  font.family: tones.serif
                  font.pixelSize: Style.font.heading + 3
                }

                Rectangle {
                  visible: root.isRobot
                  width: parent.width
                  height: robotText.implicitHeight + Style.space(16)
                  radius: 2
                  color: tones.alpha(tones.blood, 0.22)
                  border.width: 1
                  border.color: tones.bloodLight
                  Text {
                    id: robotText
                    anchors.centerIn: parent
                    text: "MOVES THE ROBOT  ·  RUN IT FROM THE WEB PAGE"
                    color: tones.bloodLight
                    font.family: tones.serif
                    font.pixelSize: Style.font.body
                    font.letterSpacing: 2
                  }
                }

                TextEdit {
                  visible: text !== ""
                  width: parent.width
                  readOnly: true
                  selectByMouse: true
                  textFormat: TextEdit.PlainText
                  wrapMode: TextEdit.Wrap
                  text: root.card ? (root.isQuestion ? root.card.body : root.card.why) : ""
                  color: tones.alpha(tones.text, 0.9)
                  selectionColor: tones.alpha(tones.gold, 0.35)
                  font.family: tones.serif
                  font.pixelSize: Style.font.title
                }

                Repeater {
                  model: root.card ? root.card.links : []
                  Text {
                    required property string modelData
                    width: column.width
                    text: modelData
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAnywhere
                    color: /^https:\/\//.test(modelData) ? tones.gold : tones.muted
                    font.family: tones.mono
                    font.pixelSize: Style.font.bodySmall
                    font.underline: /^https:\/\//.test(modelData)
                    TapHandler { onTapped: root.openLink(modelData) }
                  }
                }

                Repeater {
                  id: optionRepeater
                  model: root.isQuestion ? root.card.options : []

                  Rectangle {
                    required property string modelData
                    required property int index
                    readonly property bool picked: index === root.chosen
                    width: column.width
                    height: optionRow.implicitHeight + Style.space(16)
                    radius: 2
                    color: picked || optionHover.hovered ? tones.raised : tones.surface
                    border.width: 1
                    border.color: picked ? tones.alpha(tones.gold, 0.75) : tones.alpha(tones.border, 0.6)

                    Rectangle {
                      anchors.fill: parent
                      anchors.margins: 1
                      visible: parent.picked
                      gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: tones.alpha(tones.gold, 0.24) }
                        GradientStop { position: 0.75; color: tones.alpha(tones.gold, 0) }
                      }
                    }
                    Rectangle {
                      x: 1; y: 1
                      width: 3
                      height: parent.height - 2
                      visible: parent.picked
                      color: tones.gold
                    }

                    Row {
                      id: optionRow
                      anchors.left: parent.left
                      anchors.right: parent.right
                      anchors.verticalCenter: parent.verticalCenter
                      anchors.leftMargin: Style.space(14)
                      anchors.rightMargin: Style.space(10)
                      spacing: Style.space(10)

                      Text {
                        id: optionNumber
                        width: Style.space(12)
                        text: index + 1
                        color: parent.parent.picked ? tones.brightGold : tones.muted
                        font.family: tones.serif
                        font.pixelSize: Style.font.title
                      }
                      Text {
                        width: parent.width - optionNumber.width - (tag.visible ? tag.width + parent.spacing : 0) - parent.spacing
                        text: modelData
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: tones.text
                        font.family: tones.serif
                        font.pixelSize: Style.font.title
                      }
                      Pill {
                        id: tag
                        visible: index === root.queue.recIndex(root.card)
                        text: "recommended"
                        tint: tones.soapstone
                        ink: tones
                      }
                    }

                    HoverHandler { id: optionHover }
                    TapHandler { onTapped: root.choose(index) }
                  }
                }

                Text {
                  visible: root.card !== null && !root.isQuestion
                  text: "Runs in"
                  color: tones.ash
                  font.family: tones.serif
                  font.pixelSize: Style.font.caption
                  font.letterSpacing: 2
                  font.capitalization: Font.AllUppercase
                }
                Text {
                  visible: root.card !== null && !root.isQuestion
                  width: parent.width
                  text: root.card ? root.card.cwd : ""
                  textFormat: Text.PlainText
                  wrapMode: Text.WrapAnywhere
                  color: tones.text
                  font.family: tones.mono
                  font.pixelSize: Style.font.body
                }
                Rectangle {
                  visible: root.card !== null && !root.isQuestion
                  width: parent.width
                  height: Math.min(commandText.implicitHeight + Style.space(16), Style.space(180))
                  radius: 2
                  color: tones.alpha("#000000", 0.45)
                  border.width: 1
                  border.color: tones.alpha(tones.border, 0.8)

                  Flickable {
                    id: commandFlick
                    anchors.fill: parent
                    anchors.margins: Style.space(8)
                    clip: true
                    contentHeight: commandText.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    QQC.ScrollBar.vertical: Scroll {}

                    TextEdit {
                      id: commandText
                      width: commandFlick.width - Style.space(10)
                      readOnly: true
                      selectByMouse: true
                      textFormat: TextEdit.PlainText
                      wrapMode: TextEdit.WrapAnywhere
                      text: root.card ? root.card.command : ""
                      color: tones.text
                      selectionColor: tones.alpha(tones.gold, 0.35)
                      font.family: tones.mono
                      font.pixelSize: Style.font.body
                    }
                  }
                }
                Text {
                  visible: root.card !== null && !root.isQuestion
                  text: "sha256 " + (root.card ? root.card.sha256.slice(0, 12) : "")
                  color: tones.ash
                  font.family: tones.mono
                  font.pixelSize: Style.font.caption
                }
              }
            }

            // ---- footer
            Column {
              id: footer
              visible: root.card !== null
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              anchors.leftMargin: Style.space(18)
              anchors.rightMargin: Style.space(18)
              anchors.bottomMargin: Style.space(14)
              spacing: Style.space(8)

              TextField {
                id: replyField
                visible: root.isQuestion
                width: parent.width
                enabled: root.live
                placeholderText: "Your answer (optional)"
                font.family: tones.serif
                font.pixelSize: Style.font.title
                color: tones.text
                placeholderTextColor: tones.ash
                selectionColor: tones.alpha(tones.gold, 0.35)
                selectedTextColor: tones.text
                background: Rectangle {
                  radius: 2
                  color: tones.alpha("#000000", 0.4)
                  border.width: 1
                  border.color: replyField.activeFocus ? tones.gold : tones.alpha(tones.border, 0.9)
                }
                onTextChanged: root.drafts[root.selectedId] = text
                onAccepted: root.sendAnswer()
                Keys.onEscapePressed: keyCatcher.forceActiveFocus()
              }

              Text {
                id: status
                visible: text !== ""
                width: parent.width
                wrapMode: Text.Wrap
                text: root.error !== "" ? root.error
                  : root.queue && root.queue.stale ? "Can't reach the queue (" + root.queue.reason + "); sending is off until it reconnects"
                  : root.note
                color: root.error !== "" ? tones.bloodLight : root.queue && root.queue.stale ? tones.soapstone : tones.muted
                font.family: tones.serif
                font.pixelSize: Style.font.body
                transform: Translate { id: shakeShift }

                // A refusal shakes the line it is written on.
                SequentialAnimation {
                  id: shake
                  NumberAnimation { target: shakeShift; property: "x"; to: 5; duration: 50 }
                  NumberAnimation { target: shakeShift; property: "x"; to: -5; duration: 70 }
                  NumberAnimation { target: shakeShift; property: "x"; to: 5; duration: 70 }
                  NumberAnimation { target: shakeShift; property: "x"; to: -5; duration: 60 }
                  NumberAnimation { target: shakeShift; property: "x"; to: 0; duration: 50 }
                }
              }

              Row {
                spacing: Style.space(8)
                EmberButton {
                  visible: root.acceptable
                  enabled: root.live || root.pending
                  pending: root.pending && root.doing === "accept"
                  text: pending ? "Sending..." : "Accept"
                  tone: root.isQuestion ? tones.gold : tones.kind(root.card)
                  strong: true
                  ink: tones
                  onClicked: root.accept()
                }
                EmberButton {
                  visible: root.isQuestion
                  enabled: root.live || root.pending
                  pending: root.pending && root.doing === "answer"
                  text: pending ? "Sending..." : "Send answer"
                  tone: tones.gold
                  ink: tones
                  onClicked: root.sendAnswer()
                }
                EmberButton {
                  visible: root.card !== null && !root.isQuestion
                  enabled: root.live || root.pending
                  pending: root.pending && root.doing === "reject"
                  text: pending ? "Sending..." : root.armed ? "Click again to reject" : "Reject"
                  tone: tones.bloodLight
                  strong: root.armed
                  ink: tones
                  onClicked: root.reject()
                }
                EmberButton {
                  text: "Web"
                  tone: tones.muted
                  ink: tones
                  onClicked: { root.queue.web(); root.close() }
                }
              }

              Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: root.isQuestion
                  ? "a accept recommended  ·  1-9 or r, then Enter send  ·  / write  ·  w web  ·  Esc close"
                  : root.runnable ? "a accept (runs it now)  ·  d d reject  ·  w web  ·  Esc close"
                  : "run is web-only  ·  d d reject  ·  w web  ·  Esc close"
                color: tones.ash
                font.family: tones.mono
                font.pixelSize: Style.font.caption
              }
            }
          }
        }

        // ---- empty and unreachable: the bonfire, lit while the queue rests
        Column {
          visible: root.emptyState
          anchors.centerIn: parent
          spacing: Style.space(12)

          Bonfire {
            anchors.horizontalCenter: parent.horizontalCenter
            implicitHeight: Math.min(Style.space(300), body.height - Style.space(110))
            lit: !(root.queue && root.queue.stale)
            running: root.opened && root.emptyState
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.queue && root.queue.stale ? "CAN'T REACH THE QUEUE" : "NOTHING TO DECIDE"
            color: root.queue && root.queue.stale ? tones.bloodLight : tones.gold
            font.family: tones.serif
            font.pixelSize: Style.font.heading + 2
            font.letterSpacing: 6
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.queue && root.queue.stale ? root.queue.reason + "  ·  w web page  ·  Esc close" : "w web page  ·  Esc close"
            color: tones.ash
            font.family: tones.mono
            font.pixelSize: Style.font.caption
          }
        }
      }
    }
  }

  // A thin gold scrollbar, shown only when there is more to scroll to.
  component Scroll: QQC.ScrollBar {
    id: scroll
    contentItem: Rectangle {
      implicitWidth: 3
      radius: 1.5
      color: tones.gold
      opacity: scroll.size >= 1 ? 0 : scroll.active ? 0.7 : 0.3
      Behavior on opacity { NumberAnimation { duration: 200 } }
    }
  }

  // A small rotated square, the page's marker before an id.
  component Diamond: Rectangle {
    property real size: 6
    property color tint: "#c9a55a"
    width: size
    height: size
    rotation: 45
    color: tint
    antialiasing: true
  }
}
