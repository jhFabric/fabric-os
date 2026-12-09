import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.components

// Obsidian's vaults: a click lists every vault Obsidian knows (newest first),
// choosing one opens it as a normal window or goes to it when it is open
// (bin/fabric-obsidian). A vault that lives in a special workspace — the JH
// Notebook overlay — is shown there, since Obsidian keeps one window per vault.
//
// Menu › Features › Obsidian picks where the picker sits:
//   standalone  its own icon next to the notebook (this button)
//   notebook    right click on the notebook button (`host`); no own icon
//   off         neither; META+SHIFT+O then lists the vaults in the menu
// META+SHIFT+O runs `fabric-obsidian pick`, which opens this panel by name.
BarButton {
  id: root

  property Item host: null           // the notebook button, in "notebook" mode
  property var vaults: []            // [{ name, path, state }]
  property int sel: 0

  visible: Features.obsidian === "standalone"
  text: Theme.glyph(0xF125F)        // bookshelf: the vaults (rows use the Obsidian glyph)
  fontSize: Theme.fontSize + 2
  tooltip: "Obsidian vaults"
  active: popup.opened && popup.owner === root
  onClicked: (button) => { if (button === Qt.LeftButton) popup.toggle() }

  function refresh() { if (!read.running) read.running = true }
  function toggle() { popup.toggle() }

  function open(v) {
    if (!v) return
    Popups.close()
    Quickshell.execDetached(["fabric-obsidian", "open", v.name])
  }

  Process {
    id: read
    command: ["fabric-obsidian", "vaults"]
    stdout: StdioCollector {
      onStreamFinished: {
        root.vaults = text.split("\n").filter(l => l !== "").map(l => {
          const f = l.split("\t")
          return { name: f[0], path: f[1] || "", state: f[2] || "closed" }
        })
        root.sel = Math.min(root.sel, Math.max(0, root.vaults.length - 1))
      }
    }
  }

  Popup {
    id: popup
    owner: Features.obsidian === "notebook" && root.host ? root.host : root
    name: "obsidian"                 // fabric-obsidian pick; not used while off
    contentWidth: 300
    onAboutToOpen: { root.sel = 0; root.refresh(); keyTimer.restart() }

    // The keyboard comes to the panel once something in it has focus.
    Timer { id: keyTimer; interval: 80; onTriggered: keys.forceActiveFocus() }

    Column {
      width: parent.width
      spacing: 2

      Item {
        id: keys
        width: 1; height: 1
        Keys.onPressed: (e) => {
          const n = root.vaults.length
          if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) { if (n) root.sel = (root.sel + 1) % n; e.accepted = true }
          else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) { if (n) root.sel = (root.sel - 1 + n) % n; e.accepted = true }
          else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { root.open(root.vaults[root.sel]); e.accepted = true }
        }
      }

      Heading { text: "Obsidian" }
      Label {
        visible: root.vaults.length === 0
        text: "No vaults yet — open one in Obsidian first"
        color: Theme.muted
      }
      Repeater {
        model: root.vaults
        Item {
          required property var modelData
          required property int index
          width: parent.width
          height: row.height
          Rectangle {
            anchors.fill: parent
            color: index === root.sel ? Theme.surface : "transparent"
          }
          Row2 {
            id: row
            icon: ""
            text: modelData.name
            detail: modelData.path.replace(Quickshell.env("HOME"), "~")
            value: modelData.state === "open" ? "open"
                 : modelData.state.startsWith("special:") ? "overlay" : ""
            active: modelData.state !== "closed"
            onClicked: root.open(modelData)
          }
        }
      }
    }
  }
}
