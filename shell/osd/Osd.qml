pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import qs

// The on-screen display for the volume, microphone and brightness keys: a
// short bar at the bottom of the focused monitor, gone after 1.2 s. The keys
// run bin/fabric-volume and bin/fabric-brightness, which change the level and
// then call `qs -c fabric ipc call osd level <kind> <percent>`.
//
// Also the media keys: `qs -c fabric ipc call media playPause|next|previous`
// act on the player that last started playing (Players.qml, the same one as
// the bar's media buttons).
Singleton {
  id: osd

  property string kind: "volume"
  property real level: 0
  property bool muted: false
  property bool shown: false

  readonly property PwNode sink: Pipewire.defaultAudioSink
  readonly property PwNode source: Pipewire.defaultAudioSource
  PwObjectTracker { objects: [osd.sink, osd.source] }

  function show(k, percent) {
    kind = k
    if (k === "volume" && sink && sink.audio) { level = sink.audio.volume; muted = sink.audio.muted }
    else if (k === "microphone" && source && source.audio) { level = source.audio.volume; muted = source.audio.muted }
    else { level = percent / 100; muted = false }
    shown = true
    hideTimer.restart()
  }
  Timer { id: hideTimer; interval: 1200; onTriggered: osd.shown = false }

  readonly property string glyph: kind === "brightness" ? Theme.glyph(0xF00E0)
    : kind === "microphone" ? (muted ? Theme.glyph(0xF036D) : Theme.glyph(0xF036C))
    : muted ? Theme.glyph(0xF075F) : level < 0.34 ? Theme.glyph(0xF057F) : level < 0.67 ? Theme.glyph(0xF0580) : Theme.glyph(0xF057E)

  IpcHandler {
    target: "osd"
    // percent is only used for brightness; audio levels are read from PipeWire.
    // Not "show": that name is taken by the qs ipc command line.
    function level(kind: string, percent: int): void { osd.show(kind, percent) }
  }

  IpcHandler {
    target: "media"
    function playPause(): void { Players.playPause() }
    function next(): void { Players.next() }
    function previous(): void { Players.previous() }
  }

  LazyLoader {
    active: osd.shown

    PanelWindow {
      screen: {
        const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        return Quickshell.screens.find(s => s.name === name) || Quickshell.screens[0]
      }
      anchors.bottom: true
      margins.bottom: 80
      exclusionMode: ExclusionMode.Ignore
      implicitWidth: 300
      implicitHeight: 48
      color: "transparent"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "fabric-osd"
      mask: Region {}                       // never takes clicks

      Rectangle {
        anchors.fill: parent
        color: Theme.background
        border.color: Theme.panelBorder
        border.width: Theme.panelBorderWidth

        Text {
          id: icon
          anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
          width: 22
          text: osd.glyph
          color: osd.muted ? Theme.muted : Theme.foreground
          font.family: Theme.fontFamily
          font.pixelSize: 18
        }
        Rectangle {
          anchors { left: icon.right; leftMargin: 10; right: value.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
          height: 6
          color: Theme.base02
          Rectangle {
            width: parent.width * Math.min(1, osd.level); height: parent.height
            color: osd.muted ? Theme.muted : Theme.accent
          }
        }
        Text {
          id: value
          anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
          width: 36
          horizontalAlignment: Text.AlignRight
          text: osd.muted ? "off" : Math.round(osd.level * 100) + "%"
          color: Theme.muted
          font.family: Theme.fontFamily
          font.pixelSize: 13
        }
      }
    }
  }
}
