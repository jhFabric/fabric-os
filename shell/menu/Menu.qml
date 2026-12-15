pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.components

// The Fabric OS menu: a keyboard-first card in the middle of the focused
// monitor (square card with a teal border, the row under the cursor filled
// and in the accent colour, chevrons on submenus). Its rows come from menu.json beside this file, then
// the "menu" of every plugin that is on (plugin.json), then
// ~/.config/fabric/menu.json, each merged on top by id. A row a plugin or the
// user adds can carry "after" or "before" (a sibling's id) for its place.
//
// Keys: type to search (the menu's own rows only), Up/Down or Tab to move,
// Enter or Right to open, Left/Escape to go back, Escape on the top menu
// closes. A click outside the card closes it.
//
// The launcher (Apps › Launcher, tapping META) is a separate tool in the
// same card: its search finds the apps and the launcher commands
// (commands.json) by name or alias, "= <math>" shows a result in place, and
// Escape closes it — it never goes back into the menu.
//
// Opened from the bar's menu icon and by IPC, for key bindings:
//   qs -c fabric ipc call menu toggle root|apps|apps.install|update|onoff|…
//   (a dotted path of ids; `apps` alone is the launcher; paths from before
//   the regrouping of 2026-12-15 still work, see `renamed`)
Singleton {
  id: menu

  property bool opened: false
  property var tree: null
  property var stack: []           // submenus entered, innermost last
  property string filter: ""
  property int cursor: 0
  property var whenOk: ({})        // `when` condition -> it held at the last open

  readonly property var current: stack.length ? stack[stack.length - 1] : tree
  // The launcher is open (not the menu): its own search, Escape closes.
  readonly property bool inLauncher: !!current && current.provider === "apps"

  // ---------------------------------------------------------------- data

  readonly property string basePath: Qt.resolvedUrl("menu.json").toString().replace(/^file:\/\//, "")
  readonly property string userPath: Quickshell.env("HOME") + "/.config/fabric/menu.json"

  FileView { id: baseFile; path: menu.basePath; watchChanges: true; onFileChanged: reload(); onLoaded: menu.rebuild() }
  FileView {
    id: userFile; path: menu.userPath; watchChanges: true; printErrors: false
    onFileChanged: reload(); onLoaded: menu.rebuild(); onLoadFailed: menu.rebuild()
  }

  function parse(file) {
    try { return JSON.parse(file.text()) } catch (e) { return null }
  }

  // Items of `extra` change the item with the same id, or are added: after
  // or before the sibling they name, else at the end.
  function merge(base, extra) {
    const out = Object.assign({}, base)
    for (const k in extra) if (k !== "items") out[k] = extra[k]
    if (extra.items) {
      const items = (base.items || []).slice()
      for (const e of extra.items) {
        const i = items.findIndex(x => x.id === e.id)
        if (i >= 0) { items[i] = merge(items[i], e); continue }
        const at = e.after ? items.findIndex(x => x.id === e.after)
                 : e.before ? items.findIndex(x => x.id === e.before) : -1
        if (at < 0) items.push(e)
        else items.splice(e.after ? at + 1 : at, 0, e)
      }
      out.items = items
    }
    return out
  }

  // The menus of the plugins that are on, by plugin id.
  function pluginParts(key) {
    const reg = Plugins.registry
    return Object.keys(reg).sort().filter(id => reg[id].enabled && reg[id][key]).map(id => reg[id][key])
  }

  function rebuild() {
    let t = parse(baseFile)
    if (!t) return
    for (const m of pluginParts("menu")) t = merge(t, m)
    const user = userFile.loaded ? parse(userFile) : null
    tree = user ? merge(t, user) : t
    stack = []
  }

  // A plugin installed, removed, switched on or off: its rows and commands follow.
  Connections {
    target: Plugins
    function onRegistryChanged() { menu.rebuild(); menu.rebuildCommands() }
  }

  // `when` and `checked` conditions run in one bash call on every open, all at
  // once (each in the background, then wait): the slowest one sets the time,
  // not their sum. A row with a `when` stays hidden until it has held once, a
  // row with `checked` shows a tick while it holds.
  function conditions(node, out) {
    if (node.when && out.indexOf(node.when) < 0) out.push(node.when)
    if (node.checked && out.indexOf(node.checked) < 0) out.push(node.checked)
    for (const c of node.items || []) conditions(c, out)
    return out
  }

  Process {
    id: guards
    property var conds: []
    stdout: StdioCollector {
      onStreamFinished: {
        const ok = {}
        for (const line of text.split("\n")) if (line !== "") ok[guards.conds[Number(line)]] = true
        menu.whenOk = ok
      }
    }
  }

  function checkConditions() {
    if (!tree || guards.running) return
    const conds = conditions(tree, [])
    for (const c of commands) if (c.when && conds.indexOf(c.when) < 0) conds.push(c.when)
    if (!conds.length) return
    guards.conds = conds
    guards.command = ["bash", "-c", conds.map((c, i) => `{ if (${c}) >/dev/null 2>&1; then echo ${i}; fi; } &`).join("\n") + "\nwait"]
    guards.running = true
  }

  // `hidden` rows exist only to be opened by IPC (the clipboard history).
  function shown(node) { return !node.hidden && (!node.when || whenOk[node.when] === true) }

  // ---------------------------------------------------------------- rows

  function itemRow(node, crumb) {
    return {
      kind: node.items || node.provider ? "submenu" : "action",
      node: node, label: node.label, icon: node.icon || "", image: "",
      description: crumb !== undefined ? crumb : (node.description || ""),
      checked: !!node.checked && whenOk[node.checked] === true
    }
  }

  function appRow(entry) {
    return {
      kind: "app", entry: entry, label: entry.name, icon: "",
      image: entry.icon ? Quickshell.iconPath(entry.icon, true) : "",
      description: ""
    }
  }

  // ---------------------------------------------------------------- commands

  // Launcher commands: a shown name, aliases that only find it, a bash
  // command. commands.json beside this file and the plugins' commands
  // (plugin.json), ~/.config/fabric/commands.json merged on top by id
  // ("hidden": true removes a shipped one). They are found
  // by typing in the launcher (tapping META), not in the menu's search.
  readonly property string commandsBasePath: Qt.resolvedUrl("commands.json").toString().replace(/^file:\/\//, "")
  readonly property string commandsUserPath: Quickshell.env("HOME") + "/.config/fabric/commands.json"
  property var commands: []

  FileView { id: cmdBase; path: menu.commandsBasePath; watchChanges: true; onFileChanged: reload(); onLoaded: menu.rebuildCommands() }
  FileView {
    id: cmdUser; path: menu.commandsUserPath; watchChanges: true; printErrors: false
    onFileChanged: reload(); onLoaded: menu.rebuildCommands(); onLoadFailed: menu.rebuildCommands()
  }

  function rebuildCommands() {
    const base = parse(cmdBase)
    const user = cmdUser.loaded ? parse(cmdUser) : null
    const list = ((base && base.commands) || []).slice()
    for (const cs of pluginParts("commands")) for (const c of cs) if (!list.some(x => x.id === c.id)) list.push(c)
    for (const u of (user && user.commands) || []) {
      const i = list.findIndex(c => c.id === u.id)
      if (i >= 0) list[i] = Object.assign({}, list[i], u)
      else list.push(u)
    }
    commands = list.filter(c => !c.hidden && c.name && c.command)
      .sort((a, b) => a.name.localeCompare(b.name))
  }

  // A command with `when` (a shell condition, like menu rows) only while it
  // held at the last open.
  function liveCommands() { return commands.filter(c => !c.when || whenOk[c.when] === true) }

  // Shows the name, whichever alias matched; runs like any menu row. A
  // command that takes an argument fills "name " into the search instead.
  function commandRow(c) {
    return { kind: c.argument ? "complete" : "action", node: { action: c.command }, fill: c.name + " ",
             label: c.name, aliases: c.aliases || [], icon: c.icon || Theme.glyph(0xF018D), image: "",
             description: c.argument ? "Command · " + c.argument : "Command" }
  }

  // ---------------------------------------------------------------- arguments

  // A command with `argument` (a hint) takes the rest of the search line:
  // "ssh user@10.0.0.2" runs `fabric-ssh user@10.0.0.2`. Its optional
  // `suggest` command lists candidates (label<TAB>detail<TAB>value, like a
  // list menu), offered while typing: "ssh moth" offers "ssh mothership".
  property var suggested: ({ id: "", items: [] })

  Process {
    id: suggestProc
    property string forId: ""
    stdout: StdioCollector {
      onStreamFinished: {
        menu.suggested = { id: suggestProc.forId, items: text.split("\n").filter(l => l !== "").map(l => {
          const f = l.split("\t")
          return { label: f[0], detail: f[1] || "", value: f.length > 2 ? f[2] : f[0] }
        }) }
      }
    }
  }

  function quote(s) { return "'" + s.replace(/'/g, "'\\''") + "'" }

  // The command whose name or alias is the search's first word, with the
  // rest; null unless a space follows that word.
  function argumentCommand() {
    const m = filter.match(/^\s*(\S+)\s+([\s\S]*)$/)
    if (!m || !inLauncher) return null
    const word = m[1].toLowerCase()
    const c = liveCommands().find(k => k.argument && [k.name].concat(k.aliases || []).some(a => a.toLowerCase() === word))
    return c ? { command: c, rest: m[2].trim() } : null
  }

  readonly property var argument: argumentCommand()

  onArgumentChanged: {
    const c = argument && argument.command
    if (c && c.suggest && suggested.id !== c.id && !suggestProc.running) {
      suggestProc.forId = c.id
      suggestProc.command = ["bash", "-c", c.suggest]
      suggestProc.running = true
    }
  }

  function argumentRows(a) {
    const c = a.command, rest = a.rest, low = rest.toLowerCase()
    const icon = c.icon || Theme.glyph(0xF018D)
    const offered = suggested.id === c.id ? suggested.items : []
    const hits = offered.filter(s => (s.label + " " + s.detail).toLowerCase().indexOf(low) >= 0)
      .map(s => ({ kind: "action", node: { action: c.command + " " + quote(s.value) }, label: c.name + " " + s.label,
                   icon: icon, image: "", description: s.detail }))
    const typed = rest !== "" && !offered.some(s => s.label === rest || s.value === rest)
      ? [{ kind: "action", node: { action: c.command + " " + rest }, label: c.name + " " + rest,
           icon: icon, image: "", description: c.argument }] : []
    const rows = typed.concat(hits)
    return rows.length ? rows
      : [{ kind: "info", label: c.argument, icon: icon, image: "", description: "", muted: true }]
  }

  // ---------------------------------------------------------------- math

  // "= 19% of 240" in the launcher: one row with the result (fabric-calc,
  // Qalculate!'s engine); Enter copies it.
  property string calcText: ""
  property bool calcOk: false
  property bool calcStale: false
  readonly property bool calcMode: isCalc(filter)
  // runCalc asks this itself: in onFilterChanged the binding above still
  // holds the value for the old filter (a pasted or IPC-typed "= 1+2" never
  // computed, and the next change computed an empty line).
  function isCalc(text) { return /^\s*=/.test(text) && !!current && current.provider === "apps" }

  Process {
    id: calcProc
    stdout: StdioCollector { id: calcOut }
    stderr: StdioCollector { id: calcErr }
    onExited: (code) => {
      menu.calcOk = code === 0
      menu.calcText = (code === 0 ? calcOut.text : calcErr.text).trim()
      if (menu.calcStale) menu.runCalc()
    }
  }

  function runCalc() {
    if (!isCalc(filter)) { calcText = ""; calcOk = false; return }
    if (calcProc.running) { calcStale = true; return }
    calcStale = false
    calcProc.command = ["fabric-calc", filter]
    calcProc.running = true
  }

  function calcRow() {
    return { kind: "calc", label: calcText || "…", icon: Theme.glyph(0xF00EC), image: "",
             description: calcOk ? "Enter copies the result" : "", muted: !calcOk }
  }

  // ---------------------------------------------------------------- clipboard

  property var clips: []           // [{ id, preview }] from fabric-clipboard list

  Process {
    id: clipList
    command: ["fabric-clipboard", "list"]
    stdout: StdioCollector {
      onStreamFinished: {
        menu.clips = text.split("\n").filter(l => l !== "").map(l => {
          const tab = l.indexOf("\t")
          return { id: l.slice(0, tab), preview: l.slice(tab + 1).replace(/\s+/g, " ").trim() }
        })
      }
    }
  }

  function clipRow(c) {
    const image = /^\[\[ binary data /.test(c.preview)
    return { kind: "clip", clip: c, label: image ? c.preview.replace(/^\[\[ binary data |\]\]$/g, "") : c.preview,
             icon: image ? "\uF03E" : "\uF0EA", image: "", description: "" }
  }

  // ---------------------------------------------------------------- emoji

  property var emojis: []          // [{ emoji, name, group }] from fabric-emoji list

  Process {
    id: emojiList
    command: ["fabric-emoji", "list"]
    stdout: StdioCollector {
      onStreamFinished: {
        menu.emojis = text.split("\n").filter(l => l !== "").map(l => {
          const f = l.split("\t")
          return { emoji: f[0], name: f[1], group: f[2] || "" }
        })
      }
    }
  }

  function emojiRow(e) {
    return { kind: "emoji", emoji: e.emoji, label: e.name, icon: e.emoji, image: "", description: e.group }
  }

  // ---------------------------------------------------------------- keybindings

  property var binds: []           // [{ keys, description }] from fabric-keybindings

  Process {
    id: bindList
    command: ["fabric-keybindings"]
    stdout: StdioCollector {
      onStreamFinished: {
        menu.binds = text.split("\n").filter(l => l !== "").map(l => {
          const f = l.split("\t")
          return { keys: f[0], description: f[1] || "" }
        })
      }
    }
  }

  // Read-only rows: the description is the label (searchable), the keys the
  // detail; Enter does nothing.
  function bindRow(b) {
    return { kind: "info", label: b.description, icon: Theme.glyph(0xF030C), image: "", description: b.keys, keys: b.keys }
  }

  // ---------------------------------------------------------------- prompt

  // A `prompt` menu takes what is typed as its input instead of searching:
  // `preview` (a command, given the input as one argument) prints the line to
  // show, or fails with the reason on stderr; Enter runs `action` the same way.
  // The reminder menu uses it ("15 Tea", "14:30 Meeting").
  // A prompt opened from a `list` row with `edit` starts with that row's text
  // and gets the row's value as a second argument (what is being changed).
  property string promptText: ""
  property bool promptOk: false
  property bool promptStale: false
  property string promptContext: ""
  signal prefilled()               // the input got text from outside: cursor to its end

  function promptArgs(input) {
    return promptContext !== "" ? ["fabric-menu", input, promptContext] : ["fabric-menu", input]
  }

  Process {
    id: promptPreview
    stdout: StdioCollector { id: previewOut }
    stderr: StdioCollector { id: previewErr }
    onExited: (code) => {
      menu.promptOk = code === 0
      menu.promptText = (code === 0 ? previewOut.text : previewErr.text).trim()
      if (menu.promptStale) menu.runPreview()
    }
  }

  function runPreview() {
    if (!current || current.provider !== "prompt") return
    if (promptPreview.running) { promptStale = true; return }
    promptStale = false
    if (filter.trim() === "") { promptText = ""; promptOk = false; return }
    promptPreview.command = ["bash", "-c", current.preview + ' "$@"'].concat(promptArgs(filter))
    promptPreview.running = true
  }

  onFilterChanged: { runPreview(); runCalc() }

  // A prompt or list with `stay` runs its action and comes back to the menu
  // above (a list reloads), instead of closing: editing several rows in a row.
  Process {
    id: stayProc
    onExited: {
      if (!menu.opened) return
      if (menu.current && menu.current.provider === "prompt") {
        menu.stack = menu.stack.slice(0, -1)
        menu.promptContext = ""
        menu.filter = ""
        menu.cursor = 0
      }
      menu.loadProvider(menu.current)
    }
  }

  function runStaying(command) {
    stayProc.command = command
    stayProc.running = true
  }

  function promptRow(node) {
    const empty = filter.trim() === ""
    return { kind: "prompt", node: node, icon: node.icon || "", image: "", description: "",
             label: empty ? (node.hint || "Type, then Enter") : (promptText || "…"),
             muted: empty || !promptOk }
  }

  // ---------------------------------------------------------------- list

  // A `list` menu shows what its `list` command prints, one row per line:
  // label <TAB> detail (shown on the right) <TAB> value <TAB> edit text <TAB>
  // what Enter does <TAB> what Del does (the last two name the keys in the
  // hint; an empty Del field: no Del on that row). Enter runs `action` with
  // the value as one argument, Del runs `del` the same way. With `open`
  // ({"items": [rows]}) Enter opens a menu of its own for the row instead,
  // whose rows run their action with the value. A failing command shows its
  // message.
  property var listed: []
  property string listError: ""
  property bool listLoading: false

  Process {
    id: listProc
    stdout: StdioCollector { id: listOut }
    stderr: StdioCollector { id: listErr }
    onExited: (code) => {
      menu.listLoading = false
      menu.listError = code === 0 ? "" : (listErr.text.trim() || "Failed (exit " + code + ")")
      menu.listed = code !== 0 ? [] : listOut.text.split("\n").filter(l => l !== "").map(l => {
        const f = l.split("\t")
        return { label: f[0], detail: f[1] || "", value: f.length > 2 ? f[2] : f[0], text: f[3] || "",
                 enterLabel: f[4] || "", delLabel: f.length > 5 ? f[5] : null }
      })
    }
  }

  function listRows(node) {
    const note = (text) => [{ kind: "info", label: text, icon: node.icon || "", image: "", description: "", muted: true }]
    if (listLoading) return note("…")
    if (listError !== "") return note(listError)
    if (!listed.length) return note(node.empty || "Nothing here")
    return listed.map(e => ({ kind: "listitem", node: node, value: e.value, label: e.label, text: e.text,
                              icon: node.itemIcon || "", image: "", description: e.detail, keys: e.detail,
                              opens: !!node.open, enterLabel: e.enterLabel,
                              delLabel: !node.del ? "" : e.delLabel !== null ? e.delLabel : (node.delLabel || "delete") }))
  }

  // A row's own menu (`open` of a list): its rows run their action with the
  // row's value, quoted for bash.
  function rowMenu(row) {
    const q = "'" + String(row.value).replace(/'/g, "'\\''") + "'"
    return { label: row.label, icon: row.icon, description: row.description,
             items: row.node.open.items.map(it => Object.assign({}, it, it.action ? { action: it.action + " " + q } : {})) }
  }

  // Del on the row under the cursor: a list's `del` with the row's value.
  function remove(index) {
    const row = rows[index]
    if (!row || row.kind !== "listitem" || !row.delLabel) return false
    const run = ["bash", "-c", row.node.del + ' "$1"', "fabric-menu", row.value]
    if (row.node.stay) runStaying(run)
    else { close(); Quickshell.execDetached(run) }
    return true
  }

  // What Enter does on a row, for the key hint.
  function enterLabel(row) {
    if (!row) return ""
    if (row.kind === "listitem") return row.opens ? "open" : (row.enterLabel || row.node.enterLabel || "choose")
    return ({ submenu: "open", action: "run", prompt: "run", app: "launch", calc: "copy", complete: "complete",
              emoji: "insert", clip: "paste" })[row.kind] || ""
  }

  // Loads whatever a menu's provider lists, each time the menu is entered.
  function loadProvider(node) {
    if (node && node.provider === "list") {
      listed = []; listError = ""; listLoading = true
      listProc.command = ["bash", "-c", node.list]
      listProc.running = true
    }
    if (node && node.provider === "clipboard") { clips = []; clipList.running = true }
    if (node && node.provider === "emoji") emojiList.running = true
    if (node && node.provider === "keybindings") bindList.running = true
    if (node && node.provider === "prompt") { promptText = ""; promptOk = false }
  }

  readonly property var apps: DesktopEntries.applications.values
    .filter(e => !e.noDisplay)
    .sort((a, b) => a.name.localeCompare(b.name))

  // Every menu row below a node, with where it lives as its description. The
  // launcher is not part of it: the menu's search finds menu rows only.
  function flatten(node, crumb, out) {
    for (const c of node.items || []) {
      if (!shown(c)) continue
      const here = crumb ? crumb + " · " + c.label : c.label
      // A prompt menu has an action too (run on Enter), but is entered like a
      // submenu: one row either way.
      if (c.action || c.edit || c.provider === "prompt")
        out.push(itemRow(c, crumb + (c.description ? (crumb ? " · " : "") + c.description : "")))
      if (c.items) flatten(c, here, out)
    }
    return out
  }

  function matches(row, words) {
    const hay = (row.label + " " + row.description + " " + (row.aliases || []).join(" ") + " " +
                 (row.entry ? (row.entry.genericName || "") + " " + (row.entry.keywords || []).join(" ") : "")).toLowerCase()
    return words.every(w => hay.indexOf(w) >= 0)
  }

  // The label or one of a command's aliases starts with the search.
  function leads(row, word) {
    return [row.label].concat(row.aliases || []).some(s => s.toLowerCase().startsWith(word))
  }

  readonly property var rows: {
    if (!current) return []
    whenOk
    const f = filter.trim().toLowerCase()
    let all
    if (current.provider === "prompt") return [promptRow(current)]
    if (calcMode) return [calcRow()]
    if (argument) return argumentRows(argument)
    if (current.provider === "list") {
      all = listRows(current)
      if (f === "" || all[0].kind === "info") return all
    }
    // The launcher searches the commands and the apps; empty, it lists the apps.
    else if (current.provider === "apps") all = f !== "" ? liveCommands().map(commandRow).concat(apps.map(appRow)) : apps.map(appRow)
    else if (current.provider === "emoji") all = emojis.map(emojiRow)
    else if (current.provider === "keybindings") all = binds.map(bindRow)
    else if (current.provider === "clipboard") all = clips.map(clipRow)
      .concat(clips.length ? [{ kind: "action", node: { action: "fabric-clipboard wipe" },
                                label: "Clear history", icon: "\uF1F8", image: "", description: "" }] : [])
    else if (f !== "") all = flatten(current, "", [])
    else return (current.items || []).filter(shown).map(n => itemRow(n))
    if (f === "") return all
    const words = f.split(/\s+/)
    // A command that runs the same as a menu row (Reboot) shows once.
    const seen = {}
    const hits = all.filter(r => matches(r, words)).filter(r => {
      if (!r.node || !r.node.action || r.kind === "submenu") return true
      if (seen[r.node.action]) return false
      return (seen[r.node.action] = true)
    })
    // Rows whose label (or a command's alias) starts with the search come
    // first; within each part commands come before apps.
    return hits.filter(r => leads(r, words[0]))
      .concat(hits.filter(r => !leads(r, words[0])))
      .slice(0, 60)
  }

  onRowsChanged: cursor = Math.max(0, Math.min(cursor, rows.length - 1))

  // ---------------------------------------------------------------- actions

  // Short paths for key bindings: `apps` (tapping META) is the launcher.
  readonly property var aliases: ({ "apps": "apps.launcher" })

  // Paths from before the regrouping of 2026-12-15 (key bindings and menu.json
  // files of users): the longest old prefix is replaced by its new place.
  readonly property var renamed: ({
    "setup.launcher.commands": "toolbox.commands",
    "setup.cosmetics": "setup.appearance",
    "setup.security.fingerprint": "setup.user.fingerprint",
    "tools.toggle": "setup.control.toggle",
    "tools.features": "setup.plugins.settings",
    "tools.doctor": "toolbox.system.doctor",
    "tools.dictation": "toolbox.ai.dictation",
    "system.about": "toolbox.system.fastfetch",
    "system.snapshots": "toolbox.system.snapshots",
    "system": "onoff",
    "tools": "toolbox",
    "wiki": "knowledge"
  })

  function newPath(path) {
    const parts = path.split(".")
    for (let n = parts.length; n > 0; n--) {
      const head = parts.slice(0, n).join(".")
      if (renamed[head] !== undefined) return [renamed[head]].concat(parts.slice(n)).join(".")
    }
    return path
  }

  function find(path) {
    let node = tree, trail = []
    if (!path || path === "root") return trail
    if (aliases[path]) path = aliases[path]
    path = newPath(path)
    for (const id of path.split(".")) {
      node = (node.items || []).find(c => c.id === id)
      if (!node) return null
      trail.push(node)
    }
    return trail
  }

  function open(path) {
    if (!tree) return
    const trail = find(path)
    if (trail === null) { console.warn("menu: no such menu", path); return }
    stack = trail
    filter = ""
    cursor = 0
    suggested = { id: "", items: [] }    // fresh candidates (ssh hosts) each time
    loadProvider(trail[trail.length - 1])
    opened = true
    checkConditions()
  }

  function close() { opened = false; filter = ""; stack = [] }

  function toggle(path) {
    const trail = find(path || "root")
    const same = trail && trail.length === stack.length && trail.every((n, i) => n === stack[i])
    if (opened && same) close()
    else open(path || "root")
  }

  function back() {
    // The launcher is its own tool: leaving it closes it, never back into the menu.
    if (inLauncher) close()
    // An edit prompt was filled by the menu, not typed: Escape leaves it.
    else if (filter !== "" && promptContext === "") filter = ""
    else if (stack.length) {
      stack = stack.slice(0, -1); cursor = 0; promptContext = ""; filter = ""
      loadProvider(current)     // a list shows its changes after an edit
    }
    else close()
  }

  function activate(index) {
    const row = rows[index]
    if (!row) return
    if (row.kind === "submenu") {
      stack = stack.concat([row.node])
      filter = ""
      cursor = 0
      loadProvider(row.node)
    } else if (row.kind === "prompt") {
      if (!promptOk || filter.trim() === "") return
      const run = ["bash", "-c", row.node.action + ' "$@"'].concat(promptArgs(filter.trim()))
      if (row.node.stay) { runStaying(run); return }
      close()
      Quickshell.execDetached(run)
    } else if (row.kind === "complete") {
      filter = row.fill          // "ssh " — now type the argument
      cursor = 0
      prefilled()
    } else if (row.kind === "calc") {
      if (!calcOk) return
      const result = calcText
      close()
      Quickshell.execDetached(["bash", "-c", 'wl-copy -- "$1" >/dev/null 2>&1; notify-send -a "Fabric OS" "Copied" "$1"', "fabric-menu", result])
    } else if (row.kind === "emoji") {
      close()
      Quickshell.execDetached(["fabric-emoji", "pick", row.emoji])
    } else if (row.kind === "clip") {
      close()
      Quickshell.execDetached(["fabric-clipboard", "paste", row.clip.id])
    } else if (row.kind === "app") {
      close()
      // uwsm refuses desktop IDs with spaces ("Home Space.desktop", Steam's
      // game launchers): those run by their command line.
      if (/\s/.test(row.entry.id)) Quickshell.execDetached(["uwsm", "app", "--"].concat(row.entry.command))
      else Quickshell.execDetached(["uwsm", "app", "--", row.entry.id + ".desktop"])
    } else if (row.kind === "listitem") {
      if (row.node.open) {
        stack = stack.concat([rowMenu(row)])
        filter = ""
        cursor = 0
        return
      }
      if (row.node.edit) {
        // Into the list's own prompt, filled with the row's text.
        stack = stack.concat([Object.assign({ label: row.label }, row.node.edit)])
        promptContext = row.value
        filter = row.text || row.label
        cursor = 0
        prefilled()
        return
      }
      const run = ["bash", "-c", row.node.action + ' "$1"', "fabric-menu", row.value]
      if (row.node.stay) { runStaying(run); return }
      close()
      Quickshell.execDetached(run)
    } else if (row.kind === "info") {
      return                       // read-only (keybindings)
    } else {
      close()
      Run.cmd(row.node.action)
    }
  }

  function move(delta) {
    if (rows.length) cursor = (cursor + delta + rows.length) % rows.length
  }

  IpcHandler {
    target: "menu"
    function toggle(path: string): void { menu.toggle(path) }
    function open(path: string): void { menu.open(path) }
    function close(): void { menu.close() }
    // Opens a menu with a search already typed in (scripts, tests):
    //   qs -c fabric ipc call menu search apps "= 19% of 240"
    function search(path: string, text: string): void { menu.open(path); menu.filter = text; menu.prefilled() }
  }

  // ---------------------------------------------------------------- window

  readonly property var screen: {
    const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    return Quickshell.screens.find(s => s.name === name) || Quickshell.screens[0]
  }

  LazyLoader {
    active: menu.opened

    PanelWindow {
      id: win
      screen: menu.screen
      anchors { top: true; bottom: true; left: true; right: true }
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
      WlrLayershell.namespace: "fabric-menu"

      readonly property int rowHeight: 52
      readonly property int pad: 18

      // The card can open under a resting pointer: the highlight follows the
      // mouse only once it has moved, so the menu opens on its first row.
      property point pointerAt: Qt.point(-1, -1)
      function pointerMoved(item, x, y) {
        const p = item.mapToItem(null, x, y)
        if (pointerAt.x < 0) { pointerAt = p; return false }
        if (p.x === pointerAt.x && p.y === pointerAt.y) return false
        pointerAt = Qt.point(1e9, 1e9)   // moved once: follow from now on
        return true
      }

      MouseArea { anchors.fill: parent; onClicked: menu.close() }

      Rectangle {
        id: card
        // Clipboard entries, emoji names, keybindings and prompt previews are long:
        // those get the wide card.
        width: menu.calcMode || (menu.current && ["clipboard", "emoji", "keybindings", "prompt", "list"].includes(menu.current.provider)) ? 520 : 300
        height: column.implicitHeight + 2 * win.pad
        anchors.centerIn: parent
        color: Theme.background
        border.color: Theme.panelBorder
        border.width: 2

        MouseArea { anchors.fill: parent }   // clicks inside do not close

        Column {
          id: column
          anchors { fill: parent; margins: win.pad }
          spacing: 4

          // Search line; shows where you are while it is empty.
          Item {
            width: parent.width
            height: 34

            Text {
              anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
              visible: input.text === ""
              color: Theme.muted
              font.family: Theme.fontFamily
              font.pixelSize: 15
              text: menu.current && menu.current.provider === "prompt" && menu.current.placeholder
                    ? "  " + menu.current.placeholder
                    : menu.stack.length ? "  " + menu.current.label + "…" : (menu.tree ? menu.tree.label : "")
            }

            TextInput {
              id: input
              anchors { left: parent.left; right: parent.right; leftMargin: 4; verticalCenter: parent.verticalCenter }
              color: Theme.foreground
              selectionColor: Theme.base02
              font.family: Theme.fontFamily
              font.pixelSize: 15
              focus: true
              text: menu.filter
              onTextEdited: { menu.filter = text; menu.cursor = 0 }

              Connections {
                target: menu
                function onPrefilled() { input.cursorPosition = input.text.length }
              }

              Keys.onPressed: (event) => {
                switch (event.key) {
                case Qt.Key_Down: menu.move(1); break
                case Qt.Key_Up: menu.move(-1); break
                case Qt.Key_Tab: menu.move(1); break
                case Qt.Key_Backtab: menu.move(-1); break
                case Qt.Key_Return: case Qt.Key_Enter: menu.activate(menu.cursor); break
                case Qt.Key_Escape: menu.back(); break
                case Qt.Key_Right:
                  if (text === "" && menu.rows[menu.cursor] && (menu.rows[menu.cursor].kind === "submenu" || menu.rows[menu.cursor].opens)) menu.activate(menu.cursor)
                  else return
                  break
                // Del: the row's second action (a plugin off); in the text
                // it deletes as usual.
                case Qt.Key_Delete:
                  if (cursorPosition < text.length || !menu.remove(menu.cursor)) return
                  break
                // Left and Backspace on an empty line go back a level; the
                // launcher has none (only Escape closes it).
                case Qt.Key_Left:
                  if (text === "" && !menu.inLauncher) menu.back(); else return
                  break
                case Qt.Key_Backspace:
                  if (text === "" && !menu.inLauncher) menu.back(); else if (text !== "") return
                  break
                default: return
                }
                event.accepted = true
              }
            }
          }

          ListView {
            id: list
            width: parent.width
            height: Math.min(contentHeight, Math.round(win.height * 0.7))
            clip: true
            model: menu.rows
            currentIndex: menu.cursor
            highlightMoveDuration: 0
            boundsBehavior: Flickable.StopAtBounds

            delegate: Item {
              id: row
              required property var modelData
              required property int index
              readonly property bool selected: index === menu.cursor
              readonly property color ink: modelData.muted ? Theme.muted
                                           : selected ? Theme.accent : Theme.foreground

              width: ListView.view.width
              // A prompt row wraps its line (the preview, a long message) to
              // two lines instead of cutting it off.
              readonly property bool wraps: modelData.kind === "prompt" || modelData.kind === "calc"
              height: wraps ? win.rowHeight + 22 : win.rowHeight

              Rectangle {
                anchors.fill: parent
                color: row.selected ? Theme.surface : "transparent"
              }

              // Glyph, or the app's own icon.
              Item {
                id: iconBox
                width: 40
                height: parent.height
                Text {
                  anchors.centerIn: parent
                  visible: row.modelData.image === ""
                  text: row.modelData.icon || (row.modelData.kind === "app" ? "" : "")
                  color: row.ink
                  font.family: Theme.fontFamily
                  font.pixelSize: 16
                }
                Image {
                  anchors.centerIn: parent
                  visible: row.modelData.image !== ""
                  source: row.modelData.image
                  width: 22; height: 22
                  sourceSize.width: 44; sourceSize.height: 44
                  asynchronous: true
                }
              }

              Column {
                anchors { left: iconBox.right; leftMargin: 6; right: keysText.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                Text {
                  width: parent.width
                  text: row.modelData.label
                  color: row.ink
                  elide: Text.ElideRight
                  wrapMode: row.wraps ? Text.Wrap : Text.NoWrap
                  maximumLineCount: row.wraps ? 2 : 1
                  font.family: Theme.fontFamily
                  font.pixelSize: 15
                }
                // The second line: where a search hit lives, or what the row
                // under the cursor does (two lines at most).
                Text {
                  width: parent.width
                  visible: text !== "" && (menu.filter !== "" || row.selected) && !row.modelData.keys
                  text: row.modelData.description
                  color: Theme.muted
                  elide: Text.ElideRight
                  wrapMode: row.selected && menu.filter === "" ? Text.Wrap : Text.NoWrap
                  maximumLineCount: row.selected && menu.filter === "" ? 2 : 1
                  font.family: Theme.fontFamily
                  font.pixelSize: 11
                }
              }

              // A keybinding row shows its keys on the right.
              Text {
                id: keysText
                anchors { right: chevron.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                text: row.modelData.keys || ""
                color: Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: 13
              }

              // A submenu shows a chevron, a `checked` row a tick while it holds.
              Text {
                id: chevron
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                text: row.modelData.checked ? "\uF00C" : row.modelData.kind === "submenu" || row.modelData.opens ? "" : ""
                color: row.modelData.checked ? Theme.base0B : Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: 15
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: (mouse) => { if (win.pointerMoved(this, mouse.x, mouse.y)) menu.cursor = row.index }
                onClicked: menu.activate(row.index)
              }
            }
          }
        }
      }

      // The keys of the row under the cursor, bottom left, in the same frame
      // as the capture modes' hint: Esc/← back, Enter/→ what the row does,
      // Del a row's second action (a plugin off). Not in the launcher.
      Rectangle {
        visible: !menu.inLauncher && hintText.text !== ""
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 20; bottomMargin: 20 }
        width: hintText.implicitWidth + 24
        height: 36
        color: Theme.background
        border.color: Theme.hintBorder
        border.width: Theme.hintBorderWidth

        Text {
          id: hintText
          anchors.centerIn: parent
          readonly property var row: menu.rows[menu.cursor]
          readonly property string enter: menu.enterLabel(row)
          readonly property string del: row && row.delLabel ? row.delLabel : ""
          text: ["Esc ← back"].concat(enter ? ["Enter → " + enter] : []).concat(del ? ["Del " + del] : []).join("     ")
          color: Theme.muted
          font.family: Theme.fontFamily
          font.pixelSize: 12
        }
      }
    }
  }
}
