pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs

// The capture modes while a region is picked (bin/fabric-screenshot): a key
// hint at the bottom left of the focused monitor with every mode, the
// current one marked, and the keys; thin violet frame (Theme.hintBorder). fabric-screenshot calls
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
      margins.bottom: 20
      margins.left: 20
      exclusionMode: ExclusionMode.Ignore
      implicitWidth: row.implicitWidth + 24
      implicitHeight: 48
      color: "transparent"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "fabric-capture"
      mask: Region {}                       // the picker below gets the clicks

      Rectangle {
        anchors.fill: parent
        color: Theme.background
        border.color: Theme.hintBorder
        border.width: Theme.hintBorderWidth

        Row {
          id: row
          anchors.centerIn: parent
          spacing: 6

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

          Text {
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: 10
            text: "Tab Cycle     Esc Close"
            color: Theme.muted
            font.family: Theme.fontFamily
            font.pixelSize: 12
          }
        }
      }
    }
  }
}
