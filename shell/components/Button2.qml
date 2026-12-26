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
  color: active ? Theme.active : mouse.containsMouse || keyFocus ? Theme.hover : "transparent"
  border.color: active ? Theme.active : Theme.border
  border.width: 1

  Text {
    id: t
    anchors.centerIn: parent
    text: b.text
    color: Theme.foreground
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
  }
  MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
}
