pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs

// The legend of a panel or picker: its keys, bottom left of the focused
// monitor, in the frame of the menu's and the capture modes' legend. One
// key, one word ("F Favourite", "Tab Cycle"). A panel shows its keys with
// show(owner, text) while it is open and takes them away with hide(owner).
Singleton {
  id: legend

  property var owner: null
  property string text: ""

  function show(o, t) { owner = o; text = t }
  function hide(o) { if (owner === o) { owner = null; text = "" } }

  LazyLoader {
    active: legend.text !== ""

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
      implicitWidth: label.implicitWidth + 24
      implicitHeight: 36
      color: "transparent"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "fabric-legend"
      mask: Region {}

      Rectangle {
        anchors.fill: parent
        color: Theme.background
        border.color: Theme.hintBorder
        border.width: Theme.hintBorderWidth

        Text {
          id: label
          anchors.centerIn: parent
          text: legend.text
          color: Theme.muted
          font.family: Theme.fontFamily
          font.pixelSize: 12
        }
      }
    }
  }
}
