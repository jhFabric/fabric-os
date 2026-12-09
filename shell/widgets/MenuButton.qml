import QtQuick
import qs.menu

// The menu icon at the bar's left end: left click opens Fabric's menu, right
// click `onRight` (a terminal by default).
ScriptButton {
  icon: Qt.resolvedUrl("../icons/menu.png")
  recolor: false
  iconScale: 0.7
  tooltip: "Menu — right click: terminal"
  onRight: "uwsm app -- foot"
  onClicked: (button) => { if (button === Qt.LeftButton) Menu.toggle("root") }
}
