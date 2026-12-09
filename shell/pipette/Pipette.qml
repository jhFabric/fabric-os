import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs

// The pipette (SUPER+SHIFT+C, bin/fabric-pipette): the screen freezes, a small
// label next to the pointer shows the colour of the pixel under it.
//
//   click     copy the value and close      Tab   hex ↔ rgb
//   Esc / right click   close
//
// fabric-pipette saves a screenshot of every monitor (grim -o, full
// resolution) and calls `qs -c fabric ipc call pipette open <dir>`. Each
// monitor shows its picture; a Canvas holding the same picture answers the
// pixel under the pointer. As slim as Jonas asked for (2026-12-08): no lens,
// no history, two formats.
Scope {
  id: root

  property bool open: false
  property string dir: ""
  property bool rgb: false    // the format, kept for the session
  property int stamp: 0       // new file names each time, so Image reloads

  function close() { open = false }
  function value(c) {
    if (!c) return ""
    if (rgb) return "rgb(" + c[0] + ", " + c[1] + ", " + c[2] + ")"
    const h = n => n.toString(16).padStart(2, "0")
    return "#" + h(c[0]) + h(c[1]) + h(c[2])
  }
  function copy(c) {
    Quickshell.execDetached(["wl-copy", value(c)])
    close()
  }

  IpcHandler {
    target: "pipette"
    function open(dir: string): void { root.dir = dir; root.stamp++; root.open = true }
    function close(): void { root.close() }
  }

  Variants {
    model: root.open ? Quickshell.screens : []

    PanelWindow {
      id: win
      required property var modelData
      screen: modelData

      readonly property bool focused: Hyprland.focusedMonitor && Hyprland.focusedMonitor.name === modelData.name
      readonly property string file: "file://" + root.dir + "/" + modelData.name + ".png?" + root.stamp
      property var colour: null

      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      color: "black"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: focused ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
      WlrLayershell.namespace: "fabric-pipette"

      // The frozen screen, scaled from device pixels onto the logical size.
      Image {
        id: shot
        z: 0
        anchors.fill: parent
        source: win.file
        cache: false
        smooth: false
        fillMode: Image.Stretch
      }

      // The same picture, only to read pixels from. A Canvas keeps its
      // pixels at the screen's device ratio: sized like the window, its
      // buffer has exactly the screenshot's device pixels, so the picture
      // drawn over its logical size lies 1:1 in it and getImageData reads
      // device coordinates. (Sized in device pixels it was 1.5 times too big
      // at scale 1.5, and the pixel read was off by a third of the position.)
      // It lies under the Image, which covers it.
      Canvas {
        id: pixels
        z: -1
        width: win.width
        height: win.height
        property bool ready: false
        Component.onCompleted: loadImage(win.file)
        onImageLoaded: requestPaint()
        onPaint: {
          if (!isImageLoaded(win.file)) return
          getContext("2d").drawImage(win.file, 0, 0, width, height)
          ready = true
          area.sample()
        }
      }

      MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.CrossCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        function sample() {
          if (!pixels.ready || !containsMouse || !shot.sourceSize.width) return
          const sx = Math.min(shot.sourceSize.width - 1, Math.floor(mouseX * shot.sourceSize.width / win.width))
          const sy = Math.min(shot.sourceSize.height - 1, Math.floor(mouseY * shot.sourceSize.height / win.height))
          const d = pixels.getContext("2d").getImageData(sx, sy, 1, 1).data
          win.colour = [d[0], d[1], d[2]]
        }
        onPositionChanged: sample()
        onEntered: sample()
        onClicked: (m) => { if (m.button === Qt.LeftButton && win.colour) root.copy(win.colour); else root.close() }
      }

      // The label beside the pointer, flipped at the right and bottom edges.
      Rectangle {
        visible: area.containsMouse && win.colour !== null
        readonly property real off: 18
        x: area.mouseX + off + width > win.width ? area.mouseX - off - width : area.mouseX + off
        y: area.mouseY + off + height > win.height ? area.mouseY - off - height : area.mouseY + off
        width: row.width + 16
        height: row.height + 10
        radius: 6
        color: Theme.background
        border.color: Theme.base02
        border.width: 1

        Row {
          id: row
          anchors.centerIn: parent
          spacing: 8
          Rectangle {
            width: 14; height: 14; radius: 3
            anchors.verticalCenter: parent.verticalCenter
            color: win.colour ? Qt.rgba(win.colour[0] / 255, win.colour[1] / 255, win.colour[2] / 255, 1) : "transparent"
            border.color: Theme.base03
            border.width: 1
          }
          Text {
            text: root.value(win.colour)
            color: Theme.foreground
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
          }
        }
      }

      Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.close()
        Keys.onTabPressed: root.rgb = !root.rgb
        Keys.onBacktabPressed: root.rgb = !root.rgb
      }
    }
  }
}
