import QtQuick
import Quickshell.Hyprland
import qs
import qs.components

// The active keyboard layout, only while more than one is configured. A click
// switches to the next one.
BarButton {
  id: root

  property string active: ""
  property int count: 1

  visible: count > 1
  text: active.slice(0, 2).toUpperCase()

  Command {
    id: read
    command: ["fabric-hyprctl", "devices", "-j"]
    onOutput: (text) => {
      try {
        const kbs = JSON.parse(text).keyboards
        const main = kbs.find(k => k.main) || kbs[0]
        root.active = main.active_keymap
        root.count = main.layout.split(",").length
      } catch (e) {}
    }
  }
  Component.onCompleted: read.running = true

  Connections {
    target: Hyprland
    function onRawEvent(event) { if (event.name === "activelayout" || event.name === "configreloaded") read.running = true }
  }

  onClicked: Run.cmd("fabric-hyprctl switchxkblayout all next")
}
