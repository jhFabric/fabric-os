import QtQuick
import Quickshell
import Quickshell.Wayland
import qs

// The notification cards, stacked at the top right of the focused monitor,
// newest on top. The window is only as large as the cards, so it takes no
// clicks anywhere else.
PanelWindow {
  id: win

  screen: Screens.focused
  visible: Notifications.toasts.length > 0 && !Notifications.historyOpen
  anchors { top: true; right: true }
  margins { top: 8; right: 8 }
  exclusionMode: ExclusionMode.Normal
  implicitWidth: 360
  implicitHeight: stack.implicitHeight
  color: "transparent"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.namespace: "fabric-notifications"

  Column {
    id: stack
    width: parent.width
    spacing: 8
    Repeater {
      model: Notifications.toasts
      Card { required property var modelData; notification: modelData }
    }
  }
}
