import QtQuick
import qs.Commons

// A command card's dry-run receipt: DRY PASS and its time, or why there was no
// dry run, under a robot card's plate (RobotPlate.qml), so no view shows one
// without the other.
Column {
  id: root

  // The view (Panel.qml), for its card and clock.
  property var panel
  property Tones ink
  // The receipt from queue.sh, {at, none}; null when the card has none.
  readonly property var dry: panel.card !== null && panel.card.dry ? panel.card.dry : null

  spacing: Style.space(10)

  RobotPlate { visible: root.panel.isRobot; width: parent.width; card: root.panel.card; ink: root.ink }

  Pill {
    visible: text !== ""
    text: Store.dryPassed(root.panel.card) ? "DRY PASS " + root.panel.dayClock(Store.stamp(root.panel.card.dry.at)) : ""
    tint: root.ink.ok
    ink: root.ink
  }
  // No dry run: red on a robot card, right under its warning.
  Text {
    visible: text !== ""
    width: parent.width
    text: root.dry && root.dry.none ? "NO DRY RUN: " + root.dry.none : ""
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
    color: root.panel.isRobot ? root.ink.bloodLight : root.ink.soapstone
    font.family: root.ink.serif
    font.pixelSize: Style.font.body
  }
}
