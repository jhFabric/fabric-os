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

  // Two slots that take turns: the picture on show stays until the next one
  // has decoded, then the next fades in over it and the old one is released.
  // Only one picture per screen stays in memory.
  property Image shown: first
  readonly property Image incoming: shown === first ? second : first

  onTargetChanged: load()
  Component.onCompleted: load()

  function load() {
    if (fade.running) { fade.stop(); settle() }
    if (target === "") { first.source = ""; second.source = ""; return }
    incoming.source = shown.source.toString() === Qt.resolvedUrl(target).toString() ? "" : target
  }
  function ready(slot) {
    if (slot !== incoming || slot.status !== Image.Ready || fade.running) return
    slot.opacity = 0
    fade.target = slot
    fade.start()
  }
  function settle() {
    const old = shown
    shown = incoming
    shown.opacity = 1
    old.source = ""
  }

  component Slot: Image {
    anchors.fill: parent
    z: this === win.incoming ? 1 : 0
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    smooth: true
    // Shared: screens of one size hold one decoded picture, not one each.
    // Qt drops it when no slot shows it any more.
    cache: true
    sourceSize: win.decodeSize
    opacity: this === win.shown ? 1 : 0
    onStatusChanged: win.ready(this)
  }
  Slot { id: first }
  Slot { id: second }

  NumberAnimation {
    id: fade
    property: "opacity"
    to: 1
    duration: 300
    onFinished: win.settle()
  }
}
