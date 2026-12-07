import QtQuick
import qs

// A square icon button in a panel's header (a Nerd Font glyph or a short
// text), on the surface colour, lighter on hover.
Rectangle {
  id: ib
  property string glyph: ""
  signal clicked()

  implicitWidth: 28
  implicitHeight: 28
  color: mouse.pressed ? Theme.pressed : mouse.containsMouse ? Theme.hover : Theme.surface

  Text {
    anchors.centerIn: parent
    text: ib.glyph
    color: Theme.foreground
    font.family: Theme.fontFamily
    font.pixelSize: 14
  }
  MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ib.clicked() }
}
