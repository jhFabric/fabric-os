pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// One child for all outputs and subscribing widgets.
Singleton {
  id: root
  signal changed()
  Timer { id: debounce; interval: 400; onTriggered: root.changed() }
  Process {
    id: monitor
    running: true
    command: ["nmcli", "monitor"]
    stdout: SplitParser { onRead: { monitor.retries = 0; debounce.restart() } }
    property int retries: 0
    onExited: if (++retries <= 5) retry.restart()
  }
  Timer { id: retry; interval: 5000; onTriggered: monitor.running = true }
}
