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
// the polkit password prompt, the lock screen and idle, the pipette, the
// update notice. Start with
// `qs -p <this directory>`.
ShellRoot {
  // Singletons load on first use; these must exist from the start so their
  // IPC handlers answer the key bindings and the notification server runs.
  readonly property var services: [Menu, Notifications, Osd, Wallpapers]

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
