import QtQuick
import Quickshell
import Quickshell.Wayland
import qs

// The desktop background, one per screen, below every window: the current
// picture (Wallpapers.current, chosen in the picker or with fabric-wallpaper),
// cropped to fill the screen. Without one, or while it loads, the palette's
// background colour shows.
PanelWindow {
  id: win
  required property var modelData
  screen: modelData

  WlrLayershell.layer: WlrLayer.Background
  WlrLayershell.namespace: "fabric-wallpaper"
  exclusionMode: ExclusionMode.Ignore
  anchors { top: true; bottom: true; left: true; right: true }
  color: Theme.background

  readonly property string target: Wallpapers.current !== "" ? "file://" + Wallpapers.current : ""
  readonly property size decodeSize: Qt.size(width * (screen ? screen.devicePixelRatio : 1),
                                             height * (screen ? screen.devicePixelRatio : 1))

  // Two layers: the picture on show stays until the next one has decoded,
  // then the next fades in over it, so a switch never flashes the bare colour.
  Image {
    id: shown
    anchors.fill: parent
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    smooth: true
    cache: false
    sourceSize: win.decodeSize
    visible: source !== ""
  }

  Image {
    id: incoming
    anchors.fill: parent
    source: win.target
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    smooth: true
    cache: false
    sourceSize: win.decodeSize
    opacity: 0
    onSourceChanged: { opacity = 0; if (source === "") shown.source = "" }
    onStatusChanged: if (status === Image.Ready) fadeIn.restart()
    NumberAnimation on opacity {
      id: fadeIn
      running: false
      to: 1
      duration: 300
      // Hand the picture to the lower layer, so the next switch fades over it.
      onFinished: { shown.source = incoming.source; incoming.opacity = 0 }
    }
  }
}
