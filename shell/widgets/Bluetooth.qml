import QtQuick
import Quickshell
import Quickshell.Bluetooth
import qs
import qs.components

// Bluetooth: off, on, or connected. The panel switches the adapter, lists the
// paired devices (click connects or disconnects, × removes the pairing) and,
// while scanning, the devices nearby (click pairs, so a removed device can be
// paired again). Hidden without an adapter.
BarButton {
  id: root

  readonly property var adapter: Bluetooth.defaultAdapter
  readonly property var devices: adapter ? adapter.devices.values : []
  readonly property var paired: devices.filter(d => d.paired || d.bonded)
  readonly property var nearby: devices.filter(d => !d.paired && !d.bonded && d.name)
  readonly property bool connected: paired.some(d => d.connected)

  visible: adapter !== null
  text: !adapter || !adapter.enabled ? Theme.glyph(0xF00B2)
      : connected ? Theme.glyph(0xF00B1) : Theme.glyph(0xF00AF)
  textColor: adapter && adapter.enabled ? Theme.foreground : Theme.muted
  active: popup.opened
  onClicked: (button) => {
    if (button === Qt.LeftButton) popup.toggle()
    else if (button === Qt.RightButton && adapter) adapter.enabled = !adapter.enabled
  }

  // BlueZ only bonds while the adapter is pairable; without a bond a mouse
  // or keyboard refuses the pairing (AuthenticationFailed).
  function pair(d) {
    if (adapter && !adapter.pairable) adapter.pairable = true
    d.trusted = true
    d.pair()
  }

  function battery(d) { return d.batteryAvailable ? Math.round(d.battery * 100) + "%" : "" }

  Popup {
    id: popup
    owner: root
    name: "bluetooth"
    contentWidth: 280
    onOpenedChanged: if (!opened && root.adapter && root.adapter.discovering) root.adapter.discovering = false

    Column {
      width: parent.width
      spacing: 4

      Item {
        width: parent.width; height: 26
        Heading { anchors.verticalCenter: parent.verticalCenter; text: "Bluetooth" }
        Switch {
          anchors { right: parent.right; verticalCenter: parent.verticalCenter }
          checked: root.adapter ? root.adapter.enabled : false
          onToggled: if (root.adapter) root.adapter.enabled = !root.adapter.enabled
        }
      }

      Repeater {
        model: root.adapter && root.adapter.enabled ? root.paired : []
        Row2 {
          required property var modelData
          icon: Theme.glyph(0xF00AF)
          text: modelData.name || modelData.address
          detail: modelData.state === BluetoothDeviceState.Connecting ? "connecting…"
                : modelData.state === BluetoothDeviceState.Disconnecting ? "disconnecting…" : ""
          value: modelData.connected ? root.battery(modelData) || "connected" : ""
          active: modelData.connected
          removable: true
          onClicked: (button) => { if (button === Qt.LeftButton) modelData.connected = !modelData.connected }
          onRemoved: modelData.forget()
        }
      }

      Heading { visible: root.adapter && root.adapter.discovering; text: "Nearby" }
      Repeater {
        model: root.adapter && root.adapter.discovering ? root.nearby : []
        Row2 {
          required property var modelData
          icon: Theme.glyph(0xF00AF)
          text: modelData.name
          detail: modelData.pairing ? "pairing…" : ""
          onClicked: (button) => { if (button === Qt.LeftButton) root.pair(modelData) }
        }
      }

      Row {
        visible: root.adapter && root.adapter.enabled
        spacing: 8
        topPadding: 4
        Button2 {
          text: root.adapter && root.adapter.discovering ? "Stop scan" : "Scan"
          active: root.adapter && root.adapter.discovering
          onClicked: {
            if (!root.adapter.discovering && !root.adapter.pairable) root.adapter.pairable = true
            root.adapter.discovering = !root.adapter.discovering
          }
        }
      }
    }
  }
}
