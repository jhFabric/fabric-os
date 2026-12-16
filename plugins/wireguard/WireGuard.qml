import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.components
import "Nm.js" as Nm

// WireGuard tunnels: every tunnel is a
// NetworkManager profile of type wireguard, switched with nmcli, which needs
// no password for a local wheel user. The icon is green while a tunnel is up.
// Left click: the tunnel list; right click: switch the main tunnel (the one
// up, else the favourite — `f` on a tunnel in the list — else the one last
// used, else the first). Hidden without tunnels.
BarButton {
  id: root

  property var tunnels: []        // [{name, uuid, active}]
  property string lastUuid: ""
  property string address: ""

  readonly property var up: tunnels.find(t => t.active) || null

  visible: tunnels.length > 0
  icon: Qt.resolvedUrl("wireguard.svg")
  textColor: up ? Theme.base0B : Theme.muted
  active: popup.opened
  onClicked: (button) => {
    if (button === Qt.LeftButton) popup.toggle()
    else if (button === Qt.RightButton) {
      const fav = Favourites.get(popup.favourites)
      const t = up || tunnels.find(x => x.uuid === fav) || tunnels.find(x => x.uuid === lastUuid) || tunnels[0]
      if (t) toggleTunnel(t)
    } else refresh()
  }

  function toggleTunnel(t) {
    if (!t.active) lastUuid = t.uuid
    Run.cmd("nmcli connection " + (t.active ? "down" : "up") + " uuid " + t.uuid)
  }

  function refresh() { if (!read.running) read.running = true }

  Process {
    id: read
    command: ["bash", "-c", `nmcli -t -f NAME,UUID,TYPE,ACTIVE connection show
      echo '#address'
      uuid=$(nmcli -t -f UUID,TYPE,ACTIVE connection show --active | grep ':wireguard:' | head -1 | cut -d: -f1)
      [ -n "$uuid" ] && nmcli -g IP4.ADDRESS connection show "$uuid" | head -1`]
    stdout: StdioCollector {
      onStreamFinished: {
        const [list, addr] = text.split("#address\n")
        root.tunnels = Nm.rows(list).filter(f => f[2] === "wireguard")
          .map(f => ({ name: f[0], uuid: f[1], active: f[3] === "yes" }))
        root.address = (addr || "").trim()
      }
    }
  }

  Process {
    running: true
    command: ["nmcli", "monitor"]
    stdout: SplitParser { onRead: debounce.restart() }
  }
  Timer { id: debounce; interval: 400; onTriggered: root.refresh() }
  // nmcli monitor reports changes; the timer is only a fallback.
  Timer { interval: 60000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }

  Popup {
    id: popup
    owner: root
    name: "wireguard"
    favourites: "wireguard-tunnels"  // f marks a tunnel (Favourites.qml)
    contentWidth: 260
    onAboutToOpen: { root.refresh(); Qt.callLater(popup.preselect) }

    Column {
      width: parent.width
      spacing: 4
      Heading { text: "WireGuard" + (root.up && root.address ? " · " + root.address : "") }
      Repeater {
        model: root.tunnels
        Item {
          required property var modelData
          width: parent.width; height: 34
          Rectangle { anchors.fill: parent; color: modelData.active ? Theme.pressed : "transparent" }
          Label {
            anchors.verticalCenter: parent.verticalCenter; x: 6
            text: modelData.name + (Favourites.is(popup.favourites, modelData.uuid) ? "  \u2605" : "")
            color: modelData.active ? Theme.selected : Theme.foreground
          }
          Switch {
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            favKey: modelData.uuid
            checked: modelData.active
            onToggled: root.toggleTunnel(modelData)
          }
        }
      }
    }
  }
}
