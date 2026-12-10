import QtQuick
import Quickshell
import qs

// A square icon button in a panel's header (a Nerd Font glyph or a short
// text), on the surface colour, lighter on hover. `tooltip` shows below it
// after a moment's hover.
Rectangle {
  id: ib
  property string glyph: ""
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

  Text {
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
        border.color: Theme.base02
        border.width: 1
        Text {
          id: tip
          anchors.centerIn: parent
          text: ib.tooltip
          color: Theme.foreground
          font.family: Theme.fontFamily
          font.pixelSize: 12
        }
      }
    }
  }
}
