import QtQuick
import QtQuick.Controls as QQC
import Quickshell
import qs.Commons
import qs.Ui

// The open cards of the hq queue, oldest first, answered from the keyboard:
// r then Enter takes the recommended option. Nothing is chosen until a key or
// click chooses it, and nothing is sent by choosing. A command runs only from
// the confirmation (Confirm.qml); robot commands and gates run on the web page.
// BarWidget.qml owns the data (Queue.qml) and the button to anchor against.
Panel {
  id: root
  moduleName: "pneuma.queue"
  manageIpc: false

  property var anchorItem: null
  property var queue: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  readonly property var cards: queue ? queue.cards : []
  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property color accent: Color.accent
  readonly property color amber: "#d9a441"
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

  // ------------------------------------------------------------ selection

  property string selectedId: ""
  property int lastIndex: 0
  readonly property int sel: indexOfId(selectedId)
  readonly property var card: sel >= 0 ? cards[sel] : null
  readonly property bool isQuestion: card !== null && card.kind === "question"
  readonly property bool isRobot: card !== null && card.risk === "robot"
  readonly property bool runnable: card !== null && card.kind === "command" && !isRobot
  readonly property bool live: queue !== null && !queue.stale && queue.sending === ""
  readonly property color tint: !card ? accent : isRobot ? urgent : card.kind === "question" ? accent : amber

  readonly property bool emptyState: cards.length === 0 && queue !== null && (queue.stale || queue.loaded)

  property int chosen: -1
  property string chosenText: ""
  property bool armed: false
  property bool confirming: false
  property string confirmSha: ""
  property string error: ""
  property string note: ""
  property var drafts: ({})
  property double now: Date.now()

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

  onCardsChanged: reselect()
  Component.onCompleted: reselect()
  onSelectedIdChanged: {
    chosen = -1
    armed = false
    confirming = false
    error = ""
    replyField.text = drafts[selectedId] || ""
    list.positionViewAtIndex(Math.max(0, indexOfId(selectedId)), ListView.Contain)
  }
  onOpenedChanged: if (!opened) { confirming = false; armed = false }

  // A card that changed under a choice or an open confirmation must be read again.
  onCardChanged: {
    if (confirming && (!card || card.sha256 !== confirmSha)) {
      confirming = false
      say("The card changed. Read it again.")
    }
    if (chosen >= 0 && (!card || card.options[chosen] !== chosenText)) chosen = -1
  }

  function say(text) { note = text; noteTimer.restart() }

  Timer { id: noteTimer; interval: 6000; onTriggered: root.note = "" }
  Timer { id: armTimer; interval: 2000; onTriggered: root.armed = false }
  Timer { interval: 30000; running: root.opened; repeat: true; onTriggered: root.now = Date.now() }

  function age(created) {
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
    queue.send("answer", card.id, JSON.stringify({ option: chosen >= 0 ? chosenText : "", text: text }), "")
  }

  function reject() {
    if (!card || !live) return
    if (isQuestion) { say("Questions are answered, not rejected"); return }
    if (!armed) { armed = true; armTimer.restart(); return }
    armed = false
    queue.send("reject", card.id, "", "")
  }

  function openConfirm() {
    if (!card || !live || isQuestion) return
    if (!runnable) { say(isRobot ? "Run is web-only for robot commands" : "Run a gate from the web page"); return }
    confirmSha = card.sha256
    confirming = true
  }

  function runConfirmed() {
    if (confirming && live) queue.send("run", card.id, "", confirmSha)
  }

  function openLink(link) {
    if (/^https:\/\//.test(link)) Quickshell.execDetached(["xdg-open", link])
  }

  Connections {
    target: root.queue
    function onPosted(ok, id, route, message) {
      if (!ok) { root.error = message; return }
      root.error = ""
      if (route === "answer") delete root.drafts[id]
      if (route === "run") { root.confirming = false; root.say("Started " + id + " on r2d2; output on the web page") }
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
    contentWidth: panel.fittedContentWidth(Style.space(760), 0.9 * panel.screenW)
    contentHeight: panel.fittedContentHeight(Style.space(520), 0.7 * panel.screenH)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: replyField.activeFocus || (confirmLoader.item !== null && confirmLoader.item.fieldFocused)
      // Only d straight after d rejects: any other key, or a held d repeating, disarms.
      Keys.onReleased: function (event) { if (event.text !== "d" || event.isAutoRepeat) root.armed = false }
      onCloseRequested: { if (root.confirming) root.confirming = false; else root.close() }
      onMoveRequested: function (dx, dy) { if (dy !== 0 && !root.confirming) root.move(dy) }
      onReturnRequested: {
        if (root.confirming) return
        if (root.isQuestion) root.sendAnswer()
        else root.openConfirm()
      }
      onDeleteRequested: if (!root.confirming) root.openConfirm()
      onTabRequested: {
        if (root.confirming && confirmLoader.item) confirmLoader.item.focusField()
        else if (root.isQuestion && root.live) replyField.forceActiveFocus()
      }
      onTextKey: function (text, modifiers) {
        if (root.confirming || (modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) return
        if (text >= "1" && text <= "9") root.choose(Number(text) - 1)
        else if (text === "r") root.chooseRecommended()
        else if (text === "d") root.reject()
        else if (text === "w") { root.queue.web(); root.close() }
        else if (text === "/" && root.isQuestion && root.live) replyField.forceActiveFocus()
      }

      Row {
        visible: !root.emptyState
        anchors.fill: parent
        spacing: 0

        // ---- list
        Column {
          id: listPane
          width: Math.round(parent.width * 0.3)
          height: parent.height
          spacing: Style.space(4)

          PanelSectionHeader {
            width: parent.width
            text: "QUEUE  " + root.cards.length + (root.queue && root.queue.stale && root.queue.loaded ? "  ·  " + root.stalePhrase() : "")
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Repeater {
            model: root.queue && !root.queue.loaded && !root.queue.stale ? 3 : 0
            Rectangle {
              width: listPane.width - Style.space(8)
              height: Style.space(34)
              radius: Style.cornerRadius
              color: root.alpha(root.foreground, 0.08)
            }
          }

          ListView {
            id: list
            width: parent.width
            height: parent.height - y
            clip: true
            model: root.cards
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
              required property var modelData
              required property int index
              readonly property bool selected: index === root.sel
              width: list.width - Style.space(6)
              height: Style.space(46)
              radius: Style.cornerRadius
              color: selected ? Style.selectedFillFor(root.foreground, root.accent)
                : rowHover.hovered ? root.alpha(root.foreground, 0.08) : "transparent"

              Rectangle {
                width: 3
                height: parent.height - Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
                radius: 1.5
                color: modelData.risk === "robot" ? root.urgent : modelData.kind === "question" ? root.accent : root.amber
              }

              Column {
                anchors.left: parent.left
                anchors.right: glyph.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(4)

                Text {
                  width: parent.width
                  text: modelData.title
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                }
                Text {
                  width: parent.width
                  text: root.age(modelData.created) + "  ·  " + (modelData.origin !== "" ? modelData.origin : modelData.id)
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }

              Text {
                id: glyph
                anchors.right: parent.right
                anchors.rightMargin: Style.space(6)
                anchors.verticalCenter: parent.verticalCenter
                text: String.fromCodePoint(modelData.kind === "question" ? 0xF02D7 : modelData.kind === "gate" ? 0xF02A2 : 0xF018D)
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }

              HoverHandler { id: rowHover }
              TapHandler { onTapped: root.select(index) }
            }
          }
        }

        Rectangle {
          width: 1
          height: parent.height
          color: root.alpha(root.foreground, 0.15)
        }

        // ---- detail
        Item {
          id: detail
          width: parent.width - listPane.width - 1
          height: parent.height

          Flickable {
            id: flick
            visible: root.card !== null && !root.confirming
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: footer.top
            anchors.leftMargin: Style.space(12)
            anchors.bottomMargin: Style.space(6)
            clip: true
            contentHeight: column.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            QQC.ScrollBar.vertical: QQC.ScrollBar {}

            Column {
              id: column
              width: flick.width - Style.space(12)
              spacing: Style.space(8)

              Text {
                width: parent.width
                text: root.card ? root.card.title : ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.title
                font.bold: true
              }

              Row {
                visible: root.card !== null && !root.isQuestion
                spacing: Style.space(8)
                Pill {
                  text: root.card ? (root.card.risk || root.card.kind) : ""
                  tint: root.tint
                  fontFamily: root.fontFamily
                }
                Text {
                  text: root.card ? root.card.id : ""
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  anchors.verticalCenter: parent.verticalCenter
                }
              }

              Rectangle {
                visible: root.isRobot
                width: parent.width
                height: robotText.implicitHeight + Style.space(12)
                radius: Style.cornerRadius
                color: root.alpha(root.urgent, 0.2)
                border.width: 1
                border.color: root.urgent
                Text {
                  id: robotText
                  anchors.centerIn: parent
                  text: "Moves the robot. Run it from the web page."
                  color: root.urgent
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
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
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }

              Repeater {
                model: root.card ? root.card.links : []
                Text {
                  required property string modelData
                  width: column.width
                  text: modelData
                  textFormat: Text.PlainText
                  wrapMode: Text.WrapAnywhere
                  color: /^https:\/\//.test(modelData) ? root.accent : root.dim
                  font.family: root.fontFamily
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
                  height: optionRow.implicitHeight + Style.space(10)
                  radius: Style.cornerRadius
                  color: picked ? Style.selectedFillFor(root.foreground, root.accent)
                    : optionHover.hovered ? root.alpha(root.foreground, 0.08) : "transparent"
                  border.width: picked ? 1 : 0
                  border.color: root.accent

                  Row {
                    id: optionRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.margins: Style.space(8)
                    spacing: Style.space(8)

                    Text {
                      id: optionNumber
                      text: index + 1
                      color: root.dim
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.body
                      font.bold: true
                    }
                    Text {
                      width: parent.width - optionNumber.width - (tag.visible ? tag.width + parent.spacing : 0) - parent.spacing
                      text: modelData
                      textFormat: Text.PlainText
                      wrapMode: Text.Wrap
                      color: root.foreground
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.body
                    }
                    Pill {
                      id: tag
                      visible: index === root.queue.recIndex(root.card)
                      text: "recommended"
                      tint: root.accent
                      fontFamily: root.fontFamily
                    }
                  }

                  HoverHandler { id: optionHover }
                  TapHandler { onTapped: root.choose(index) }
                }
              }

              Text {
                visible: root.runnable || (root.card !== null && root.card.kind === "gate")
                text: "RUNS IN"
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }
              Text {
                visible: root.card !== null && !root.isQuestion
                width: parent.width
                text: root.card ? root.card.cwd : ""
                textFormat: Text.PlainText
                wrapMode: Text.WrapAnywhere
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
              Rectangle {
                visible: root.card !== null && !root.isQuestion
                width: parent.width
                height: Math.min(commandText.implicitHeight + Style.space(12), Style.space(180))
                radius: Style.cornerRadius
                color: "transparent"
                border.width: 1
                border.color: root.alpha(root.foreground, 0.3)

                Flickable {
                  id: commandFlick
                  anchors.fill: parent
                  anchors.margins: Style.space(6)
                  clip: true
                  contentHeight: commandText.implicitHeight
                  boundsBehavior: Flickable.StopAtBounds
                  QQC.ScrollBar.vertical: QQC.ScrollBar {}

                  TextEdit {
                    id: commandText
                    width: commandFlick.width - Style.space(10)
                    readOnly: true
                    selectByMouse: true
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.WrapAnywhere
                    text: root.card ? root.card.command : ""
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
              }
              Text {
                visible: root.card !== null && !root.isQuestion
                text: "sha256 " + (root.card ? root.card.sha256.slice(0, 12) : "")
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }

          Loader {
            id: confirmLoader
            active: root.confirming
            anchors.fill: parent
            anchors.leftMargin: Style.space(12)
            sourceComponent: Confirm {
              card: root.card
              sending: root.queue.sending !== ""
              error: root.error
              foreground: root.foreground
              urgent: root.urgent
              tint: root.tint
              fontFamily: root.fontFamily
              Component.onCompleted: focusField()
              onConfirmed: root.runConfirmed()
              onCancelled: root.confirming = false
            }
          }

          // ---- footer
          Column {
            id: footer
            visible: !root.confirming && root.card !== null
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: Style.space(12)
            spacing: Style.space(6)

            Item {
              id: replyWrap
              visible: root.isQuestion
              width: parent.width
              height: replyField.implicitHeight

              SequentialAnimation {
                id: shake
                NumberAnimation { target: replyWrap; property: "x"; to: 8; duration: 40 }
                NumberAnimation { target: replyWrap; property: "x"; to: -8; duration: 80 }
                NumberAnimation { target: replyWrap; property: "x"; to: 0; duration: 40 }
              }

              TextField {
                id: replyField
                width: parent.width
                enabled: root.live
                placeholderText: "Your answer (optional)"
                font.family: root.fontFamily
                onTextChanged: root.drafts[root.selectedId] = text
                onAccepted: root.sendAnswer()
                Keys.onEscapePressed: keyCatcher.forceActiveFocus()
              }
            }

            Text {
              visible: text !== ""
              width: parent.width
              wrapMode: Text.Wrap
              text: root.error !== "" ? root.error
                : root.queue && root.queue.stale ? "Can't reach the queue (" + root.queue.reason + "); sending is off until it reconnects"
                : root.note
              color: root.error !== "" ? root.urgent : root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Row {
              spacing: Style.space(8)
              Button {
                visible: root.isQuestion
                enabled: root.live
                opacity: enabled ? 1 : 0.4
                text: root.queue && root.queue.sending !== "" ? "Sending..." : "Send answer"
                bordered: true
                onClicked: root.sendAnswer()
              }
              Button {
                visible: root.runnable
                enabled: root.live
                opacity: enabled ? 1 : 0.4
                text: "Run..."
                bordered: true
                onClicked: root.openConfirm()
              }
              Button {
                visible: root.card !== null && !root.isQuestion
                enabled: root.live
                opacity: enabled ? 1 : 0.4
                text: root.armed ? "Click again to reject" : "Reject"
                foreground: root.armed ? root.urgent : Color.foreground
                bordered: true
                onClicked: root.reject()
              }
              Button {
                text: "Web"
                bordered: true
                onClicked: { root.queue.web(); root.close() }
              }
            }

            Text {
              width: parent.width
              wrapMode: Text.Wrap
              text: root.isQuestion
                ? "Enter send  ·  1-9 pick  ·  r recommended  ·  / write  ·  w web  ·  Esc close"
                : root.runnable ? "x run...  ·  d reject  ·  w web  ·  Esc close"
                : root.isRobot ? "run is web-only  ·  d reject  ·  w web  ·  Esc close"
                : "run a gate from the web page  ·  d reject  ·  w web  ·  Esc close"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }
      }

      // ---- empty and unreachable
      Column {
        visible: root.emptyState
        anchors.centerIn: parent
        spacing: Style.space(10)

        Sword {
          anchors.horizontalCenter: parent.horizontalCenter
          length: Style.space(56)
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: root.queue && root.queue.stale ? "Can't reach the queue" : "Nothing waiting."
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.title
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: root.queue && root.queue.stale ? root.queue.reason + "  ·  w web page  ·  Esc close" : "w web page  ·  Esc close"
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
