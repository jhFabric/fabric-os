//@ pragma UseQApplication
// NVIDIA driver bug (seen on 615.78.08 and 620.85.02): after a resume from
// suspend, explicit sync can wedge the shell inside the driver (kernel:
// "Failed to register auto-value-update on pre-wait value for sync FD
// semaphore surface"), and bar, menu and lock freeze after unlock. Reports:
// NVIDIA/egl-wayland2#66, NVIDIA/open-gpu-kernel-modules#1586,
// omacom/omarchy#19125; the workaround follows omacom/omarchy#18171.
// DefaultEnv affects this process only, after Quickshell has saved the
// environment it hands to programs it starts (they keep explicit sync); a
// value set in the session wins, and only NVIDIA's EGL driver reads it.
// Remove this line and tests/nvidia-resume.py once a driver release fixes
// the semaphore bug (see the issues above).
//@ pragma DefaultEnv __NV_DISABLE_EXPLICIT_SYNC=1
// About ten minutes after a start NVIDIA's driver moves textures the shell
// still shows from graphics memory into RAM (thread CPMMListener): 90 MB more
// RAM for 36 MB of graphics memory, measured on 620.85.02 with two screens.
// 0 keeps the thread from starting. NVIDIA does not document the setting, an
// update may drop it: the thread's name in /proc/PID/task/*/comm tells.
// Report: LKPJohn2026/caelestia_4#178. A value set in the session wins.
//@ pragma DefaultEnv __GL_CPMM=0
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.components
import qs.menu
import qs.notify
import qs.osd
import qs.lock
import qs.polkit
import qs.bluetooth
import qs.wallpaper
import qs.pipette
import qs

// Fabric OS shell: wallpaper and bar per monitor, the menu, notifications, OSD,
// the capture modes bar, the polkit password prompt, Bluetooth pairing, the lock screen and
// idle, the pipette, the update notice, the plugins' overlays. Start with
// `qs -p <this directory>`.
ShellRoot {
  // The packaged shell does not reload itself: a package update replaces its
  // files one by one, and a reload in between fails and takes the lock screen
  // with it. fabric-shell-restart starts the new version instead. A copy in
  // ~/.config/quickshell/fabric (development) still reloads on every change.
  settings.watchFiles: Quickshell.shellDir.startsWith(Quickshell.env("HOME") + "/")
  // Singletons load on first use; these must exist from the start so their
  // IPC handlers answer the key bindings, the notification server runs and
  // the clock answers fabric-clock-resync.
  readonly property var services: [Menu, Notifications, Osd, Capture, Legend, Wallpapers, Time]

  // META+Q closes from the top down (fabric.dismiss in hyprland.lua): while
  // the shell shows something that has the keyboard, Hyprland sends
  // fabric:dismiss instead of closing the window, and the topmost of these
  // closes, one per press, as on Escape. A plugin overlay takes part with a
  // dismiss() on its root that closes it when it is open and returns true.
  function dismiss() {
    if (polkit.shown) { polkit.cancel(); return }
    if (pairing.shown) { pairing.cancel(); return }
    if (pipette.open) { pipette.close(); return }
    for (const l of overlays.instances) {
      const o = l.item
      if (o && typeof o.dismiss === "function" && o.dismiss()) return
    }
    if (Menu.opened) Menu.close()
    else if (Wallpapers.pickerOpen) Wallpapers.pickerOpen = false
    else if (Notifications.historyOpen) Notifications.historyOpen = false
    else if (Popups.current) Popups.close()
  }
  // A key may send pressed and released: the first of the two counts.
  property double dismissedAt: 0
  function dismissKey() {
    const now = Date.now()
    if (now - dismissedAt < 250) return
    dismissedAt = now
    dismiss()
  }
  GlobalShortcut {
    appid: "fabric"
    name: "dismiss"
    description: "Fabric OS: close the topmost overlay (META+Q)"
    onPressed: dismissKey()
    onReleased: dismissKey()
  }

  Toasts {}
  History {}
  Picker {}
  Polkit { id: polkit }
  Pairing { id: pairing }
  Lock {}
  Pipette { id: pipette }
  UpdateNotice {}

  // Plugin overlays ("overlays" in plugin.json): made once while the
  // plugin is on, gone when it is switched off or removed.
  Variants {
    id: overlays
    model: Plugins.overlays
    LazyLoader {
      required property string modelData
      source: modelData
      active: true
    }
  }

  Variants {
    model: Quickshell.screens
    Background {}
  }
  Variants {
    model: Quickshell.screens
    Bar {}
  }
}
