import QtQuick
import qs.Commons
import qs.Ui

// The hq queue in the bar: a sword that burns while a decision is open, its
// count beside it. Left click opens the panel (Panel.qml) that answers the
// cards; right click opens the web page. The panel is summoned by the shell's
// own `shell toggle pneuma.queue`, which picks the monitor with the cursor.
BarWidget {
  id: root

  moduleName: "pneuma.queue"

  // Bar.findPanelWidget requires open/close/opened on the bar-widget root.
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function open() { if (panelLoader.item) panelLoader.item.open() }
  function close() { if (panelLoader.item) panelLoader.item.close() }
  function togglePanel() { if (panelLoader.item) panelLoader.item.toggle() }
  function closeForPopoutSwitch() { if (panelLoader.item) panelLoader.item.closeForPopoutSwitch() }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    target.bar = root.bar
    target.anchorItem = button
    target.hostWidget = root
    target.queue = queue
  }

  readonly property string tooltip: queue.stale ? "Queue unreachable"
    : queue.count === 0 ? "Nothing waiting"
    : queue.count + (queue.count === 1 ? " decision waiting" : " decisions waiting")

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()

  Queue {
    id: queue
    panelOpen: root.opened
  }

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  // Not a BarIconButton: its icon slot shrinks whatever it can measure into a
  // 12 px box, and the sword and its flames are drawn larger than that.
  WidgetButton {
    id: button

    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    fontSize: Style.bar.iconFont
    hasVisualContent: true
    tooltipText: root.tooltip
    fixedWidth: Math.max(Style.bar.iconSlot, content.width + Style.space(12))

    onPressed: function (pressedButton) {
      if (pressedButton === Qt.RightButton) queue.web()
      else if (pressedButton === Qt.LeftButton) root.togglePanel()
    }

    Row {
      id: content
      anchors.centerIn: parent
      spacing: Style.space(4)
      scale: button.pressScale

      Text {
        visible: text !== ""
        anchors.verticalCenter: parent.verticalCenter
        text: queue.count > 99 ? "99+" : queue.count > 0 ? String(queue.count) : ""
        color: button.foreground
        font.family: button.fontFamily
        font.pixelSize: button.fontSize
      }

      Sword {
        length: Style.bar.iconSlot - 3
        lit: queue.count > 0
        animated: queue.count > 0 && !queue.stale
        badge: queue.stale
      }
    }
  }
}
