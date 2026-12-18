import QtQuick
import qs.Commons

// The panel's keys, over its body while ? is on (Panel.qml): the shown tab's
// column of one table. It takes the clicks meant for what it covers.
Item {
  id: root

  property int tab: 0
  property Tones ink

  // Each key, what it does on the queue, sessions and asks tabs; "" where it
  // does nothing. The queue window passes its own, one column.
  property var table: [
    ["n", "write an ask for pneuma", "write an ask for pneuma", "write an ask (Return sends it)"],
    ["f", "", "write an ask about the session", "write an ask about the selected ask"],
    ["a", "accept: run the command, or send the answer", "", ""],
    ["r", "mark the recommended option", "", ""],
    ["r r", "", "", "ask the selected ask again"],
    ["1-9", "mark an option", "", ""],
    ["d d", "reject the command", "", ""],
    ["/  Tab", "write an answer", "", ""],
    ["Return", "send the answer", "read the full answer (after a failure: retry)", "read the selected ask (after a failure: retry)"],
    ["j/k", "move through the cards and runs", "move; in the reader, a line", "move; in the reader, a line"],
    ["[  ]", "", "", "the reader's older/newer answer"],
    ["Space/b", "", "a page down/up in the reader", "a page down/up in the reader"],
    ["g/G", "", "the reader's top/end", "the reader's top/end"],
    ["y", "", "copy the whole answer", "copy the answer shown"],
    ["m", "", "write a message to the session", ""],
    ["i i", "", "send its queued message now, cutting its turn", ""],
    ["x", "", "cancel its queued message", ""],
    ["o", "", "open it in the drop-down terminal", ""],
    ["h/l", "switch tabs", "switch tabs", "switch tabs"],
    ["w", "open the web page", "open the web page", "open the web page"],
    ["t", "switch the look", "switch the look", "switch the look"],
    ["e", "open the queue window", "open the queue window", "open the queue window"],
    ["Esc", "close", "close the reader, else the panel", "close the reader, else the panel"]
  ]

  Rectangle { anchors.fill: parent; color: root.ink.bg }
  // Every button and the wheel stop here: a middle click would focus (and paste
  // into) the reply field under it, a wheel turn scroll the hidden detail.
  MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: function (wheel) { wheel.accepted = true } }

  Column {
    anchors.centerIn: parent
    spacing: Style.space(6)

    Row {
      spacing: Style.space(12)
      leftPadding: Style.space(78)
      bottomPadding: Style.space(6)
      Text {
        id: heading
        text: "KEYS"
        color: root.ink.gold
        font.family: root.ink.serif
        font.pixelSize: Style.font.subtitle
        font.letterSpacing: 4
      }
      Text {
        anchors.baseline: heading.baseline
        text: "? or Esc closes"
        color: root.ink.ash
        font.family: root.ink.mono
        font.pixelSize: Style.font.caption
      }
    }
    Repeater {
      model: root.table.filter(function (r) { return r[root.tab + 1] !== "" })
      Row {
        id: line
        required property var modelData
        spacing: Style.space(14)
        Text {
          width: Style.space(64)
          horizontalAlignment: Text.AlignRight
          text: line.modelData[0]
          color: root.ink.focus
          font.family: root.ink.mono
          font.pixelSize: Style.font.body
        }
        Text {
          text: line.modelData[root.tab + 1]
          color: root.ink.text
          font.family: root.ink.serif
          font.pixelSize: Style.font.body
        }
      }
    }
  }
}
