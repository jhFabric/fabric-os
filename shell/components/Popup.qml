import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs

// A panel that drops down under a bar button, in the menu's look (square card,
// violet border, Theme.panelBorder). A click outside it, Escape (handled by the bar, which holds
// the keyboard while a panel is open), or the button again closes it.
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

  // Keys in the panel: a field that has the keyboard gets them first; an
  // Escape it leaves alone ends up here and closes the panel. A panel that
  // hides its focused field calls takeKeys() so Escape keeps working.
  function takeKeys() { body.forceActiveFocus() }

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
    border.color: Theme.panelBorder
    border.width: 2

    Item {
      id: body
      anchors { fill: parent; margins: popup.pad }
      Keys.onEscapePressed: Popups.close()
    }
  }

  // Clicks on the bar keep the panel open, so the button can close it and
  // another button can take over. The grab is armed a moment after the panel
  // maps: armed in the same instant, the panel's surface does not exist yet,
  // is left off the grab's list, and then gets no pointer input at all (no
  // hover, no clicks) while the grab holds.
  property bool grabArmed: false
  onVisibleChanged: if (visible) armGrab.restart(); else { armGrab.stop(); grabArmed = false }
  Timer { id: armGrab; interval: 60; onTriggered: popup.grabArmed = popup.visible }

  // While a screenshot is taken (Popups.held) the grab is off, so the
  // region picker taking the focus does not close the panel.
  HyprlandFocusGrab {
    active: popup.grabArmed && !Popups.held
    windows: [popup, popup.owner.QsWindow.window]
    onCleared: if (Popups.current === popup && !Popups.held) Popups.close()
  }
}
