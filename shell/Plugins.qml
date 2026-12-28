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
  function widget(ref) { return find(ref).url }

  // The same with `moved`: true when the plugin under that id is not on and
  // the one it was renamed to (or a personal copy under its former id)
  // stands in. The registry takes renames from the packaged index.
  function find(ref) {
    const dot = ref.indexOf(".")
    if (dot === 0) return { url: "", moved: false }
    const id = dot < 0 ? ref : ref.slice(0, dot)
    const name = dot < 0 ? ref : ref.slice(dot + 1)
    const url = (key, widget) => {
      const p = registry[key]
      const f = p && p.enabled !== false && p.widgets ? p.widgets[widget] : ""
      return f ? "file://" + f : ""
    }
    if (registry[id] && registry[id].enabled !== false) return { url: url(id, name), moved: false }
    for (const key in registry) {
      const p = registry[key]
      if (p.enabled === false || (p.renamedTo !== id && !(p.renamedFrom || []).includes(id))) continue
      // The widget named like its plugin was renamed along with it.
      return { url: url(key, name) || (name === id ? url(key, key) : ""), moved: true }
    }
    return { url: "", moved: false }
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

  // Menu rows that offer a plugin of Fabric's while it is not on, by plugin
  // id ("offer" in its plugin.json, prepared in the packaged index).
  property var offers: ({})
  FileView {
    path: Quickshell.env("FABRIC_PLUGIN_INDEX") || "/usr/share/fabric/plugin-index.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        const index = JSON.parse(text()), out = {}
        for (const id in index) if (index[id].offer) out[id] = index[id].offer
        plugins.offers = out
      } catch (e) { console.warn("plugin index: invalid") }
    }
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

    // The helper's diagnosis (a file or plugin id, never file contents)
    // reaches the shell journal as a warning, stripped of ANSI escapes and
    // bounded in length. A failed run without any output is reported too.
    // A healthy run stays silent; registry handling and re-reading are
    // unchanged.
    property int exitCode: 0
    property bool hasExited: false
    property bool stderrDone: false
    property bool diagnosed: false

    // Each run is judged only by its own exit code and output: the markers
    // are reset when the process starts, so no earlier run can suppress or
    // repeat a report, whatever order exit and stream end arrive in. This
    // covers restarts over pending as well; a late signal of an earlier run
    // meets fresh markers.
    onStarted: {
      exitCode = 0
      hasExited = false
      stderrDone = false
      diagnosed = false
    }

    function reportFailure() {
      if (!hasExited || !stderrDone || diagnosed || exitCode === 0) return
      console.warn("fabric-plugin list: failed with exit " + exitCode + " and no diagnosis")
    }

    onExited: (code) => {
      exitCode = code
      hasExited = true
      reportFailure()
      if (plugins.pending) { plugins.pending = false; Qt.callLater(plugins.refresh) }
    }
    stdout: StdioCollector {
      onStreamFinished: {
        try { plugins.registry = text.trim() === "" ? {} : (JSON.parse(text) || {}) }
        catch (e) { console.warn("fabric-plugin list: invalid response"); plugins.registry = {} }
      }
    }
    stderr: StdioCollector {
      onStreamFinished: {
        list.stderrDone = true
        const clean = text.replace(/\x1b\[[0-9;?]*[ -/]*[@-~]/g, "").trim()
        if (clean === "") { list.reportFailure(); return }
        list.diagnosed = true
        console.warn("fabric-plugin list: " + (clean.length > 400 ? clean.slice(0, 400) + " […]" : clean))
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
