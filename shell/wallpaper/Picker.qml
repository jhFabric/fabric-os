import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.components
import qs.osd

// The wallpaper picker (Menu › Wallpaper): the
// pictures in ~/Pictures/Wallpaper as a carousel over the dimmed desktop, the
// chosen one large in the middle, its neighbours as slanted slices.
//
//   ← → / Tab / wheel   move          Enter / click   use it
//   type                 filter by name   Esc             clear filter, close
PanelWindow {
  id: win

  screen: {
    const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    return Quickshell.screens.find(s => s.name === name) || Quickshell.screens[0]
  }
  visible: Wallpapers.pickerOpen
  anchors { top: true; bottom: true; left: true; right: true }
  exclusionMode: ExclusionMode.Ignore
  color: Qt.rgba(0, 0, 0, 0.55)
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
  WlrLayershell.namespace: "fabric-wallpaper-picker"

  property string filter: ""
  property int index: 0

  readonly property var shown: {
    const f = filter.toLowerCase()
    return f === "" ? Wallpapers.images
                    : Wallpapers.images.filter(p => Wallpapers.name(p).toLowerCase().indexOf(f) >= 0)
  }

  // Geometry: the chosen picture at 16:10, slices beside it.
  readonly property real bigH: Math.round(Math.min(height * 0.5, width * 0.32, 520))
  readonly property real bigW: Math.round(bigH * 1.6)
  readonly property real sliceW: Math.round(bigH * 0.24)
  readonly property real gap: 10
  readonly property real skew: 0.14
  readonly property int radius: Math.min(9, Math.ceil((width - bigW) / 2 / (sliceW + gap)) + 1)

  function move(d) { if (shown.length) index = (index + d + shown.length) % shown.length }
  function apply() {
    if (!shown.length) return
    Wallpapers.set(shown[index])
    Wallpapers.pickerOpen = false
  }
  function close() { Wallpapers.pickerOpen = false }

  // Start on the current picture; a filter starts on its first match.
  onVisibleChanged: {
    if (!visible) { Legend.hide(win); return }
    Legend.show(win, "Tab Cycle     ⏎ Use     Esc Close")
    filter = ""; index = Math.max(0, Wallpapers.images.indexOf(Wallpapers.current)); keys.forceActiveFocus()
  }
  onShownChanged: index = filter === "" ? Math.max(0, shown.indexOf(Wallpapers.current)) : 0

  MouseArea {
    anchors.fill: parent
    onClicked: win.close()
    onWheel: (wheel) => win.move(wheel.angleDelta.y > 0 || wheel.angleDelta.x > 0 ? -1 : 1)
  }

  Item {
    id: keys
    focus: true
    Keys.onPressed: (event) => {
      switch (event.key) {
      case Qt.Key_Left: case Qt.Key_Backtab: win.move(-1); break
      case Qt.Key_Right: case Qt.Key_Tab: win.move(1); break
      case Qt.Key_Home: win.index = 0; break
      case Qt.Key_End: win.index = Math.max(0, win.shown.length - 1); break
      case Qt.Key_Return: case Qt.Key_Enter: win.apply(); break
      case Qt.Key_Escape: if (win.filter !== "") win.filter = ""; else win.close(); break
      case Qt.Key_Backspace: win.filter = win.filter.slice(0, -1); break
      default:
        if (event.text !== "" && event.text.charCodeAt(0) >= 32 && !(event.modifiers & (Qt.ControlModifier | Qt.MetaModifier)))
          win.filter += event.text
        else return
      }
      event.accepted = true
    }
  }

  Item {
    id: stage
    anchors.centerIn: parent
    anchors.verticalCenterOffset: -30
    width: parent.width
    height: win.bigH

    Repeater {
      model: win.shown

      Item {
        id: card
        required property string modelData
        required property int index
        readonly property int rel: index - win.index
        readonly property bool chosen: rel === 0
        readonly property bool near: Math.abs(rel) <= win.radius

        visible: near
        width: chosen ? win.bigW : win.sliceW
        height: chosen ? win.bigH : Math.round(win.bigH * 0.86)
        y: (stage.height - height) / 2
        x: {
          const c = stage.width / 2
          if (chosen) return c - win.bigW / 2
          if (rel < 0) return c - win.bigW / 2 - win.gap + rel * (win.sliceW + win.gap)
          return c + win.bigW / 2 + win.gap + (rel - 1) * (win.sliceW + win.gap)
        }
        z: chosen ? 2 : 1
        Behavior on x { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

        // A parallelogram: the frame is sheared and clips; the picture inside
        // is sheared back, so it shows upright through the slanted window.
        Item {
          id: frame
          anchors.fill: parent
          clip: true
          transform: Matrix4x4 {
            matrix: Qt.matrix4x4(1, -win.skew, 0, win.skew * frame.height / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
          }

          Image {
            x: -win.skew * frame.height / 2
            width: frame.width + win.skew * frame.height
            height: frame.height
            source: card.near ? "file://" + card.modelData : ""
            sourceSize.height: win.bigH * (win.screen ? win.screen.devicePixelRatio : 1)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            transform: Matrix4x4 {
              matrix: Qt.matrix4x4(1, win.skew, 0, -win.skew * frame.height / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }
          }

          Rectangle {                    // dims the slices
            anchors.fill: parent
            color: "black"
            opacity: card.chosen ? 0 : 0.4
            Behavior on opacity { NumberAnimation { duration: 170 } }
          }

          Rectangle {                    // frame of the chosen one
            anchors.fill: parent
            color: "transparent"
            border.color: Theme.accent
            border.width: card.chosen ? 3 : 0
          }
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: card.chosen ? win.apply() : (win.index = card.index)
        }
      }
    }
  }

  Column {
    anchors { top: stage.bottom; topMargin: 22; horizontalCenter: parent.horizontalCenter }
    spacing: 6

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: win.shown.length ? Wallpapers.name(win.shown[win.index] || "")
                               + (win.shown[win.index] === Wallpapers.current ? "  ·  current" : "")
                             : (Wallpapers.images.length ? "Nothing matches “" + win.filter + "”"
                                                         : "No pictures in ~/Pictures/Wallpaper yet")
      color: "white"
      font.family: Theme.fontFamily
      font.pixelSize: 17
      font.bold: true
      style: Text.Outline
      styleColor: Qt.rgba(0, 0, 0, 0.6)
    }
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      visible: text !== ""
      text: (win.filter !== "" ? "filter: " + win.filter + "   ·   " : "")
            + (win.shown.length ? (win.index + 1) + " / " + win.shown.length : "")
      color: Qt.rgba(1, 1, 1, 0.75)
      font.family: Theme.fontFamily
      font.pixelSize: 12
      style: Text.Outline
      styleColor: Qt.rgba(0, 0, 0, 0.6)
    }
  }
}
