pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Starts commands detached from the shell, through bash so that $HOME and
// pipes work. Scripts are given by absolute path: the session's PATH need
// not contain ~/.local/bin.
Singleton {
  id: root

  // A command started by watch() has ended: what it switched can be read now.
  signal finished()

  function cmd(command) {
    app(["bash", "-lc", command])
  }

  // Applications outlive the shell service in their own UWSM unit. The
  // shell's own core dumps are off (fabric-shell.service), theirs are not.
  // uwsm-app is uwsm's client for its running service (wanted by
  // fabric-shell.service): `uwsm app` starts Python for every program.
  readonly property var unit: ["bash", "-c", 'ulimit -S -c hard; exec uwsm-app -- "$@"', "uwsm-app"]
  function app(argv) {
    Quickshell.execDetached(unit.concat(argv))
  }

  // Like cmd(), and finished() follows when the command has ended. The shell
  // waits only through `setsid --fork --wait`: the command is not its own
  // child, so a restart of the shell ends the waiting and not the command.
  function watch(command) {
    watched.createObject(root, {
      command: ["setsid", "--fork", "--wait", "bash", "-c", 'exec "$@" </dev/null >/dev/null 2>&1', "watch"]
        .concat(unit, ["bash", "-lc", command])
    }).running = true
  }
  property Component watched: Component {
    Process { onExited: { root.finished(); destroy() } }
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
