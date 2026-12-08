pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Which bar panel is open. Only one at a time: opening one closes the other.
// Panels with a name can also be opened by IPC, on the focused monitor's bar:
//   qs -c fabric ipc call bar toggle calendar
// The bars can be hidden and shown again (SUPER+SHIFT+SPACE):
//   qs -c fabric ipc call bar toggleVisible
// fabric-screenshot holds an open panel while it picks and takes the shot:
//   qs -c fabric ipc call bar hold true   (and false afterwards)
Singleton {
  id: popups

  property var current: null
  property bool barVisible: true
  property bool held: false        // keep the open panel while focus moves
  property var named: []           // every Popup with a name, on every bar

  function toggle(p) { current = current === p ? null : p }
  function close() { current = null }

  function find(name) {
    const mon = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    const all = named.filter(p => p.name === name)
    return all.find(p => p.screenName === mon) || all[0] || null
  }

  IpcHandler {
    target: "bar"
    function toggle(name: string): void {
      const p = popups.find(name)
      if (p) p.toggle(); else console.warn("bar: no panel named", name)
    }
    function close(): void { popups.close() }
    function hold(on: bool): void { popups.held = on }
    function toggleVisible(): void {
      popups.close()
      popups.barVisible = !popups.barVisible
    }
  }
}
