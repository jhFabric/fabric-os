import QtQuick
import Quickshell
import qs
import qs.components

// Date and time. A left click swaps to the long format (date, ISO week,
// year) and back; the calendar popup with khal events comes in a later step.
BarButton {
  id: root

  property string format: "ddd d MMM HH:mm"
  property string formatAlt: "d MMMM 'W'ww yyyy"
  property bool alt: false

  SystemClock { id: clock; precision: SystemClock.Minutes }

  // ISO 8601 week number, which Qt's date formats do not offer.
  function isoWeek(d) {
    const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()))
    const day = t.getUTCDay() || 7
    t.setUTCDate(t.getUTCDate() + 4 - day)
    const yearStart = new Date(Date.UTC(t.getUTCFullYear(), 0, 1))
    return Math.ceil(((t - yearStart) / 86400000 + 1) / 7)
  }

  text: {
    const d = clock.date
    const f = (alt ? formatAlt : format).replace(/ww/g, String(isoWeek(d)).padStart(2, "0"))
    return Qt.formatDateTime(d, f)
  }
  onClicked: (button) => { if (button === Qt.LeftButton) alt = !alt }
}
