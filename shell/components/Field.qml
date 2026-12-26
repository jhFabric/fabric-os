import QtQuick
import qs

// A one-line text field in a panel: dark box, accent border while focused,
// muted placeholder. Panels get keys through the bar, which holds the
// keyboard while a panel is open; a click into the field focuses it.
//
//   Field { id: f; placeholder: "Title"; onKey: (e) => { if (e.key === Qt.Key_Escape) { …; e.accepted = true } } }
//
// `key` is emitted for every key before the field handles it; set
// event.accepted to keep the field from handling it. Enter emits `accepted`.
Rectangle {
  id: field

  property string placeholder: ""
  property alias text: input.text
  property alias input: input
  property int fontSize: 13
  readonly property bool focused: input.activeFocus

  signal key(var event)
  signal accepted()

  function takeFocus() { input.forceActiveFocus() }
  function selectAll() { input.selectAll() }

  width: parent ? parent.width : 200
  height: 30
  color: Theme.surface
  border.width: 1
  border.color: input.activeFocus ? Theme.accent : Theme.border
  radius: 4
  opacity: enabled ? 1 : 0.5

  Label {
    anchors { left: parent.left; right: parent.right; leftMargin: 8; rightMargin: 8; verticalCenter: parent.verticalCenter }
    visible: input.text === ""
    text: field.placeholder
    color: Theme.muted
    elide: Text.ElideRight
    font.pixelSize: field.fontSize
  }

  TextInput {
    id: input
    anchors { left: parent.left; right: parent.right; leftMargin: 8; rightMargin: 8; verticalCenter: parent.verticalCenter }
    color: Theme.foreground
    selectionColor: Theme.selection
    font.family: Theme.fontFamily
    font.pixelSize: field.fontSize
    clip: true
    enabled: field.enabled
    onAccepted: field.accepted()
    Keys.onPressed: (event) => { event.accepted = false; field.key(event) }
  }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.IBeamCursor
    onPressed: (e) => { input.forceActiveFocus(); e.accepted = false }
  }
}
