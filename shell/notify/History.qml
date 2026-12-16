import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.components

// The notification history (from the bar): every notification not yet
// dismissed, newest first, with do-not-disturb and "Clear all". Escape or a
// click outside closes it.
PanelWindow {
  id: win

  screen: {
    const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    return Quickshell.screens.find(s => s.name === name) || Quickshell.screens[0]
  }
  visible: Notifications.historyOpen
  anchors { top: true; bottom: true; left: true; right: true }
  exclusionMode: ExclusionMode.Normal
  color: "transparent"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
  WlrLayershell.namespace: "fabric-notification-history"

  MouseArea { anchors.fill: parent; onClicked: Notifications.historyOpen = false }

  Rectangle {
    id: panel
    anchors { top: parent.top; right: parent.right; topMargin: 8; rightMargin: 8 }
    width: 392
    height: Math.min(parent.height - 16, column.implicitHeight + 32)
    color: Theme.background
    border.color: Theme.panelBorder
    border.width: Theme.panelBorderWidth

    MouseArea { anchors.fill: parent }

    Item {
      focus: true
      anchors.fill: parent
      Keys.onEscapePressed: Notifications.historyOpen = false
    }

    Column {
      id: column
      x: 16; y: 16
      width: parent.width - 32
      spacing: 8

      Item {
        width: parent.width; height: 26
        Heading { anchors.verticalCenter: parent.verticalCenter; text: "Notifications · " + Notifications.history.length }
        Row {
          anchors { right: parent.right; verticalCenter: parent.verticalCenter }
          spacing: 8
          Label { anchors.verticalCenter: parent.verticalCenter; text: "Do not disturb"; color: Theme.muted; font.pixelSize: 11 }
          Switch { anchors.verticalCenter: parent.verticalCenter; checked: Notifications.dnd; onToggled: Notifications.setDnd(!Notifications.dnd) }
        }
      }

      Label { visible: Notifications.history.length === 0; text: "Nothing new"; color: Theme.muted }

      Flickable {
        width: parent.width
        height: Math.min(contentHeight, win.height - 140)
        contentHeight: list.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
          id: list
          width: parent.width
          spacing: 8
          Repeater {
            model: Notifications.history
            Card { required property var modelData; notification: modelData; toast: false; width: list.width }
          }
        }
      }

      Button2 { visible: Notifications.history.length > 0; text: "Clear all"; onClicked: Notifications.dismissAll() }
    }
  }
}
