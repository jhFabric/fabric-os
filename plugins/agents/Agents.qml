import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs
import qs.components

// The Agents panel: one bar button for every AI CLI, the active provider
// between arrows in the popup (the arrow keys cycle the same way).
BarButton {
  id: root

  readonly property var providers: [
    { id: "claude", label: "Claude Code", command: "fabric-claude", picker: "--agents", latest: "--continue", usage: "fabric-claude-usage", force: "--force", page: "https://claude.ai/settings/usage", workspace: "~/Agents/Claude", glyph: 0xF06A9 },
    { id: "codex", label: "Codex", command: "fabric-codex", picker: "--resume", latest: "--continue", workspace: "~/Agents/Codex", usage: "fabric-codex-usage", logo: Qt.resolvedUrl("openai-light.svg") },
    { id: "vibe", label: "Mistral Vibe", command: "fabric-vibe", picker: "--resume", latest: "--continue", workspace: "~/Agents/Mistral", logo: Qt.resolvedUrl("mistral-light.svg") }
  ]
  property var provider: providers[0]
  readonly property bool showUsage: selection.initialized && !!provider.usage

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

  icon: provider.logo || ""
  text: provider.glyph ? Theme.glyph(provider.glyph) : ""
  tooltip: provider.label
  textColor: !showUsage ? Theme.foreground : session >= 0.95 ? Theme.base08 : session >= 0.8 ? Theme.accent : Theme.foreground
  active: popup.opened
  onClicked: (button) => {
    if (button === Qt.LeftButton) popup.toggle()
    else if (button === Qt.RightButton) launch(provider.picker)
    else refresh(true)
  }

  function choose(index) {
    const next = providers[index]
    if (!selection.initialized || !next) return
    if (provider.id === next.id) return
    provider = next
    selection.setText(next.id + "\n")
  }

  function cycle(direction) {
    const current = providers.findIndex(p => p.id === provider.id)
    choose((current + direction + providers.length) % providers.length)
  }

  onProviderChanged: {
    usage = null
    if (showUsage) debounce.restart()
  }
  onShowUsageChanged: if (showUsage) debounce.restart()

  // Coalesce rapid Tab presses and never display another provider's reply.
  Timer { id: debounce; interval: 250; onTriggered: root.refresh(false) }
  function refresh(force) {
    if (!showUsage || probe.running) return
    if (!force && usage && Date.now() - probe.checked < 60000) return
    probe.sourceId = provider.id
    probe.command = force && provider.force ? [provider.usage, provider.force] : [provider.usage]
    probe.running = true
  }

  Process {
    id: probe
    property string sourceId: ""
    property double checked: 0
    onExited: if (sourceId !== root.provider.id) debounce.restart()
    stdout: StdioCollector {
      onStreamFinished: {
        if (probe.sourceId !== root.provider.id) return
        try {
          root.usage = JSON.parse(text)
          probe.checked = Date.now()
        } catch (e) {
          root.usage = { limits: [], problem: "Usage unavailable." }
        }
      }
    }
  }
  Timer { interval: 5 * 60 * 1000; running: root.showUsage; repeat: true; onTriggered: root.refresh(false) }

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
    name: "agents"
    contentWidth: 330
    legendKeys: ["←→ Provider", "↑↓ Navigate", "Enter Select", "Tab Panel", "Esc Close"]
    cycleArrow: direction => root.cycle(direction)
    onAboutToOpen: root.refresh(false)

    Column {
      width: parent.width
      spacing: 10

      // The active provider between two arrows; Left/Right cycle the same way, Tab moves on to the next panel.
      Row {
        width: parent.width
        spacing: 6
        enabled: selection.initialized
        IconButton {
          glyph: "\uF104"
          tooltip: "Previous provider"
          onClicked: root.cycle(-1)
        }
        Item {
          width: parent.width - 2 * 28 - 2 * 6
          height: 28
          Label {
            anchors.centerIn: parent
            text: root.provider.label
            color: Theme.selected
            font.pixelSize: 14
          }
        }
        IconButton {
          glyph: "\uF105"
          tooltip: "Next provider"
          onClicked: root.cycle(1)
        }
      }

      Item {
        width: parent.width
        height: 36
        Text {
          id: robot
          anchors.verticalCenter: parent.verticalCenter
          width: 22
          text: root.text
          color: Theme.foreground
          font.family: Theme.fontFamily
          font.pixelSize: 22
        }
        Image {
          id: logo
          anchors.centerIn: robot
          width: 22; height: 22
          source: root.icon
          fillMode: Image.PreserveAspectFit
          visible: false
          layer.enabled: true
        }
        MultiEffect {
          visible: !!root.provider.logo
          anchors.fill: logo
          source: logo
          brightness: 1
          colorization: 1
          colorizationColor: Theme.foreground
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
            text: probe.running ? "checking…" : root.usage && root.usage.todayPrompts !== undefined ? root.usage.todayPrompts + " prompts today" : root.provider.workspace
          }
        }
        Row {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: 6
          IconButton { visible: !!root.provider.page; glyph: Theme.glyph(0xF03CC); tooltip: "Usage page on claude.ai"; onClicked: { Quickshell.execDetached(["xdg-open", root.provider.page]); Popups.close() } }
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
            text: Math.round(modelData.percent * 100) + "%  " + root.resetsIn(modelData.resetsAt)
            color: Theme.muted
            font.pixelSize: 12
          }
          Rectangle {
            anchors.left: name.right
            anchors.right: parent.right
            anchors.rightMargin: 106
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
