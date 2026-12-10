import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.components

// The todo button. Left click: the list picker, like the Obsidian vault
// picker; choosing a list gives a field that adds todos to it, one per
// Enter, so a shopping round goes in one go (Esc goes back to the lists).
// One sync follows a round: 4 s after the last todo, or when the panel
// closes, not one per todo.
// Right click: the pad, `pad` in bar.json (a command showing every todo,
// e.g. a full todo app); without one, `fabric-todo pad`.
//
// Lists come from todoman (`fabric-todo lists`). bar.json's "lists" picks
// and orders them and gives them names:
//   {"id": "todo", "pad": "~/bin/my-todos",
//    "lists": [["perso", "Personal"], ["fam-einkauf", "Shopping"]]}
// Without it every list shows, by its own name.
BarButton {
  id: root

  property string pad: ""
  property var lists: []             // bar.json: [[id, name], …]
  property var found: []             // [{ id, name }] from todoman
  readonly property var shown: lists.length
    ? lists.map(l => ({ id: l[0], name: l[1] || l[0] }))
    : found
  property var chosen: null          // the list being added to
  property var added: []             // what went in this round
  property string error: ""

  icon: Qt.resolvedUrl("todo.svg")
  tooltip: "Add a todo — right click: all todos"
  active: popup.opened
  onClicked: (button) => {
    if (button === Qt.LeftButton) popup.toggle()
    else if (button === Qt.RightButton) Run.cmd(pad !== "" ? pad : "fabric-todo pad")
  }

  // The field takes the typing both ways: focused when the panel has the
  // keyboard (after a click into it), as the panel's textTarget while the
  // bar holds it (the panel used by keys alone).
  function choose(l) {
    chosen = l
    added = []
    error = ""
    popup.setNav(null)
    popup.textTarget = field
    Qt.callLater(() => field.takeFocus())
  }
  function back() {
    chosen = null
    error = ""
    popup.textTarget = null
    Qt.callLater(() => { popup.takeKeys(); const n = popup.navItems(); if (n.length) popup.setNav(n[0]) })
  }
  function add(text) {
    const t = text.trim()
    if (t === "" || !chosen || adder.running) return
    adder.summary = t
    adder.command = ["fabric-todo", "add", chosen.id, t]
    adder.running = true
  }

  Process {
    id: reader
    command: ["fabric-todo", "lists"]
    stdout: StdioCollector {
      onStreamFinished: root.found = text.split("\n").filter(l => l !== "").map(l => {
        const f = l.split("\t")
        return { id: f[0], name: f[1] || f[0] }
      })
    }
  }
  Process {
    id: adder
    property string summary: ""
    onExited: (code) => {
      if (code === 0) { root.added = [summary].concat(root.added); root.error = ""; syncLater.restart() }
      else root.error = "Could not add “" + summary + "”"
    }
  }

  Timer { id: syncLater; interval: 4000; onTriggered: Quickshell.execDetached(["fabric-todo", "sync"]) }
  Connections {
    target: popup
    function onOpenedChanged() { if (!popup.opened && syncLater.running) { syncLater.stop(); Quickshell.execDetached(["fabric-todo", "sync"]) } }
  }

  Popup {
    id: popup
    owner: root
    name: "todo"
    contentWidth: 300
    onAboutToOpen: {
      popup.textTarget = null
      root.chosen = null
      root.added = []
      root.error = ""
      if (!root.lists.length && !reader.running) reader.running = true
      keyTimer.restart()
    }
    Timer {
      id: keyTimer; interval: 80
      onTriggered: { popup.takeKeys(); const n = popup.navItems(); if (n.length) popup.setNav(n[0]) }
    }

    Column {
      width: parent.width
      spacing: 2

      // The lists
      Heading { visible: root.chosen === null; text: "Add a todo to" }
      Label {
        visible: root.chosen === null && root.shown.length === 0
        text: "No todo lists (todoman has none)"
        color: Theme.muted
      }
      Repeater {
        model: root.chosen === null ? root.shown : []
        Row2 {
          required property var modelData
          icon: Theme.glyph(0xF0134)
          text: modelData.name
          onClicked: root.choose(modelData)
        }
      }

      // Adding to the chosen list
      Heading { visible: root.chosen !== null; text: root.chosen ? root.chosen.name : "" }
      Field {
        id: field
        visible: root.chosen !== null
        width: parent.width
        height: 32
        placeholder: "New todo — Enter adds, Esc: lists"
        onAccepted: { const t = text; text = ""; root.add(t) }
        onKey: (e) => { if (e.key === Qt.Key_Escape) { text = ""; root.back(); e.accepted = true } }
      }
      Label {
        visible: root.error !== ""
        text: root.error
        color: Theme.base08
      }
      Item { visible: root.chosen !== null && root.added.length > 0; width: 1; height: 4 }
      Repeater {
        model: root.chosen !== null ? root.added : []
        Label {
          required property string modelData
          width: parent.width
          text: Theme.glyph(0xF012C) + "  " + modelData
          color: Theme.muted
          elide: Text.ElideRight
        }
      }
    }
  }
}
