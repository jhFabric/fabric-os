import QtQuick
import qs.components

// An icon that runs a script: the bar handles for the notebook, the todo pad
// and TIDAL. The scripts (jh-desktop-kit, ~/.local/bin) decide what a click
// does, so the button and the matching key binding can never drift apart.
BarButton {
  property string onLeft: ""
  property string onRight: ""

  onClicked: (button) => {
    if (button === Qt.LeftButton && onLeft !== "") Run.cmd(onLeft)
    else if (button === Qt.RightButton && onRight !== "") Run.cmd(onRight)
  }
}
