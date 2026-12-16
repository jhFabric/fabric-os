pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.components

// The legend of a panel or picker: its keys, bottom left of the focused
// monitor, drawn by components/LegendBox.qml like every legend. One key, one
// word ("F Favourite", "Tab Cycle"). A panel shows its keys with
// show(owner, keys) while it is open (a list of entries, or one string) and
// takes them away with hide(owner).
Singleton {
  id: legend

  property var owner: null
  property var keys: []

  function show(o, k) { owner = o; keys = k }
  function hide(o) { if (owner === o) { owner = null; keys = [] } }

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
