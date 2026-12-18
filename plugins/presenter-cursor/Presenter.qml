import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.components

Scope {
  id: root
  readonly property var modes: ["Lens S", "Lens M", "Lens L", "Laser"]
  property int mode: -1
  property bool locked: false
  // The screenshot tool holds the bar from before selection through capture.
  readonly property bool showing: mode >= 0 && !Popups.held

  function dismiss() {
    if (!showing) return false
    mode = -1
    locked = false
    return true
  }

  IpcHandler {
    target: "presenter"
    function open(): void {
      if (!Popups.held && root.mode < 0) root.mode = 0
    }
  }

  GlobalShortcut {
    appid: "fabric"
    name: "presenter-cycle"
    onPressed: if (root.showing && !root.locked) root.mode = (root.mode + 1) % root.modes.length
  }
  GlobalShortcut {
    appid: "fabric"
    name: "presenter-lock"
    onPressed: if (root.showing) root.locked = true
  }
  GlobalShortcut {
    appid: "fabric"
    name: "presenter-close"
    onPressed: root.dismiss()
  }

  // The mapped legend owns the effect. Destroying the overlay also releases
  // Hyprland's temporary bindings and shader, even if the shell crashes.
  Variants {
    model: root.showing ? [root.mode + (root.locked ? "-locked" : "-free")
      + "-" + Theme.base08.toString().slice(1)] : []

    PanelWindow {
      required property string modelData
      screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) || Quickshell.screens[0]
      anchors.bottom: true
      anchors.left: true
      margins.bottom: Theme.legendMargin
      margins.left: Theme.legendMargin
      exclusionMode: ExclusionMode.Ignore
      implicitWidth: box.implicitWidth
      implicitHeight: box.implicitHeight
      color: "transparent"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "fabric-presenter-" + modelData
      mask: Region {}

      LegendBox {
        id: box
        anchors.fill: parent
        options: root.locked ? [] : root.modes
        current: root.mode
        keys: root.locked ? ["Esc"] : ["Tab Cycle", "L Lock", "Esc Close"]
      }
    }
  }
}
