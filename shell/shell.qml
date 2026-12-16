//@ pragma UseQApplication
import QtQuick
import Quickshell
import qs.menu
import qs.notify
import qs.osd
import qs.lock
import qs.polkit
import qs.wallpaper
import qs.pipette

// Fabric OS shell: wallpaper and bar per monitor, the menu, notifications, OSD,
// the capture modes bar, the polkit password prompt, the lock screen and
// idle, the pipette, the update notice. Start with
// `qs -p <this directory>`.
ShellRoot {
  // The packaged shell does not reload itself: a package update replaces its
  // files one by one, and a reload in between fails and takes the lock screen
  // with it. fabric-shell-restart starts the new version instead. A copy in
  // ~/.config/quickshell/fabric (development) still reloads on every change.
  settings.watchFiles: Quickshell.shellDir.startsWith(Quickshell.env("HOME") + "/")
  // Singletons load on first use; these must exist from the start so their
  // IPC handlers answer the key bindings and the notification server runs.
  readonly property var services: [Menu, Notifications, Osd, Capture, Legend, Wallpapers]

  Toasts {}
  History {}
  Picker {}
  Polkit {}
  Lock {}
  Pipette {}
  UpdateNotice {}

  Variants {
    model: Quickshell.screens
    Background {}
  }
  Variants {
    model: Quickshell.screens
    Bar {}
  }
}
