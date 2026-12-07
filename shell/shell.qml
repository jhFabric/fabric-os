//@ pragma UseQApplication
import QtQuick
import Quickshell
import qs.menu

// Fabric OS shell: one bar per monitor and the menu. Start with
// `qs -p <this directory>`.
ShellRoot {
  // Singletons load on first use; the menu must exist from the start so its
  // IPC handler answers the key bindings.
  readonly property bool menuReady: Menu.opened || true

  Variants {
    model: Quickshell.screens
    Bar {}
  }
}
