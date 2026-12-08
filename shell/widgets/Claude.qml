import QtQuick
import Quickshell.Io
import qs
import qs.components

// Claude Code usage. The icon turns orange from 80 % of the 5-hour session
// and red from 95 %; a left click shows a slim panel in the manner of
// Omarchy's agents panel: plan and today's prompts, one line per limit (thin
// bar, time until it resets; bin/fabric-claude-usage), and buttons for the
// usage page, the last session continued and a new one (bin/fabric-claude);
// a right click on the icon opens the session overview.
// A middle click checks the usage again.
BarButton {
  id: root

  property var usage: null
  readonly property real session: usage && usage.limits.length ? usage.limits[0].percent : 0

  text: Theme.glyph(0xF06A9)
  textColor: session >= 0.95 ? Theme.base08 : session >= 0.8 ? Theme.accent : Theme.foreground
  active: popup.opened
  // Left click: the panel; right click: Claude Code's session overview
  // (`claude agents`, as on helios); middle click: usage again.
  onClicked: (button) => {
    if (button === Qt.LeftButton) popup.toggle()
    else if (button === Qt.RightButton) Run.cmd("fabric-claude --agents")
    else refresh(true)
  }

  function refresh(force) {
    if (probe.running) return
    probe.command = force ? ["fabric-claude-usage", "--force"] : ["fabric-claude-usage"]
    probe.running = true
  }

  Process {
    id: probe
    stdout: StdioCollector {
      onStreamFinished: { try { root.usage = JSON.parse(text) } catch (e) {} }
    }
  }
  Timer { interval: 5 * 60 * 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh(false) }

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

      // Header: icon, name and plan, today's prompts; open usage, continue, new.
      Item {
        width: parent.width
        height: 36
        Text {
          id: robot
          anchors.verticalCenter: parent.verticalCenter
          text: Theme.glyph(0xF06A9)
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
            Label { text: "Claude"; font.pixelSize: 14 }
            Label {
              topPadding: 3
              text: root.usage && root.usage.tier ? root.usage.tier : ""
              color: Theme.muted
              font.pixelSize: 11
            }
          }
          Heading {
            topPadding: 0; bottomPadding: 0
            font.pixelSize: 10
            text: probe.running ? "checking…" : root.usage ? root.usage.todayPrompts + " prompts today" : ""
          }
        }
        Row {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: 6
          IconButton { glyph: Theme.glyph(0xF03CC); tooltip: "Usage page on claude.ai"; onClicked: { Run.cmd("xdg-open https://claude.ai/settings/usage"); Popups.close() } }
          IconButton { glyph: Theme.glyph(0xF489); tooltip: "Claude Code: continue the last session"; onClicked: { Run.cmd("fabric-claude --continue"); Popups.close() } }
          IconButton { glyph: "+"; tooltip: "Claude Code: new session"; onClicked: { Run.cmd("fabric-claude"); Popups.close() } }
        }
      }

      Rectangle { width: parent.width; height: 1; color: Theme.surface }

      Label {
        visible: root.usage !== null && root.usage.problem !== ""
        width: parent.width
        wrapMode: Text.WordWrap
        text: root.usage ? root.usage.problem : ""
        color: Theme.muted
      }

      // One line per limit: name, a thin bar, time until it resets.
      Repeater {
        model: root.usage ? root.usage.limits : []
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
