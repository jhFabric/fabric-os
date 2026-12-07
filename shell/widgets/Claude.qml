import QtQuick
import Quickshell.Io
import qs
import qs.components

// Claude Code usage. The icon turns orange from 80 % of the 5-hour session
// and red from 95 %; a left click shows the session and weekly limits with
// their reset times and today's prompts (bin/fabric-claude-usage), and opens
// Claude Code (bin/fabric-claude): a new session or the last one continued.
BarButton {
  id: root

  property var usage: null
  readonly property real session: usage && usage.limits.length ? usage.limits[0].percent : 0

  text: Theme.glyph(0xF06A9)
  textColor: session >= 0.95 ? Theme.base08 : session >= 0.8 ? Theme.accent : Theme.foreground
  active: popup.opened
  onClicked: (button) => { if (button === Qt.LeftButton) popup.toggle(); else refresh(true) }

  function refresh(force) {
    if (probe.running) return
    probe.command = force ? ["fabric-claude-usage", "--force"] : ["fabric-claude-usage"]
    probe.running = true
  }

  function resetsIn(iso) {
    if (!iso) return ""
    const mins = Math.max(0, Math.round((new Date(iso) - new Date()) / 60000))
    if (mins < 60) return "resets in " + mins + " min"
    if (mins < 24 * 60) return "resets in " + Math.floor(mins / 60) + " h " + (mins % 60) + " min"
    return "resets " + Qt.formatDateTime(new Date(iso), "ddd HH:mm")
  }

  Process {
    id: probe
    stdout: StdioCollector {
      onStreamFinished: { try { root.usage = JSON.parse(text) } catch (e) {} }
    }
  }
  Timer { interval: 5 * 60 * 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh(false) }

  Popup {
    id: popup
    owner: root
    name: "claude"
    contentWidth: 270
    onAboutToOpen: root.refresh(false)

    Column {
      width: parent.width
      spacing: 6

      Heading { text: "Claude" + (root.usage && root.usage.tier ? " · " + root.usage.tier : "") }

      Label {
        visible: root.usage !== null && root.usage.problem !== ""
        width: parent.width
        wrapMode: Text.WordWrap
        text: root.usage ? root.usage.problem : ""
        color: Theme.muted
      }

      Repeater {
        model: root.usage ? root.usage.limits : []
        Column {
          required property var modelData
          width: parent.width
          spacing: 3
          Item {
            width: parent.width; height: 18
            Label { text: modelData.label }
            Label { anchors.right: parent.right; text: Math.round(modelData.percent * 100) + "%"; color: Theme.muted }
          }
          Rectangle {
            width: parent.width; height: 6; color: Theme.base02
            Rectangle {
              width: parent.width * Math.min(1, modelData.percent); height: parent.height
              color: modelData.percent >= 0.95 ? Theme.base08 : modelData.percent >= 0.8 ? Theme.accent : Theme.base0B
            }
          }
          Label { text: root.resetsIn(modelData.resetsAt); color: Theme.muted; font.pixelSize: 11 }
        }
      }

      Label {
        visible: root.usage !== null
        text: root.usage ? root.usage.todayPrompts + " prompts today" : ""
        color: Theme.muted
      }

      Row {
        spacing: 8
        topPadding: 2
        Button2 { text: "New session"; onClicked: { Run.cmd("fabric-claude"); Popups.close() } }
        Button2 { text: "Continue"; onClicked: { Run.cmd("fabric-claude --continue"); Popups.close() } }
      }

      Row {
        spacing: 8
        Button2 { text: probe.running ? "Checking…" : "Refresh"; onClicked: root.refresh(true) }
        Button2 { text: "claude.ai"; onClicked: { Run.cmd("xdg-open https://claude.ai/settings/usage"); Popups.close() } }
      }
    }
  }
}
