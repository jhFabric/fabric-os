import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.components

// Date and time. Left click opens the calendar, right click swaps to the long
// format (date, ISO week, year) and back.
//
// The calendar: a month grid with ISO week numbers; days with events carry a
// dot, a click on a day lists its events. Events come from
// ~/.local/bin/jh-cal (khal over the vdirsyncer store, jh-desktop-kit), so the
// calendars stay Thunderbird's to edit: this is a read-out with a sync button.
// Months step with the chevrons or the wheel.
BarButton {
  id: root

  property string format: "ddd d MMM HH:mm"
  property string formatAlt: "d MMMM 'W'ww yyyy"
  property bool alt: false

  readonly property string jhCal: Quickshell.env("HOME") + "/.local/bin/jh-cal"

  SystemClock { id: clock; precision: SystemClock.Minutes }

  // ISO 8601 week number, which Qt's date formats do not offer.
  function isoWeek(d) {
    const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()))
    const day = t.getUTCDay() || 7
    t.setUTCDate(t.getUTCDate() + 4 - day)
    const yearStart = new Date(Date.UTC(t.getUTCFullYear(), 0, 1))
    return Math.ceil(((t - yearStart) / 86400000 + 1) / 7)
  }

  function iso(d) { return Qt.formatDate(d, "yyyy-MM-dd") }

  text: {
    const d = clock.date
    const f = (alt ? formatAlt : format).replace(/ww/g, String(isoWeek(d)).padStart(2, "0"))
    return Qt.formatDateTime(d, f)
  }
  active: popup.opened

  onClicked: (button) => {
    if (button === Qt.LeftButton) popup.toggle()
    else if (button === Qt.RightButton) alt = !alt
  }

  // ------------------------------------------------------------ calendar data

  property date month: new Date(clock.date.getFullYear(), clock.date.getMonth(), 1)
  property string picked: iso(clock.date)
  property var days: ({})          // "YYYY-MM-DD" -> [event]
  property string calError: ""

  // The grid starts on the Monday on or before the 1st and shows six weeks.
  readonly property date gridStart: {
    const d = new Date(month.getFullYear(), month.getMonth(), 1)
    d.setDate(d.getDate() - ((d.getDay() + 6) % 7))
    return d
  }

  function stepMonth(n) {
    month = new Date(month.getFullYear(), month.getMonth() + n, 1)
    load()
  }

  function load() {
    events.command = [jhCal, "days", iso(gridStart), "42"]
    events.running = true
  }

  Process {
    id: events
    stdout: StdioCollector {
      onStreamFinished: {
        try { root.days = JSON.parse(text).days || {}; root.calError = "" }
        catch (e) { root.calError = "Calendar unavailable (jh-cal)" }
      }
    }
    onExited: (code) => { if (code !== 0) root.calError = "Calendar unavailable (jh-cal)" }
  }

  Process {
    id: sync
    command: [root.jhCal, "sync"]
    onExited: root.load()
  }

  Popup {
    id: popup
    owner: root
    name: "calendar"
    contentWidth: 340
    onAboutToOpen: {
      root.month = new Date(clock.date.getFullYear(), clock.date.getMonth(), 1)
      root.picked = root.iso(clock.date)
      root.load()
    }

    Column {
      width: parent.width
      spacing: 6

      // Month and chevrons.
      Item {
        width: parent.width
        height: 28
        Label {
          anchors.verticalCenter: parent.verticalCenter
          text: Qt.formatDate(root.month, "MMMM yyyy")
          font.pixelSize: 15
        }
        Row {
          anchors { right: parent.right; verticalCenter: parent.verticalCenter }
          BarButton { text: ""; onClicked: root.stepMonth(-1) }
          BarButton { text: ""; onClicked: root.stepMonth(1) }
        }
      }

      // Weekday header and six weeks, each led by its ISO week number.
      Grid {
        id: grid
        columns: 8
        readonly property real cell: parent.width / 8

        Repeater {
          model: ["W", "Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
          Label {
            required property string modelData
            width: grid.cell; height: 22
            horizontalAlignment: Text.AlignHCenter
            text: modelData
            color: Theme.muted
            font.pixelSize: 11
          }
        }

        Repeater {
          model: 48
          Item {
            id: cellItem
            required property int index
            readonly property bool weekCol: index % 8 === 0
            readonly property int dayIndex: Math.floor(index / 8) * 7 + (index % 8) - 1
            readonly property date day: {
              const d = new Date(root.gridStart)
              d.setDate(d.getDate() + (weekCol ? Math.floor(index / 8) * 7 : dayIndex))
              return d
            }
            readonly property string key: root.iso(day)
            readonly property bool inMonth: day.getMonth() === root.month.getMonth()
            readonly property bool today: key === root.iso(clock.date)
            readonly property bool hasEvents: !weekCol && (root.days[key] || []).length > 0

            width: grid.cell; height: 30

            Rectangle {
              anchors.centerIn: parent
              width: 28; height: 26
              visible: !cellItem.weekCol && (cellItem.today || cellItem.key === root.picked)
              color: cellItem.today ? Theme.accent : "transparent"
              border.color: Theme.base0B
              border.width: cellItem.key === root.picked && !cellItem.today ? 1 : 0
            }
            Label {
              anchors.centerIn: parent
              text: cellItem.weekCol ? root.isoWeek(cellItem.day) : cellItem.day.getDate()
              color: cellItem.weekCol ? Theme.base03
                   : cellItem.today ? Theme.background
                   : cellItem.inMonth ? Theme.foreground : Theme.base03
              font.pixelSize: cellItem.weekCol ? 10 : 12
            }
            Rectangle {
              visible: cellItem.hasEvents
              width: 4; height: 4; radius: 2
              anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 1 }
              color: cellItem.today ? Theme.foreground : Theme.accent
            }
            MouseArea {
              anchors.fill: parent
              enabled: !cellItem.weekCol
              cursorShape: Qt.PointingHandCursor
              onClicked: root.picked = cellItem.key
              onWheel: (e) => root.stepMonth(e.angleDelta.y > 0 ? -1 : 1)
            }
          }
        }
      }

      Rectangle { width: parent.width; height: 1; color: Theme.base02 }

      // The picked day's events.
      Heading { text: Qt.formatDate(new Date(root.picked + "T00:00"), "dddd d MMMM") }

      Label {
        visible: root.calError !== "" || (root.days[root.picked] || []).length === 0
        text: root.calError !== "" ? root.calError : "No events"
        color: Theme.muted
      }

      Repeater {
        model: root.days[root.picked] || []
        Row2 {
          required property var modelData
          text: modelData.title
          value: modelData.allDay ? "all day"
               : (modelData.start || "…") + (modelData.end ? "–" + modelData.end : "")
          detail: modelData.calendar + (modelData.location ? " · " + modelData.location : "")
          onClicked: Run.cmd(root.jhCal + " open")
        }
      }

      Row {
        spacing: 8
        topPadding: 4
        Button2 { text: sync.running ? "Syncing…" : "Sync"; onClicked: if (!sync.running) sync.running = true }
        Button2 { text: "Thunderbird"; onClicked: { Run.cmd(root.jhCal + " open"); Popups.close() } }
      }
    }
  }
}
