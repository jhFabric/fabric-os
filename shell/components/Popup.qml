import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs

// A panel that drops down under a bar button, in the menu's look (square card,
// green border). A click outside it, Escape, or the button again closes it.
//
//   Popup { owner: someBarButton; Column { … } }
PopupWindow {
  id: popup

  required property Item owner
  property string name: ""          // for `qs ipc call bar toggle <name>`
  readonly property string screenName: owner.QsWindow.window && owner.QsWindow.window.screen
    ? owner.QsWindow.window.screen.name : ""
  property int contentWidth: 320
  readonly property bool opened: Popups.current === popup
  readonly property int pad: 16
  default property alias content: body.data

  signal aboutToOpen()

  Component.onCompleted: if (name !== "") Popups.named = Popups.named.concat([popup])
  Component.onDestruction: Popups.named = Popups.named.filter(p => p !== popup)

  function toggle() {
    if (!opened) aboutToOpen()
    Popups.toggle(popup)
  }

  anchor.item: owner
  anchor.rect.x: 0
  anchor.rect.y: 0
  anchor.rect.width: owner.width
  anchor.rect.height: owner.height + 4
  anchor.edges: Edges.Bottom
  anchor.gravity: Edges.Bottom
  anchor.adjustment: PopupAdjustment.Slide

  implicitWidth: contentWidth + 2 * pad
  implicitHeight: body.childrenRect.height + 2 * pad
  visible: opened
  color: "transparent"

  Rectangle {
    anchors.fill: parent
    color: Theme.background
    border.color: Theme.base0B
    border.width: 2

    Item {
      id: body
      focus: true
      anchors { fill: parent; margins: popup.pad }
      Keys.onEscapePressed: Popups.close()
    }
  }

  // Clicks on the bar keep the panel open, so the button can close it and
  // another button can take over.
  HyprlandFocusGrab {
    active: popup.visible
    windows: [popup, popup.owner.QsWindow.window]
    onCleared: if (Popups.current === popup) Popups.close()
  }
}
