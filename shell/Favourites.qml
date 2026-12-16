pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Favourites in pickers (a design rule for every Fabric plugin): wherever a
// panel offers a choice without a search field — the Obsidian vault picker,
// the WireGuard tunnels — `f` on the row under the key cursor makes it that
// picker's favourite (again: no favourite). The next time the picker opens,
// the key cursor starts on it, so Enter is enough. One favourite per
// picker, kept in ~/.local/state/fabric/favourites.json as
// {"<picker>": "<row key>"}. Lists with a search field (the menu, the
// launcher) are not pickers in this sense: there `f` is typed.
//
// A panel takes part with `favourites: "<picker>"` (Popup.qml); its rows
// carry `favKey` (Row2, Switch, or any navigable item with that property).
Singleton {
  id: favs

  readonly property string dir: Quickshell.env("HOME") + "/.local/state/fabric"
  property var map: ({})

  FileView {
    id: file
    path: favs.dir + "/favourites.json"
    watchChanges: true
    printErrors: false
    atomicWrites: true
    onFileChanged: reload()
    onLoaded: { try { favs.map = JSON.parse(text()) || {} } catch (e) { favs.map = {} } }
    onLoadFailed: favs.map = {}
    onSaveFailed: mkdir.running = true
  }

  Process {
    id: mkdir
    command: ["mkdir", "-p", favs.dir]
    onExited: (code) => { if (code === 0) favs.save() }
  }

  function save() { file.setText(JSON.stringify(map) + "\n") }

  function get(picker) { return map[picker] || "" }
  function is(picker, key) { return key !== "" && map[picker] === key }

  // KEY becomes PICKER's favourite, or stops being it.
  function toggle(picker, key) {
    if (!picker || !key) return
    const m = Object.assign({}, map)
    if (m[picker] === key) delete m[picker]
    else m[picker] = key
    map = m
    save()
  }
}
