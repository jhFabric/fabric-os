import QtQuick
import qs

// A small text button inside a panel.
Rectangle {
  id: b
  property string text: ""
  property bool active: false
  signal clicked()
  property bool navigable: true
  property bool keyFocus: false
  function activate() { clicked() }

  implicitWidth: t.implicitWidth + 20
  implicitHeight: 26
  color: active ? Theme.base0B : mouse.containsMouse ? Theme.surface : "transparent"
  border.color: keyFocus ? Theme.foreground : active ? Theme.base0B : Theme.base02
  border.width: 1

  Text {
    id: t
    anchors.centerIn: parent
    text: b.text
    color: Theme.foreground
    font.family: Theme.fontFamily
    font.pixelSize: 12
  }
  MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
}
