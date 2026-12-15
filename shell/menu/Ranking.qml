pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The launcher's ranking: what was picked, how often, after which typing.
// Kept in ~/.local/state/fabric/launcher.json:
//   {"items": {KEY: {"score": n, "missed": n}}, "typed": {TEXT: {KEY: n}}}
// KEY is "app:<desktop id>", "cmd:<command id>" or "file:<path>".
//
// Only a pick counts (Enter or a click on a launcher row; Escape does not),
// and time never does: scores wait however long the launcher was not used.
// The row ranked first loses only when it is passed over: after `patience`
// picks in a row that chose another row, each further one keeps `fall` of
// its score, down to 1; picking it once resets that. Scores stop at `cap`,
// so a new favourite can overtake an old one. What was picked after typing
// a text counts for that text too ("ff" → Firefox).
Singleton {
  id: ranking

  readonly property string path: Quickshell.env("HOME") + "/.local/state/fabric/launcher.json"
  readonly property int cap: 50
  readonly property int patience: 5
  readonly property real fall: 0.85
  readonly property int maxTyped: 400      // texts remembered; the oldest go first

  property var items: ({})
  property var typed: ({})

  FileView {
    id: file
    path: ranking.path
    watchChanges: true
    printErrors: false
    atomicWrites: true
    onFileChanged: reload()
    onLoaded: ranking.load(text())
    onLoadFailed: { ranking.items = {}; ranking.typed = {} }   // none yet, or reset
    onSaveFailed: mkdir.running = true
  }

  // The state folder of a fresh account may not exist yet.
  Process {
    id: mkdir
    command: ["mkdir", "-p", Quickshell.env("HOME") + "/.local/state/fabric"]
    onExited: (code) => { if (code === 0) ranking.save() }
  }

  function load(text) {
    try {
      const d = JSON.parse(text)
      items = d.items || {}
      typed = d.typed || {}
    } catch (e) {
      items = {}
      typed = {}
    }
  }

  function save() { file.setText(JSON.stringify({ items: items, typed: typed }) + "\n") }

  function norm(text) { return text.trim().toLowerCase().slice(0, 24) }

  function score(key) { const i = items[key]; return i ? i.score : 0 }
  function typedScore(text, key) { const t = typed[norm(text)]; return t && t[key] ? t[key] : 0 }

  // Where a row ranks for TEXT: its own score, three times what it got for
  // exactly this text, half a point when its name starts with the text.
  function rank(key, text, leads) {
    return score(key) + 3 * typedScore(text, key) + (leads ? 0.5 : 0)
  }

  // KEY was picked after typing TEXT, while TOP was the row ranked first;
  // INFO is kept with the key (a file's kind).
  function picked(key, text, top, info) {
    if (!key) return
    const it = Object.assign({}, items)
    const cur = it[key] || { score: 0, missed: 0 }
    it[key] = Object.assign({}, cur, info || {},
                            { score: Math.min(cap, Math.round((cur.score + 1) * 100) / 100), missed: 0 })
    if (top && top !== key && it[top]) {
      const t = it[top], missed = (t.missed || 0) + 1
      it[top] = Object.assign({}, t, {
        score: missed > patience ? Math.max(1, Math.round(t.score * fall * 100) / 100) : t.score,
        missed: missed })
    }
    const q = norm(text), ty = Object.assign({}, typed)
    if (q !== "") {
      const m = Object.assign({}, ty[q] || {})
      m[key] = Math.min(cap, (m[key] || 0) + 1)
      delete ty[q]                                // to the end: the newest
      ty[q] = m
      const keys = Object.keys(ty)
      for (let i = 0; i < keys.length - maxTyped; i++) delete ty[keys[i]]
    }
    items = it
    typed = ty
    save()
  }

  // Drops the keys of one kind ("app:", "file:") that are gone; KEEP holds
  // the keys that still exist.
  function prune(kind, keep) {
    const gone = Object.keys(items).filter(k => k.startsWith(kind) && !keep[k])
    if (!gone.length) return
    const it = Object.assign({}, items), ty = {}
    for (const k of gone) delete it[k]
    for (const t of Object.keys(typed)) {
      const m = Object.assign({}, typed[t])
      for (const k of gone) delete m[k]
      if (Object.keys(m).length) ty[t] = m
    }
    items = it
    typed = ty
    save()
  }

  // The file keys with a score: the Files category shows them first.
  function scoredFiles() {
    return Object.keys(items).filter(k => k.startsWith("file:")).sort((a, b) => score(b) - score(a))
      .map(k => k.slice(5))
  }
}
