import QtQuick
import QtQuick.Effects
import qs

// One clickable slot in the bar: an icon (recoloured to the bar foreground,
// so any single-colour SVG/PNG follows the palette) or a text label.
// Emits clicked(button) with Qt.LeftButton / RightButton / MiddleButton.
Item {
  id: root

  property url icon: ""
  property bool recolor: true        // false keeps a multi-colour icon as is
  property real iconScale: 0.55      // icon size as a fraction of the bar
  property string text: ""
  property color textColor: Theme.foreground
  property string tooltip: ""
  property bool active: false        // drawn as pressed, e.g. an open panel

  signal clicked(int button)
  signal scrolled(int steps)

  readonly property real iconBox: Math.round(Theme.barHeight * iconScale)

  implicitHeight: Theme.barHeight
  implicitWidth: icon != "" ? Theme.barHeight : label.implicitWidth + 2 * Theme.gap

  Rectangle {
    anchors.fill: parent
    anchors.margins: 2
    radius: Theme.radius
    color: mouse.pressed || root.active ? Theme.pressed
         : mouse.containsMouse ? Theme.hover : "transparent"
  }

  Image {
    id: image
    visible: root.icon != "" && !root.recolor
    anchors.centerIn: parent
    width: root.iconBox
    height: root.iconBox
    source: root.icon
    fillMode: Image.PreserveAspectFit
    sourceSize.width: Math.round(root.iconBox * 2)
    sourceSize.height: Math.round(root.iconBox * 2)
    smooth: true
    layer.enabled: root.recolor
  }

  MultiEffect {
    visible: root.icon != "" && root.recolor
    anchors.fill: image
    source: image
    colorization: 1.0
    colorizationColor: root.textColor
    brightness: 1.0
  }

  Text {
    id: label
    visible: root.icon == ""
    anchors.centerIn: parent
    text: root.text
    color: root.textColor
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    cursorShape: Qt.PointingHandCursor
    onClicked: (e) => root.clicked(e.button)
    onWheel: (e) => {
      const steps = e.angleDelta.y > 0 ? -1 : e.angleDelta.y < 0 ? 1 : 0
      if (steps !== 0) root.scrolled(steps)
    }
  }
}
