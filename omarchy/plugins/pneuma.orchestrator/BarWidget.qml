import QtQuick
import Quickshell.Io
import qs.Ui

// Bar button for the orchestrator drop-down: hypr/bin/agents-dropdown toggles
// the pinned Ghostty window attached to the r2d2 `agents` session.
// The count beside the icon is how many sessions need the user (Needs.qml);
// right click lists them in Panel.qml.
BarWidget {
  id: root

  moduleName: "pneuma.orchestrator"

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
    target.needs = needs
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()

  Needs { id: needs }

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

  // Where a toast click lands.
  IpcHandler {
    target: "pneuma.orchestrator"
    function goRemote(id: string, name: string): void { root.close(); needs.goRemote(id, name) }
    function goLocal(session: string, paneId: string): void { root.close(); needs.goLocal(session, paneId) }
  }

  BarIconButton {
    id: button

    anchors.fill: parent
    bar: root.bar
    // Above the BMP, so built from the codepoint (see pneuma.easy-mode).
    text: String.fromCodePoint(0xF0AD0)
    labelText: needs.rows.length > 0 ? String(needs.rows.length) : ""
    tooltipText: "Orchestrator"
    onPressed: function (pressedButton) {
      if (pressedButton === Qt.RightButton) root.togglePanel()
      else if (pressedButton === Qt.LeftButton && root.bar)
        root.bar.run("$HOME/.config/hypr/bin/agents-dropdown toggle")
    }
  }
}
