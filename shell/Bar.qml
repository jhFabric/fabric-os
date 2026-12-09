import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.widgets
import qs.menu
import qs.components

// The top bar on one monitor, laid out like Jonas's bar on Omarchy
// (requirement 2026-12-07: today's bar is the spec):
//   left    menu icon, workspaces
//   center  indicators, notebook, Obsidian vaults (Menu › Features), todo,
//           clock, weather
//   right   tray, keyboard layout, media, TIDAL, Claude, WireGuard,
//           Bluetooth, displays, audio, network, power
// Widgets still to come are listed in shell/README.md.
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
  // closes the panel. A panel is a popup of the bar and gets no keys itself;
  // otherwise the bar never takes focus.
  readonly property bool panelOpen: Popups.current !== null && Popups.current.screenName === (screen ? screen.name : "")
  WlrLayershell.keyboardFocus: panelOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
  Item {
    focus: bar.panelOpen
    Keys.onEscapePressed: Popups.close()
  }

  readonly property string bin: Quickshell.env("HOME") + "/.local/bin/"

  Row {
    anchors { left: parent.left; leftMargin: Theme.gap; verticalCenter: parent.verticalCenter }
    spacing: Theme.gap

    ScriptButton {
      icon: Qt.resolvedUrl("icons/menu.png")
      recolor: false
      iconScale: 0.7
      tooltip: "Menu — right click: terminal"
      onRight: "uwsm app -- foot"
      onClicked: (button) => { if (button === Qt.LeftButton) Menu.toggle("root") }
    }
    Workspaces { screen: bar.modelData }
  }

  // Indicators hang off the left of the centred group and grow leftwards, so
  // nothing in the middle moves when one appears (widgets/Indicators.qml).
  Indicators {
    id: indicators
    anchors { right: centre.left; rightMargin: centre.spacing; verticalCenter: parent.verticalCenter }
  }
  // The spot whose hover shows the switched-off indicators: where they appear,
  // plus the active ones. It lives here because hover does not reach a child
  // that sticks out of its widget.
  Item {
    readonly property real reach: indicators.revealed ? 0 : indicators.hiddenWidth
    x: indicators.x - reach
    width: indicators.width + reach + centre.spacing
    height: parent.height
    HoverHandler { onHoveredChanged: indicators.zoneHovered = hovered }
  }

  Row {
    id: centre
    anchors.centerIn: parent
    spacing: Theme.gap / 2

    ScriptButton {
      id: notebook
      icon: Qt.resolvedUrl("icons/notebook.png")
      tooltip: Features.obsidian === "notebook" ? "JH-Notebook — right click: vaults" : "JH-Notebook"
      onLeft: bar.bin + "jh-notebook"
      onClicked: (button) => { if (button === Qt.RightButton && Features.obsidian === "notebook") obsidian.toggle() }
    }
    Obsidian { id: obsidian; host: notebook }
    ScriptButton {
      icon: Qt.resolvedUrl("icons/todo.svg")
      tooltip: "Todos — click toggles, right click syncs"
      onLeft: bar.bin + "jh-todo"
      onRight: bar.bin + "jh-todo sync"
    }
    Clock {}
    Weather {}
  }

  Row {
    anchors { right: parent.right; rightMargin: Theme.gap; verticalCenter: parent.verticalCenter }
    spacing: Theme.gap / 2

    Tray {}
    KeyboardLayout {}
    Media {}
    ScriptButton {
      icon: Qt.resolvedUrl("icons/tidal.svg")
      tooltip: "TIDAL — right click quits"
      onLeft: bar.bin + "jh-tidal"
      onRight: "pkill -x -o tidal-hifi"
    }
    Claude {}
    WireGuard {}
    Bluetooth {}
    Displays {}
    Audio {}
    Network {}
    Power {}
  }
}
