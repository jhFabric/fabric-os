import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.components

// The Obsidian button (the notebook icon, the only Obsidian widget in the
// bar). Its vault picker lists every vault Obsidian knows, newest first;
// choosing one opens it as a normal window (bin/fabric-obsidian) — a vault
// held in an overlay, the JH Notebook on SUPER+N, is moved out onto the
// current workspace for that, since Obsidian keeps one window per vault.
//
// Menu › Setup › Plugins › Fabric-Core › Obsidian sets what the clicks do:
//   picker   left click the vault picker, right click the overlay (default)
//   overlay  left click the overlay, right click the vault picker
// The overlay is `overlay`, a command set in bar.json
// ({"id": "obsidian", "overlay": "<command>"}); without one both clicks
// open the picker. META+SHIFT+O runs `fabric-obsidian pick`,
// which opens this panel by name.
BarButton {
  id: root

  property string overlay: ""        // command that shows the overlay vault
  property var vaults: []            // [{ name, path }], newest first

  icon: Qt.resolvedUrl("notebook.png")
  property string overlayName: "Notebook"  // what the overlay is called in the tooltip
  // Menu › Setup › Plugins › Fabric-Core › Obsidian (setting "obsidian" in plugin.json)
  readonly property string mode: Features.values.obsidian === "overlay" ? "overlay" : "picker"
  tooltip: overlay === "" ? "Obsidian vaults"
         : mode === "overlay" ? overlayName + " — right click: vaults"
         : "Obsidian vaults — right click: " + overlayName
  active: popup.opened
  onClicked: (button) => {
    const picker = overlay === "" || (mode === "overlay") === (button === Qt.RightButton)
    if (button !== Qt.LeftButton && button !== Qt.RightButton) return
    if (picker) popup.toggle()
    else Run.cmd(overlay)
  }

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
          return { name: f[0], path: f[1] || "" }
        })
        // The key cursor on the favourite vault (f), else the newest, so
        // Enter opens it at once.
        Qt.callLater(() => { if (popup.opened && !popup.navItem) popup.preselect() })
      }
    }
  }

  Popup {
    id: popup
    owner: root
    name: "obsidian"                 // fabric-obsidian pick
    favourites: "obsidian-vaults"    // f marks a vault (Favourites.qml)
    contentWidth: 300
    onAboutToOpen: { root.refresh(); keyTimer.restart() }

    // The keyboard comes to the panel once something in it has focus; the
    // arrows and Enter are the panel's own (Popup.key).
    Timer { id: keyTimer; interval: 80; onTriggered: popup.takeKeys() }

    Column {
      width: parent.width
      spacing: 2

      Heading { text: "Obsidian" }
      Label {
        visible: root.vaults.length > 1
        text: "f on a vault: your favourite, chosen first"
        color: Theme.muted
        font.pixelSize: 11
      }
      Label {
        visible: root.vaults.length === 0
        text: "No vaults yet — open one in Obsidian first"
        color: Theme.muted
      }
      Repeater {
        model: root.vaults
        Row2 {
          required property var modelData
          icon: "\uE6BB"
          text: modelData.name
          detail: modelData.path.replace(Quickshell.env("HOME"), "~")
          favKey: modelData.path || modelData.name
          picker: popup.favourites
          onClicked: root.open(modelData)
        }
      }
    }
  }
}
