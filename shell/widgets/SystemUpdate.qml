import QtQuick
import Quickshell.Io
import qs
import qs.components

// Pending updates (Arch repositories via checkupdates, AUR via yay), checked
// hourly. Hidden while there are none; a click runs the update.
BarButton {
  id: root

  property int count: 0

  visible: count > 0
  text: Theme.glyph(0xF06B0) + " " + count
  tooltip: count + " updates"

  Process {
    id: check
    command: ["bash", "-c", "{ checkupdates 2>/dev/null; yay -Qua 2>/dev/null; } | grep -c ."]
    stdout: StdioCollector { onStreamFinished: root.count = parseInt(text) || 0 }
  }
  Timer { interval: 60 * 60 * 1000; running: true; repeat: true; onTriggered: check.running = true }
  Timer { interval: 60 * 1000; running: true; onTriggered: check.running = true }

  // The update runs in its own window; check again once it has had time.
  Timer { id: recheck; interval: 5 * 60 * 1000; onTriggered: check.running = true }

  onClicked: { Run.cmd("fabric-dialog fabric-update"); recheck.restart() }
}
