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
//   fabric-ipc lock lock        lock now (SUPER+SHIFT+L, the menu); without
//                               a shell the request waits for the next one
//   fabric-ipc lock isLocked    true | false
//   fabric-ipc lock toggleIdle  idle lock off / on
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

  // Authentication cannot tear down coverage between confirmation and sleep.
  property bool sleepPending: false
  property bool passwordValid: false
  property bool fingerValid: false
  property bool requested: false
  property bool failed: false
  // A restart was accepted and this process is about to exit.
  property bool restarting: false
  function stateName() {
    if (restarting) return "unknown"
    if (sessionLock.locked && sessionLock.secure) return "secure"
    if (failed) return "failed"
    if (requested || sessionLock.locked) return "requested"
    return sessionLock.secure ? "unknown" : "unlocked"
  }
  Timer {
    id: confirmation
    interval: 6000
    onTriggered: if (!sessionLock.secure) {
      root.failed = true
      console.warn("Fabric lock coverage unconfirmed")
    }
  }
  // Recover input after an aborted transition or a lost watcher. This timer
  // never acknowledges a lock or unlocks a session.
  Timer {
    id: recovery
    interval: 24000
    onTriggered: root.checkSleep()
  }
  property int sleepRequest: 0
  function checkSleep() {
    if (sleepCheck.running) return
    sleepCheck.request = sleepRequest
    sleepCheck.running = true
  }
  Process {
    id: sleepCheck
    property int request: 0   // an answer from before a newer request says nothing about it
    command: ["timeout", "2", "flock", "-n", Quickshell.env("XDG_RUNTIME_DIR") + "/fabric-sleep.lock",
              "busctl", "get-property", "org.freedesktop.login1", "/org/freedesktop/login1",
              "org.freedesktop.login1.Manager", "PreparingForSleep"]
    stdout: StdioCollector {
      onStreamFinished: if (root.sleepPending && sleepCheck.request === root.sleepRequest && text.trim() === "b false") root.woke()
    }
  }
  Component.onCompleted: {
    if (Quickshell.env("FABRIC_RECOVER_LOCK") === "1") lock()
  }

  function lock() {
    if (restarting) {
      // A lock taken now would lose its client at once. The successor reads
      // this marker (libexec/fabric-shell-session) and locks as it starts.
      handover.setText(Date.now() + "\n")   // an unchanged text would write nothing
      return
    }
    if (sessionLock.locked) return
    error = ""
    busy = false
    requested = true
    failed = false
    confirmation.restart()
    sessionLock.locked = true
    fingerCheck.running = false
    fingerCheck.running = true
  }

  // Written before setText returns: a helper process could be killed with the
  // service before it gets there.
  FileView {
    id: handover
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/fabric-recover-" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
    preload: false
    blockWrites: true
    printErrors: false
    onSaveFailed: console.warn("Fabric lock request could not be handed over")
  }

  function unlocked() {
    error = ""
    pending = ""
    if (sleepPending || !sessionLock.secure) return
    passwordValid = false
    fingerValid = false
    requested = false
    failed = false
    confirmation.stop()
    sessionLock.locked = false
    fingerprint = false
    fingerRestart.stop()
    if (fprint.active) fprint.abort()
    if (pam.active) pam.abort()
    Quickshell.execDetached(["uwsm", "app", "--", "fabric-shell-restart", "--pending"])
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
    if (sleepPending || !fingerprint || !sessionLock.locked || fprint.active || fingerWake.running) return
    fingerValid = true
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
    recovery.stop()
    sleepPending = false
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
    if (sleepPending) { if (!recovery.running) checkSleep(); return }
    if (busy || pam.active || text === "") return
    passwordValid = true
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
    dpms.command = ["fabric-hyprctl", "dispatch", "hl.dsp.dpms({ action = \"" + (on ? "on" : "off") + "\" })"]
    dpms.running = true
  }
  Process { id: dpms }

  WlSessionLock {
    id: sessionLock
    onSecureStateChanged: {
      if (secure) {
        root.failed = false
        confirmation.stop()
        api.confirmed()
      }
    }
    onLockStateChanged: if (!locked && root.requested) root.failed = true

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
      Rectangle { anchors.fill: parent; color: Theme.scrim }

      Column {
        anchors.centerIn: parent
        spacing: 14
        width: 360

        Label {
          anchors.horizontalCenter: parent.horizontalCenter
          text: Qt.formatTime(Time.date, "HH:mm")
          font.pixelSize: 72
          font.bold: true
        }
        Label {
          anchors.horizontalCenter: parent.horizontalCenter
          text: Qt.formatDate(Time.date, "dddd, d MMMM")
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
          // Hyprland passes its own shortcuts on while locked: the lock key would type an L.
          onKey: (e) => {
            if (e.modifiers & Qt.MetaModifier) e.accepted = true
            else if (e.key === Qt.Key_Escape) { text = ""; e.accepted = true }
          }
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
          color: root.error !== "" ? Theme.danger : Theme.muted
          font.pixelSize: Theme.fontSize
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
      if (!root.passwordValid) return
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
      if (!root.fingerValid) return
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
    command: ["timeout", "2", "busctl", "get-property", "org.freedesktop.login1", "/org/freedesktop/login1",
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
    id: api
    target: "lock"
    signal confirmed()
    function state(): string { return root.stateName() }
    function request(): string { root.lock(); return root.stateName() }
    function held(): string { return root.sleepPending ? root.stateName() : "unknown" }
    function prepareSleep(): string {
      root.passwordValid = false
      root.fingerValid = false
      root.pending = ""
      root.busy = false
      if (pam.active) pam.abort()
      if (fprint.active) fprint.abort()
      fingerRestart.stop()
      root.sleepPending = true
      root.sleepRequest++
      recovery.restart()
      root.lock()
      return root.stateName()
    }
    function health(pid: string): string {
      return String(Quickshell.processId) === pid && ["unlocked", "secure"].includes(root.stateName()) ? "ready" : "unknown"
    }
    function restart(pid: string): string {
      // Check and quit in the same event. Never authorize a later external kill.
      if (root.restarting || String(Quickshell.processId) !== pid || root.sleepPending || root.stateName() !== "unlocked")
        return "deferred"
      root.restarting = true
      Qt.exit(75)
      return "accepted"
    }
    function lock(): void { root.lock() }
    // An exiting shell holds no lock, whatever it was asked for.
    function isLocked(): string { return root.restarting || root.stateName() === "unlocked" ? "false" : "true" }
    function woke(): void { root.woke() }
    function toggleIdle(): void {
      root.idleLock = !root.idleLock
      root.notify(root.idleLock ? "Idle lock on" : "Idle lock off",
                  root.idleLock ? "Locks after " + Math.round(root.lockAfter / 60) + " min without input"
                                : "Until you switch it on again or log out")
    }
  }
}
