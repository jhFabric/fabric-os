import QtQuick
import qs

// The legend: key hints, one key and one word each ("Esc Close",
// "Tab Cycle"), bottom left. Every legend of Fabric OS is this component, a
// shell panel through the Legend singleton (osd/Legend.qml), a GTK app
// through fabric_legend.Legend (share/python). Its look comes from
// legend.json through Theme; a caller sets the keys, the position and, where
// a key cycles through options, the options with the current one:
//
//   LegendBox { keys: ["Tab Cycle", "Esc Close"] }
//   LegendBox { position: "window"; keys: [...] } a bar along the bottom
//   LegendBox { options: ["Screenshot", "Text"]; current: 0; keys: [...] }
//
// position "free" (the default): a box that floats in the bottom left
// corner, for widgets: the menu, panels, pickers, the capture modes; the
// caller places it in its corner. "window": a bar docked along the bottom
// edge of a screen-filling app, the app's content above it, never covered.
//
// options stand before the keys; the current one has the highlight, by
// default a light grey like the key cursor in a panel. A caller may set
// highlight and highlightText to other colours.
Rectangle {
  id: box

  // The entries, or one string already joined.
  property var keys: []
  // "free" or "window" (only the bottom edge so far).
  property string position: "free"
  readonly property bool docked: position === "window"
  // Options a key cycles through: strings, or { icon, name }.
  property var options: []
  property int current: -1
  property color highlight: Theme.legendHighlight
  property color highlightText: Theme.legendHighlightText

  readonly property string text: Array.isArray(keys) ? keys.join(" ".repeat(Theme.legendGap)) : (keys || "")

  visible: text !== "" || options.length > 0
  anchors.left: docked ? parent.left : undefined
  anchors.right: docked ? parent.right : undefined
  anchors.bottom: docked ? parent.bottom : undefined
  implicitWidth: row.implicitWidth + 2 * Theme.legendPaddingX
  implicitHeight: row.implicitHeight + 2 * Theme.legendPaddingY
  color: Theme.legendBackground
  border.color: Theme.legendBorder
  border.width: Theme.legendBorderWidth

  Row {
    id: row
    anchors.centerIn: box.docked ? undefined : parent
    anchors.left: box.docked ? parent.left : undefined
    anchors.leftMargin: box.docked ? Theme.legendPaddingX : 0
    anchors.verticalCenter: box.docked ? parent.verticalCenter : undefined
    spacing: 0

    Repeater {
      model: box.options

      Rectangle {
        required property var modelData
        required property int index
        readonly property bool active: index === box.current
        anchors.verticalCenter: parent.verticalCenter
        width: label.implicitWidth + 2 * Theme.legendOptionPaddingX
        height: label.implicitHeight + 2 * Theme.legendOptionPaddingY
        color: active ? box.highlight : "transparent"

        Text {
          id: label
          anchors.centerIn: parent
          readonly property var option: parent.modelData
          text: typeof option === "string" ? option
                : (option.icon ? option.icon + "  " : "") + option.name
          color: parent.active ? box.highlightText : Theme.legendText
          font.family: Theme.legendFontFamily
          font.pixelSize: Theme.legendFontSize
        }
      }
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      leftPadding: box.options.length > 0 && box.text !== "" ? Theme.legendPaddingX : 0
      text: box.text
      color: Theme.legendText
      font.family: Theme.legendFontFamily
      font.pixelSize: Theme.legendFontSize
    }
  }
}
