import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.components

// The question while a Bluetooth device pairs: the code both sides show, one
// to type here, or one to type on the device. The agent behind it
// (libexec/fabric-bluetooth-agent) runs only while devices can pair: the
// Bluetooth panel is open, a device is pairing, or a question is.
Scope {
  id: root

  property var request: null          // {ask, device, code}
  readonly property bool shown: request !== null
  readonly property bool typed: shown && (request.ask === "pin" || request.ask === "passkey")
  readonly property bool wanted: shown || (Popups.current !== null && Popups.current.name === "bluetooth")
    || (Bluetooth.defaultAdapter !== null && Bluetooth.defaultAdapter.devices.values.some(d => d.pairing))
  onWantedChanged: if (wanted) { linger.stop(); agent.running = true } else linger.restart()

  Timer { id: linger; interval: 3000; onTriggered: if (!root.wanted) agent.running = false }

  readonly property string question: !shown ? ""
    : request.ask === "confirm" ? "Pair with " + request.device + "?\n" + request.code
    : request.ask === "authorize" ? "Pair with " + request.device + "?"
    : request.ask === "show" ? "Type on " + request.device + ":\n" + request.code
    : "PIN of " + request.device

  function reply(line) {
    if (!shown) return
    request = null
    agent.write(line + "\n")
  }
  function cancel() { reply("no") }

  Process {
    id: agent
    command: ["/usr/lib/fabric/fabric-bluetooth-agent"]
    stdinEnabled: true
    stdout: SplitParser {
      onRead: line => {
        const m = JSON.parse(line)
        root.request = m.ask ? m : null
      }
    }
    onExited: root.request = null
  }

  LazyLoader {
    active: root.shown

    PanelWindow {
      screen: Screens.focused
      anchors { top: true; bottom: true; left: true; right: true }
      color: Theme.scrimSoft
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
      WlrLayershell.namespace: "fabric-pairing"

      MouseArea { anchors.fill: parent; onClicked: root.cancel() }

      MessageBox {
        id: box
        // Later: request changes before what is computed from it.
        function show() {
          if (!root.shown) return
          open(root.question, root.request.ask === "show" ? ["Cancel"] : ["Pair", "Cancel"])
          if (root.typed) { pin.text = ""; pin.takeFocus() }
        }
        Component.onCompleted: Qt.callLater(show)
        Connections {
          target: root
          function onRequestChanged() { Qt.callLater(box.show) }
        }
        onChosen: i => {
          if (choices[i] === "Cancel") root.cancel()
          else root.reply(root.typed ? "=" + pin.text : "yes")
        }
        onCancelled: root.cancel()

        content: Field {
          id: pin
          visible: root.typed
          width: 200
          input.maximumLength: root.shown && root.request.ask === "passkey" ? 6 : 16
          onAccepted: box.take(box.current)
        }
      }
    }
  }
}
