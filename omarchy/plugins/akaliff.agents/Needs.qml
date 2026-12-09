import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Sessions that need the user: hq sessions on r2d2 plus local zellij panes.
// needs.sh does the reducing; this file polls it, toasts new arrivals, and
// carries a click to the session, in the agents scratchpad or the local window.
Item {
  id: root
  visible: false

  readonly property string script: Qt.resolvedUrl("needs.sh").toString().replace("file://", "")
  readonly property string notifyBin: (Quickshell.env("OMARCHY_PATH") || "") + "/bin/omarchy-notification-send"
  readonly property string shellBin: (Quickshell.env("OMARCHY_PATH") || "") + "/bin/omarchy-shell"

  property var r2d2Rows: []
  property var localRows: []
  property bool r2d2Stale: false
  property bool localStale: false
  readonly property var rows: r2d2Rows.concat(localRows)
  readonly property bool stale: r2d2Stale || localStale

  // A source toasts only once it has a baseline; the first poll records one.
  property var known: ({})

  function apply(source, text, current, baselined) {
    var lines = String(text || "").trim().split("\n")
    if (lines[lines.length - 1] !== "ok") return null
    var rows = []
    for (var i = 0; i < lines.length - 1; i++) rows.push(JSON.parse(lines[i]))
    if (baselined) {
      for (var j = 0; j < rows.length; j++)
        if (!known[rows[j].key]) toast(rows[j])
    }
    for (var k = 0; k < current.length; k++) delete known[current[k].key]
    for (var m = 0; m < rows.length; m++) known[rows[m].key] = true
    return rows
  }

  property bool r2d2Baselined: false
  property bool localBaselined: false

  Process {
    id: r2d2Poll
    command: [root.script, "r2d2"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var rows = root.apply("r2d2", text, root.r2d2Rows, root.r2d2Baselined)
        root.r2d2Stale = rows === null
        if (rows !== null) { root.r2d2Rows = rows; root.r2d2Baselined = true }
      }
    }
  }

  Process {
    id: localPoll
    command: [root.script, "local"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var rows = root.apply("local", text, root.localRows, root.localBaselined)
        root.localStale = rows === null
        if (rows !== null) { root.localRows = rows; root.localBaselined = true }
      }
    }
  }

  Timer {
    interval: 30000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: {
      if (!r2d2Poll.running) r2d2Poll.running = true
      if (!localPoll.running) localPoll.running = true
    }
  }

  // ----------------------------------------------------------------- toast

  function actionArgv(row) {
    return row.where === "r2d2"
      ? [root.shellBin, "omarchy.agents", "goRemote", row.id, row.name]
      : [root.shellBin, "omarchy.agents", "goLocal", row.session, row.id]
  }

  function toast(row) {
    Quickshell.execDetached([root.notifyBin, "--app-name", "My Agents", "-u", "normal", "-g", "󱚣",
      row.name + " needs you", row.where + ": " + row.wait, "--exec"].concat(root.actionArgv(row)))
  }

  // ----------------------------------------------------------------- click

  Process {
    id: action
    onExited: (code) => { if (code === 0) showTimer.restart() }
  }

  // The panel holds exclusive keyboard focus until it closes, and a dispatch
  // aimed at a window is swallowed meanwhile: wait for the close.
  property string showWhat: ""
  Timer {
    id: showTimer
    interval: 200
    onTriggered: root.show()
  }

  Process {
    id: scratchpadShown
    command: ["sh", "-c", "hyprctl -j monitors | jq -e 'any(.[]; .specialWorkspace.name == \"special:agents\")'"]
    onExited: (code) => { if (code !== 0) Hyprland.dispatch('hl.dsp.workspace.toggle_special("agents")') }
  }

  function show() {
    if (showWhat === "scratchpad") {
      scratchpadShown.running = true
      return
    }
    var list = Hyprland.toplevels.values
    for (var i = 0; i < list.length; i++) {
      var ipc = list[i].lastIpcObject
      if (ipc && ipc.class === "com.mitchellh.ghostty")
        return Hyprland.dispatch('hl.dsp.focus({ window = hl.get_window("address:0x' + list[i].address + '") })')
    }
  }

  function goRemote(id, name) {
    showWhat = "scratchpad"
    action.command = [root.script, "open-r2d2", name, id]
    action.running = true
  }

  function goLocal(session, paneId) {
    showWhat = "window"
    action.command = [root.script, "focus-local", session, paneId]
    action.running = true
  }
}
