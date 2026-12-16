pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.components

// The legend of a panel or picker: its keys, bottom left of the focused
// monitor, drawn by components/LegendBox.qml like every legend. One key, one
// word ("F Favourite", "Tab Cycle"). A panel shows its keys with
// show(owner, keys) while it is open (a list of entries, or one string) and
// takes them away with hide(owner). Another process does the same through
// IPC (target "legend", below).
Singleton {
  id: legend

  property var owner: null
  property var keys: []

  function show(o, k) { owner = o; keys = k }
  function hide(o) { if (owner === o) { owner = null; keys = [] } }

  // For apps in their own process, such as the translator (its own
  // Quickshell instance): qs -c fabric ipc call legend keys <owner> <keys>,
  // the entries separated by tabs; hide <owner> takes them away.
  IpcHandler {
    target: "legend"
    // Not "show": the qs command line takes that word as its own subcommand.
    function keys(owner: string, keys: string): void { legend.show(owner, keys.split("\t").filter(k => k !== "")) }
    function hide(owner: string): void { legend.hide(owner) }
  }

  LazyLoader {
    active: Array.isArray(legend.keys) ? legend.keys.length > 0 : !!legend.keys

    PanelWindow {
      screen: {
        const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        return Quickshell.screens.find(s => s.name === name) || Quickshell.screens[0]
      }
      anchors.bottom: true
      anchors.left: true
      margins.bottom: Theme.legendMargin
      margins.left: Theme.legendMargin
      exclusionMode: ExclusionMode.Ignore
      implicitWidth: box.implicitWidth
      implicitHeight: box.implicitHeight
      color: "transparent"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "fabric-legend"
      mask: Region {}

      LegendBox {
        id: box
        anchors.fill: parent
        keys: legend.keys
      }
    }
  }
}
