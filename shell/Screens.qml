pragma Singleton

import Quickshell
import Quickshell.Hyprland

// The screen Hyprland focuses, where a card, the menu or the OSD shows.
Singleton {
  readonly property string focusedName: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
  readonly property var focused: Quickshell.screens.find(s => s.name === focusedName) || Quickshell.screens[0]
}
