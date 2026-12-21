import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.widgets
import qs.components

// The top bar on one monitor. What it shows is configuration, not code:
// bar.json next to this file, with the user's ~/.config/fabric/bar.json laid
// over it (BarLayout.qml): a left group, a centred group with the indicators
// hanging off its left, and a right group. Each entry is a BarItem.
PanelWindow {
  id: bar

  required property var modelData
  screen: modelData
  visible: Popups.barVisible

  anchors { top: true; left: true; right: true }
  implicitHeight: Theme.barHeight
  color: Theme.background
  WlrLayershell.namespace: "fabric-bar"
  // While one of its panels is open the bar takes the keyboard, so Escape
  // closes the panel and the arrows and Enter work in it (Popup.key); the
  // popup window itself takes keys too when the compositor focuses it (its
  // body holds focus then, see Popup.qml). Otherwise the bar never takes
  // focus.
  readonly property bool panelOpen: Popups.current !== null && Popups.current.screenName === (screen ? screen.name : "")
  WlrLayershell.keyboardFocus: panelOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
  Item {
    focus: bar.panelOpen
    // Escape asks the panel first (an entry field may take it), else closes.
    Keys.onEscapePressed: (e) => { if (!(Popups.current && Popups.current.key(e))) Popups.close() }
    Keys.onPressed: (e) => { if (Popups.current && Popups.current.key(e)) e.accepted = true }
  }

  Row {
    anchors { left: parent.left; leftMargin: Theme.gap / 2; verticalCenter: parent.verticalCenter }
    Repeater {
      model: BarLayout.left
      BarItem { required property var modelData; spec: modelData; screen: bar.modelData; gap: Theme.gap }
    }
  }

  // Indicators hang off the left of the centred group and grow leftwards, so
  // nothing in the middle moves when one appears (widgets/Indicators.qml).
  Indicators {
    id: indicators
    anchors { right: centre.left; rightMargin: Theme.gap / 4; verticalCenter: parent.verticalCenter }
    lidAwakeCmd: BarLayout.expand(BarLayout.indicators.lidAwake || "")
  }
  // The spot whose hover shows the switched-off indicators: where they appear,
  // plus the active ones. It lives here because hover does not reach a child
  // that sticks out of its widget.
  Item {
    readonly property real reach: indicators.revealed ? 0 : indicators.hiddenWidth
    x: indicators.x - reach
    width: indicators.width + reach + Theme.gap / 2
    height: parent.height
    HoverHandler { onHoveredChanged: indicators.zoneHovered = hovered }
  }

  Row {
    id: centre
    anchors.centerIn: parent
    Repeater {
      model: BarLayout.center
      BarItem { required property var modelData; spec: modelData; screen: bar.modelData; gap: Theme.gap / 2 }
    }
  }

  Row {
    anchors { right: parent.right; rightMargin: Theme.gap * 3 / 4; verticalCenter: parent.verticalCenter }
    Repeater {
      model: BarLayout.right
      BarItem { required property var modelData; spec: modelData; screen: bar.modelData; gap: Theme.gap / 2 }
    }
  }
}
