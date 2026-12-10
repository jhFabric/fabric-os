pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Which bar panel is open. Only one at a time: opening one closes the other.
// Panels with a name can also be opened by IPC, on the focused monitor's bar:
//   qs -c fabric ipc call bar toggle calendar
// Tab / Shift+Tab in an open panel moves to the next widget's panel.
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
  property var all: []             // every Popup, for Tab / Shift+Tab

  function toggle(p) { current = current === p ? null : p }
  // Tab / Shift+Tab in an open panel: the panel of the next widget to the
  // right / left on the same bar (around at the ends). Only widgets that
  // are shown count.
  function step(d) {
    const cur = current
    if (!cur) return
    const list = all.filter(p => p.screenName === cur.screenName && p.owner.visible && p.owner.width > 0)
      .map(p => ({ p: p, x: p.owner.mapToGlobal(0, 0).x }))
      .sort((a, b) => a.x - b.x)
      .map(e => e.p)
    const at = list.indexOf(cur)
    if (at < 0 || list.length < 2) return
    list[(at + d + list.length) % list.length].toggle()
  }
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
