import QtQuick
import Quickshell
import Quickshell.Io

// One ranking of the launcher: what was picked, how often, after which
// typing. Each tab has its own (Menu.qml): the Runner's in
// ~/.local/state/fabric/launcher-runner.json (KEY "app:<desktop id>" or
// "cmd:<command id>"), the Files tab's in launcher-files.json
// ("file:<path>"). Both hold
//   {"items": {KEY: {"score": n, "missed": n}}, "typed": {TEXT: {KEY: n}},
//    "hidden": {KEY: label}}
// Hidden rows (Del in the launcher) stay out of their tab until Menu › Apps
// › Hidden in the launcher shows them again (bin/fabric-launcher).
// The one launcher.json of before (2026-12-16) is split into them once:
// each takes the keys of its `kinds`.
//
// Only a pick counts (Enter or a click on a launcher row; Escape does not),
// and time never does: scores wait however long the launcher was not used.
// The row ranked first loses only when it is passed over: after `patience`
// picks in a row that chose another row, each further one keeps `fall` of
// its score, down to 1; picking it once resets that. Scores stop at `cap`,
// so a new favourite can overtake an old one. What was picked after typing
// a text counts for that text too ("ff" → Firefox).
Scope {
  id: ranking

  required property string pool            // "runner" or "files"
  required property var kinds              // its key prefixes: ["app:", "cmd:"]
  readonly property string dir: Quickshell.env("HOME") + "/.local/state/fabric"
  readonly property string path: dir + "/launcher-" + pool + ".json"
  readonly property int cap: 50
  readonly property int patience: 5
  readonly property real fall: 0.85
  readonly property int maxTyped: 400      // texts remembered; the oldest go first

  property var items: ({})
  property var typed: ({})
  property var hidden: ({})

  FileView {
    id: file
    path: ranking.path
    watchChanges: true
    printErrors: false
    atomicWrites: true
    onFileChanged: reload()
    onLoaded: ranking.load(text())
    onLoadFailed: { ranking.items = {}; ranking.typed = {}; ranking.hidden = {}; legacy.path = ranking.dir + "/launcher.json" }   // none yet: the old file?
    onSaveFailed: mkdir.running = true
  }

  // The single launcher.json of before: this pool's keys, once.
  FileView {
    id: legacy
    path: ""
    printErrors: false
    onLoaded: ranking.adopt(text())
  }

  // The state folder of a fresh account may not exist yet.
  Process {
    id: mkdir
    command: ["mkdir", "-p", ranking.dir]
    onExited: (code) => { if (code === 0) ranking.save() }
  }

  function mine(key) { return kinds.some(k => key.startsWith(k)) }

  function adopt(text) {
    let d
    try { d = JSON.parse(text) } catch (e) { return }
    const it = {}, ty = {}
    for (const k of Object.keys(d.items || {})) if (mine(k)) it[k] = d.items[k]
    for (const t of Object.keys(d.typed || {})) {
      const m = {}
      for (const k of Object.keys(d.typed[t])) if (mine(k)) m[k] = d.typed[t][k]
      if (Object.keys(m).length) ty[t] = m
    }
    if (!Object.keys(it).length) return
    items = it
    typed = ty
    save()
  }

  function load(text) {
    try {
      const d = JSON.parse(text)
      items = d.items || {}
      typed = d.typed || {}
      hidden = d.hidden || {}
    } catch (e) {
      items = {}
      typed = {}
      hidden = {}
    }
  }

  function save() { file.setText(JSON.stringify({ items: items, typed: typed, hidden: hidden }) + "\n") }

  function isHidden(key) { return !!key && hidden[key] !== undefined }

  // KEY (shown as LABEL) leaves its tab until it is shown again.
  function hide(key, label) {
    if (!key) return
    const h = Object.assign({}, hidden)
    h[key] = label || key
    hidden = h
    save()
  }

  function norm(text) { return text.trim().toLowerCase().slice(0, 24) }

  function score(key) { const i = items[key]; return i ? i.score : 0 }
  function typedScore(text, key) { const t = typed[norm(text)]; return t && t[key] ? t[key] : 0 }

  // Where a row ranks for TEXT: its own score, three times what it got for
  // exactly this text, half a point when its name starts with the text, and
  // a START score (a recent file: below 1, so any pick outranks it).
  function rank(key, text, leads, start) {
    return score(key) + 3 * typedScore(text, key) + (leads ? 0.5 : 0) + (start || 0)
  }

  // The same, spelled out (the launcher's Ctrl+I view).
  function explain(key, text, leads, start) {
    const parts = []
    const s = score(key), t = typedScore(text, key)
    if (s) parts.push("picked " + s + (items[key] && items[key].missed ? " (passed over " + items[key].missed + "×)" : ""))
    if (t) parts.push("for “" + norm(text) + "” " + t + "×3")
    if (leads) parts.push("name starts with it +0.5")
    if (start) parts.push("recent +" + Math.round(start * 100) / 100)
    const total = Math.round(rank(key, text, leads, start) * 100) / 100
    return (parts.length ? parts.join(" · ") : "never picked") + " = " + total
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

  // The file keys with a score: the Files tab shows them first.
  function scoredFiles() {
    return Object.keys(items).filter(k => k.startsWith("file:")).sort((a, b) => score(b) - score(a))
      .map(k => k.slice(5))
  }
}
