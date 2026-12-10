import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs
import qs.components

// The system tray, folded behind a chevron: a click on the
// chevron shows or hides the icons. Left click activates an icon, right click
// opens its menu. Icons in `hidden` (tray item ids, set in bar.json:
// {"id": "tray", "hidden": [ids]}) never show. Open, the icons fold away 3 s after the pointer
// has left the tray (counting at once, if it opened without the pointer) —
// except while one of their menus is open; the 3 s start again when it closes.
Row {
  id: root

  property var hidden: []
  property bool open: false
  // The QsMenuAnchor whose menu is open, or null. Tracked by the anchor
  // itself, so it is right whether the menu closes by a pick, Escape or a
  // click elsewhere — the bar sees no pointer events while a menu has the grab.
  property var openMenu: null

  readonly property bool hovered: hover.hovered

  HoverHandler { id: hover }

  // Declarative: the timer runs exactly while the tray is open, unhovered and
  // menu-free, and starts over from 3 s each time that becomes true.
  Timer {
    interval: 3000
    running: root.open && !root.hovered && root.openMenu === null
    onTriggered: root.open = false
  }

  readonly property var items: SystemTray.items.values.filter(i => hidden.indexOf(i.id) < 0)

  visible: items.length > 0

  BarButton {
    text: root.open ? "\uF105" : "\uF104"     // chevrons: right while open, left while folded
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
        if (button === Qt.LeftButton && !modelData.onlyMenu) modelData.activate()
        else if (button === Qt.MiddleButton) modelData.secondaryActivate()
        else if (modelData.hasMenu) menu.open()
      }

      QsMenuAnchor {
        id: menu
        menu: slot.modelData.menu
        anchor.item: slot
        anchor.edges: Edges.Bottom | Edges.Left
        anchor.gravity: Edges.Bottom | Edges.Right
        onOpened: root.openMenu = menu
        onClosed: if (root.openMenu === menu) root.openMenu = null
      }

      // An app that quits with its menu open takes the anchor along.
      Component.onDestruction: if (root.openMenu === menu) root.openMenu = null
    }
  }
}
