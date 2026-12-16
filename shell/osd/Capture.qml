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

      // The modes before the keys, in the one legend component.
      LegendBox {
        id: box
        anchors.fill: parent
        keys: ["Tab Cycle", "Esc Close"]

        Repeater {
          model: capture.list

          Rectangle {
            required property var modelData
            required property int index
            readonly property bool active: index === capture.current
            width: label.implicitWidth + 20
            height: 32
            color: active ? Theme.accent : "transparent"

            Text {
              id: label
              anchors.centerIn: parent
              text: (parent.modelData.icon ? parent.modelData.icon + "  " : "") + parent.modelData.name
              color: parent.active ? Theme.background : Theme.foreground
              font.family: Theme.fontFamily
              font.pixelSize: 14
              font.bold: parent.active
            }
          }
        }
      }
    }
  }
}
