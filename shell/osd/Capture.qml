pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.components

// The capture modes while a region is picked (bin/fabric-screenshot): a key
// hint at the bottom left of the focused monitor with every mode, the
// current one marked, and the keys; drawn by components/LegendBox.qml. fabric-screenshot calls
//   qs -c fabric ipc call capture modes "<icon TAB name, one line each>" <index>
// when the picker opens and on every Tab, and `capture hide` when it ends
// (qs ipc splits arguments at commas, so the list is lines, not JSON).
// The bar takes no clicks: the picker under it gets them.
Singleton {
  id: capture

  property var list: []
  property int current: 0
  property bool shown: false

  IpcHandler {
    target: "capture"
    function modes(lines: string, index: int): void {
      capture.list = lines.split("\n").filter(l => l !== "").map(l => {
        const f = l.split("\t")
        return f.length > 1 ? { icon: f[0], name: f[1] } : { icon: "", name: f[0] }
      })
      capture.current = index
      capture.shown = capture.list.length > 1
    }
    function hide(): void { capture.shown = false }
  }

  LazyLoader {
    active: capture.shown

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
      WlrLayershell.namespace: "fabric-capture"
      mask: Region {}                       // the picker below gets the clicks

      // The modes are the legend's options, the current one highlighted.
      LegendBox {
        id: box
        anchors.fill: parent
        options: capture.list
        current: capture.current
        keys: ["Tab Cycle", "Esc Close"]
      }
    }
  }
}
