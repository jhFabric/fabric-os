pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The installed plugins, as `fabric-plugin list --json` reports them:
// { "<id>": { "dir": …, "name": …, "widgets": { "<name>": "<file>" },
//             "overlays": { "<name>": "<file>" }, … } }.
// Read again whenever ~/.config/fabric/plugins.json changes (fabric-plugin
// touches it after an install, a removal, enable or disable).
Singleton {
  id: plugins

  property var registry: ({})

  // "<plugin>.<widget>" → file URL of the widget's QML, or "" when unknown.
  // A bare "<plugin>" is the widget named like its plugin ("weather").
  function widget(ref) {
    const dot = ref.indexOf(".")
    if (dot === 0) return ""
    const id = dot < 0 ? ref : ref.slice(0, dot)
    const name = dot < 0 ? ref : ref.slice(dot + 1)
    const p = registry[id]
    const f = p && p.enabled !== false && p.widgets ? p.widgets[name] : ""
    return f ? "file://" + f : ""
  }

  // File URLs of the overlays of every plugin that is on (shell.qml makes
  // each once): cards and panels of their own, opened over IPC.
  readonly property var overlays: {
    const out = []
    for (const id in registry) {
      const p = registry[id]
      if (p.enabled === false || !p.overlays) continue
      for (const name in p.overlays) out.push("file://" + p.overlays[name])
    }
    return out
  }

  property bool pending: false
  function refresh() {
    if (list.running) pending = true
    else list.running = true
  }

  Process {
    id: list
    command: ["fabric-plugin", "list", "--json"]
    running: true
    onExited: if (plugins.pending) { plugins.pending = false; Qt.callLater(plugins.refresh) }
    stdout: StdioCollector {
      onStreamFinished: {
        try { plugins.registry = text.trim() === "" ? {} : (JSON.parse(text) || {}) }
        catch (e) { console.warn("fabric-plugin list: invalid response"); plugins.registry = {} }
      }
    }
  }

  FileView {
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config")
          + "/fabric/plugins.json"
    watchChanges: true
    printErrors: false
    onFileChanged: plugins.refresh()
  }

  FileView {
    path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config")
          + "/fabric/features.json"
    watchChanges: true
    printErrors: false
    onFileChanged: plugins.refresh()
  }

  // Written by a pacman hook (80-fabric-plugins.hook) whenever a plugin
  // package comes, changes or goes, so `pacman -S fabric-plugin-…` shows up
  // without a shell restart.
  FileView {
    path: "/var/lib/fabric/plugins.stamp"
    watchChanges: true
    printErrors: false
    onFileChanged: plugins.refresh()
  }
}
