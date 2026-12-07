import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs
import qs.components

// Output volume. Wheel: ±5 %, middle click: mute, left click: the panel with
// output and microphone volume and the devices to switch between.
BarButton {
  id: root

  readonly property PwNode sink: Pipewire.defaultAudioSink
  readonly property PwNode source: Pipewire.defaultAudioSource
  readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
  readonly property var sources: Pipewire.nodes.values.filter(n => !n.isSink && !n.isStream && n.audio
                                                                 && !(n.name || "").endsWith(".monitor"))

  PwObjectTracker { objects: [root.sink, root.source].concat(root.sinks).concat(root.sources) }

  readonly property real volume: sink && sink.audio ? sink.audio.volume : 0
  readonly property bool muted: sink && sink.audio ? sink.audio.muted : true
  readonly property bool headphones: sink !== null && /head|mv7|airpod|buds/i.test(name(sink))

  function name(n) { return n ? (n.description || n.nickname || n.name || "") : "" }
  function setVolume(v) { if (sink && sink.audio) { sink.audio.muted = false; sink.audio.volume = Math.max(0, Math.min(1, v)) } }

  text: muted ? Theme.glyph(0xF075F)
      : headphones ? Theme.glyph(0xF02CB)
      : volume < 0.34 ? Theme.glyph(0xF057F) : volume < 0.67 ? Theme.glyph(0xF0580) : Theme.glyph(0xF057E)
  textColor: muted ? Theme.muted : Theme.foreground
  active: popup.opened

  onClicked: (button) => {
    if (button === Qt.LeftButton) popup.toggle()
    else if (button === Qt.MiddleButton && sink && sink.audio) sink.audio.muted = !sink.audio.muted
  }
  onScrolled: (steps) => setVolume(volume - steps * 0.05)

  Popup {
    id: popup
    owner: root
    name: "audio"
    contentWidth: 300

    Column {
      width: parent.width
      spacing: 4

      Heading { text: "Output · " + Math.round(root.volume * 100) + "%" + (root.muted ? " · muted" : "") }
      Row {
        width: parent.width
        spacing: 8
        BarButton {
          text: root.muted ? Theme.glyph(0xF075F) : Theme.glyph(0xF057E)
          onClicked: if (root.sink && root.sink.audio) root.sink.audio.muted = !root.sink.audio.muted
        }
        Slider {
          width: parent.width - 42
          anchors.verticalCenter: parent.verticalCenter
          value: root.volume
          onMoved: (v) => root.setVolume(v)
        }
      }
      Repeater {
        model: root.sinks
        Row2 {
          required property var modelData
          icon: Theme.glyph(0xF04C3)
          text: root.name(modelData)
          active: modelData === root.sink
          onClicked: Pipewire.preferredDefaultAudioSink = modelData
        }
      }

      Heading {
        text: "Microphone" + (root.source && root.source.audio
              ? " · " + Math.round(root.source.audio.volume * 100) + "%" + (root.source.audio.muted ? " · muted" : "") : "")
        visible: root.sources.length > 0
      }
      Row {
        visible: root.source !== null
        width: parent.width
        spacing: 8
        BarButton {
          text: root.source && root.source.audio && root.source.audio.muted ? Theme.glyph(0xF036D) : Theme.glyph(0xF036C)
          onClicked: if (root.source && root.source.audio) root.source.audio.muted = !root.source.audio.muted
        }
        Slider {
          width: parent.width - 42
          anchors.verticalCenter: parent.verticalCenter
          value: root.source && root.source.audio ? root.source.audio.volume : 0
          onMoved: (v) => { if (root.source && root.source.audio) root.source.audio.volume = v }
        }
      }
      Repeater {
        model: root.sources
        Row2 {
          required property var modelData
          icon: Theme.glyph(0xF036C)
          text: root.name(modelData)
          active: modelData === root.source
          onClicked: Pipewire.preferredDefaultAudioSource = modelData
        }
      }
    }
  }
}
