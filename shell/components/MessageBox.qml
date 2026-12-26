import QtQuick
import qs

// A message: a short text and the choices that answer it, always centred
// over its parent (the app's card or the screen) as an overlay, with a
// violet frame. Every message of Fabric OS is this component in the shell
// and fabric_message.Message (share/python) in a GTK app; its look comes
// from message.json through Theme. A caller sets the text, the choices and
// their orientation, and reacts to chosen(index) or cancelled():
//
//   MessageBox {
//     id: ask
//     onChosen: i => i === 0 ? save() : discard()
//   }
//   ask.open("Unsaved changes", ["Save", "Discard"])            // side by side
//   ask.open("Pick one", ["A", "B", "C"], "vertical")         // one above the other
//
// "horizontal": Left and Right move; "vertical": Up and Down. Tab and
// Shift+Tab move in either; Enter takes the chosen one (a click too), Esc
// cancels. The chosen one has the legend's light grey. keys holds the
// legend entries for its keys, for the caller's legend.
Rectangle {
  id: box

  property string text: ""
  property var choices: []
  property string orientation: "horizontal"
  property int current: 0
  readonly property bool horizontal: orientation !== "vertical"
  readonly property var keys: [horizontal ? "←→ Choose" : "↑↓ Choose", "⏎ Confirm", "Esc Cancel"]

  property alias content: body.data
  signal inputKey(var event)
  signal chosen(int index)
  signal cancelled()

  function open(text, choices, orientation, current) {
    box.text = text || ""
    box.choices = choices || []
    box.orientation = orientation || "horizontal"
    box.current = current ?? 0
    box.visible = true
    box.forceActiveFocus()
  }
  function take(i) { box.visible = false; box.chosen(i) }
  function cancel() { box.visible = false; box.cancelled() }
  function move(step) { box.current = (box.current + step + box.choices.length) % box.choices.length }

  visible: false
  z: 100
  anchors.centerIn: parent
  implicitWidth: column.implicitWidth + 2 * Theme.messagePaddingX
  implicitHeight: column.implicitHeight + 2 * Theme.messagePaddingY
  color: Theme.messageBackground
  border.color: Theme.messageBorder
  border.width: Theme.messageBorderWidth
  focus: visible

  Keys.onPressed: event => {
    event.accepted = false
    box.inputKey(event)
    if (event.accepted) return
    const next = box.horizontal ? Qt.Key_Right : Qt.Key_Down
    const back = box.horizontal ? Qt.Key_Left : Qt.Key_Up
    if (!box.choices.length) {
      if (event.key === Qt.Key_Escape) box.cancel()
      event.accepted = true
      return
    }
    if (event.key === next || (event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier))) box.move(1)
    else if (event.key === back || event.key === Qt.Key_Backtab) box.move(-1)
    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) box.take(box.current)
    else if (event.key === Qt.Key_Escape) box.cancel()
    event.accepted = true      // the message holds the keys while it is shown
  }

  MouseArea { anchors.fill: parent }

  Column {
    id: column
    anchors.centerIn: parent
    spacing: Theme.messageGap

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      visible: box.text !== ""
      text: box.text
      textFormat: Text.PlainText   // may name a device or a file
      horizontalAlignment: Text.AlignHCenter
      color: Theme.messageText
      font.family: Theme.messageFontFamily
      font.pixelSize: Theme.messageFontSize
    }

    Column {
      id: body
      visible: children.length > 0
      spacing: Theme.messageGap
    }

    Grid {
      visible: box.choices.length > 0
      anchors.horizontalCenter: parent.horizontalCenter
      columns: box.horizontal ? Math.max(1, box.choices.length) : 1
      horizontalItemAlignment: Grid.AlignHCenter
      spacing: Math.round(Theme.messageGap / 2)

      Repeater {
        model: box.choices

        Rectangle {
          required property var modelData
          required property int index
          readonly property bool active: index === box.current
          width: choice.implicitWidth + 2 * Theme.messageOptionPaddingX
          height: choice.implicitHeight + 2 * Theme.messageOptionPaddingY
          color: active ? Theme.messageHighlight : "transparent"

          Text {
            id: choice
            anchors.centerIn: parent
            text: parent.modelData
            color: parent.active ? Theme.messageHighlightText : Theme.messageOption
            font.family: Theme.messageFontFamily
            font.pixelSize: Theme.messageFontSize
          }

          MouseArea {
            anchors.fill: parent
            onClicked: box.take(parent.index)
          }
        }
      }
    }
  }
}
