import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import qs
import qs.components
import qs.wallpaper

// Lock screen and idle (Jonas, 2026-12-07: helios's values). After 300 s
// without input the session locks, after 3600 s the screens switch off
// (DPMS; any key or mouse move switches them on). Apps that inhibit idle
// (video in a browser, wayland-pipewire-idle-inhibit while audio plays) and
// Stay awake (a logind idle inhibitor, `fabric-toggle stay-awake`) hold both
// off. SUPER+CTRL+I switches the idle lock off and on for this session.
//
// The lock is Wayland's session lock: every screen gets a lock surface with
// the wallpaper, the time and a password field; the password is checked by
// PAM with pam/fabric-lock from this directory. If the shell dies while
// locked, Hyprland keeps the screens locked.
//
//   qs -c fabric ipc call lock lock        lock now (SUPER+CTRL+L, the menu,
//                                          fabric-lock-on-sleep)
//   qs -c fabric ipc call lock isLocked    true | false
//   qs -c fabric ipc call lock toggleIdle  idle lock off / on
//
// FABRIC_IDLE_LOCK_SECONDS and FABRIC_IDLE_DPMS_SECONDS override the
// timeouts (for tests).
Scope {
  id: root

  readonly property int lockAfter: Number(Quickshell.env("FABRIC_IDLE_LOCK_SECONDS")) || 300
  readonly property int screensOffAfter: Number(Quickshell.env("FABRIC_IDLE_DPMS_SECONDS")) || 3600
  property bool idleLock: true

  property string error: ""
  property bool busy: false
  property string pending: ""
  property bool screensOff: false

  function lock() {
    if (sessionLock.locked) return
    error = ""
    busy = false
    sessionLock.locked = true
  }

  function submit(text) {
    if (busy || text === "") return
    error = ""
    busy = true
    pending = text
    if (!pam.start()) { busy = false; pending = ""; error = "Could not start the password check" }
  }

  function notify(title, body) {
    note.command = ["notify-send", "-a", "Lock", "-u", "low", title, body]
    note.running = true
  }
  Process { id: note }

  function screens(on) {
    screensOff = !on
    dpms.command = ["hyprctl", "dispatch", "hl.dsp.dpms({ action = \"" + (on ? "on" : "off") + "\" })"]
    dpms.running = true
  }
  Process { id: dpms }

  WlSessionLock {
    id: sessionLock
    locked: false

    WlSessionLockSurface {
      id: surface
      color: Theme.background

      Image {
        anchors.fill: parent
        source: Wallpapers.current !== "" ? "file://" + Wallpapers.current : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize: Qt.size(surface.width, surface.height)
      }
      Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.55) }

      SystemClock { id: clock; precision: SystemClock.Minutes }

      Column {
        anchors.centerIn: parent
        spacing: 14
        width: 360

        Label {
          anchors.horizontalCenter: parent.horizontalCenter
          text: Qt.formatTime(clock.date, "HH:mm")
          font.pixelSize: 72
          font.bold: true
        }
        Label {
          anchors.horizontalCenter: parent.horizontalCenter
          text: Qt.formatDate(clock.date, "dddd, d MMMM")
          color: Theme.muted
          font.pixelSize: 16
        }
        Item { width: 1; height: 18 }
        Field {
          id: pass
          placeholder: root.busy ? "Checking…" : "Password"
          enabled: !root.busy
          input.echoMode: TextInput.Password
          height: 36
          fontSize: 15
          Component.onCompleted: takeFocus()
          onEnabledChanged: if (enabled) takeFocus()
          onAccepted: { const t = text; text = ""; root.submit(t) }
          onKey: (e) => { if (e.key === Qt.Key_Escape) { text = ""; e.accepted = true } }
        }
        Label {
          anchors.horizontalCenter: parent.horizontalCenter
          text: root.error !== "" ? root.error : Theme.glyph(0xF033E) + "  Locked"
          color: root.error !== "" ? Theme.base08 : Theme.muted
          font.pixelSize: 12
        }
      }
      // A click anywhere gives the field the keyboard back.
      MouseArea { anchors.fill: parent; z: -1; onClicked: pass.takeFocus() }
    }
  }

  PamContext {
    id: pam
    configDirectory: Quickshell.shellDir + "/lock/pam"
    config: "fabric-lock"
    user: Quickshell.env("USER")
    onResponseRequiredChanged: {
      if (responseRequired && root.pending !== "") {
        respond(root.pending)
        root.pending = ""
      }
    }
    onCompleted: (result) => {
      root.busy = false
      root.pending = ""
      if (result === PamResult.Success) {
        root.error = ""
        sessionLock.locked = false
      } else {
        root.error = "Wrong password"
      }
    }
    onError: (err) => {
      root.busy = false
      root.pending = ""
      root.error = "Password check failed"
    }
  }

  // Idle: on going idle, ask logind whether Stay awake (or another idle
  // inhibitor) holds it off, then act.
  property string idleAction: ""
  Process {
    id: inhibited
    command: ["busctl", "get-property", "org.freedesktop.login1", "/org/freedesktop/login1",
              "org.freedesktop.login1.Manager", "BlockInhibited"]
    stdout: StdioCollector {
      onStreamFinished: {
        if (/idle/.test(text)) return
        if (root.idleAction === "lock" && lockIdle.isIdle) root.lock()
        if (root.idleAction === "off" && offIdle.isIdle) root.screens(false)
      }
    }
  }
  function onIdle(action) {
    idleAction = action
    inhibited.running = false
    inhibited.running = true
  }

  IdleMonitor {
    id: lockIdle
    enabled: root.idleLock
    timeout: root.lockAfter
    respectInhibitors: true
    onIsIdleChanged: if (isIdle) root.onIdle("lock")
  }
  IdleMonitor {
    id: offIdle
    timeout: root.screensOffAfter
    respectInhibitors: true
    onIsIdleChanged: {
      if (isIdle) root.onIdle("off")
      else if (root.screensOff) root.screens(true)
    }
  }

  IpcHandler {
    target: "lock"
    function lock(): void { root.lock() }
    function isLocked(): string { return sessionLock.locked ? "true" : "false" }
    function toggleIdle(): void {
      root.idleLock = !root.idleLock
      root.notify(root.idleLock ? "Idle lock on" : "Idle lock off",
                  root.idleLock ? "Locks after " + Math.round(root.lockAfter / 60) + " min without input"
                                : "Until you switch it on again or log out")
    }
  }
}
