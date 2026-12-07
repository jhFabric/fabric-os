import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs
import qs.components

// The displays: each monitor with its mode, and scale presets for the one
// picked (the focused one at first). A laptop panel also gets a brightness
// slider (brightnessctl). Scale changes apply at once through hyprctl eval
// and last until Hyprland reloads its config, which keeps the saved scale.
BarButton {
  id: root

  property var monitors: []
  property string picked: ""
  property real brightness: -1     // -1: no backlight

  readonly property var scales: [1, 1.25, 1.5, 1.6, 2]
  readonly property var current: monitors.find(m => m.name === picked) || monitors[0] || null

  text: Theme.glyph(0xF0379)
  active: popup.opened
  onClicked: (button) => { if (button === Qt.LeftButton) popup.toggle() }

  function refresh() { if (!read.running) read.running = true }

  Process {
    id: read
    command: ["bash", "-c", "hyprctl monitors -j; echo '#'; brightnessctl -m -c backlight 2>/dev/null | head -1"]
    stdout: StdioCollector {
      onStreamFinished: {
        const [mons, bl] = text.split("\n#\n")
        try { root.monitors = JSON.parse(mons) } catch (e) {}
        if (!root.monitors.find(m => m.name === root.picked)) {
          const f = root.monitors.find(m => m.focused)
          root.picked = f ? f.name : ""
        }
        const b = (bl || "").trim().split(",")
        root.brightness = b.length > 3 ? parseInt(b[3]) / 100 : -1
      }
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (/^monitor(added|removed)|configreloaded/.test(event.name)) root.refresh()
    }
  }
  Component.onCompleted: refresh()

  function setScale(s) {
    if (!current) return
    Quickshell.execDetached(["hyprctl", "eval", `hl.monitor({ output = "${current.name}", scale = ${s} })`])
    refreshLater.restart()
  }
  Timer { id: refreshLater; interval: 500; onTriggered: root.refresh() }

  Popup {
    id: popup
    owner: root
    name: "displays"
    contentWidth: 300
    onAboutToOpen: root.refresh()

    Column {
      width: parent.width
      spacing: 4

      Heading { visible: root.brightness >= 0; text: "Brightness · " + Math.round(root.brightness * 100) + "%" }
      Slider {
        visible: root.brightness >= 0
        width: parent.width
        value: root.brightness
        onMoved: (v) => {
          root.brightness = Math.max(0.01, v)
          Quickshell.execDetached(["brightnessctl", "-q", "-c", "backlight", "set", Math.round(root.brightness * 100) + "%"])
        }
      }

      Heading { text: "Displays" }
      Repeater {
        model: root.monitors
        Row2 {
          required property var modelData
          icon: Theme.glyph(0xF0379)
          text: modelData.name + (modelData.model ? " · " + modelData.model : "")
          detail: modelData.width + "×" + modelData.height + " @ " + Math.round(modelData.refreshRate) + " Hz"
          value: "×" + modelData.scale
          active: modelData.name === root.picked
          onClicked: root.picked = modelData.name
        }
      }

      Heading { text: "Scale · " + (root.current ? root.current.name : "") }
      Row {
        spacing: 6
        Repeater {
          model: root.scales
          Button2 {
            required property real modelData
            text: String(modelData)
            active: root.current !== null && Math.abs(root.current.scale - modelData) < 0.01
            onClicked: root.setScale(modelData)
          }
        }
      }
    }
  }
}
