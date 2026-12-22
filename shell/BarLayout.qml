pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The bar's layout: the shipped bar.json next to this file, with the user's
// ~/.config/fabric/bar.json laid over it key by key (left, center, right,
// indicators). Both files are followed live.
Singleton {
  id: layout

  property var left: []
  property var center: []
  property var right: []
  property var indicators: ({})

  property var shipped: ({})
  // No plugin widgets while the user's layout cannot be established.
  readonly property var user: personal.value || ({left:["menu","workspaces"], center:["clock"],
                                                  right:["tray","audio","network","power"], indicators:{}})

  // null for a file that is not valid JSON (yet: an editor or a copy may be
  // half-way through writing it); the last valid state then stays in use.
  function parse(text, file) {
    if (text.trim() === "") return null
    try { return JSON.parse(text) || {} } catch (e) { console.warn(file + ":", e); return null }
  }

  function apply() {
    const pick = (k, d) => (k in user) ? user[k] : ((k in shipped) ? shipped[k] : d)
    left = pick("left", [])
    center = pick("center", [])
    right = pick("right", [])
    indicators = pick("indicators", {})
  }

  // True for an entry that names a renamed plugin by its other id while the
  // layout also names it by the id in use: it is shown once, there.
  function redundant(ref) {
    const target = Plugins.find(ref)
    if (!target.moved || !target.url) return false
    return [left, center, right].some(group => (group || []).some(e => {
      const other = Plugins.find(typeof e === "string" ? e : (e && e.type !== "button" && e.id) || "")
      return !other.moved && other.url === target.url
    }))
  }

  // "~/x" → "$HOME/x" in a setting.
  function expand(v) {
    return (typeof v === "string" && v.startsWith("~/")) ? Quickshell.env("HOME") + v.slice(1) : v
  }

  FileView {
    path: Qt.resolvedUrl("bar.json").toString().replace(/^file:\/\//, "")
    watchChanges: true
    onFileChanged: reload()
    onLoaded: { const v = layout.parse(text(), path); if (v !== null) { layout.shipped = v; layout.apply() } }
  }
  JsonFile {
    id: personal
    domain: "bar"
    onUpdated: layout.apply()
  }
}
