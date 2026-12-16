pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The shell's one clock, to the minute: the bar's clock and calendar and the
// lock screen read `Time.date`.
//
// Quickshell's SystemClock waits for the next minute on a monotonic timer,
// which stands still while the machine sleeps and does not see the wall
// clock being set. After a wake, an NTP step or a new time zone it would show
// the old time for up to a minute, on the lock screen exactly when it is
// looked at. The user timer fabric-clock-resync.timer
// (system/systemd-user/) fires on every such jump and calls
// `qs -c fabric ipc call clock resync`, which starts the clock afresh.
Singleton {
  id: time

  readonly property date date: clock.date

  SystemClock { id: clock; precision: SystemClock.Minutes }

  // Switching the clock off and on reads the wall clock now and schedules
  // the next minute from it.
  function resync(): void {
    clock.enabled = false
    clock.enabled = true
  }

  IpcHandler {
    target: "clock"
    function resync(): void { time.resync() }
  }
}
