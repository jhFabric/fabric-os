pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.components
import "Nm.js" as Nm

// NetworkManager's state for the bars of all screens and for plugins (the
// WireGuard tunnels): one reader, started again when nmcli monitor reports a
// change (NetworkEvents). The timer is only a fallback.
Singleton {
  id: root

  property var devices: []        // [{device, type, state, connection}]
  property var wifi: []           // [{inUse, signal, security, ssid}], the strongest first
  property var connections: []    // saved ones: [{name, uuid, type, active}]
  property bool wifiOn: false
  property string address: ""     // of the first connected device
  property string tunnelAddress: ""  // of the first WireGuard tunnel that is up

  // A change during a read is read again after it.
  property bool pending: false
  function refresh() {
    if (read.running) pending = true
    else read.running = true
  }
  function toggleWifi() {
    Run.cmd("nmcli radio wifi " + (wifiOn ? "off" : "on"))
    wifiOn = !wifiOn
  }

  Process {
    id: read
    command: ["bash", "-c", `
      echo '#devices'; nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device
      echo '#radio'; nmcli radio wifi
      echo '#wifi'; nmcli -t -f IN-USE,SIGNAL,SECURITY,SSID device wifi list --rescan no 2>/dev/null
      echo '#connections'; nmcli -t -f NAME,UUID,TYPE,ACTIVE connection show
      echo '#address'; dev=$(nmcli -t -f DEVICE,STATE device | grep -m1 ':connected$' | cut -d: -f1)
      [ -n "$dev" ] && nmcli -g IP4.ADDRESS device show "$dev" | head -1
      echo '#tunnel'; uuid=$(nmcli -t -f UUID,TYPE connection show --active | grep -m1 ':wireguard$' | cut -d: -f1)
      [ -n "$uuid" ] && nmcli -g IP4.ADDRESS connection show "$uuid" | head -1`]
    stdout: StdioCollector {
      onStreamFinished: {
        const part = {}
        let at = ""
        for (const line of text.split("\n")) {
          if (line.startsWith("#")) { at = line.slice(1); part[at] = []; continue }
          if (line !== "" && at) part[at].push(line)
        }
        const rows = name => Nm.rows((part[name] || []).join("\n"))
        root.devices = rows("devices").map(f => ({ device: f[0], type: f[1], state: f[2], connection: f[3] }))
        root.wifiOn = (part.radio || [])[0] === "enabled"
        const seen = {}
        root.wifi = rows("wifi")
          .map(f => ({ inUse: f[0] === "*", signal: parseInt(f[1]) || 0, security: f[2], ssid: f[3] }))
          .filter(n => n.ssid && !seen[n.ssid] && (seen[n.ssid] = true))
          .sort((a, b) => b.inUse - a.inUse || b.signal - a.signal)
        root.connections = rows("connections").map(f => ({ name: f[0], uuid: f[1], type: f[2], active: f[3] === "yes" }))
        root.address = (part.address || [])[0] || ""
        root.tunnelAddress = (part.tunnel || [])[0] || ""
      }
    }
    onExited: if (root.pending) { root.pending = false; Qt.callLater(root.refresh) }
  }

  Connections {
    target: NetworkEvents
    function onChanged() { root.refresh() }
  }
  Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }
}
