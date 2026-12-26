import QtQuick
import qs
import qs.components

// WireGuard tunnels: every tunnel is a
// NetworkManager profile of type wireguard, switched with nmcli, which needs
// no password for a local wheel user. The icon is green while a tunnel is up.
// Left click: the tunnel list; right click: switch the main tunnel (the one
// up, else the favourite — `f` on a tunnel in the list — else the one last
// used, else the first). Hidden without tunnels.
BarButton {
  id: root

  readonly property var tunnels: NetworkState.connections.filter(c => c.type === "wireguard")
  property string lastUuid: ""
  readonly property string address: NetworkState.tunnelAddress

  readonly property var up: tunnels.find(t => t.active) || null

  visible: tunnels.length > 0
  icon: Qt.resolvedUrl("wireguard.svg")
  textColor: up ? Theme.active : Theme.muted
  active: popup.opened
  onClicked: (button) => {
    if (button === Qt.LeftButton) popup.toggle()
    else if (button === Qt.RightButton) {
      const fav = Favourites.get(popup.favourites)
      const t = up || tunnels.find(x => x.uuid === fav) || tunnels.find(x => x.uuid === lastUuid) || tunnels[0]
      if (t) toggleTunnel(t)
    } else NetworkState.refresh()
  }

  function toggleTunnel(t) {
    if (!t.active) lastUuid = t.uuid
    Run.cmd("nmcli connection " + (t.active ? "down" : "up") + " uuid " + t.uuid)
  }

  Popup {
    id: popup
    owner: root
    name: "wireguard"
    favourites: "wireguard-tunnels"  // f marks a tunnel (Favourites.qml)
    contentWidth: 260
    onAboutToOpen: { NetworkState.refresh(); Qt.callLater(popup.preselect) }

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
