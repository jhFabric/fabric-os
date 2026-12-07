import QtQuick
import Quickshell.Io
import qs
import qs.components

// Small icons that appear only while a desktop state is on: screen recording,
// night light, stay awake. A click switches the state off (recording: stops
// and saves it). Switching on happens in the menu (Toggle) or by key.
// Do-not-disturb joins once Fabric OS has its own notifications.
Row {
  id: root

  property bool recording: false
  property bool nightlight: false
  property bool stayAwake: false

  Process {
    id: probe
    command: ["bash", "-c", "pgrep -x gpu-screen-recorder >/dev/null && echo recording on; fabric-toggle status"]
    stdout: StdioCollector {
      onStreamFinished: {
        root.recording = /recording on/.test(text)
        root.nightlight = /nightlight on/.test(text)
        root.stayAwake = /stay-awake on/.test(text)
      }
    }
  }
  Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true; onTriggered: probe.running = true }

  function after(cmd) { Run.cmd(cmd); Qt.callLater(() => probe.running = true) }

  BarButton {
    visible: root.recording
    text: Theme.glyph(0xF044A)          // record
    textColor: Theme.base08
    onClicked: root.after("pkill -INT -x gpu-screen-recorder")
  }
  BarButton {
    visible: root.nightlight
    text: Theme.glyph(0xF0594)          // moon
    onClicked: root.after("fabric-toggle nightlight off")
  }
  BarButton {
    visible: root.stayAwake
    text: Theme.glyph(0xF0176)          // coffee
    onClicked: root.after("fabric-toggle stay-awake off")
  }
}
