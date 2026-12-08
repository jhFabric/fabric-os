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

  // checkupdates exits 0 with updates, 2 without, 1 when it could not check
  // (no network, a busy database). A failed check keeps the last count and
  // tries again in five minutes, so the indicator does not vanish meanwhile.
  Process {
    id: check
    command: ["bash", "-c", "repo=$(checkupdates 2>/dev/null); rc=$?; "
      + "[ $rc = 1 ] && { echo failed; exit; }; "
      + "{ printf '%s\\n' \"$repo\"; yay -Qua 2>/dev/null; } | grep -c ."]
    stdout: StdioCollector {
      onStreamFinished: {
        if (text.trim() === "failed") { retry.restart(); return }
        root.count = parseInt(text) || 0
      }
    }
  }
  Timer { id: retry; interval: 5 * 60 * 1000; onTriggered: check.running = true }
  Timer { interval: 60 * 60 * 1000; running: true; repeat: true; onTriggered: check.running = true }
  Timer { interval: 60 * 1000; running: true; onTriggered: check.running = true }

  // The update runs in its own window; check again once it has had time.
  Timer { id: recheck; interval: 5 * 60 * 1000; onTriggered: check.running = true }

  onClicked: { Run.cmd("fabric-dialog fabric-update"); recheck.restart() }
}
