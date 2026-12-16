import QtQuick
import qs.Commons

// The warning on a card that moves the robot, with NO DRY RUN until hq sends a
// recorded pass. The same plate in every view.
Rectangle {
  id: root

  property var card
  property Tones ink
  readonly property bool dryPassed: Store.dryPassed(card)

  height: robotText.implicitHeight + Style.space(16)
  radius: root.ink.radius
  color: root.ink.eva ? root.ink.blood : root.ink.alpha(root.ink.blood, 0.22)
  border.width: 1
  border.color: root.ink.eva ? root.ink.blood : root.ink.bloodLight
  // Hazard bands above and below: the only stripes on screen.
  Image { visible: root.ink.eva; anchors.bottom: parent.top; width: parent.width; height: 6; source: "assets/eva-stripes.svg"; fillMode: Image.Tile }
  Image { visible: root.ink.eva; anchors.top: parent.bottom; width: parent.width; height: 6; source: "assets/eva-stripes.svg"; fillMode: Image.Tile }
  Row {
    anchors.centerIn: parent
    spacing: Style.space(8)
    Text { visible: root.ink.eva; text: "WARNING"; color: robotText.color; font: robotText.font }
    Text { visible: root.ink.eva; anchors.verticalCenter: parent.verticalCenter; text: "警告"; color: robotText.color; font.family: "Noto Serif CJK JP"; font.pixelSize: Style.font.caption; font.weight: Font.Bold }
    Text { visible: root.ink.eva; text: "·"; color: robotText.color; font: robotText.font }
    Text {
      id: robotText
      text: "ACCEPTING THIS MOVES THE ROBOT"
      color: root.ink.eva ? root.ink.bg : root.ink.bloodLight
      font.family: root.ink.serif
      font.pixelSize: Style.font.body
      font.letterSpacing: 2
    }
    Text { visible: !root.dryPassed; text: "·"; color: robotText.color; font: robotText.font }
    Text { visible: !root.dryPassed; text: "NO DRY RUN"; color: robotText.color; font: robotText.font }
  }
}
