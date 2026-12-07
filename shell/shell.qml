//@ pragma UseQApplication
import QtQuick
import Quickshell

// Fabric OS shell: one bar per monitor. Start with `qs -p <this directory>`.
ShellRoot {
  Variants {
    model: Quickshell.screens
    Bar {}
  }
}
