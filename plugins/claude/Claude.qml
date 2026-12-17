import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.components

// Keep the widget ID for existing bar layouts.
BarButton {
  id: root

  readonly property var providers: [
    { id: "claude", label: "Claude Code", command: "fabric-claude", picker: "--agents", latest: "--continue", usage: true, workspace: "~/Claude", glyph: 0xF06A9 },
    { id: "codex", label: "Codex", command: "fabric-codex", picker: "--resume", latest: "--continue", workspace: "~/Codex", glyph: 0xF489 }
  ]
  property var provider: providers[0]
  readonly property bool showUsage: selection.initialized && provider.usage === true

  FileView {
    id: selection
    property bool initialized: false
    path: Quickshell.env("HOME") + "/.config/fabric/agent-provider"
    watchChanges: true
    printErrors: false
    onSaveFailed: (error) => {
      Quickshell.execDetached(["notify-send", "Agents", "Could not save the selected provider."])
      reload()
    }
    onFileChanged: reload()
    onLoadFailed: { root.provider = root.providers[0]; initialized = true }
    onLoaded: {
      const key = text().trim()
      root.provider = root.providers.find(p => p.id === key) || root.providers[0]
      initialized = true
    }
  }

  function launch(option) {
    if (!selection.initialized || option === undefined) return
    Quickshell.execDetached(option ? [provider.command, option] : [provider.command])
    Popups.close()
  }

  property var usage: null
  readonly property real session: usage && usage.limits && usage.limits.length ? usage.limits[0].percent : 0

  text: Theme.glyph(root.provider.glyph)
  tooltip: provider.label
  textColor: !showUsage ? Theme.foreground : session >= 0.95 ? Theme.base08 : session >= 0.8 ? Theme.accent : Theme.foreground
  active: popup.opened
  onClicked: (button) => {
    if (button === Qt.LeftButton) popup.toggle()
    else if (button === Qt.RightButton) launch(provider.picker)
    else refresh(true)
  }

  function refresh(force) {
    if (!showUsage || probe.running) return
    probe.command = force ? ["fabric-claude-usage", "--force"] : ["fabric-claude-usage"]
    probe.running = true
  }

  Process {
    id: probe
    stdout: StdioCollector {
      onStreamFinished: { try { root.usage = JSON.parse(text) } catch (e) {} }
    }
  }
  Timer { interval: 5 * 60 * 1000; running: root.showUsage; repeat: true; triggeredOnStart: true; onTriggered: root.refresh(false) }

  // "Session (5 hours)" -> "Session", "Week (all models)" -> "Week".
  function shortLabel(label) { return String(label).replace(/ \(.*\)$/, "") }

  // Time until the limit resets, compact: "47m", "3h 32m", "2d 4h".
  function resetsIn(iso) {
    if (!iso) return ""
    const mins = Math.max(0, Math.round((new Date(iso) - new Date()) / 60000))
    if (mins < 60) return mins + "m"
    if (mins < 24 * 60) return Math.floor(mins / 60) + "h " + (mins % 60) + "m"
    return Math.floor(mins / 1440) + "d " + Math.floor((mins % 1440) / 60) + "h"
  }

  Popup {
    id: popup
    owner: root
    name: "claude"
    contentWidth: 330
    onAboutToOpen: root.refresh(false)

    Column {
      width: parent.width
      spacing: 10

      Grid {
        width: parent.width
        columns: 2
        spacing: 6
        enabled: selection.initialized
        Repeater {
          model: root.providers
          Button2 {
            required property var modelData
            width: (parent.width - parent.spacing) / parent.columns
            text: modelData.label
            active: root.provider.id === modelData.id
            onClicked: {
              root.provider = modelData
              selection.setText(modelData.id + "\n")
            }
          }
        }
      }

      Item {
        width: parent.width
        height: 36
        Text {
          id: robot
          anchors.verticalCenter: parent.verticalCenter
          text: Theme.glyph(root.provider.glyph)
          color: Theme.foreground
          font.family: Theme.fontFamily
          font.pixelSize: 22
        }
        Column {
          anchors.left: robot.right
          anchors.leftMargin: 12
          anchors.verticalCenter: parent.verticalCenter
          spacing: 1
          Row {
            spacing: 8
            Label { text: root.provider.label; font.pixelSize: 14 }
            Label {
              topPadding: 3
              text: root.showUsage && root.usage && root.usage.tier ? root.usage.tier : ""
              color: Theme.muted
              font.pixelSize: 11
            }
          }
          Heading {
            topPadding: 0; bottomPadding: 0
            font.pixelSize: 10
            text: !root.showUsage ? root.provider.workspace : probe.running ? "checking…" : root.usage ? root.usage.todayPrompts + " prompts today" : ""
          }
        }
        Row {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: 6
          IconButton { visible: root.showUsage; glyph: Theme.glyph(0xF03CC); tooltip: "Usage page on claude.ai"; onClicked: { Run.cmd("xdg-open https://claude.ai/settings/usage"); Popups.close() } }
          IconButton { visible: !!root.provider.picker; glyph: Theme.glyph(0xF07C); tooltip: "Browse sessions"; onClicked: root.launch(root.provider.picker) }
          IconButton { visible: !!root.provider.latest; glyph: Theme.glyph(0xF489); tooltip: "Continue the last session"; onClicked: root.launch(root.provider.latest) }
          IconButton { glyph: "+"; tooltip: "New session"; onClicked: root.launch("") }
        }
      }

      Rectangle { visible: root.showUsage; width: parent.width; height: 1; color: Theme.surface }

      Label {
        visible: root.showUsage && root.usage !== null && root.usage.problem !== ""
        width: parent.width
        wrapMode: Text.WordWrap
        text: root.usage ? root.usage.problem : ""
        color: Theme.muted
      }

      // One line per limit: name, a thin bar, time until it resets.
      Repeater {
        model: root.showUsage && root.usage ? root.usage.limits : []
        Item {
          required property var modelData
          width: parent.width
          height: 18
          Label { id: name; width: 70; anchors.verticalCenter: parent.verticalCenter; text: root.shortLabel(modelData.label) }
          Label {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.resetsIn(modelData.resetsAt)
            color: Theme.muted
            font.pixelSize: 12
          }
          Rectangle {
            anchors.left: name.right
            anchors.right: parent.right
            anchors.rightMargin: 64
            anchors.verticalCenter: parent.verticalCenter
            height: 4
            color: Theme.surface
            Rectangle {
              width: parent.width * Math.min(1, modelData.percent)
              height: parent.height
              color: modelData.percent >= 0.95 ? Theme.base08 : modelData.percent >= 0.8 ? Theme.accent : Theme.foreground
            }
          }
        }
      }
    }
  }
}
