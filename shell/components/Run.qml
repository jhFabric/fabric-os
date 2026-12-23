pragma Singleton

import QtQuick
import Quickshell

// Starts commands detached from the shell, through bash so that $HOME and
// pipes work. Scripts are given by absolute path: the session's PATH need
// not contain ~/.local/bin.
Singleton {
  function cmd(command) {
    app(["bash", "-lc", command])
  }

  // Applications outlive the shell service in their own UWSM unit. The
  // shell's own core dumps are off (fabric-shell.service), theirs are not.
  function app(argv) {
    Quickshell.execDetached(["bash", "-c", 'ulimit -S -c hard; exec uwsm app -- "$@"', "uwsm-app"].concat(argv))
  }

  // Hyprland 0.57 takes Lua dispatch expressions, e.g.
  // hl.dsp.focus({ workspace = 3 }).
  function hypr(expression) {
    Quickshell.execDetached(["timeout", "-k", "1", "3", "hyprctl", "dispatch", expression])
  }

  // Runs Lua in Hyprland, e.g. a function of Fabric's hyprland.lua:
  // fabric.focus_workspace(3).
  function lua(code) {
    Quickshell.execDetached(["timeout", "-k", "1", "3", "hyprctl", "eval", code])
  }
}
