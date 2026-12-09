import QtQuick
import qs.Commons
import qs.Ui

// The sessions that need the user, listed from the bar button's right click.
// BarWidget.qml owns the data (Needs.qml) and the button to anchor against.
Panel {
  id: root
  moduleName: "pneuma.orchestrator"
  manageIpc: false

  property var anchorItem: null
  property var needs: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  readonly property var rows: needs ? needs.rows : []
  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()

      Column {
        id: column
        width: parent.width
        spacing: Style.space(4)

        PanelSectionHeader {
          width: parent.width
          text: root.needs && root.needs.stale ? "NEEDS YOU · STALE" : "NEEDS YOU"
          foreground: root.foreground
          fontFamily: root.fontFamily
        }

        Text {
          visible: root.rows.length === 0
          width: parent.width
          topPadding: Style.space(8)
          bottomPadding: Style.space(8)
          text: "Nothing needs you."
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          horizontalAlignment: Text.AlignHCenter
        }

        Repeater {
          model: root.rows.slice(0, 6)

          Rectangle {
            required property var modelData
            width: parent.width
            implicitHeight: rowText.implicitHeight + Style.space(10)
            radius: Style.cornerRadius
            color: rowHover.hovered ? root.alpha(root.foreground, 0.08) : "transparent"

            Column {
              id: rowText
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(8)
              anchors.rightMargin: Style.space(8)

              Text {
                width: parent.width
                text: modelData.name + "  ·  " + modelData.where
                color: modelData.state.toLowerCase() === "failed" ? root.urgent : root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                elide: Text.ElideRight
              }

              Text {
                width: parent.width
                text: modelData.wait
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
              }
            }

            HoverHandler { id: rowHover }
            TapHandler {
              onTapped: {
                root.close()
                if (modelData.where === "r2d2") root.needs.goRemote(modelData.id, modelData.name)
                else root.needs.goLocal(modelData.session, modelData.id)
              }
            }
          }
        }

        Text {
          visible: root.rows.length > 6
          text: "+" + (root.rows.length - 6) + " more"
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
