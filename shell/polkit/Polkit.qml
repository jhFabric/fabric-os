import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Polkit
import qs
import qs.components

// The polkit agent: when an app asks for admin rights (pkexec, a Nautilus
// admin mount, a printer dialog, …) a card on the focused monitor asks for
// the password. Enter authenticates, Escape or a click outside cancels; a
// wrong password is asked again in place. The card closes as soon as the
// answer is in, without waiting for polkit to finish its side.
Scope {
  id: root

  readonly property var flow: agent.flow
  property bool shown: false
  property string error: ""

  PolkitAgent { id: agent }

  Connections {
    target: agent
    function onAuthenticationRequestStarted() {
      root.error = ""
      root.shown = true
    }
  }
  Connections {
    target: root.flow
    ignoreUnknownSignals: true
    function onAuthenticationSucceeded() { root.shown = false }
    function onAuthenticationRequestCancelled() { root.shown = false }
    function onAuthenticationFailed() { root.error = "Wrong password, try again" }
    function onIsCompletedChanged() { if (root.flow && root.flow.isCompleted) root.shown = false }
  }

  function submit(text) {
    if (!flow || !flow.isResponseRequired) return
    root.error = ""
    flow.submit(text)
  }
  function cancel() {
    root.shown = false
    if (flow) flow.cancelAuthenticationRequest()
  }

  readonly property var screen: {
    const name = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    return Quickshell.screens.find(s => s.name === name) || Quickshell.screens[0]
  }

  LazyLoader {
    active: root.shown && root.flow !== null

    PanelWindow {
      screen: root.screen
      anchors { top: true; bottom: true; left: true; right: true }
      color: Qt.rgba(0, 0, 0, 0.35)
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
      WlrLayershell.namespace: "fabric-polkit"

      MouseArea { anchors.fill: parent; onClicked: root.cancel() }

      Rectangle {
        width: 420
        height: column.implicitHeight + 36
        anchors.centerIn: parent
        color: Theme.background
        border.color: Theme.panelBorder
        border.width: Theme.panelBorderWidth

        MouseArea { anchors.fill: parent }   // clicks inside do not cancel

        Column {
          id: column
          anchors { fill: parent; margins: 18 }
          spacing: 8

          Row {
            spacing: 10
            Label { text: Theme.glyph(0xF033E); font.pixelSize: 20; color: Theme.accent }   // padlock
            Label {
              anchors.verticalCenter: parent.verticalCenter
              text: "Authentication required"
              font.pixelSize: 14
              font.bold: true
            }
          }
          Label {
            width: parent.width
            text: root.flow ? root.flow.message : ""
            wrapMode: Text.Wrap
          }
          Label {
            width: parent.width
            visible: text !== ""
            text: root.flow ? root.flow.actionId : ""
            color: Theme.muted
            font.pixelSize: 11
            elide: Text.ElideMiddle
          }

          Item { width: 1; height: 4 }

          Field {
            id: pass
            placeholder: root.flow && root.flow.inputPrompt ? root.flow.inputPrompt.replace(/:\s*$/, "") : "Password"
            enabled: root.flow !== null && root.flow.isResponseRequired
            input.echoMode: root.flow && root.flow.responseVisible ? TextInput.Normal : TextInput.Password
            Component.onCompleted: takeFocus()
            onEnabledChanged: if (enabled) { text = ""; takeFocus() }
            onAccepted: root.submit(text)
            onKey: (e) => { if (e.key === Qt.Key_Escape) { root.cancel(); e.accepted = true } }
          }
          Label {
            width: parent.width
            visible: text !== ""
            text: root.error !== "" ? root.error
                  : root.flow && root.flow.supplementaryMessage ? root.flow.supplementaryMessage : ""
            color: root.error !== "" || (root.flow && root.flow.supplementaryIsError) ? Theme.base08 : Theme.muted
            wrapMode: Text.Wrap
            font.pixelSize: 11
          }

          Row {
            anchors.right: parent.right
            spacing: 6
            Button2 { text: "Cancel"; onClicked: root.cancel() }
            Button2 { text: "Authenticate"; active: true; onClicked: root.submit(pass.text) }
          }
        }
      }
    }
  }
}
