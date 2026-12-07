pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The wallpaper state: the current picture (~/.config/fabric/wallpaper, set by
// bin/fabric-wallpaper) and the pictures in ~/Pictures/Wallpaper to choose
// from. IPC target "wallpaper": pick (open the picker, as SUPER+CTRL+SPACE
// does), next, previous.
Singleton {
  id: root

  property string current: ""
  property var images: []          // absolute paths, sorted by name
  property bool pickerOpen: false

  FileView {
    path: Quickshell.env("HOME") + "/.config/fabric/wallpaper"
    watchChanges: true
    printErrors: false             // no file is a normal state: no wallpaper
    onFileChanged: reload()
    onLoaded: root.current = text().trim()
    onLoadFailed: root.current = ""
  }

  Process {
    id: lister
    command: ["fabric-wallpaper", "list"]
    stdout: StdioCollector {
      onStreamFinished: root.images = text.split("\n").filter(l => l !== "")
    }
  }

  // The folder is read again each time the picker opens, so new pictures show.
  function refresh() { if (!lister.running) lister.running = true }

  function set(path) { Quickshell.execDetached(["fabric-wallpaper", "set", path]) }

  function name(path) {
    const file = path.slice(path.lastIndexOf("/") + 1)
    const dot = file.lastIndexOf(".")
    return dot > 0 ? file.slice(0, dot) : file
  }

  function open() { refresh(); pickerOpen = true }

  IpcHandler {
    target: "wallpaper"
    function pick(): void { if (root.pickerOpen) root.pickerOpen = false; else root.open() }
    function next(): void { Quickshell.execDetached(["fabric-wallpaper", "next"]) }
    function previous(): void { Quickshell.execDetached(["fabric-wallpaper", "prev"]) }
  }
}
