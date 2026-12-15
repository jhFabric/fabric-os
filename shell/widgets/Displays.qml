import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs
import qs.components

// The displays: each monitor with its mode, and for the one picked (the
// focused one at first) a brightness slider and scale presets. Brightness:
// the backlight of a built-in panel or DDC/CI of an external monitor
// (`fabric-brightness`); without either the slider stays hidden. Scales:
// only those Hyprland accepts for the monitor's mode. Refresh rates: those
// the monitor offers at its current resolution. A click saves either
// (`fabric-scale`, kept across reloads); "Forget" returns to the config's.
// A laptop with one external monitor also gets the display modes
// (`fabric-display-mode`: extend, mirror, laptop only, external only).
BarButton {
  id: root

  property var monitors: []
  property string picked: ""
  property real brightness: -1     // -1: no control for the picked monitor
  property var saved: ({})          // fabric-scale list: output -> {scale, mode}
  property string mode: "single"    // fabric-display-mode status
  property var names: ({})          // fabric-display-mode names: output -> "Display 1", "Laptop" …
  readonly property var modes: [["extend", "Extend"], ["mirror", "Mirror"], ["laptop", "Laptop"], ["external", "External"]]

  readonly property var presets: [1, 1.25, 1.5, 1.6, 2, 3]
  readonly property var current: monitors.find(m => m.name === picked) || monitors[0] || null
  // Hyprland wants whole logical pixels in 1/120 steps: round each preset up
  // to the next scale that divides the mode, and drop duplicates.
  readonly property var scales: {
    if (!current) return presets
    const gcd = (a, b) => b ? gcd(b, a % b) : a
    const g = gcd(current.width * 120, current.height * 120)
    const out = []
    for (const s of presets) {
      let k = Math.min(Math.round(s * 120), g)
      while (g % k) k++
      const v = Math.round(k / 120 * 1000) / 1000
      if (!out.includes(v)) out.push(v)
    }
    return out
  }

  // The refresh rates offered at the current resolution, highest first.
  readonly property var rates: {
    if (!current || !current.availableModes) return []
    const p = current.width + "x" + current.height + "@"
    const out = []
    for (const m of current.availableModes) {
      if (!m.startsWith(p)) continue
      const r = parseFloat(m.slice(p.length))
      if (!isNaN(r) && !out.some(x => Math.abs(x - r) < 0.05)) out.push(r)
    }
    return out.sort((a, b) => b - a)
  }
  function hz(r) { return (Math.abs(r - Math.round(r)) < 0.03 ? Math.round(r) : r.toFixed(2)) + " Hz" }

  text: Theme.glyph(0xF0379)
  active: popup.opened
  // Right: the display layout (extend, mirror, one screen), as META+P.
  onClicked: (button) => {
    if (button === Qt.LeftButton) popup.toggle()
    else if (button === Qt.RightButton) { Popups.close(); Run.cmd("qs -c fabric ipc call menu toggle displays") }
  }

  function refresh() { if (!read.running) read.running = true }

  Process {
    id: read
    command: ["bash", "-c", "hyprctl monitors -j; echo '#'; fabric-scale list; echo '#'; fabric-display-mode status; echo '#'; fabric-display-mode names"]
    stdout: StdioCollector {
      onStreamFinished: {
        const [mons, sv, md, nm] = text.split("\n#\n")
        root.mode = (md || "single").trim()
        const names = {}
        for (const l of (nm || "").split("\n")) {
          const f = l.split("\t")
          if (f.length === 2) names[f[0]] = f[1]
        }
        root.names = names
        try { root.monitors = JSON.parse(mons) } catch (e) {}
        try { root.saved = JSON.parse(sv) } catch (e) { root.saved = {} }
        if (!root.monitors.find(m => m.name === root.picked)) {
          const f = root.monitors.find(m => m.focused)
          root.picked = f ? f.name : ""
        }
        root.readBrightness()
      }
    }
  }

  // DDC answers slowly (up to a second): read after each pick, write after
  // the slider rests for a moment.
  onPickedChanged: readBrightness()
  function readBrightness() {
    if (!picked) return
    bright.command = ["fabric-brightness", "--monitor", picked, "get"]
    bright.running = true
  }
  Process {
    id: bright
    stdout: StdioCollector {
      onStreamFinished: { const v = parseInt(text); root.brightness = isNaN(v) ? -1 : v / 100 }
    }
    onExited: (code) => { if (code !== 0) root.brightness = -1 }
  }
  Timer {
    id: writeBrightness
    interval: 250
    onTriggered: Quickshell.execDetached(["fabric-brightness", "--monitor", root.picked, "--quiet", "set",
                                          String(Math.round(root.brightness * 100))])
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
    Quickshell.execDetached(["fabric-scale", "set", current.name, String(s)])
    refreshLater.restart()
  }
  function setRate(r) {
    if (!current) return
    Quickshell.execDetached(["fabric-scale", "rate", current.name, String(r)])
    refreshLater.restart()
  }
  function setMode(m) {
    Quickshell.execDetached(["fabric-display-mode", m])
    refreshLater.restart()
  }
  function forgetScale() {
    if (!current) return
    Quickshell.execDetached(["fabric-scale", "forget", current.name])
    refreshLater.restart()
  }
  Timer { id: refreshLater; interval: 1000; onTriggered: root.refresh() }

  Popup {
    id: popup
    owner: root
    name: "displays"
    contentWidth: 300
    onAboutToOpen: root.refresh()

    Column {
      width: parent.width
      spacing: 4

      Heading { visible: root.brightness >= 0; text: "Brightness · " + (root.current ? root.current.name + " · " : "") + Math.round(root.brightness * 100) + "%" }
      Slider {
        visible: root.brightness >= 0
        width: parent.width
        value: root.brightness
        onMoved: (v) => {
          root.brightness = Math.max(0.01, v)
          writeBrightness.restart()
        }
      }

      Heading { visible: root.mode !== "single"; text: "Mode" }
      Row {
        visible: root.mode !== "single"
        spacing: 6
        Repeater {
          model: root.modes
          Button2 {
            required property var modelData
            text: modelData[1]
            active: root.mode === modelData[0]
            onClicked: root.setMode(modelData[0])
          }
        }
      }

      Heading { text: "Displays" }
      Repeater {
        model: root.monitors
        Row2 {
          required property var modelData
          icon: Theme.glyph(0xF0379)
          text: (root.names[modelData.name] || modelData.name) + (modelData.model ? " · " + modelData.model : "")
          detail: modelData.name + " · " + modelData.width + "×" + modelData.height + " @ " + Math.round(modelData.refreshRate) + " Hz"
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
      Heading { visible: root.rates.length > 1; text: "Refresh rate · " + (root.current ? root.current.name : "") }
      Flow {
        visible: root.rates.length > 1
        width: parent.width
        spacing: 6
        Repeater {
          model: root.rates
          Button2 {
            required property real modelData
            text: root.hz(modelData)
            active: root.current !== null && Math.abs(root.current.refreshRate - modelData) < 0.05
            onClicked: root.setRate(modelData)
          }
        }
      }
      Label {
        visible: root.current !== null && root.saved[root.current.name] !== undefined
        text: "Saved for " + (root.current ? root.current.name : "") + " · Forget"
        color: forgetMouse.containsMouse || keyFocus ? Theme.accent : Theme.muted
        property bool navigable: true
        property bool keyFocus: false
        function activate() { root.forgetScale() }
        font.pixelSize: 11
        MouseArea {
          id: forgetMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.forgetScale()
        }
      }
    }
  }
}
