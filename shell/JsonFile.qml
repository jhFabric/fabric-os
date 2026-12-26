import QtQuick
import Quickshell
import Quickshell.Io
import qs.components

// CLI and shell read the same validated personal layer. A file event during
// a read requests one fresh read, including after an editor's atomic rename.
Scope {
  id: root
  required property string domain
  property var value: null
  signal updated()
  function refresh() { reader.refresh() }
  FileView {
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config")
          + "/fabric/" + root.domain + ".json"
    watchChanges: true
    printErrors: false
    onFileChanged: root.refresh()
  }
  Command {
    id: reader
    command: ["python3", "/usr/share/fabric/python/fabric_config.py", "read", root.domain]
    onOutput: (text) => {
      try { root.value = JSON.parse(text) }
      catch (e) { root.value = null; console.warn("Unavailable configuration", root.domain) }
      root.updated()
    }
  }
  Component.onCompleted: refresh()
}
