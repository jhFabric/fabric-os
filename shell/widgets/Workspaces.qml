import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs
import qs.components

// The workspaces of the monitor this bar sits on.
//
// Every physical monitor owns its own block of ten Hyprland workspaces
// (block 0: 1-10, block 1: 11-20, …; hyprland.lua assigns them and writes
// $XDG_RUNTIME_DIR/fabric-workspace-blocks), shown here as 1-10. Workspaces
// 1-5 are always listed; 6-10 only while they exist. The one the monitor
// shows is a filled square, one with windows a digit, an empty one a dim
// digit. Workspaces of an unplugged monitor that moved here follow in the
// accent colour, reachable by click and wheel until their monitor returns.
//
// Tiling only: a click only switches workspace, it
// never changes a layout mode. The wheel steps through the list, stopping at
// either end.
Row {
  id: root

  required property var screen
  readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
  property var blocks: ({})   // output name -> block
  readonly property int block: monitor ? (monitor.name in blocks ? blocks[monitor.name] : monitor.id) * 10 : 0

  FileView {
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/fabric-workspace-blocks"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      const map = {}
      for (const line of text().split("\n")) {
        const f = line.split("\t")
        if (f.length === 2 && f[1] !== "") map[f[0]] = parseInt(f[1])
      }
      root.blocks = map
    }
  }
  readonly property int shownId: monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1

  function workspace(id) {
    const list = Hyprland.workspaces.values
    for (let i = 0; i < list.length; i++) if (list[i].id === id) return list[i]
    return null
  }

  readonly property var entries: {
    // Re-evaluate when workspaces come and go or the shown one changes.
    Hyprland.workspaces.values.length; shownId
    const out = []
    for (let n = 1; n <= 10; n++) {
      const id = block + n
      const ws = workspace(id)
      if (n <= 5 || ws) out.push({ n: n, id: id, exists: ws !== null, guest: false,
                                   windows: ws ? ws.toplevels.values.length : 0 })
    }
    // Guests: this monitor's workspaces from another block (their monitor is gone).
    const guests = Hyprland.workspaces.values
      .filter(w => w.id > 0 && (w.id <= block || w.id > block + 10) && w.monitor === monitor)
      .sort((a, b) => a.id - b.id)
    for (const w of guests)
      out.push({ n: (w.id - 1) % 10 + 1, id: w.id, exists: true, guest: true, windows: w.toplevels.values.length })
    return out
  }

  // Through Fabric's hyprland.lua, which also puts away a special workspace
  // shown on that monitor; a config without it (not reloaded since the
  // update) just switches.
  function go(id) {
    Run.lua(`if fabric and fabric.focus_workspace then fabric.focus_workspace(${id}) else hl.dispatch(hl.dsp.focus({ workspace = ${id} })) end`)
  }

  function step(steps) {
    const ids = entries.map(e => e.id)
    const at = ids.indexOf(shownId)
    const next = Math.max(0, Math.min(ids.length - 1, (at < 0 ? 0 : at) + steps))
    if (ids[next] !== shownId) go(ids[next])
  }

  Repeater {
    model: root.entries

    BarButton {
      required property var modelData
      readonly property bool shown: modelData.id === root.shownId

      implicitWidth: Theme.barHeight - 4
      text: shown ? "" : String(modelData.n % 10)
      textColor: modelData.guest ? Theme.base0D : modelData.windows > 0 ? Theme.foreground : Theme.muted
      tooltip: modelData.guest ? "Workspace " + modelData.n + " of a monitor that is not connected"
                               : "Workspace " + modelData.n
      onClicked: root.go(modelData.id)
      onScrolled: (steps) => root.step(steps)

      // The shown workspace: a filled square instead of its digit.
      Rectangle {
        visible: parent.shown
        anchors.centerIn: parent
        width: 10; height: 10; radius: 2
        color: Theme.foreground
      }
    }
  }
}
