pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs

// The notification server of the desktop (org.freedesktop.Notifications).
//
// A notification shows as a card at the top right of the focused monitor and
// stays in the history until dismissed; the card leaves after its timeout
// (5 s by default; critical ones stay). While do-not-disturb is on, only
// critical notifications show a card; all of them still reach the history.
// DND survives a restart (~/.local/state/fabric/dnd).
//
// IPC, for the key bindings (as on helios, SUPER+COMMA family):
//   qs -c fabric ipc call notifications act|dismissOne|dismissAll|history|toggleDnd
Singleton {
  id: root

  property bool dnd: false
  property bool historyOpen: false
  property var toasts: []                    // notifications showing a card, newest first
  // notification id -> ms since epoch; kept across a shell reload, when the
  // server hands its notifications to the new shell again.
  property alias arrivedAt: kept.arrivedAt
  PersistentProperties {
    id: kept
    reloadableId: "fabricNotifications"
    property var arrivedAt: ({})
  }

  readonly property var history: server.trackedNotifications.values.slice().reverse()
  readonly property int maxHistory: 100

  NotificationServer {
    id: server
    keepOnReload: true
    actionsSupported: true
    actionIconsSupported: false
    bodySupported: true
    bodyMarkupSupported: true
    bodyHyperlinksSupported: true
    imageSupported: true
    persistenceSupported: true

    onNotification: (n) => {
      n.tracked = true
      // Carried over from before a shell reload: back into the history only,
      // not on screen again as a new card.
      if (n.lastGeneration) return
      root.arrivedAt[n.id] = Date.now()
      if (!root.dnd || n.urgency === NotificationUrgency.Critical)
        root.toasts = [n].concat(root.toasts.filter(t => t !== n)).slice(0, 5)
      // The oldest leave the history beyond its limit.
      const all = server.trackedNotifications.values
      for (let i = 0; i < all.length - root.maxHistory; i++) all[i].dismiss()
    }
  }

  // A card's time on screen in ms; 0 keeps it until dismissed.
  function timeout(n) {
    if (n.urgency === NotificationUrgency.Critical || n.resident) return 0
    const t = n.expireTimeout
    if (t > 0) return t <= 600 ? t * 1000 : t     // seconds or milliseconds
    return 5000
  }

  function hide(n) { toasts = toasts.filter(t => t !== n) }
  function dismiss(n) { hide(n); n.dismiss() }

  // The default action if there is one, else the first; then the card goes.
  function invoke(n) {
    const a = n.actions.find(x => x.identifier === "default") || n.actions[0]
    if (a) a.invoke()
    if (!n.resident) dismiss(n); else hide(n)
  }

  function dismissAll() {
    for (const n of server.trackedNotifications.values.slice()) n.dismiss()
    toasts = []
  }

  // ---------------------------------------------------------------- DND

  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/fabric"
  FileView {
    id: dndFile
    path: root.stateDir + "/dnd"
    printErrors: false
    onLoaded: root.dnd = text().trim() === "on"
  }
  function setDnd(on) {
    dnd = on
    if (on) toasts = toasts.filter(t => t.urgency === NotificationUrgency.Critical)
    Quickshell.execDetached(["bash", "-c", `mkdir -p "${stateDir}" && echo ${on ? "on" : "off"} > "${stateDir}/dnd"`])
  }

  IpcHandler {
    target: "notifications"
    function act(): void {
      const n = root.toasts[0] || root.history[0]
      if (n) { if (n.actions.length) root.invoke(n); else root.dismiss(n) }
    }
    function dismissOne(): void { const n = root.toasts[0] || root.history[0]; if (n) root.dismiss(n) }
    function dismissAll(): void { root.dismissAll() }
    function history(): void { root.historyOpen = !root.historyOpen }
    function toggleDnd(): void { root.setDnd(!root.dnd) }
    function dndOn(): bool { return root.dnd }
  }
}
