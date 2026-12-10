import QtQuick
import Quickshell.Io
import qs
import qs.components
import "Nm.js" as Nm

// Network state through NetworkManager: wired, Wi-Fi signal or offline. The
// panel shows the connection and its address and, with a Wi-Fi card, the
// networks in range: a click connects (asking for the password in a dialog
// when the network is new).
BarButton {
  id: root

  property var devices: []        // [{device, type, state, connection}]
  property var wifi: []           // [{inUse, signal, security, ssid}]
  property var known: []          // saved connection names
  property bool wifiOn: false
  property string address: ""

  readonly property var primary: devices.find(d => d.state === "connected" && (d.type === "ethernet" || d.type === "wifi")) || null
  readonly property bool hasWifi: devices.some(d => d.type === "wifi")
  readonly property int signal: { const w = wifi.find(n => n.inUse); return w ? w.signal : 0 }

  text: !primary ? Theme.glyph(0xF092E)
      : primary.type === "ethernet" ? Theme.glyph(0xF0200)
      : signal >= 80 ? Theme.glyph(0xF0928) : signal >= 60 ? Theme.glyph(0xF0925)
      : signal >= 40 ? Theme.glyph(0xF0922) : Theme.glyph(0xF091F)
  textColor: primary ? Theme.foreground : Theme.muted
  active: popup.opened
  // Right: Wi-Fi on / off, as the switch in the panel.
  onClicked: (button) => {
    if (button === Qt.LeftButton) popup.toggle()
    else if (button === Qt.RightButton) { Run.cmd("nmcli radio wifi " + (root.wifiOn ? "off" : "on")); root.wifiOn = !root.wifiOn }
  }

  function refresh() { if (!read.running) read.running = true }

  Process {
    id: read
    command: ["bash", "-c", `
      echo '#devices'; nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device
      echo '#radio'; nmcli radio wifi
      echo '#wifi'; nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID device wifi list --rescan no 2>/dev/null
      echo '#known'; nmcli -t -f NAME,TYPE connection show
      echo '#address'; dev=$(nmcli -t -f DEVICE,STATE device | grep -m1 ':connected$' | cut -d: -f1)
      [ -n "$dev" ] && nmcli -g IP4.ADDRESS device show "$dev" | head -1`]
    stdout: StdioCollector {
      onStreamFinished: {
        const part = {}
        let at = ""
        for (const line of text.split("\n")) {
          if (line.startsWith("#")) { at = line.slice(1); part[at] = []; continue }
          if (line !== "" && at) part[at].push(line)
        }
        root.devices = Nm.rows((part.devices || []).join("\n"))
          .map(f => ({ device: f[0], type: f[1], state: f[2], connection: f[3] }))
        root.wifiOn = (part.radio || [])[0] === "enabled"
        const seen = {}
        root.wifi = Nm.rows((part.wifi || []).join("\n"))
          .map(f => ({ inUse: f[0] === "*", signal: parseInt(f[1]) || 0, security: f[2], ssid: f[3] }))
          .filter(n => n.ssid && !seen[n.ssid] && (seen[n.ssid] = true))
          .sort((a, b) => b.inUse - a.inUse || b.signal - a.signal)
        root.known = Nm.rows((part.known || []).join("\n")).map(f => f[0])
        root.address = (part.address || [])[0] || ""
      }
    }
  }

  // nmcli monitor prints a line on every change; read the state again then.
  Process {
    running: true
    command: ["nmcli", "monitor"]
    stdout: SplitParser { onRead: debounce.restart() }
  }
  Timer { id: debounce; interval: 400; onTriggered: root.refresh() }
  Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }

  function connect(n) {
    if (n.inUse) return
    if (root.known.indexOf(n.ssid) >= 0) Run.cmd(`nmcli connection up id '${n.ssid.replace(/'/g, "'\\''")}'`)
    else if (n.security === "" || n.security === "--") Run.cmd(`nmcli device wifi connect '${n.ssid.replace(/'/g, "'\\''")}'`)
    else { Run.cmd(`fabric-dialog nmcli --ask device wifi connect '${n.ssid.replace(/'/g, "'\\''")}'`); Popups.close() }
  }

  Popup {
    id: popup
    owner: root
    name: "network"
    contentWidth: 290
    onAboutToOpen: { root.refresh(); if (root.hasWifi) Run.cmd("nmcli device wifi rescan") }

    Column {
      width: parent.width
      spacing: 4

      Heading { text: "Network" }
      Row2 {
        icon: root.text
        text: root.primary ? root.primary.connection : "Offline"
        detail: root.primary ? root.primary.device + (root.address ? " · " + root.address : "") : ""
        active: root.primary !== null
        onClicked: { Run.cmd("nm-connection-editor"); Popups.close() }
      }

      Item {
        visible: root.hasWifi
        width: parent.width; height: 26
        Heading { anchors.verticalCenter: parent.verticalCenter; text: "Wi-Fi" }
        Switch {
          anchors { right: parent.right; verticalCenter: parent.verticalCenter }
          checked: root.wifiOn
          onToggled: { Run.cmd("nmcli radio wifi " + (root.wifiOn ? "off" : "on")); root.wifiOn = !root.wifiOn }
        }
      }
      Repeater {
        model: root.hasWifi && root.wifiOn ? root.wifi.slice(0, 10) : []
        Row2 {
          required property var modelData
          icon: modelData.signal >= 60 ? Theme.glyph(0xF0928) : modelData.signal >= 30 ? Theme.glyph(0xF0922) : Theme.glyph(0xF091F)
          text: modelData.ssid
          value: (modelData.security && modelData.security !== "--" ? " " : "") + modelData.signal + "%"
          active: modelData.inUse
          onClicked: root.connect(modelData)
        }
      }
    }
  }
}
