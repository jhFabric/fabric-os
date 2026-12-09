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

  // obsidian: the vault picker. "standalone" = its own bar icon,
  // "notebook" = right click on the notebook button, "off".
  property string obsidian: "standalone"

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
    obsidian = ["standalone", "notebook", "off"].indexOf(f.obsidian) >= 0 ? f.obsidian : "standalone"
  }
}
