import QtQuick
import qs
import qs.components

// Network state through NetworkManager: wired, Wi-Fi signal or offline. The
// panel shows the connection and its address and, with a Wi-Fi card, the
// networks in range: a click connects (asking for the password in a dialog
// when the network is new).
BarButton {
  id: root

  // Read once for the bars of all screens (NetworkState.qml).
  readonly property var devices: NetworkState.devices
  readonly property var wifi: NetworkState.wifi
  readonly property bool wifiOn: NetworkState.wifiOn
  readonly property string address: NetworkState.address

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
    else if (button === Qt.RightButton) { NetworkState.toggleWifi() }
  }

  function connect(n) {
    if (n.inUse) return
    if (NetworkState.connections.some(c => c.name === n.ssid)) Run.cmd(`nmcli connection up id '${n.ssid.replace(/'/g, "'\\''")}'`)
    else if (n.security === "" || n.security === "--") Run.cmd(`nmcli device wifi connect '${n.ssid.replace(/'/g, "'\\''")}'`)
    else { Run.cmd(`fabric-dialog nmcli --ask device wifi connect '${n.ssid.replace(/'/g, "'\\''")}'`); Popups.close() }
  }

  Popup {
    id: popup
    owner: root
    name: "network"
    contentWidth: 290
    onAboutToOpen: { NetworkState.refresh(); if (root.hasWifi) Run.cmd("nmcli device wifi rescan") }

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
          onToggled: { NetworkState.toggleWifi() }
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
