import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs
import qs.components

// The system tray, folded behind a chevron as on helios: a click on the
// chevron shows or hides the icons. Left click activates an icon, right click
// opens its menu. Icons in `hidden` (tray item ids) never show — TIDAL's,
// which has its own button. Open, the icons fold away again 3 s after the
// pointer leaves (or after opening, if it never comes); a click on an icon
// keeps them until the pointer has been back over the tray and left again,
// so an open tray menu keeps its icon.
Row {
  id: root

  property var hidden: ["tidal-hifi_status_icon_1"]
  property bool open: false
  property bool pinned: false

  readonly property bool hovered: hover.hovered
  onOpenChanged: { pinned = false; fold.restart() }
  onHoveredChanged: {
    if (hovered) pinned = false
    fold.restart()
  }

  HoverHandler { id: hover }

  Timer {
    id: fold
    interval: 3000
    onTriggered: if (root.open && !root.hovered && !root.pinned) root.open = false
  }

  readonly property var items: SystemTray.items.values.filter(i => hidden.indexOf(i.id) < 0)

  visible: items.length > 0

  BarButton {
    text: root.open ? "" : ""
    textColor: Theme.muted
    onClicked: root.open = !root.open
  }

  Repeater {
    model: root.open ? root.items : []

    BarButton {
      id: slot
      required property var modelData
      icon: modelData.icon
      recolor: false
      iconScale: 0.6
      onClicked: (button) => {
        root.pinned = true
        if (button === Qt.LeftButton && !modelData.onlyMenu) modelData.activate()
        else if (button === Qt.MiddleButton) modelData.secondaryActivate()
        else if (modelData.hasMenu) {
          const p = slot.mapToItem(null, 0, slot.height)
          modelData.display(slot.QsWindow.window, p.x, p.y)
        }
      }
    }
  }
}
