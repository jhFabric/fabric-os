//@ pragma UseQApplication
import QtQuick
import Quickshell
import qs.menu
import qs.notify
import qs.osd

// Fabric OS shell: one bar per monitor, the menu, notifications and the OSD. Start with
// `qs -p <this directory>`.
ShellRoot {
  // Singletons load on first use; these must exist from the start so their
  // IPC handlers answer the key bindings and the notification server runs.
  readonly property var services: [Menu, Notifications, Osd]

  Toasts {}
  History {}

  Variants {
    model: Quickshell.screens
    Bar {}
  }
}
