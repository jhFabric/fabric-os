pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.components
import "Calc.js" as Calc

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
// same card with two tabs, each its own search pool with its own ranking:
// Runner (the apps, the launcher commands of the plugins and the user, and
// the calculator: a formula shows its result as the first row) and Files.
// Escape closes it — it never goes back into the menu.
//
// Opened from the bar's menu icon and by IPC, for key bindings:
//   fabric-ipc menu toggle root|apps|apps.install|update|onoff|…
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

  readonly property string basePath: (Quickshell.env("FABRIC_SH") || "/usr/share/fabric/sh") + "/../config/menu.json"
  FileView { id: baseFile; path: menu.basePath; watchChanges: true; onFileChanged: reload(); onLoaded: menu.rebuild() }
  JsonFile { id: userFile; domain: "menu"; onUpdated: menu.rebuild() }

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
        if (!e.label) continue // A partial override without a matching base row.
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

  // ---------------------------------------------------------------- setup

  // A plugin that is set up per user declares it once (plugin.json "setup",
  // fabric-plugin --help): `ready` holds once it is set up, `run` sets it up
  // (in fabric-dialog), `pending` holds while it waits for the next login,
  // `menu` is the path of its menu. From that come, here and nowhere else:
  // the row "Set up" first in that menu while it is not ready, "Log out to
  // finish" while it is pending, the launcher command "<name>: set up", and
  // the gate of every row of the plugin marked "needsSetup": shown only once
  // it is ready (and not pending).
  function setups() {
    const reg = Plugins.registry
    return Object.keys(reg).sort().filter(id => reg[id].enabled && reg[id].setup && reg[id].setup.ready && reg[id].setup.run)
      .map(id => Object.assign({ id: id, name: reg[id].setup.name || reg[id].name || id }, reg[id].setup))
  }
  function readyCondition(s) { return s.pending ? `(${s.ready}) && ! (${s.pending})` : s.ready }

  function gate(node, cond) {
    const out = Object.assign({}, node)
    if (node.needsSetup) out.when = node.when ? `(${cond}) && (${node.when})` : cond
    if (node.items) out.items = node.items.map(c => gate(c, cond))
    return out
  }

  // The generated rows, first in the menu at `path`.
  function addSetupRows(tree, path, s) {
    const rows = [{ id: "setup", label: "Set up", icon: "󰏗", action: "fabric-dialog " + s.run,
                    when: `! (${s.ready})`, description: s.description || "" }]
    if (s.pending) rows.push({ id: "relogin", label: "Log out to finish", icon: "󰍃", action: "uwsm stop",
                               when: s.pending, description: "The setup counts from the next login" })
    const ids = path.split(".")
    const walk = (node, depth) => {
      const out = Object.assign({}, node)
      if (depth === ids.length) {
        const rest = (node.items || []).filter(c => !rows.some(r => r.id === c.id))
        out.items = rows.concat(rest)
        return out
      }
      const items = (node.items || []).slice()
      const i = items.findIndex(c => c.id === ids[depth])
      if (i < 0) return node
      items[i] = walk(items[i], depth + 1)
      out.items = items
      return out
    }
    return walk(tree, 0)
  }

  function rebuild() {
    let t = parse(baseFile)
    if (!t) return
    const reg = Plugins.registry
    // "Install" for the plugins that offer it and are not on.
    const offers = Plugins.offers
    for (const id of Object.keys(offers).sort())
      if (!reg[id] || !reg[id].enabled && !reg[id].supersededBy) t = merge(t, offers[id])
    if (userFile.value) for (const id of Object.keys(reg).sort()) {
      const p = reg[id]
      if (!p.enabled || !p.menu) continue
      try { t = merge(t, p.setup && p.setup.ready ? gate(p.menu, readyCondition(p.setup)) : p.menu) }
      catch (e) { console.warn("Plugin", id, "invalid menu") }
    }
    const user = userFile.value
    if (user) for (const s of setups()) if (s.menu) {
      try { t = addSetupRows(t, s.menu, s) }
      catch (e) { console.warn("Plugin", s.id, "invalid setup menu") }
    }
    tree = user ? merge(t, user) : t
    stack = []
  }

  // A plugin installed, removed, switched on or off: its rows and commands follow.
  Connections {
    target: Plugins
    function onRegistryChanged() { menu.rebuild(); menu.rebuildCommands() }
    function onOffersChanged() { menu.rebuild() }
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
    property bool again: false       // asked for while it ran: once more after
    stdout: StdioCollector {
      onStreamFinished: {
        const ok = {}
        for (const line of text.split("\n")) if (line !== "") ok[guards.conds[Number(line)]] = true
        menu.whenOk = ok
        if (guards.again) { guards.again = false; guardTimer.restart() }
      }
    }
  }

  // They start 50 ms after the card opens, and the launcher asks only its
  // commands' ones: a burst of shells at the moment the card opened held it
  // back by 40–90 ms (measured on venus, 2026-12-15).
  Timer { id: guardTimer; interval: 50; onTriggered: menu.checkConditions() }

  function checkConditions() {
    if (!tree) return
    if (guards.running) { guards.again = true; return }
    const conds = inLauncher ? [] : conditions(tree, [])
    if (!inLauncher) for (const m of pluginParts("setupMenu")) conditions(m, conds)
    // A list row's own menu is not in the tree: its conditions carry the row.
    if (!inLauncher) for (const m of stack) conditions(m, conds)
    for (const c of commands) if (c.when && conds.indexOf(c.when) < 0) conds.push(c.when)
    if (!conds.length) return
    guards.conds = conds
    // Keep syntax errors and hangs in one condition out of its neighbours.
    guards.command = ["bash", "-c",
      'i=0; for c do (timeout -k 1 4 bash -c "$c" >/dev/null 2>&1 && echo "$i") & ((i++)); done; wait',
      "fabric-guards"].concat(conds)
    guards.running = true
  }

  // `hidden` rows exist only to be opened by IPC (the clipboard history).
  function shown(node) { return !node.hidden && (!node.when || whenOk[node.when] === true) }

  // ---------------------------------------------------------------- rows

  function itemRow(node, crumb) {
    return {
      kind: node.items || node.provider ? "submenu" : "action",
      node: node, label: node.label, icon: node.icon || "", image: "",
      description: crumb !== undefined ? crumb : "",
      checked: !!node.checked && whenOk[node.checked] === true
    }
  }

  function appRow(entry) {
    return {
      kind: "app", key: "app:" + entry.id, entry: entry, label: entry.name, icon: "",
      image: entry.icon ? Quickshell.iconPath(entry.icon, true) : "",
      description: ""
    }
  }

  // ---------------------------------------------------------------- commands

  // Launcher commands: a shown name, aliases that only find it, a bash
  // command. Fabric's come from the plugins that are on (plugin.json
  // "commands") and from share/config/commands.json, the
  // user's from ~/.config/fabric/commands.json, merged on top by id
  // ("hidden": true removes a shipped one); a new id of the user's is
  // *theirs* in the launcher. They are found by typing in the launcher
  // (tapping META), not in the menu's search.
  property var commands: []
  JsonFile { id: cmdUser; domain: "commands"; onUpdated: menu.rebuildCommands() }

  FileView {
    id: coreCommands
    path: menu.basePath.replace(/menu\.json$/, "commands.json")
    watchChanges: true
    onFileChanged: reload()
    onLoaded: menu.rebuildCommands()
  }

  function rebuildCommands() {
    const user = cmdUser.value
    if (!user) { commands = []; return }
    const list = []
    const reg = Plugins.registry
    for (const id of Object.keys(reg).sort()) {
      if (!reg[id].enabled || !reg[id].commands) continue
      try {
        for (const c of reg[id].commands) if (!list.some(x => x.id === c.id)) list.push(c)
      } catch (e) { console.warn("Plugin", id, "invalid commands") }
    }
    for (const c of (parse(coreCommands) || {}).commands || []) if (!list.some(x => x.id === c.id)) list.push(c)
    for (const st of setups()) if (!list.some(x => x.id === st.id + "-setup"))
      list.push({ id: st.id + "-setup", name: st.name + ": set up", icon: "󰏗",
                  command: "fabric-dialog " + st.run, when: `! (${st.ready})` })
    for (const u of (user && user.commands) || []) {
      const i = list.findIndex(c => c.id === u.id)
      if (i >= 0) list[i] = Object.assign({}, list[i], u)
      else list.push(Object.assign({ mine: true }, u))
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
    return { kind: c.argument ? "complete" : "action", key: "cmd:" + (c.id || c.name), node: { action: c.command }, fill: c.name + " ",
             label: c.name, aliases: c.aliases || [], icon: c.icon || Theme.glyph(0xF018D), image: "",
             description: (c.mine ? "Your command" : "Command") + (c.argument ? " · " + c.argument : "") }
  }

  // ---------------------------------------------------------------- arguments

  // A command with `argument` (a hint) takes the rest of the search line:
  // "ssh user@10.0.0.2" runs `fabric-ssh user@10.0.0.2`. Its optional
  // `suggest` command lists candidates (label<TAB>detail<TAB>value, like a
  // list menu), offered while typing: "ssh moth" offers "ssh mothership".
  property var suggested: ({ id: "", items: [] })

  Command {
    id: suggestProc
    property string forId: ""
    onOutput: (text) => {
      menu.suggested = { id: suggestProc.forId, items: suggestProc.rows(text).map(f => ({ label: f[0], detail: f[1] || "", value: f.length > 2 ? f[2] : f[0] })) }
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

  // ---------------------------------------------------------------- launcher

  // The launcher's two tabs, each a search pool of its own with its own
  // ranking; Tab and Shift+Tab switch them (Runner again on every open).
  // Runner: the apps, the commands and the calculator. Files: the home
  // folder (fabric-files), the picked ones first.
  readonly property var categories: ["Runner", "Files"]
  property int category: 0
  readonly property string categoryName: categories[category]

  Ranking { id: runnerRank; pool: "runner"; kinds: ["app:", "cmd:"] }
  Ranking { id: filesRank; pool: "files"; kinds: ["file:"] }

  // The ranking of the tab that is open.
  readonly property var ranking: categoryName === "Files" ? filesRank : runnerRank

  // Recently used files (GTK's list) start with a score below one pick, the
  // newest highest, so they come before files found by name alone.
  property var recentStart: ({})     // path -> start score
  Command {
    id: recentProc
    command: ["fabric-files", "recent", "30"]
    onOutput: (text) => {
      const paths = recentProc.rows(text).map(f => f[2] || f[0])
      const m = {}
      paths.forEach((p, i) => { m[p] = Math.round(0.75 * (1 - i / paths.length) * 100) / 100 })
      menu.recentStart = m
    }
  }
  function start(r) { return r.kind === "file" ? (recentStart[r.path] || 0) : 0 }

  function switchCategory(delta) {
    category = (category + delta + categories.length) % categories.length
    cursor = 0
    if (categoryName === "Files") { pruneFiles(); runFiles(); if (!recentProc.running) recentProc.running = true }
  }

  property var files: []             // [{ name, where, path, kind }] for filesFor
  property string filesFor: "\u0000"
  property bool filesLoading: false

  Timer { id: filesTimer; interval: 120; onTriggered: menu.runFiles() }

  Command {
    id: filesProc
    property string forText: ""
    onOutput: (text) => {
      menu.files = filesProc.rows(text).map(f => ({ name: f[0], where: f[1] || "", path: f[2] || f[0], kind: f[3] || "file" }))
      menu.filesFor = filesProc.forText
      menu.filesLoading = false
      if (menu.inLauncher && menu.categoryName === "Files" && menu.filter.trim() !== filesProc.forText) menu.runFiles()
    }
  }

  // Recent files on an empty line, else a search (the newest line wins).
  function runFiles() {
    if (!inLauncher || categoryName !== "Files" || filesProc.running) return
    const t = filter.trim()
    filesProc.forText = t
    filesLoading = true
    filesProc.command = t === "" ? ["fabric-files", "recent", "30"] : ["fabric-files", "search", t, "40"]
    filesProc.running = true
  }

  // Picked files that are gone leave the ranking (a share that is away
  // counts as there).
  Process {
    id: existsProc
    property var asked: []
    stdout: StdioCollector { id: existsOut }
    onExited: (code) => {
      if (code !== 0) return
      const keep = {}
      for (const p of existsOut.text.split("\n")) if (p !== "") keep["file:" + p] = true
      filesRank.prune("file:", keep)
    }
  }

  function pruneFiles() {
    const paths = filesRank.scoredFiles()
    if (!paths.length || existsProc.running) return
    existsProc.command = ["fabric-files", "exists"].concat(paths)
    existsProc.running = true
  }

  function home(path) {
    const h = Quickshell.env("HOME")
    return path === h || path.startsWith(h + "/") ? "~" + path.slice(h.length) : path
  }

  function fileRow(f) {
    return { kind: "file", key: "file:" + f.path, path: f.path, fileKind: f.kind, label: f.name,
             icon: f.kind === "dir" ? Theme.glyph(0xF024B) : Theme.glyph(0xF0214), image: "",
             description: home(f.path.slice(0, f.path.length - f.name.length - 1)) || "/" }
  }

  // A picked file from the ranking alone (its folder or file kind as picked).
  function scoredFileRow(path) {
    const item = filesRank.items["file:" + path] || {}
    return fileRow({ name: path.slice(path.lastIndexOf("/") + 1) || path, path: path, kind: item.kind || "file" })
  }

  // The launcher's rows for the search F (lower case, trimmed) in the open
  // tab. Rows rank by what was picked in that tab (its Ranking), then names
  // that start with the search, then by name (apps and commands alike).
  function launcherRows(f) {
    whenOk
    runnerRank.items; runnerRank.typed
    filesRank.items; filesRank.typed
    recentStart
    if (categoryName === "Files") {
      const fetched = filesFor === filter.trim() ? files : []
      const seen = {}
      const pool = filesRank.scoredFiles().map(scoredFileRow).concat(fetched.map(fileRow))
        .filter(r => !seen[r.key] && (seen[r.key] = true))
      if (!pool.length)
        return [{ kind: "info", label: filesLoading ? "…" : f === "" ? "No recent files" : "Nothing found",
                  icon: Theme.glyph(0xF0214), image: "", description: "", muted: true }]
      if (f === "") return order(pool, "", [""], filesRank).slice(0, 60)
      // The search found them by name already; the picked ones must match.
      const words = f.split(/\s+/)
      return order(pool.filter(r => fetched.some(x => "file:" + x.path === r.key) || matches(r, words)), f, words, filesRank).slice(0, 60)
    }
    // Runner: the commands and the apps; a formula's result on top.
    const pool = liveCommands().map(commandRow).concat(apps.map(appRow))
    if (f === "") return order(pool, "", [""], runnerRank).slice(0, 400)
    const words = f.split(/\s+/)
    const seen = {}
    const hits = pool.filter(r => matches(r, words)).filter(r => {
      if (!r.node || !r.node.action) return true
      if (seen[r.node.action]) return false
      return (seen[r.node.action] = true)
    })
    const result = Calc.evaluate(filter)
    return (result !== "" ? [calcRow(result)] : []).concat(order(hits, f, words, runnerRank).slice(0, 60))
  }

  // Sorted by rank in RANK (a tab's Ranking); ties by name, files in the
  // order the search found them (folders and short paths first). Names
  // compare as lower-case strings: localeCompare costs about 2 ms per
  // hundred calls in the shell's JavaScript, which made an empty launcher
  // line take 260 ms (venus).
  function order(rows, f, words, rank) {
    return rows.map((r, i) => {
        const lead = f !== "" && leads(r, words[0])
        return { r: r,
                 i: i, n: r.label.toLowerCase(), k: rank.rank(r.key, f, lead, start(r)) }
      })
      .sort((a, b) => b.k - a.k
                      || (a.r.kind === "file" && b.r.kind === "file" ? a.i - b.i : a.n < b.n ? -1 : a.n > b.n ? 1 : a.i - b.i))
      .map(x => x.r)
  }

  // ---------------------------------------------------------------- math

  // A formula typed in the Runner ("2+3*4", "19% of 240", Calc.js) shows its
  // one result as the first row; Enter copies it (the legend says so).
  // Nothing else changes:
  // the apps and commands that match follow below it.
  function calcRow(result) {
    return { kind: "calc", result: result, label: "= " + result, icon: Theme.glyph(0xF00EC), image: "", description: "" }
  }

  // ---------------------------------------------------------------- clipboard

  property var clips: []           // [{ id, preview }] from fabric-clipboard list

  Command {
    id: clipList
    command: ["fabric-clipboard", "list"]
    onOutput: (text) => {
      menu.clips = text.split("\n").filter(l => l !== "").map(l => {
        const tab = l.indexOf("\t")
        return { id: l.slice(0, tab), preview: l.slice(tab + 1).replace(/\s+/g, " ").trim() }
      })
    }
  }

  function clipRow(c) {
    const image = /^\[\[ binary data /.test(c.preview)
    return { kind: "clip", clip: c, label: image ? c.preview.replace(/^\[\[ binary data |\]\]$/g, "") : c.preview,
             icon: image ? "\uF03E" : "\uF0EA", image: "", description: "" }
  }

  // ---------------------------------------------------------------- emoji

  property var emojis: []          // [{ emoji, name, group }] from fabric-emoji list

  Command {
    id: emojiList
    command: ["fabric-emoji", "list"]
    onOutput: (text) => {
      menu.emojis = emojiList.rows(text).map(f => ({ emoji: f[0], name: f[1], group: f[2] || "" }))
    }
  }

  function emojiRow(e) {
    return { kind: "emoji", emoji: e.emoji, label: e.name, icon: e.emoji, image: "", description: e.group }
  }

  // ---------------------------------------------------------------- keybindings

  property var binds: []
  readonly property bool inBindings: !!current && current.provider === "keybindings"
  signal commandSaved(var command)
  signal bindingSaved(string error)
  signal editBinding(var binding)

  Command {
    id: bindList
    command: ["fabric-keybindings"]
    onOutput: (text) => {
      try { menu.binds = JSON.parse(text) }
      catch (e) { menu.binds = [] }
    }
  }

  Process {
    id: editBind
    stderr: StdioCollector { id: bindError }
    onExited: code => {
      if (menu.inBindings) bindList.running = true
      menu.bindingSaved(code ? bindError.text.trim() || "Keybind failed" : "")
    }
  }

  function changeBind(action, binding) {
    if (editBind.running || bindList.running) return
    editBind.command = ["fabric-keybindings", action, JSON.stringify(binding)]
    editBind.running = true
  }

  function bindRow(b) {
    const command = b.command && commands.find(c => c.id === b.target)
    const reserved = !b.target && ["esc", "escape", "code:9"].includes(b.combo.toLowerCase())
    return { kind: "binding", binding: b, reserved: reserved, label: command ? command.name : b.description, icon: Theme.glyph(0xF030C),
             image: "", description: b.keys, keys: b.profile ? "set by your profile  " + b.keys : b.keys, muted: !!b.disabled }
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

  onFilterChanged: {
    runPreview()
    if (inLauncher && categoryName === "Files") filesTimer.restart()
  }

  // A prompt or list with `stay` runs its action and comes back to the menu
  // above (a list reloads), instead of closing: editing several rows in a row.
  Process {
    id: stayProc
    property var prompt: null
    property bool offerKeybind: false
    stdout: StdioCollector { id: stayResult }
    onExited: code => {
      if (prompt && (menu.current !== prompt || code !== 0)) return
      if (!menu.opened) return
      if (menu.current && menu.current.provider === "prompt") {
        menu.stack = menu.stack.slice(0, -1)
        menu.promptContext = ""
        menu.filter = ""
        menu.cursor = 0
      }
      menu.loadProvider(menu.current)
      guardTimer.restart()         // its ticks may have changed
      if (prompt && prompt.action === "fabric-command --save") cmdUser.refresh()
      if (offerKeybind && stayResult.text.trim()) menu.commandSaved(JSON.parse(stayResult.text))
    }
  }

  function runStaying(command) {
    if (stayProc.running) return
    stayProc.prompt = current.provider === "prompt" ? current : null
    stayProc.offerKeybind = current.action === "fabric-command --save"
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
                              opens: !!node.open || !!pluginMenu(node, e.value), enterLabel: e.enterLabel,
                              delLabel: !node.del ? "" : e.delLabel !== null ? e.delLabel : (node.delLabel || "delete") }))
  }

  // A row's own menu (`open` of a list): its rows run their action with the
  // row's value, quoted for bash, and a row's `when` gets the value too
  // (`fabric-vm running NAME`: Shut down only while that machine runs).
  function rowMenu(row) {
    const q = "'" + String(row.value).replace(/'/g, "'\\''") + "'"
    return { label: row.label, icon: row.icon, description: row.description,
             items: row.node.open.items.map(it => Object.assign({}, it,
               it.action ? { action: it.action + " " + q } : {},
               it.when ? { when: it.when + " " + q } : {})) }
  }

  // Setup › Plugins (a list with "pluginMenus"): a plugin that is on and has
  // a "setupMenu" in its plugin.json opens that as its own menu — its
  // settings — with Details at the end (what Enter showed before).
  function pluginMenu(node, id) {
    if (!node.pluginMenus) return null
    const p = Plugins.registry[id]
    if (!p || !p.enabled || !p.setupMenu || !(p.setupMenu.items || []).length) return null
    return { id: id, label: p.name || id, icon: node.itemIcon || "", description: p.description || "",
             items: p.setupMenu.items.concat([{ id: "details", label: "Details", icon: Theme.glyph(0xF02FD),
                                                action: "fabric-dialog fabric-plugin act on " + quote(id) }]) }
  }

  // Del on the row under the cursor: a list's `del` with the row's value.
  function remove(index) {
    const row = rows[index]
    if (!row || row.kind !== "listitem" || !row.delLabel) return false
    const run = ["bash", "-c", row.node.del + ' "$1"', "fabric-menu", row.value]
    if (row.node.stay) runStaying(run)
    else { close(); Run.app(run) }
    return true
  }

  // What Enter does on a row, for the key hint.
  function enterLabel(row) {
    if (!row) return ""
    if (row.kind === "listitem") return row.opens ? "open" : (row.enterLabel || row.node.enterLabel || "choose")
    return ({ submenu: "open", action: "run", prompt: "run", app: "launch", calc: "copy", complete: "complete",
              emoji: "insert", clip: "paste", file: "open" })[row.kind] || ""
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

  // The first launcher of a session looked up every app's icon and took
  // about 230 ms more (venus); they are looked up once, a few seconds after
  // the shell starts, so the first open is as fast as the others.
  Timer { interval: 4000; running: true; onTriggered: menu.warmIcons() }

  function warmIcons() {
    for (const e of apps) if (e.icon) Quickshell.iconPath(e.icon, true)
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
        out.push(itemRow(c, crumb))
      if (c.items) flatten(c, here, out)
    }
    return out
  }

  function matches(row, words) {
    // A file is found by its name, not by the folders on its way.
    const hay = row.kind === "file" ? row.label.toLowerCase() :
                (row.label + " " + row.description + " " + (row.node && row.node.description || "") + " " + (row.aliases || []).join(" ") + " " +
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
    if (argument) return argumentRows(argument)
    if (current.provider === "list") {
      // Fixed rows of the menu (Users: Add user) follow the list.
      all = listRows(current).concat((current.items || []).filter(shown).map(n => itemRow(n)))
      if (f === "" || all[0].kind === "info") return all
    }
    else if (current.provider === "apps") return launcherRows(f)
    else if (current.provider === "emoji") all = emojis.map(emojiRow)
    else if (current.provider === "keybindings") all = binds.map(bindRow)
    else if (current.provider === "clipboard") all = clips.map(clipRow)
      .concat(clips.length ? [{ kind: "action", node: { action: "fabric-clipboard wipe" },
                                label: "Clear history", icon: "\uF1F8", image: "", description: "" }] : [])
    else if (f !== "") all = flatten(current, "", [])
    else return (current.items || []).filter(shown).map(n => itemRow(n, current.explain ? n.description || "" : undefined))
    if (f === "") return all
    const words = f.split(/\s+/)
    // A command that runs the same as a menu row (Reboot) shows once.
    const seen = {}
    const hits = all.filter(r => matches(r, words)).filter(r => {
      if (!r.node || !r.node.action || r.kind === "submenu") return true
      if (seen[r.node.action]) return false
      return (seen[r.node.action] = true)
    })
    if (inBindings) return hits
    // Rows whose label starts with the search come first.
    return hits.filter(r => leads(r, words[0]))
      .concat(hits.filter(r => !leads(r, words[0])))
      .slice(0, 60)
  }

  onRowsChanged: cursor = Math.max(0, Math.min(cursor, rows.length - 1))

  // ---------------------------------------------------------------- actions

  // Short paths for key bindings: `apps` (tapping META) is the launcher.
  readonly property var aliases: ({ "apps": "apps.launcher" })

  // Paths from before the regrouping of 2026-12-15 and the end of Setup ›
  // Plugins › Settings on 2026-12-16 (key bindings and menu.json files of
  // users): the longest old prefix is replaced by its new place.
  readonly property var renamed: ({
    "setup.launcher.commands": "toolbox.commands",
    "setup.cosmetics": "setup.appearance",
    "setup.security.sshd": "setup.security.ssh.server",
    "setup.security.ssh-agent": "setup.security.ssh.agent",
    "setup.security.docker": "setup.security.passwordless.docker",
    "setup.user.ssh-agent": "setup.security.ssh.agent",
    "setup.user.docker": "setup.security.passwordless.docker",
    "setup.user.nopasswd": "setup.security.passwordless.sudo",
    "setup.user.fingerprint": "setup.security.fingerprint",
    "setup.user.fido2": "setup.security.fido2",
    "setup.user.add": "setup.user.accounts.add",
    "tools.toggle": "setup.control.toggle",
    "tools.features": "setup.plugins.core",
    "setup.plugins.settings.files": "setup.plugins.core.files",
    "setup.plugins.settings.obsidian": "setup.plugins.core.obsidian",
    "setup.plugins.settings": "setup.plugins",
    "tools.doctor": "toolbox.system.doctor",
    "tools.dictation": "toolbox.ai.dictation",
    "toolbox.ai.models": "toolbox.ai.ollama",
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
    // A plugin's own menu is a row of a plugin list, not an item:
    // "setup.plugins.core.files" opens the files plugin's settings.
    for (const id of path.split(".")) {
      node = (node.items || []).find(c => c.id === id) || pluginMenu(node, id)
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
    category = 0
    loadProvider(trail[trail.length - 1])
    opened = true
    guardTimer.restart()
    if (inLauncher) pruneRanking()
  }

  // Apps and commands that are gone leave the ranking.
  function pruneRanking() {
    if (apps.length) {
      const keep = {}
      for (const a of apps) keep["app:" + a.id] = true
      runnerRank.prune("app:", keep)
    }
    if (commands.length) {
      const keep = {}
      for (const c of commands) keep["cmd:" + (c.id || c.name)] = true
      runnerRank.prune("cmd:", keep)
    }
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
    // Opened on its own (the welcome menu): nothing above it.
    else if (filter === "" && stack.length === 1 && current.hidden && current.items) close()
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
    // A pick in the launcher counts for the ranking of its tab (the
    // calculator's row has no key and never counts).
    if (inLauncher && row.key) {
      const top = rows.find(r => r.key)
      ranking.picked(row.key, filter, top && top.key, row.kind === "file" ? { kind: row.fileKind } : null)
    }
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
      Run.app(run)
    } else if (row.kind === "complete") {
      filter = row.fill          // "ssh " — now type the argument
      cursor = 0
      prefilled()
    } else if (row.kind === "calc") {
      const result = row.result
      close()
      Quickshell.execDetached(["bash", "-c", 'wl-copy -- "$1" >/dev/null 2>&1; notify-send -a "Fabric OS" "Copied" "$1"', "fabric-menu", result])
    } else if (row.kind === "emoji") {
      close()
      Quickshell.execDetached(["fabric-emoji", "pick", row.emoji])
    } else if (row.kind === "clip") {
      close()
      Quickshell.execDetached(["fabric-clipboard", "paste", row.clip.id])
    } else if (row.kind === "file") {
      close()
      Run.app(["xdg-open", row.path])
    } else if (row.kind === "app") {
      close()
      // uwsm refuses desktop IDs with spaces ("Home Space.desktop", Steam's
      // game launchers): those run by their command line.
      if (/\s/.test(row.entry.id)) Run.app(row.entry.command)
      else Run.app([row.entry.id + ".desktop"])
    } else if (row.kind === "listitem") {
      const own = pluginMenu(row.node, row.value)
      if (row.node.open || own) {
        stack = stack.concat([own || rowMenu(row)])
        filter = ""
        cursor = 0
        guardTimer.restart()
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
      Run.app(run)
    } else if (row.kind === "binding") {
      if (row.reserved) return
      if (row.binding.disabled) changeBind("enable", row.binding)
      else editBinding(row.binding)
    } else if (row.kind === "info") {
      return
    } else {
      if (row.node.stay) { runStaying(["bash", "-c", row.node.action]); return }
      close()
      Run.cmd(row.node.action)
    }
  }

  function move(delta) {
    if (rows.length) cursor = (cursor + delta + rows.length) % rows.length
  }

  // Keys open the menu through Hyprland's global shortcuts
  // (`hl.dsp.global("fabric:menu-<path>")`, fabric.menu_key in Lua): no
  // `qs ipc` process per key press, which was about 30 ms of the 55 it took
  // the card to show (venus). A key bound on release (tapping META) may
  // send only `released`: the first of the two counts, the other is
  // ignored.
  readonly property var shortcutPaths: ["root", "apps", "onoff", "clipboard", "displays", "emoji", "keybindings"]
  property double shortcutAt: 0

  function shortcut(path) {
    const now = Date.now()
    if (now - shortcutAt < 250) return
    shortcutAt = now
    toggle(path)
  }

  Variants {
    model: menu.shortcutPaths
    GlobalShortcut {
      required property string modelData
      appid: "fabric"
      name: "menu-" + modelData
      description: "Fabric OS menu: " + modelData
      onPressed: menu.shortcut(modelData)
      onReleased: menu.shortcut(modelData)
    }
  }

  IpcHandler {
    target: "menu"
    function toggle(path: string): void { menu.toggle(path) }
    function open(path: string): void { menu.open(path) }
    function close(): void { menu.close() }
    // Opens a menu with a search already typed in (scripts, tests):
    //   fabric-ipc menu search apps "19% of 240"
    function search(path: string, text: string): void { menu.open(path); menu.filter = text; menu.prefilled() }
  }

  // ---------------------------------------------------------------- window

  readonly property var screen: Screens.focused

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
        // The launcher is wide enough for its categories, Files for paths.
        width: menu.inLauncher ? (menu.categoryName === "Files" ? 560 : 460)
             : (menu.current && ["clipboard", "emoji", "keybindings", "prompt", "list"].includes(menu.current.provider)) || menu.current && menu.current.explain ? 520 : 300
        height: column.implicitHeight + 2 * win.pad
        anchors.centerIn: parent
        color: Theme.background
        border.color: Theme.panelBorder
        border.width: Theme.panelBorderWidth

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
              font.pixelSize: Theme.textSize
              text: menu.current && menu.current.provider === "prompt" && menu.current.placeholder
                    ? "  " + menu.current.placeholder
                    : menu.stack.length ? "  " + menu.current.label + "…" : (menu.tree ? menu.tree.label : "")
            }

            TextInput {
              id: input
              anchors { left: parent.left; right: parent.right; leftMargin: 4; verticalCenter: parent.verticalCenter }
              color: Theme.foreground
              selectionColor: Theme.selection
              font.family: Theme.fontFamily
              font.pixelSize: Theme.textSize
              focus: true
              text: menu.filter
              onTextEdited: { menu.filter = text; menu.cursor = 0 }

              Connections {
                target: menu
                function onPrefilled() { input.cursorPosition = input.text.length }
              }

              Keys.onPressed: (event) => {
                if (menu.inBindings && event.key === Qt.Key_N && event.modifiers === Qt.ControlModifier) {
                  if (!event.isAutoRepeat) editor.start()
                  event.accepted = true
                  return
                }
                switch (event.key) {
                case Qt.Key_Down: menu.move(1); break
                case Qt.Key_Up: menu.move(-1); break
                // Tab switches the launcher's category, elsewhere it moves.
                case Qt.Key_Tab: if (menu.inLauncher) menu.switchCategory(1); else menu.move(1); break
                case Qt.Key_Backtab: if (menu.inLauncher) menu.switchCategory(-1); else menu.move(-1); break
                case Qt.Key_Return: case Qt.Key_Enter: menu.activate(menu.cursor); break
                case Qt.Key_Escape: menu.back(); break
                case Qt.Key_Right:
                  if (text === "" && menu.rows[menu.cursor] && (menu.rows[menu.cursor].kind === "submenu" || menu.rows[menu.cursor].opens)) menu.activate(menu.cursor)
                  else return
                  break
                // Del: the row's second action (a plugin off); in the text
                // it deletes as usual.
                case Qt.Key_Delete:
                  if (menu.inBindings && cursorPosition === text.length) {
                    const row = menu.rows[menu.cursor]
                    const drop = event.modifiers & Qt.ControlModifier
                    if (!event.isAutoRepeat && row && !row.reserved && (drop || !row.muted))
                      menu.changeBind(drop ? "delete" : "disable", row.binding)
                  } else if (cursorPosition < text.length || !menu.remove(menu.cursor)) return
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

          // The launcher's tabs under its search line; Tab switches (the key
          // hint at the bottom left says so).
          Row {
            visible: menu.inLauncher && !menu.argument
            leftPadding: 4
            spacing: 14
            bottomPadding: 4

            Repeater {
              model: menu.categories
              Text {
                required property string modelData
                required property int index
                text: modelData
                color: index === menu.category ? Theme.accent : Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                font.bold: index === menu.category
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: menu.switchCategory(parent.index - menu.category) }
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

              opacity: modelData.kind === "binding" && modelData.muted ? 0.55 : 1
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
                  font.pixelSize: Theme.textSize
                }
                // The second line: where a search hit lives, or what the row
                // under the cursor does (two lines at most).
                Text {
                  width: parent.width
                  visible: text !== "" && (menu.filter !== "" || row.selected || row.modelData.kind === "file" || !!menu.current && !!menu.current.explain) && !row.modelData.keys
                  text: row.modelData.description
                  color: Theme.muted
                  elide: Text.ElideRight
                  wrapMode: row.selected && menu.filter === "" ? Text.Wrap : Text.NoWrap
                  maximumLineCount: row.selected && menu.filter === "" ? 2 : 1
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.textXs
                }
              }

              // A keybinding row shows its keys on the right.
              Text {
                id: keysText
                anchors { right: chevron.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                text: row.modelData.keys || ""
                color: Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textMd
              }

              // A submenu shows a chevron, a `checked` row a tick while it holds.
              Text {
                id: chevron
                anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                text: row.modelData.checked ? "\uF00C" : row.modelData.kind === "submenu" || row.modelData.opens ? "" : ""
                color: row.modelData.checked ? Theme.active : Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.textSize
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

      MouseArea {
        anchors.fill: parent
        visible: ask.visible || editor.visible || failure.visible
        z: 99
        onClicked: {
          if (editor.visible) editor.cancel()
          else if (ask.visible) ask.cancel()
          else failure.cancel()
        }
      }
      MessageBox {
        id: ask
        property var saved
        onChosen: i => { if (i === 0) editor.start(saved); else input.forceActiveFocus() }
        onCancelled: input.forceActiveFocus()
      }
      MessageBox {
        id: failure
        onChosen: input.forceActiveFocus()
        onCancelled: input.forceActiveFocus()
      }
      KeybindMessage {
        id: editor
        hasCommands: true
        commands: menu.liveCommands().filter(c => !menu.setups().some(s => s.id + "-setup" === c.id))
        onSave: binding => menu.changeBind(binding.previous ? "edit" : "add", binding)
        onCancelled: input.forceActiveFocus()
      }
      Connections {
        target: menu
        function onEditBinding(binding) { editor.start(null, binding) }
        function onCommandSaved(command) {
          ask.saved = command
          ask.open("Create Keybind?", ["Yes", "No"])
        }
        function onBindingSaved(error) {
          if (editor.visible) {
            if (error) { editor.error = error; editor.forceActiveFocus() }
            else editor.cancel()
          } else if (error) failure.open(error, ["OK"])
        }
      }

      // The legend: the keys of the row under the cursor, bottom left
      // (components/LegendBox.qml). One key, one word: Esc Back / Esc Close,
      // ⏎ what the row does, Del a row's second action, Tab Cycle between
      // the launcher's tabs.
      LegendBox {
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: Theme.legendMargin; bottomMargin: Theme.legendMargin }
        readonly property var row: menu.rows[menu.cursor]
        readonly property string enter: menu.enterLabel(row)
        readonly property string del: row && row.delLabel ? row.delLabel : ""
        function word(w) { return w.charAt(0).toUpperCase() + w.slice(1) }
        keys: ask.visible ? ask.keys : failure.visible ? failure.keys
              : editor.visible ? (editor.recording ? ["Esc Cancel"] : ["Esc Cancel", "⏎ Confirm"].concat(
                  editor.hasCommands && !editor.chordOnly ? ["Tab Cycle"] : []))
              : menu.inBindings ? ["Esc Back", "Ctrl+N New"].concat(!row || row.reserved ? []
                  : row.muted ? ["⏎ Enable", "Ctrl+Del Delete"] : ["⏎ Edit", "Del Disable", "Ctrl+Del Delete"])
              : (menu.inLauncher ? ["Esc Close", "Tab Cycle"] : ["Esc Back"])
                .concat(enter ? ["⏎ " + word(enter)] : []).concat(del ? ["Del " + word(del)] : [])
      }
    }
  }
}
