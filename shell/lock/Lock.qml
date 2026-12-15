import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import qs
import qs.components
import qs.wallpaper

// Lock screen and idle. After 300 s
// without input the session locks, after 3600 s the screens switch off
// (DPMS; any key or mouse move switches them on). Apps that inhibit idle
// (video in a browser, wayland-pipewire-idle-inhibit while audio plays) and
// Stay awake (a logind idle inhibitor, `fabric-toggle stay-awake`) hold both
// off. Menu › Toggles switches the idle lock off and on for this session.
//
// The lock is Wayland's session lock: every screen gets a lock surface with
// the wallpaper, the time and a password field; the password is checked by
// PAM with pam/fabric-lock from this directory. When Setup › Security ›
// Fingerprint is on (`fabric-security is fingerprint`), a second check with
// pam/fabric-lock-fingerprint runs beside it: a known finger on the reader
// unlocks as well, whichever comes first. If the shell dies while locked,
// Hyprland keeps the screens locked; so fabric-shell-restart defers a restart
// asked for while locked, and the unlock runs it (`--pending`).
//
//   qs -c fabric ipc call lock lock        lock now (SUPER+SHIFT+L, the menu,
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
    fingerCheck.running = false
    fingerCheck.running = true
  }

  function unlocked() {
    error = ""
    sessionLock.locked = false
    fingerprint = false
    fingerRestart.stop()
    if (fprint.active) fprint.abort()
    if (pam.active) pam.abort()
    Quickshell.execDetached(["fabric-shell-restart", "--pending"])
  }

  // Fingerprint: on when fabric-security set it up (pam_fprintd in sudo's
  // PAM file); then one try at a time, started again after each result.
  property bool fingerprint: false
  property int fingerFastFails: 0
  property double fingerStartedAt: 0
  Process {
    id: fingerCheck
    command: ["fabric-security", "is", "fingerprint"]
    onExited: (code) => {
      root.fingerprint = code === 0 && sessionLock.locked
      root.fingerFastFails = 0
      if (root.fingerprint) root.startFinger()
    }
  }
  function startFinger() {
    if (!fingerprint || !sessionLock.locked || fprint.active || fingerWake.running) return
    fingerStartedAt = Date.now()
    if (!fprint.start()) fingerprint = false
  }
  Timer { id: fingerRestart; interval: 800; onTriggered: root.startFinger() }

  // After a wake from sleep (fabric-lock-on-sleep calls `lock woke`): a USB
  // reader drops off the bus and comes back as a new device, so the run that
  // was waiting before the sleep fails ("Failed to match") and the next ones
  // fail at once, which switched the finger off for this lock. Stop that run,
  // give the reader a few seconds, then check and start afresh.
  function woke() {
    if (!sessionLock.locked) return
    fingerRestart.stop()
    fingerWake.restart()
    if (fprint.active) fprint.abort()
    error = ""
  }
  Timer {
    id: fingerWake
    interval: 3000
    onTriggered: { root.error = ""; fingerCheck.running = false; fingerCheck.running = true }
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
          // The dots are drawn below, spaced apart (Qt's own password echo
          // sets them edge to edge and takes no letter spacing); the typed
          // text and its caret stay invisible.
          input.color: "transparent"
          input.cursorDelegate: Item {}
          height: 36
          fontSize: 15
          Component.onCompleted: takeFocus()
          onEnabledChanged: if (enabled) takeFocus()
          onAccepted: { const t = text; text = ""; root.submit(t) }
          onKey: (e) => { if (e.key === Qt.Key_Escape) { text = ""; e.accepted = true } }
          Row {
            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
            spacing: 9
            Repeater {
              model: Math.min(pass.text.length, Math.floor((pass.width - 24) / 17))
              Rectangle { width: 8; height: 8; radius: 4; color: Theme.foreground }
            }
          }
        }
        Label {
          anchors.horizontalCenter: parent.horizontalCenter
          text: root.error !== "" ? root.error
              : Theme.glyph(0xF033E) + "  Locked" + (root.fingerprint ? "  ·  " + Theme.glyph(0xF0237) + "  or use your finger" : "")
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
        root.unlocked()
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

  PamContext {
    id: fprint
    configDirectory: Quickshell.shellDir + "/lock/pam"
    config: "fabric-lock-fingerprint"
    user: Quickshell.env("USER")
    onPamMessage: {
      // pam_fprintd's own words: "Place your finger…", "Failed to match…"
      if (messageIsError && sessionLock.locked && !root.busy && !fingerWake.running) root.error = message
    }
    onCompleted: (result) => {
      if (result === PamResult.Success) { root.unlocked(); return }
      if (!sessionLock.locked || fingerWake.running) return
      // A run that ends at once (no reader, fprintd gone) more than a few
      // times in a row means no fingerprint this time; the password stays.
      root.fingerFastFails = Date.now() - root.fingerStartedAt < 1500 ? root.fingerFastFails + 1 : 0
      if (root.fingerFastFails >= 3) { root.fingerprint = false; return }
      fingerRestart.restart()
    }
    onError: (err) => {
      if (!sessionLock.locked || fingerWake.running) return
      root.fingerFastFails++
      if (root.fingerFastFails >= 3) { root.fingerprint = false; return }
      fingerRestart.restart()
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
    function woke(): void { root.woke() }
    function toggleIdle(): void {
      root.idleLock = !root.idleLock
      root.notify(root.idleLock ? "Idle lock on" : "Idle lock off",
                  root.idleLock ? "Locks after " + Math.round(root.lockAfter / 60) + " min without input"
                                : "Until you switch it on again or log out")
    }
  }
}
