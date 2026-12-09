pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The optional parts of the desktop, as chosen in Menu › Features
// (bin/fabric-feature writes ~/.config/fabric/features.json; the shell
// follows the file live). A feature missing from the file has the default
// below, so a fresh install and an old file both work.
Singleton {
  id: features

  // obsidian: what a left click on the Obsidian (notebook) button does:
  // "picker" the vault picker, "overlay" the notebook overlay.
  property string obsidian: "picker"

  FileView {
    path: Quickshell.env("HOME") + "/.config/fabric/features.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: features.apply(text())
    onLoadFailed: features.apply("{}")
  }

  function apply(json) {
    let f = {}
    try { f = JSON.parse(json) || {} } catch (e) {}
    obsidian = f.obsidian === "overlay" ? "overlay" : "picker"
  }
}
