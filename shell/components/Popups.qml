pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Which bar panel is open. Only one at a time: opening one closes the other.
// Panels with a name can also be opened by IPC, on the focused monitor's bar:
//   qs -c fabric ipc call bar toggle calendar
Singleton {
  id: popups

  property var current: null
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
  }
}
