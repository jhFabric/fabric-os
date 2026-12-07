import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs
import qs.components

// The workspaces of the monitor this bar sits on.
//
// Every monitor owns its own block of ten Hyprland workspaces (monitor 0:
// 1-10, monitor 1: 11-20, …), shown here as 1-10. Workspaces 1-5 are always
// listed; 6-10 only while they exist. The one the monitor shows is a filled
// square, one with windows a digit, an empty one a dim digit.
//
// Tiling only (requirement 2026-11-09): a click only switches workspace, it
// never changes a layout mode. The wheel steps through the list, stopping at
// either end.
Row {
  id: root

  required property var screen
  readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
  readonly property int block: monitor ? monitor.id * 10 : 0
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
      if (n <= 5 || ws) out.push({ n: n, id: id, exists: ws !== null,
                                   windows: ws ? ws.toplevels.values.length : 0 })
    }
    return out
  }

  function go(id) { Run.hypr(`hl.dsp.focus({ workspace = ${id} })`) }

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
      textColor: modelData.windows > 0 ? Theme.foreground : Theme.muted
      tooltip: "Workspace " + modelData.n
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
