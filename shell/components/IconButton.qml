import QtQuick
import QtQuick.Effects
import Quickshell
import qs

// A square icon button in a panel's header (a Nerd Font glyph or a short
// text, or `image`: an SVG drawn in the text colour, e.g. a brand logo), on
// the surface colour, lighter on hover. `tooltip` shows below it
// after a moment's hover.
Rectangle {
  id: ib
  property string glyph: ""
  property url image: ""
  property string tooltip: ""
  signal clicked()
  property bool navigable: true
  property bool keyFocus: false
  function activate() { clicked() }

  implicitWidth: 28
  implicitHeight: 28
  // It rests on the surface colour already, so the key cursor takes the
  // next step up.
  color: mouse.pressed || keyFocus ? Theme.pressed : mouse.containsMouse ? Theme.hover : Theme.surface

  Image {
    id: img
    visible: false
    anchors.centerIn: parent
    width: 15; height: 15
    source: ib.image
    sourceSize.width: Math.round(15 * Screen.devicePixelRatio)
    sourceSize.height: Math.round(15 * Screen.devicePixelRatio)
    fillMode: Image.PreserveAspectFit
    layer.enabled: true
  }
  MultiEffect {
    visible: ib.image != "" && img.status === Image.Ready
    anchors.fill: img
    source: img
    colorization: 1.0
    colorizationColor: Theme.foreground
    brightness: 1.0
  }
  Text {
    visible: ib.image == "" || img.status !== Image.Ready
    anchors.centerIn: parent
    text: ib.glyph
    color: Theme.foreground
    font.family: Theme.fontFamily
    font.pixelSize: 14
  }
  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: ib.clicked()
    onContainsMouseChanged: {
      if (containsMouse) tipDelay.restart()
      else { tipDelay.stop(); ib.tipShown = false }
    }
    onPressed: { tipDelay.stop(); ib.tipShown = false }
  }

  property bool tipShown: false
  Timer { id: tipDelay; interval: 500; onTriggered: ib.tipShown = true }

  LazyLoader {
    active: ib.tipShown && ib.tooltip !== ""

    PopupWindow {
      anchor.item: ib
      anchor.rect.width: ib.width
      anchor.rect.height: ib.height + 4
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
          text: ib.tooltip
          color: Theme.foreground
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSize
        }
      }
    }
  }
}
