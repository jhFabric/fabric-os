pragma Singleton

import QtQuick
import Quickshell

// Starts commands detached from the shell, through bash so that $HOME and
// pipes work. Scripts are given by absolute path: the session's PATH need
// not contain ~/.local/bin.
Singleton {
  function cmd(command) {
    Quickshell.execDetached(["bash", "-lc", command])
  }

  // Hyprland 0.57 takes Lua dispatch expressions, e.g.
  // hl.dsp.focus({ workspace = 3 }).
  function hypr(expression) {
    Quickshell.execDetached(["hyprctl", "dispatch", expression])
  }

  // Runs Lua in Hyprland, e.g. a function of Fabric's hyprland.lua:
  // fabric.focus_workspace(3).
  function lua(code) {
    Quickshell.execDetached(["hyprctl", "eval", code])
  }
}
