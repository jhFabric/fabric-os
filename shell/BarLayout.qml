pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The bar's layout: the shipped share/config/bar.json, with the user's
// ~/.config/fabric/bar.json laid over it key by key (left, center, right,
// indicators). A section is either a list, which replaces the shipped one, or
// the changes to it: {"add": [ … ], "remove": [ "id", … ]}. Both files are
// followed live.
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

  // The shipped section with the user's changes. An added entry goes to the end,
  // or next to the one "after" or "before" names; one that is there already gets
  // the added settings and stays, unless a place is named.
  function change(base, diff) {
    const id = e => typeof e === "string" ? e : (e.id || "")
    const out = (base || []).filter(e => !(diff.remove || []).includes(id(e)))
    for (const added of diff.add || []) {
      let entry = typeof added === "string" ? { id: added } : Object.assign({}, added)
      const place = entry.after || entry.before, after = !!entry.after
      delete entry.after
      delete entry.before
      let at = entry.id ? out.findIndex(e => id(e) === entry.id) : -1
      if (at >= 0) {
        entry = Object.assign({}, typeof out[at] === "string" ? {} : out[at], entry)
        out.splice(at, 1)
      } else at = out.length
      const next = place ? out.findIndex(e => id(e) === place) : -1
      out.splice(next < 0 ? at : after ? next + 1 : next, 0, entry)
    }
    return out
  }

  function apply() {
    const pick = (k, d) => (k in user) ? user[k] : ((k in shipped) ? shipped[k] : d)
    const section = k => {
      const v = pick(k, [])
      return Array.isArray(v) ? v : change(shipped[k], v)
    }
    left = section("left")
    center = section("center")
    right = section("right")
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
    path: (Quickshell.env("FABRIC_SH") || "/usr/share/fabric/sh") + "/../config/bar.json"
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
