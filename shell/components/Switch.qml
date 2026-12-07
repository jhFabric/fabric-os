import QtQuick
import qs

// An on/off switch. Emits toggled(); the owner changes `checked`.
Item {
  id: sw
  property bool checked: false
  signal toggled()

  implicitWidth: 34
  implicitHeight: 18

  Rectangle {
    anchors.fill: parent
    radius: height / 2
    color: sw.checked ? Theme.base0B : Theme.base02
    Rectangle {
      width: parent.height - 4; height: width; radius: width / 2
      y: 2
      x: sw.checked ? parent.width - width - 2 : 2
      color: Theme.foreground
      Behavior on x { NumberAnimation { duration: 120 } }
    }
  }
  MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: sw.toggled() }
}
