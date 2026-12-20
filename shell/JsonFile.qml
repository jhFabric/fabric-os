import QtQuick
import Quickshell
import Quickshell.Io

// CLI and shell read the same validated personal layer. A file event during
// a read requests one fresh read, including after an editor's atomic rename.
Scope {
  id: root
  required property string domain
  property var value: null
  property bool pending: false
  signal updated()
  function refresh() {
    if (reader.running) pending = true
    else reader.running = true
  }
  FileView {
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config")
          + "/fabric/" + root.domain + ".json"
    watchChanges: true
    printErrors: false
    onFileChanged: root.refresh()
  }
  Process {
    id: reader
    command: ["python3", "/usr/share/fabric/python/fabric_config.py", "read", root.domain]
    stdout: StdioCollector {
      onStreamFinished: {
        try { root.value = JSON.parse(text) }
        catch (e) { root.value = null; console.warn("Unavailable configuration", root.domain) }
        root.updated()
      }
    }
    onExited: if (root.pending) { root.pending = false; Qt.callLater(root.refresh) }
  }
  Component.onCompleted: refresh()
}
