import QtQuick
import QtQuick.Effects
import Quickshell
import qs

// One clickable slot in the bar: an icon (recoloured to the bar foreground,
// so any single-colour SVG/PNG follows the palette) or a text label.
// Emits clicked(button) with Qt.LeftButton / RightButton / MiddleButton.
Item {
  id: root

  property url icon: ""
  property bool recolor: true        // false keeps a multi-colour icon as is
  property real iconScale: 0.55      // icon size as a fraction of the bar
  property int fontSize: Theme.fontSize  // glyph size of a text label
  property string text: ""
  property color textColor: Theme.foreground
  property string tooltip: ""
  property bool active: false        // drawn as pressed, e.g. an open panel
  readonly property bool hovered: mouse.containsMouse
  // Inside a panel (the calendar's month arrows) it takes the key cursor;
  // the bar's own buttons are never in a panel's list.
  property bool navigable: true
  property bool keyFocus: false
  function activate() { clicked(Qt.LeftButton) }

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
         : mouse.containsMouse || root.keyFocus ? Theme.hover : "transparent"
  }

  Image {
    id: image
    visible: root.icon != "" && !root.recolor
    anchors.centerIn: parent
    width: root.iconBox
    height: root.iconBox
    source: root.icon
    fillMode: Image.PreserveAspectFit
    // Rasterised at the screen's own pixel size: a larger raster scaled down
    // blurs the fine gaps of an icon like the notebook's (Obsidian) facets.
    sourceSize.width: Math.round(root.iconBox * Screen.devicePixelRatio)
    sourceSize.height: Math.round(root.iconBox * Screen.devicePixelRatio)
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
    font.pixelSize: root.fontSize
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
    onContainsMouseChanged: {
      if (containsMouse) tipDelay.restart()
      else { tipDelay.stop(); root.tipShown = false }
    }
    onPressed: { tipDelay.stop(); root.tipShown = false }
  }

  // Tooltip: under the button after a moment's hover, never over an open panel.
  property bool tipShown: false
  Timer { id: tipDelay; interval: 600; onTriggered: root.tipShown = true }

  LazyLoader {
    active: root.tipShown && root.tooltip !== "" && Popups.current === null

    PopupWindow {
      anchor.item: root
      anchor.rect.width: root.width
      anchor.rect.height: root.height + 4
      anchor.edges: Edges.Bottom
      anchor.gravity: Edges.Bottom
      anchor.adjustment: PopupAdjustment.Slide
      implicitWidth: tip.implicitWidth + 16
      implicitHeight: tip.implicitHeight + 10
      visible: true
      color: "transparent"

      Rectangle {
        anchors.fill: parent
        color: Theme.surface
        border.color: Theme.border
        border.width: 1
        Text {
          id: tip
          anchors.centerIn: parent
          text: root.tooltip
          color: Theme.foreground
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSize
        }
      }
    }
  }
}
