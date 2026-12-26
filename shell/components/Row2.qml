import QtQuick
import qs

// A clickable list row in a panel: glyph, label, a dim second line, a dim
// value on the right. Grounds in three steps: the key cursor or the pointer
// one grey lighter than the panel, what is chosen (`active`: the current
// output, the connected device…) one more, with violet text. `removable`
// adds a × at the right edge, as on a notification; it sends `removed`.
Item {
  id: row

  property string icon: ""
  property string text: ""
  property string detail: ""
  property string value: ""
  property bool active: false
  // In a picker (Popup.favourites): this row's key for the favourite; a
  // favourite row shows a star.
  property string favKey: ""
  property string picker: ""
  readonly property bool favourite: picker !== "" && Favourites.is(picker, favKey)
  property bool enabled: true
  property bool removable: false
  // The panel's key cursor (Popup.qml).
  property bool navigable: true
  property bool keyFocus: false
  function activate() { if (enabled) clicked(Qt.LeftButton) }

  signal clicked(int button)
  signal removed()

  width: parent ? parent.width : 280
  height: detail !== "" ? 44 : 34
  opacity: enabled ? 1 : 0.45

  Rectangle {
    anchors.fill: parent
    readonly property bool lit: row.keyFocus || (mouse.containsMouse && row.enabled)
    color: row.active ? (lit ? Theme.pressedHover : Theme.pressed)
         : lit ? Theme.hover : "transparent"
  }

  Text {
    id: glyph
    anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
    width: row.icon !== "" ? 24 : 0
    text: row.icon
    color: row.active ? Theme.selected : Theme.foreground
    font.family: Theme.fontFamily
    font.pixelSize: Theme.textSize
  }

  Column {
    anchors { left: glyph.right; leftMargin: 6; right: val.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
    Label { width: parent.width; text: row.text; color: row.active ? Theme.selected : Theme.foreground }
    Label { width: parent.width; visible: row.detail !== ""; text: row.detail; color: Theme.muted; font.pixelSize: Theme.textXs }
  }

  Label {
    id: val
    anchors { right: remove.left; rightMargin: row.removable ? 10 : 0; verticalCenter: parent.verticalCenter }
    text: row.favourite ? (row.value !== "" ? row.value + "  \u2605" : "\u2605") : row.value
    color: row.favourite ? Theme.accent : Theme.muted
    font.pixelSize: Theme.fontSize
  }

  Text {
    id: remove
    anchors { right: parent.right; rightMargin: row.removable ? 10 : 8; verticalCenter: parent.verticalCenter }
    width: row.removable ? implicitWidth : 0
    visible: row.removable
    text: "\uF00D"
    color: removeMouse.containsMouse ? Theme.accent : Theme.muted
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSize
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

  // Above the row's own area, so a click on × only removes.
  MouseArea {
    id: removeMouse
    visible: row.removable && row.enabled
    anchors.fill: remove
    anchors.margins: -6
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: row.removed()
  }
}
