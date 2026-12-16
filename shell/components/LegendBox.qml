import QtQuick
import qs

// The legend: key hints, one key and one word each ("Esc Close",
// "Tab Cycle"), bottom left. Every legend of Fabric OS is this component, a
// shell panel through the Legend singleton (osd/Legend.qml), a GTK app
// through fabric_legend.Legend (share/python). Its look comes from
// legend.json through Theme; a caller sets only the keys and, where it has
// them, leading items such as the capture modes:
//
//   LegendBox { keys: ["Tab Cycle", "Esc Close"] }
//   LegendBox { keys: [...]; Repeater { ... } }   items before the keys
Rectangle {
  id: box

  // The entries, or one string already joined.
  property var keys: []
  // Items placed before the keys (the capture modes).
  default property alias content: lead.data

  readonly property string text: Array.isArray(keys) ? keys.join(" ".repeat(Theme.legendGap)) : (keys || "")

  visible: text !== "" || lead.children.length > 0
  implicitWidth: row.implicitWidth + 2 * Theme.legendPaddingX
  implicitHeight: row.implicitHeight + 2 * Theme.legendPaddingY
  color: Theme.legendBackground
  border.color: Theme.legendBorder
  border.width: Theme.legendBorderWidth

  Row {
    id: row
    anchors.centerIn: parent
    spacing: 0

    Row {
      id: lead
      anchors.verticalCenter: parent.verticalCenter
      spacing: Theme.gap
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      leftPadding: lead.children.length > 0 && box.text !== "" ? Theme.legendPaddingX : 0
      text: box.text
      color: Theme.legendText
      font.family: Theme.legendFontFamily
      font.pixelSize: Theme.legendFontSize
    }
  }
}
