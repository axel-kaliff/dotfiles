import QtQuick
import qs.Ui

// Bar button for the orchestrator drop-down: toggles the `agents` special
// workspace, which hypr/scratchpads.lua fills with a Ghostty window on r2d2.
BarWidget {
  id: root

  moduleName: "pneuma.orchestrator"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button

    anchors.fill: parent
    bar: root.bar
    // Above the BMP, so built from the codepoint (see pneuma.easy-mode).
    text: String.fromCodePoint(0xF0AD0)
    tooltipText: "Orchestrator"
    onPressed: function (pressedButton) {
      if (pressedButton !== Qt.LeftButton || !root.bar) return
      root.bar.run("hyprctl dispatch 'hl.dsp.workspace.toggle_special(\"agents\")'")
    }
  }
}
