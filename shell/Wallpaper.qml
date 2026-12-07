import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs

// The desktop background, one per screen, below every window. The picture is
// the file named in ~/.config/fabric/wallpaper (one line, a path; set it with
// `fabric-wallpaper set <image>`), cropped to fill the screen. Without one, or
// while it loads, the palette's background colour shows. The file is watched,
// so a change applies at once.
PanelWindow {
  id: win
  required property var modelData
  screen: modelData

  WlrLayershell.layer: WlrLayer.Background
  WlrLayershell.namespace: "fabric-wallpaper"
  exclusionMode: ExclusionMode.Ignore
  anchors { top: true; bottom: true; left: true; right: true }
  color: Theme.background

  property string path: ""

  FileView {
    path: Quickshell.env("HOME") + "/.config/fabric/wallpaper"
    printErrors: false             // no file is a normal state: no wallpaper
    watchChanges: true
    onFileChanged: reload()
    onLoaded: win.path = text().trim()
    onLoadFailed: win.path = ""
  }

  Image {
    anchors.fill: parent
    source: win.path !== "" ? "file://" + win.path : ""
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    smooth: true
    cache: false
    // Decode at screen size, not at the photo's full size.
    sourceSize { width: win.width * (win.screen ? win.screen.devicePixelRatio : 1); height: win.height * (win.screen ? win.screen.devicePixelRatio : 1) }
    opacity: status === Image.Ready ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 250 } }
  }
}
