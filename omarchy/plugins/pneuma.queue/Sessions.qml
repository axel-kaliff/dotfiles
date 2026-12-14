import QtQuick
import QtQuick.Controls as QQC
import Quickshell
import Quickshell.Io
import qs.Commons

// The panel's sessions tab (Panel.qml): both hosts' Claude Code sessions in
// one list, grouped by what they need from the user, the selected one's detail
// beside it, and each host's plan usage per account on the bottom line. Return
// opens the selected session's last answer in the reader. A session's name,
// ask and answer come from the session: plain text only.
Item {
  id: root

  // Panel.qml, for its queues, clock, look state and time helpers.
  property var panel
  property Tones ink

  // The collector's display states: the word a row shows, its group (an index
  // into `groups`) and its colour.
  readonly property var states: ({
    prompt: { word: "PROMPT", group: 0, tone: "bloodLight" },
    input: { word: "BLOCKED", group: 0, tone: "soapstone" },
    limited: { word: "LIMIT", group: 0, tone: "soapstone" },
    failed: { word: "FAILED", group: 0, tone: "bloodLight" },
    stale: { word: "STALLED", group: 0, tone: "soapstone" },
    working: { word: "working", group: 1, tone: "live" },
    idle: { word: "idle", group: 2, tone: "muted" },
    done: { word: "done", group: 3, tone: "ash" },
    stopped: { word: "stopped", group: 3, tone: "ash" }
  })
  readonly property var groups: ["NEEDS YOU", "WORKING", "IDLE", "FINISHED"]

  // Both hosts' sessions by group: NEEDS YOU waiting longest first, WORKING and
  // IDLE by name, FINISHED unread first, then newest answer first.
  readonly property var rows: panel.queues.reduce(function (all, q) { return all.concat(q.sessions) }, []).sort(function (a, b) {
    var g = root.states[a.state].group, h = root.states[b.state].group
    if (g !== h) return g - h
    if (g === 0) return root.panel.stamp(a.since) - root.panel.stamp(b.since)
    if (g === 3) return (root.unread(b) - root.unread(a)) || (root.answerTime(b) - root.answerTime(a))
    return root.label(a).localeCompare(root.label(b))
  })
  readonly property int needYou: rows.filter(function (s) { return root.states[s.state].group === 0 }).length
  // Each host's accounts, r2d2's first, each with its host.
  readonly property var quota: panel.queues.reduce(function (all, q) {
    return all.concat(q.quota.map(function (a) { return Object.assign({ host: q.host }, a) }))
  }, [])
  // Why a host's dashboard could not list its sessions, one line per host.
  readonly property string listErrors: panel.queues.filter(function (q) { return q.sessionsError !== "" })
    .map(function (q) { return q.host + ": sessions not listed (" + q.sessionsError + "); these are the last listed" }).join("     ")

  function label(s) { return s.name || s.id }
  function keyOf(s) { return s.host + "/" + s.key }
  function answerTime(s) { return s.answer ? panel.stamp(s.answer.at) : 0 }
  function stale(s) { return panel.staleQueues.some(function (q) { return q.host === s.host }) }
  // Tokens of the last request in thousands, — before the first captured turn.
  function context(s) { return s.context === null ? "—" : Math.round(s.context / 1000) + "k" }
  // An answer's size: bytes under 1 KB, else KB to a tenth.
  function size(bytes) { return bytes < 1024 ? bytes + " B" : (bytes / 1024).toFixed(1) + " KB" }
  // A reset time: its clock today, else its weekday and clock.
  function resets(t) {
    var d = new Date(panel.stamp(t))
    var day = d.toDateString() === new Date(panel.now).toDateString()
    return (day ? "" : ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][d.getDay()] + " ") + Qt.formatTime(d, "HH:mm")
  }

  // --------------------------------------------------------------- unread

  // The answers read, {"<host>/<key>": "<answer at>"}, beside the look file and
  // shared with the other monitors' panels. Session ids and times only.
  FileView {
    id: readFile
    path: Quickshell.env("HOME") + "/.local/state/pneuma/queue-read.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
  }
  // A file that does not hold an object counts as nothing read; the next read writes it anew.
  readonly property var seen: {
    try { var read = JSON.parse(readFile.text()) } catch (e) { return {} }
    return read !== null && typeof read === "object" && !Array.isArray(read) ? read : {}
  }
  function unread(s) { return s.answer !== null && seen[keyOf(s)] !== s.answer.at }
  // Stores the answer's time, dropping the sessions neither host lists any more;
  // a host not heard from yet (no good poll, no cache) keeps its marks.
  function markRead(s) {
    var next = {}
    var listed = rows.map(function (r) { return root.keyOf(r) })
    Object.keys(seen).forEach(function (k) {
      var unheard = panel.queues.some(function (q) { return q.lastGoodAt === 0 && k.indexOf(q.host + "/") === 0 })
      if (unheard || listed.indexOf(k) >= 0) next[k] = root.seen[k]
    })
    next[keyOf(s)] = s.answer.at
    readFile.setText(JSON.stringify(next))
  }

  // ------------------------------------------------------------ selection

  property string selectedKey: ""
  property int lastIndex: 0
  readonly property int sel: rows.map(function (s) { return root.keyOf(s) }).indexOf(selectedKey)
  readonly property var session: sel >= 0 ? rows[sel] : null

  function select(i) {
    lastIndex = i
    selectedKey = keyOf(rows[i])
    list.positionViewAtIndex(i, ListView.Contain)
  }
  // j/k: the next or previous session, or a line in the reader.
  function move(step) {
    if (reading !== null) scrollTo(answerView.contentY + step * lineHeight)
    else if (rows.length > 0) select(Math.max(0, Math.min(rows.length - 1, sel + step)))
  }
  // A new list keeps the selected session, or the place of one that left it,
  // in view.
  function keep() {
    if (sel >= 0) list.positionViewAtIndex(sel, ListView.Contain)
    else if (rows.length > 0) select(Math.min(lastIndex, rows.length - 1))
  }
  onRowsChanged: Qt.callLater(keep)

  // --------------------------------------------------------------- reader

  // The session open in the reader, its answer {key, at, text, cut} once
  // fetched, or why the fetch failed. The text goes when the reader closes.
  property var reading: null
  property var reply: null
  property string failure: ""
  readonly property real lineHeight: answerText.lineCount > 0 ? answerText.contentHeight / answerText.lineCount : 0

  // Return: opens the selected session's answer, or fetches it again after a failure.
  function read() {
    if (reading === null) {
      if (!session || !session.answer) return
      reading = session
      markRead(session)
    } else if (failure === "") return
    failure = ""
    panel.queues.filter(function (q) { return q.host === root.reading.host })[0].fetchAnswer(reading.key)
  }
  function fetched(host, key, ok, r) {
    if (reading === null || reading.host !== host || reading.key !== key) return
    if (ok) reply = r
    else failure = r
  }
  function closeReader() { reading = null; reply = null; failure = "" }
  function scrollTo(y) { answerView.contentY = Math.max(0, Math.min(answerView.contentHeight - answerView.height, y)) }
  // Space and b: a page down or up, keeping one line.
  function turn(step) { scrollTo(answerView.contentY + step * (answerView.height - lineHeight)) }
  // The reader's letters: b, g and G the top and the end, y copies the whole text.
  function key(text) {
    if (reading === null) return
    if (text === "b") turn(-1)
    else if (text === "g") scrollTo(0)
    else if (text === "G") scrollTo(answerView.contentHeight)
    else if (text === "y") { answerText.selectAll(); answerText.copy(); answerText.deselect() }
  }

  // ----------------------------------------------------------------- view

  Item {
    id: top
    width: parent.width
    height: parent.height - (strip.visible ? strip.height : 0)

    // ---- list
    Item {
      id: listPane
      visible: root.rows.length > 0 && root.reading === null
      // Cached as a texture, as the card list is, so the embers do not redraw it.
      layer.enabled: true
      width: Math.round(parent.width * 0.5)
      height: parent.height

      ListView {
        id: list
        anchors.fill: parent
        anchors.margins: Style.space(10)
        anchors.leftMargin: Style.space(12)
        clip: true
        model: root.rows
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: Scroll { ink: root.ink }

        delegate: Column {
          id: row
          required property var modelData
          required property int index
          readonly property string rowKey: root.keyOf(modelData)
          readonly property var look: root.states[modelData.state]
          readonly property bool selected: rowKey === root.selectedKey
          // Selected with an answer: the chip that reads it stands in for the
          // cells, all of which the detail beside the list shows.
          readonly property bool offers: selected && modelData.answer !== null
          width: list.width - Style.space(10)

          // A group's name above its first row, so it scrolls with its rows.
          Text {
            visible: row.index === 0 || root.states[root.rows[row.index - 1].state].group !== row.look.group
            height: Style.space(24)
            verticalAlignment: Text.AlignBottom
            bottomPadding: Style.space(5)
            text: root.groups[row.look.group]
            color: root.ink.ash
            font.family: root.ink.serif
            font.pixelSize: Style.font.caption
            font.letterSpacing: 4

            // Once per group, at the right end of its name's line.
            Text {
              x: row.width - width - Style.space(6)
              anchors.baseline: parent.baseline
              text: "Return reads a session's full answer"
              color: root.ink.muted
              font.family: root.ink.serif
              font.pixelSize: Style.font.caption
            }
          }

          Rectangle {
            width: parent.width
            height: Style.space(26)
            radius: root.ink.radius
            color: row.selected || rowHover.hovered ? root.ink.raised : "transparent"
            border.width: row.selected ? 1 : 0
            border.color: root.ink.focus
            // A row of a host that cannot be reached is its last-seen state: dimmed.
            opacity: root.stale(row.modelData) ? 0.6 : 1

            Rectangle {
              visible: row.look.group === 0
              x: 1; y: 1
              width: root.ink.eva ? 6 : 3
              height: parent.height - 2
              color: root.ink[row.look.tone]
            }
            Dot { visible: root.unread(row.modelData); x: Style.space(6) }

            Row {
              anchors.fill: parent
              anchors.leftMargin: Style.space(12)
              anchors.rightMargin: Style.space(6)
              spacing: Style.space(6)

              Text {
                width: parent.width - Style.space(192) - 5 * parent.spacing
                anchors.verticalCenter: parent.verticalCenter
                text: root.label(row.modelData)
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                color: row.selected ? root.ink.text : root.ink.alpha(root.ink.text, 0.88)
                font.family: root.ink.serif
                font.pixelSize: Style.font.body
              }
              Cell { visible: !row.offers; width: Style.space(34); text: row.modelData.role || "·" }
              Cell {
                visible: !row.offers
                width: Style.space(58)
                text: row.look.word + (root.stale(row.modelData) ? "?" : "")
                color: root.ink[row.look.tone]
              }
              Cell {
                visible: !row.offers
                width: Style.space(28)
                horizontalAlignment: Text.AlignRight
                text: root.panel.age(row.look.group === 0 ? row.modelData.since : row.modelData.started)
              }
              Cell { visible: !row.offers; width: Style.space(32); horizontalAlignment: Text.AlignRight; text: root.context(row.modelData) }
              Cell {
                visible: !row.offers
                width: Style.space(40)
                horizontalAlignment: Text.AlignRight
                text: row.modelData.host
                color: row.modelData.host === "pneuma" ? root.ink.local : root.ink.muted
              }
            }

            // Return, or a click here, reads the answer.
            Rectangle {
              visible: row.offers
              anchors.right: parent.right
              anchors.rightMargin: Style.space(6)
              anchors.verticalCenter: parent.verticalCenter
              width: chip.implicitWidth + Style.space(12)
              height: chip.implicitHeight + Style.space(4)
              radius: root.ink.radius
              color: root.ink.alpha(root.ink.focus, 0.12)
              border.width: 1
              border.color: root.ink.alpha(root.ink.focus, 0.6)

              Text {
                id: chip
                anchors.centerIn: parent
                text: row.modelData.answer ? "Return  read answer · " + root.size(row.modelData.answer.bytes) : ""
                textFormat: Text.PlainText
                color: root.ink.focus
                font.family: root.ink.mono
                font.pixelSize: Style.font.caption
              }
              TapHandler { onTapped: root.read() }
            }

            HoverHandler { id: rowHover }
            TapHandler {
              onTapped: root.select(row.index)
              onDoubleTapped: root.read()
            }
          }
        }
      }
    }

    Rectangle {
      visible: listPane.visible
      x: listPane.width
      width: 1
      height: parent.height
      gradient: Gradient {
        GradientStop { position: 0; color: root.ink.alpha(root.ink.border, 0.2) }
        GradientStop { position: 0.5; color: root.ink.border }
        GradientStop { position: 1; color: root.ink.alpha(root.ink.border, 0.2) }
      }
    }

    // ---- detail
    Item {
      id: detail
      visible: root.session !== null && root.reading === null
      layer.enabled: true
      x: listPane.width + 1
      width: parent.width - x
      height: parent.height

      Column {
        x: Style.space(18)
        y: Style.space(14)
        width: parent.width - Style.space(36)
        spacing: Style.space(10)

        Item {
          width: parent.width
          height: name.implicitHeight
          Row {
            spacing: Style.space(8)
            Rectangle {
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(6)
              height: width
              rotation: root.ink.eva ? 0 : 45
              antialiasing: true
              color: root.session ? root.ink[root.states[root.session.state].tone] : root.ink.gold
            }
            Text {
              id: name
              width: Math.min(implicitWidth, detail.width - Style.space(60) - meta.implicitWidth)
              text: root.session ? root.label(root.session) : ""
              textFormat: Text.PlainText
              elide: Text.ElideRight
              color: root.ink.text
              font.family: root.ink.serif
              font.pixelSize: Style.font.heading + 3
            }
          }
          Text {
            id: meta
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.session ? [root.session.role, root.session.host, root.session.id].filter(Boolean).join("  ·  ") : ""
            textFormat: Text.PlainText
            color: root.ink.ash
            font.family: root.ink.mono
            font.pixelSize: Style.font.caption
          }
        }

        // The state and how long it has lasted, which prompt, the age, the context.
        Flow {
          width: parent.width
          spacing: Style.space(16)
          Text {
            text: root.session ? root.states[root.session.state].word + (root.stale(root.session) ? "?" : "")
              + (root.states[root.session.state].group === 0 ? " " + root.panel.age(root.session.since) : "") : ""
            color: root.session ? root.ink[root.states[root.session.state].tone] : root.ink.ash
            font.family: root.ink.serif
            font.pixelSize: Style.font.body
            font.letterSpacing: 2
          }
          Text {
            visible: text !== ""
            text: root.session && root.session.waitingFor ? root.session.waitingFor : ""
            textFormat: Text.PlainText
            color: root.ink.soapstone
            font.family: root.ink.serif
            font.pixelSize: Style.font.body
          }
          Text {
            text: root.session ? "started " + root.panel.age(root.session.started) + " ago" : ""
            color: root.ink.muted
            font.family: root.ink.serif
            font.pixelSize: Style.font.body
          }
          Text {
            text: root.session ? "context " + root.context(root.session) : ""
            color: root.ink.muted
            font.family: root.ink.serif
            font.pixelSize: Style.font.body
          }
        }

        Text {
          visible: text !== ""
          width: parent.width
          text: root.session && root.session.ask ? "Waiting for: " + root.session.ask : ""
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: root.ink.text
          font.family: root.ink.serif
          font.pixelSize: Style.font.title
        }

        Item { width: 1; height: Style.space(6) }

        Row {
          visible: root.session !== null && root.session.answer !== null
          spacing: Style.space(10)
          Text {
            text: root.session && root.session.answer ? "LAST ANSWER  " + root.panel.dayClock(root.panel.stamp(root.session.answer.at)) : ""
            color: root.ink.ash
            font.family: root.ink.serif
            font.pixelSize: Style.font.caption
            font.letterSpacing: 2
          }
          Dot { visible: root.session !== null && root.unread(root.session) }
        }
        Text {
          visible: text !== ""
          width: parent.width
          text: root.session && root.session.answer ? root.session.answer.title : ""
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: root.ink.alpha(root.ink.text, 0.9)
          font.family: root.ink.serif
          font.pixelSize: Style.font.title
        }
      }

      Text {
        visible: root.session !== null && root.session.answer !== null
        anchors.left: keyLine.left
        anchors.bottom: keyLine.top
        anchors.bottomMargin: Style.space(6)
        text: "Return reads the full answer"
        color: root.ink.text
        font.family: root.ink.serif
        font.pixelSize: Style.font.body
      }
      Text {
        id: keyLine
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: Style.space(18)
        anchors.bottomMargin: Style.space(10)
        wrapMode: Text.Wrap
        text: "j/k move  ·  h/l tabs  ·  w web  ·  t theme  ·  Esc close  ·  ? keys"
        color: root.ink.ash
        font.family: root.ink.mono
        font.pixelSize: Style.font.caption
      }
    }

    // ---- the answer reader, over both panes
    Item {
      visible: root.reading !== null
      anchors.fill: parent
      anchors.leftMargin: Style.space(18)
      anchors.rightMargin: Style.space(18)
      anchors.topMargin: Style.space(14)
      anchors.bottomMargin: Style.space(10)

      Item {
        id: readHead
        width: parent.width
        height: readName.implicitHeight
        Row {
          spacing: Style.space(8)
          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Style.space(6)
            height: width
            rotation: root.ink.eva ? 0 : 45
            antialiasing: true
            color: root.reading ? root.ink[root.states[root.reading.state].tone] : root.ink.gold
          }
          Text {
            id: readName
            width: Math.min(implicitWidth, readHead.width - readWhere.implicitWidth - readMeta.implicitWidth - Style.space(60))
            text: root.reading ? root.label(root.reading) : ""
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.ink.text
            font.family: root.ink.serif
            font.pixelSize: Style.font.heading + 3
          }
          Text {
            id: readWhere
            anchors.verticalCenter: parent.verticalCenter
            text: root.reading ? [root.reading.role, root.reading.host].filter(Boolean).join("  ·  ") : ""
            textFormat: Text.PlainText
            color: root.ink.ash
            font.family: root.ink.mono
            font.pixelSize: Style.font.caption
          }
        }
        // The answer's time and size, and the lines in view.
        Text {
          id: readMeta
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: root.reply ? root.panel.dayClock(root.panel.stamp(root.reply.at)) + " · " + (root.reply.text.length / 1024).toFixed(1) + " KB · line "
            + (Math.round(answerView.contentY / root.lineHeight) + 1) + "-"
            + Math.min(answerText.lineCount, Math.round((answerView.contentY + answerView.height) / root.lineHeight)) + " of " + answerText.lineCount : ""
          color: root.ink.ash
          font.family: root.ink.mono
          font.pixelSize: Style.font.caption
        }
      }
      Rectangle {
        id: readRule
        y: readHead.height + Style.space(8)
        width: parent.width
        height: 1
        color: root.ink.alpha(root.ink.border, 0.8)
      }

      Flickable {
        id: answerView
        y: readRule.y + Style.space(9)
        width: parent.width
        height: footRule.y - y - Style.space(8)
        clip: true
        contentHeight: answerText.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        QQC.ScrollBar.vertical: Scroll { ink: root.ink }

        TextEdit {
          id: answerText
          width: answerView.width - Style.space(10)
          readOnly: true
          selectByMouse: true
          textFormat: TextEdit.PlainText
          wrapMode: TextEdit.Wrap
          text: root.reply ? root.reply.text + (root.reply.cut ? "\n[cut at 64 KiB; the full text is in the session]" : "") : ""
          color: root.ink.text
          selectionColor: root.ink.alpha(root.ink.gold, 0.35)
          font.family: root.ink.mono
          font.pixelSize: Style.font.body
        }
      }
      Text {
        visible: root.reply === null
        anchors.centerIn: answerView
        width: answerView.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: root.failure !== "" ? root.failure + "  ·  Return retries" : "FETCHING"
        textFormat: Text.PlainText
        color: root.failure !== "" ? root.ink.bloodLight : root.ink.ash
        font.family: root.ink.serif
        font.pixelSize: Style.font.body
        font.letterSpacing: root.failure !== "" ? 0 : 4
      }

      Rectangle {
        id: footRule
        y: parent.height - readFoot.height - Style.space(8)
        width: parent.width
        height: 1
        color: root.ink.alpha(root.ink.border, 0.8)
      }
      Text {
        id: readFoot
        anchors.bottom: parent.bottom
        text: "j/k line  ·  Space/b page  ·  g/G top/end  ·  y copy all  ·  Esc back  ·  ? keys"
        color: root.ink.ash
        font.family: root.ink.mono
        font.pixelSize: Style.font.caption
      }
    }

    // ---- no session on either host: the bonfire, above the quota strip
    Column {
      visible: root.panel.heard && root.rows.length === 0 && root.reading === null
      anchors.centerIn: parent
      spacing: Style.space(12)

      Bonfire {
        visible: !root.ink.eva
        anchors.horizontalCenter: parent.horizontalCenter
        implicitHeight: Math.min(Style.space(380), top.height - Style.space(110))
        lit: root.panel.staleQueues.length === 0
        running: root.panel.opened && root.visible && parent.visible && !root.ink.eva
      }
      HexField {
        visible: root.ink.eva
        anchors.horizontalCenter: parent.horizontalCenter
        implicitHeight: Math.min(Style.space(380), top.height - Style.space(110))
        lit: root.panel.staleQueues.length === 0
        running: root.panel.opened && root.visible && parent.visible && root.ink.eva
      }
      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(10)
        Text {
          text: root.ink.eva ? "STANDBY" : "NO SESSIONS"
          color: root.ink.ok
          font.family: root.ink.serif
          font.pixelSize: Style.font.heading + 2
          font.letterSpacing: 6
        }
        Text {
          visible: root.ink.eva
          anchors.verticalCenter: parent.verticalCenter
          text: "待機"
          color: root.ink.ok
          font.family: "Noto Serif CJK JP"
          font.pixelSize: Style.font.caption
          font.weight: Font.Bold
        }
      }
      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: "h/l tabs  ·  w web page  ·  t theme  ·  Esc close  ·  ? keys"
        color: root.ink.ash
        font.family: root.ink.mono
        font.pixelSize: Style.font.caption
      }
    }
  }

  // ---- the bottom line: why a listing failed, and each account's plan usage
  Column {
    id: strip
    anchors.bottom: parent.bottom
    width: parent.width
    leftPadding: Style.space(16)
    rightPadding: Style.space(16)
    bottomPadding: Style.space(10)
    spacing: Style.space(4)
    visible: root.quota.length > 0 || root.listErrors !== ""

    Rectangle {
      width: parent.width - Style.space(32)
      height: 1
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: "transparent" }
        GradientStop { position: 0.5; color: root.ink.border }
        GradientStop { position: 1; color: "transparent" }
      }
    }
    Item { width: 1; height: Style.space(2) }
    Text {
      visible: text !== ""
      width: parent.width - Style.space(32)
      text: root.listErrors
      textFormat: Text.PlainText
      elide: Text.ElideRight
      color: root.ink.soapstone
      font.family: root.ink.serif
      font.pixelSize: Style.font.caption
    }
    Repeater {
      model: root.quota
      Row {
        id: account
        required property var modelData
        spacing: Style.space(14)
        Cell { width: Style.space(96); text: account.modelData.host + " " + account.modelData.account; color: root.ink.muted; elide: Text.ElideRight }
        Meter { label: "5h"; use: account.modelData.fiveHour; failing: account.modelData.error !== null }
        Meter { label: "7d"; use: account.modelData.sevenDay; failing: account.modelData.error !== null }
        Cell {
          visible: account.modelData.error !== null
          text: [account.modelData.at ? "as of " + root.panel.dayClock(root.panel.stamp(account.modelData.at)) : "", account.modelData.error].filter(Boolean).join(" · ")
          color: root.ink.ash
        }
      }
    }
  }

  // A small caption in the mono face, as the card rows' second line.
  component Cell: Text {
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    color: root.ink.ash
    font.family: root.ink.mono
    font.pixelSize: Style.font.caption
  }

  // An unread answer's mark.
  component Dot: Text {
    anchors.verticalCenter: parent.verticalCenter
    text: "●"
    color: root.ink.gold
    font.pixelSize: Style.font.caption - 3
  }

  // One window's use: a meter, its percent and when it resets; — before a good
  // read, "reset due" once its reset time has passed. Grey while reads fail,
  // the alarm tone from 90 %.
  component Meter: Row {
    id: meter
    property string label
    property var use
    property bool failing
    readonly property bool due: use !== null && root.panel.stamp(use.resetsAt) <= root.panel.now
    readonly property bool shown: use !== null && !due
    readonly property color tint: failing ? root.ink.ash : use !== null && use.used >= 90 ? root.ink.bloodLight : root.ink.gold
    // Fixed, so the lines' meters stand in columns.
    width: Style.space(200)
    spacing: Style.space(6)
    Cell { text: meter.label }
    Cell { visible: !meter.shown; text: meter.due ? "reset due" : "—" }
    Rectangle {
      visible: meter.shown
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(64)
      height: Style.space(5)
      color: root.ink.alpha(meter.tint, 0.2)
      Rectangle {
        width: meter.shown ? parent.width * Math.min(100, meter.use.used) / 100 : 0
        height: parent.height
        color: meter.tint
      }
    }
    Cell { visible: meter.shown; text: meter.shown ? Math.floor(meter.use.used) + " %" : ""; color: meter.tint }
    Cell { visible: meter.shown; text: meter.shown ? "resets " + root.resets(meter.use.resetsAt) : "" }
  }
}
