import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// The hq queues of r2d2 and of this machine in the bar: a sword that burns
// while a decision is open on either, their count beside it. Left click opens
// the panel (Panel.qml) that answers the cards; right click opens r2d2's web
// page. The panel is summoned by the shell's own `shell toggle pneuma.queue`,
// which picks the monitor with the cursor.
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
    target.queues = root.queues
  }

  readonly property var queues: [r2d2, pneuma]
  readonly property int count: r2d2.count + pneuma.count
  readonly property var staleHosts: queues.filter(function (q) { return q.stale }).map(function (q) { return q.host })
  // Sessions on either host that need the user (the panel's NEEDS YOU group).
  readonly property int needYou: panelLoader.item ? panelLoader.item.needYou : 0

  readonly property string tooltip: (count === 0 ? "Nothing waiting" : count + (count === 1 ? " decision waiting" : " decisions waiting"))
    + (needYou > 0 ? " · " + needYou + (needYou === 1 ? " session needs you" : " sessions need you") : "")
    + (staleHosts.length > 0 ? " · queue unreachable on " + staleHosts.join(" and ") : "")

  // The look, Dark Souls or eva (Tones.qml), kept across restarts and shared
  // by the bars of every monitor; t in the panel switches it.
  FileView {
    id: themeFile
    path: Quickshell.env("HOME") + "/.local/state/pneuma/queue.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    // Loaded before the first frame, so an eva bar never starts as Dark Souls.
    Component.onCompleted: waitForJob()
    JsonAdapter { id: saved; property bool eva: false }
  }
  readonly property bool eva: saved.eva
  function toggleTheme() { saved.eva = !saved.eva; themeFile.writeAdapter() }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()

  Queue {
    id: r2d2
    host: "r2d2"
    panelOpen: root.opened
  }

  Queue {
    id: pneuma
    host: "pneuma"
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
      if (pressedButton === Qt.RightButton) r2d2.web()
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
        text: root.count > 99 ? "99+" : root.count > 0 ? String(root.count) : ""
        color: button.foreground
        font.family: button.fontFamily
        font.pixelSize: button.fontSize
      }

      Sword {
        visible: !root.eva
        length: Style.bar.iconSlot - 3
        lit: root.count > 0
        animated: root.queues.some(function (q) { return q.count > 0 && !q.stale })
        badge: root.staleHosts.length > 0
      }
      Hex {
        visible: root.eva
        length: Style.bar.iconSlot - 3
        lit: root.count > 0
        animated: root.queues.some(function (q) { return q.count > 0 && !q.stale })
        badge: root.staleHosts.length > 0
      }
    }
  }
}
