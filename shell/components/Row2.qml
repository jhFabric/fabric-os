import QtQuick
import qs

// A clickable list row in a panel: glyph, label, a dim second line, a dim
// value on the right. `active` marks what is chosen (the current output,
// the connected device…): violet text on a grey ground, as a pressed bar
// button.
Item {
  id: row

  property string icon: ""
  property string text: ""
  property string detail: ""
  property string value: ""
  property bool active: false
  property bool enabled: true
  // The panel's key cursor (Popup.qml).
  property bool navigable: true
  property bool keyFocus: false
  function activate() { if (enabled) clicked(Qt.LeftButton) }

  signal clicked(int button)

  width: parent ? parent.width : 280
  height: detail !== "" ? 44 : 34
  opacity: enabled ? 1 : 0.45

  Rectangle {
    anchors.fill: parent
    color: row.active ? Theme.pressed
         : mouse.containsMouse && row.enabled ? Theme.surface : "transparent"
  }

  // The key cursor: a thin frame, on top of hover and choice alike.
  Rectangle {
    anchors.fill: parent
    visible: row.keyFocus
    color: "transparent"
    border.color: Theme.muted
    border.width: 1
  }

  Text {
    id: glyph
    anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
    width: row.icon !== "" ? 24 : 0
    text: row.icon
    color: row.active ? Theme.selected : Theme.foreground
    font.family: Theme.fontFamily
    font.pixelSize: 15
  }

  Column {
    anchors { left: glyph.right; leftMargin: 6; right: val.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
    Label { width: parent.width; text: row.text; color: row.active ? Theme.selected : Theme.foreground }
    Label { width: parent.width; visible: row.detail !== ""; text: row.detail; color: Theme.muted; font.pixelSize: 11 }
  }

  Label {
    id: val
    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
    text: row.value
    color: Theme.muted
    font.pixelSize: 12
  }

  MouseArea {
    id: mouse
    anchors.fill: parent
    hoverEnabled: true
    enabled: row.enabled
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onClicked: (e) => row.clicked(e.button)
  }
}
