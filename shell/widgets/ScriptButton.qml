import QtQuick
import qs.components

// An icon that runs a command per click: bar.json's {"type": "button"}
// entries. The command decides what a click does, so a button and a key
// binding that run the same command can never drift apart.
BarButton {
  property string onLeft: ""
  property string onRight: ""

  onClicked: (button) => {
    if (button === Qt.LeftButton && onLeft !== "") Run.cmd(onLeft)
    else if (button === Qt.RightButton && onRight !== "") Run.cmd(onRight)
  }
}
