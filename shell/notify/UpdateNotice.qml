import QtQuick
import Quickshell
import Quickshell.Io

// Pending updates (Arch repositories via checkupdates, AUR via yay) as one
// notification instead of a counter in the bar: checked when the session
// starts and after every wake from sleep. With updates, one notification lists
// them and a click on it runs `fabric-update` in a dialog; a later check
// replaces it, and closes it once nothing is pending. Nothing is shown while
// the system is current. (Replaced the bar's update counter on 2026-12-09,
// which went stale between its hourly checks.)
//
// The notification goes over D-Bus to this shell's own notification server
// (gdbus call … Notify), so its id is known at once; its click arrives as the
// server's ActionInvoked signal (gdbus monitor).
Scope {
  id: root

  readonly property string bus: "org.freedesktop.Notifications"
  readonly property string path: "/org/freedesktop/Notifications"

  // Kept across a shell reload: a reload is no new session and gets no new
  // check, and the open notification stays this one's to replace or close.
  PersistentProperties {
    id: kept
    reloadableId: "fabricUpdateNotice"
    property bool checked: false
    property int notificationId: 0
  }
  property int failures: 0

  function check() { if (!checkProc.running) checkProc.running = true }

  // checkupdates exits 0 with updates, 2 without, 1 when it could not check
  // (no network yet after a wake, a busy database): then again in five
  // minutes, at most six times.
  Process {
    id: checkProc
    command: ["bash", "-c", "repo=$(checkupdates 2>/dev/null); rc=$?; "
      + "[ $rc = 1 ] && { echo failed; exit; }; "
      + "{ printf '%s\\n' \"$repo\"; yay -Qua 2>/dev/null; } | grep ."]
    stdout: StdioCollector {
      onStreamFinished: {
        if (text.trim() === "failed") {
          if (++root.failures <= 6) retry.restart()
          return
        }
        root.failures = 0
        root.show(text.split("\n").filter(l => l.trim()).map(l => l.trim().split(/\s+/)[0]))
      }
    }
  }
  Timer { id: retry; interval: 5 * 60 * 1000; onTriggered: root.check() }

  // qs -c fabric ipc call updates check   (a check now, e.g. after updating)
  IpcHandler {
    target: "updates"
    function check(): void { root.check() }
  }

  // After login the network may still be coming up; after a wake, too.
  Timer { id: soon; interval: 30 * 1000; onTriggered: root.check() }
  Component.onCompleted: { if (!kept.checked) { kept.checked = true; soon.restart() } }

  Process {
    running: true
    command: ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1"]
    stdout: SplitParser {
      onRead: (line) => { if (line.includes("PrepareForSleep (false")) soon.restart() }
    }
  }

  // ------------------------------------------------------------ the notice

  function gstr(s) { return JSON.stringify(s) }   // a GVariant string literal

  function show(pkgs) {
    const old = kept.notificationId
    if (pkgs.length === 0) {
      if (old) {
        Quickshell.execDetached(["gdbus", "call", "--session", "--dest", bus, "--object-path", path,
          "--method", bus + ".CloseNotification", String(old)])
        kept.notificationId = 0
      }
      return
    }
    const n = pkgs.length
    const shown = pkgs.slice(0, 8).join(", ")
    const body = shown + (n > 8 ? ` and ${n - 8} more` : "") + "\nClick to update."
    // A new notification rather than replacing the old one in place, so its
    // card shows again; the old one is closed first.
    const close = old
      ? `gdbus call --session --dest ${bus} --object-path ${path} --method ${bus}.CloseNotification ${old} >/dev/null; `
      : ""
    notifyProc.command = ["bash", "-c", close
      + `gdbus call --session --dest ${bus} --object-path ${path} --method ${bus}.Notify `
      + `"$1" 0 system-software-update "$2" "$3" '["default", "Update"]' '{}' 15000`,
      "fabric-update-notice", gstr("Updates"),
      gstr(n === 1 ? "1 update available" : `${n} updates available`), gstr(body)]
    kept.notificationId = 0
    notifyProc.running = true
  }

  // Prints "(uint32 42,)".
  Process {
    id: notifyProc
    stdout: StdioCollector {
      onStreamFinished: {
        const m = text.match(/uint32 (\d+)/)
        kept.notificationId = m ? parseInt(m[1]) : 0
      }
    }
  }

  // "…ActionInvoked (uint32 42, 'default')" and "…NotificationClosed (uint32 42, uint32 2)".
  Process {
    running: true
    command: ["gdbus", "monitor", "--session", "--dest", root.bus]
    stdout: SplitParser {
      onRead: (line) => {
        const m = line.match(/\.(ActionInvoked|NotificationClosed) \(uint32 (\d+),/)
        if (!m || parseInt(m[2]) !== kept.notificationId || kept.notificationId === 0) return
        if (m[1] === "ActionInvoked") Quickshell.execDetached(["fabric-dialog", "fabric-update"])
        kept.notificationId = 0
      }
    }
  }
}
