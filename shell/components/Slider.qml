import QtQuick
import qs

// A horizontal 0…1 slider. Emits moved(value) while dragged or clicked and on
// the wheel (5 % a notch); the owner applies it and feeds `value` back.
Item {
  id: sl
  property real value: 0
  signal moved(real value)
  // Key cursor: Left/Right move it 5 %.
  property bool navigable: true
  property bool keyFocus: false
  function activate() {}
  function step(d) { moved(Math.max(0, Math.min(1, value + d * 0.05))) }

  implicitHeight: 22
  readonly property real shown: Math.max(0, Math.min(1, value))

  Rectangle {
    id: track
    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
    height: 4
    color: Theme.border
    Rectangle { width: parent.width * sl.shown; height: parent.height; color: Theme.accent }
  }
  Rectangle {
    width: 12; height: 12; radius: 6
    anchors.verticalCenter: parent.verticalCenter
    x: (sl.width - width) * sl.shown
    color: Theme.foreground
    border.color: Theme.selected
    border.width: sl.keyFocus ? 2 : 0
  }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    function at(x) { return Math.max(0, Math.min(1, x / width)) }
    onPressed: (e) => sl.moved(at(e.x))
    onPositionChanged: (e) => { if (pressed) sl.moved(at(e.x)) }
    onWheel: (e) => sl.moved(Math.max(0, Math.min(1, sl.value + (e.angleDelta.y > 0 ? 0.05 : -0.05))))
  }
}
