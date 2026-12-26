//@ pragma UseQApplication
// The same NVIDIA resume bug as in shell.qml (see the comment there): logind
// suspends at the login screen too (a battery lid close, a manual suspend),
// so the greeter can be running across a wake and wedge the same way,
// freezing the login screen. Remove this line together with shell.qml's once
// a driver release fixes the semaphore bug.
//@ pragma DefaultEnv __NV_DISABLE_EXPLICIT_SYNC=1
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Greetd
import Quickshell.Wayland
import qs
import qs.components

// Fabric OS's login screen after a logout: the boot splash's picture (the
// teal Arch logo, a field below it with one dot per character, messages
// small at the bottom), so boot, login and lock look alike. The images are
// the splash's own (/usr/share/plymouth/themes/fabric, recoloured with the
// colour theme by fabric-plymouth-theme); without them the field is drawn.
//
// Run by libexec/fabric-greeter inside its own Hyprland as the user
// "greeter": `qs -p /usr/share/fabric/shell/greeter.qml`. The password goes
// to greetd (Quickshell.Services.Greetd, PAM "greetd"); on success greetd
// starts the chosen session as the chosen user and this quits.
// FABRIC_GREETER_USERS lists who may log in, the default first; with more
// than one, Up and Down (or a click on the name) choose. Shut down and
// Reboot sit at the bottom right. FABRIC_GREETER_SESSIONS (JSON, from
// libexec/fabric-greeter-sessions) lists the desktops, Fabric first; with
// more than one, the bottom left shows it: Ctrl+Left and Ctrl+Right or a
// click choose. The choice is not kept, the next login starts at Fabric.
ShellRoot {
  id: root

  readonly property var users: (Quickshell.env("FABRIC_GREETER_USERS") || Quickshell.env("USER") || "")
                                 .split(" ").filter(u => u !== "")
  readonly property var sessions: {
    try {
      const list = JSON.parse(Quickshell.env("FABRIC_GREETER_SESSIONS"))
      if (Array.isArray(list) && list.length && list.every(s => s.name && s.command)) return list
    } catch (e) {}
    return [{ name: "Fabric", command: "/usr/lib/fabric/fabric-session", env: [] }]
  }
  property int sessionIndex: 0
  readonly property var session: sessions[sessionIndex]
  readonly property string splash: "/usr/share/plymouth/themes/fabric/"
  readonly property color background: "#0f0d0d"   // the splash's background

  property int userIndex: 0
  readonly property string user: users.length ? users[userIndex] : ""
  property string message: Greetd.available ? "" : "greetd is not running"
  property bool messageIsError: !Greetd.available
  property bool busy: false
  property string pending: ""
  // A second question from PAM (a one-time code …): the next Enter answers it.
  property bool answering: false

  function say(text, isError) { message = text; messageIsError = isError }

  function nextUser(step) {
    if (users.length < 2 || busy) return
    userIndex = (userIndex + step + users.length) % users.length
    say("", false)
  }

  function nextSession(step) {
    if (sessions.length < 2 || busy) return
    sessionIndex = (sessionIndex + step + sessions.length) % sessions.length
  }

  function submit(text) {
    if (busy || user === "" || !Greetd.available) return
    if (answering) {
      answering = false
      busy = true
      Greetd.respond(text)
      return
    }
    if (text === "") return
    say("", false)
    busy = true
    pending = text
    Greetd.createSession(user)
  }

  function failed(text) {
    busy = false
    pending = ""
    answering = false
    say(text, true)
  }

  Connections {
    target: Greetd
    function onAuthMessage(message, error, responseRequired, echoResponse) {
      if (responseRequired && root.pending !== "") {
        Greetd.respond(root.pending)
        root.pending = ""
      } else if (responseRequired) {
        root.busy = false
        root.answering = true
        root.say(message, false)
      } else if (message !== "") {
        root.say(message, error)
      }
    }
    function onAuthFailure(message) { root.failed("Wrong password") }
    function onError(error) { Greetd.cancelSession(); root.failed("Login failed: " + error) }
    function onReadyToLaunch() { Greetd.launch([root.session.command], root.session.env || [], true) }
  }

  // The form shows on the screen Hyprland focuses (the cursor's); the other
  // screens show the background and the logo.
  readonly property string mainScreen: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name
                                       : (Quickshell.screens.length ? Quickshell.screens[0].name : "")

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: win
      required property var modelData
      readonly property bool main: modelData.name === root.mainScreen
      screen: modelData
      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.namespace: "fabric-greeter"
      WlrLayershell.keyboardFocus: main ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
      color: root.background

      Image {
        id: logo
        source: "file://" + root.splash + "logo.png"
        x: Math.round((win.width - width) / 2)
        y: Math.round(win.height / 2 - height / 2 - 40)
      }

      Item {
        id: entry
        visible: win.main
        width: 300
        height: 48
        x: Math.round((win.width - width) / 2)
        y: (logo.status === Image.Ready ? logo.y + logo.height : Math.round(win.height / 2)) + 48
        opacity: root.busy ? 0.5 : 1

        Image {
          id: entryImage
          anchors.fill: parent
          source: "file://" + root.splash + "entry.png"
        }
        Rectangle {
          anchors.fill: parent
          visible: entryImage.status !== Image.Ready
          color: Theme.background
          border { width: 2; color: Theme.panelBorder }
        }

        // The typed text stays invisible; the dots below stand for it (an
        // answer PAM wants echoed shows as text).
        TextInput {
          id: input
          anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
          verticalAlignment: TextInput.AlignVCenter
          echoMode: root.answering ? TextInput.Normal : TextInput.Password
          color: root.answering ? Theme.foreground : "transparent"
          cursorDelegate: Item {}
          font.family: Theme.fontFamily
          font.pixelSize: Theme.textSize
          enabled: !root.busy
          focus: win.main
          onAccepted: { const t = text; text = ""; root.submit(t) }
          onEnabledChanged: if (enabled && win.main) forceActiveFocus()
          Keys.onPressed: (e) => {
            if (e.modifiers & Qt.ControlModifier && (e.key === Qt.Key_Left || e.key === Qt.Key_Right)) {
              root.nextSession(e.key === Qt.Key_Left ? -1 : 1)
              e.accepted = true
            } else if (e.key === Qt.Key_Up) { root.nextUser(-1); e.accepted = true }
            else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) { root.nextUser(1); e.accepted = true }
            else if (e.key === Qt.Key_Escape) { text = ""; e.accepted = true }
          }
        }
        Row {
          visible: !root.answering
          anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
          spacing: 6
          Repeater {
            model: Math.min(input.text.length, Math.floor((entry.width - 36) / 16))
            Image {
              id: dot
              source: "file://" + root.splash + "bullet.png"
              width: 10; height: 10
              Rectangle {
                anchors.fill: parent
                visible: dot.status !== Image.Ready
                radius: 5
                color: Theme.foreground
              }
            }
          }
        }
        MouseArea { anchors.fill: parent; onClicked: input.forceActiveFocus() }
      }

      // Who logs in; a click (or Up/Down) takes the next user.
      Label {
        visible: win.main
        anchors { horizontalCenter: parent.horizontalCenter; top: entry.bottom; topMargin: 14 }
        text: root.users.length > 1 ? "‹  " + root.user + "  ›" : root.user
        color: Theme.muted
        font.pixelSize: 14
        MouseArea {
          anchors.fill: parent
          enabled: root.users.length > 1
          cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: root.nextUser(1)
        }
      }

      Label {
        visible: win.main && root.message !== ""
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 60 }
        text: root.message
        color: root.messageIsError ? Theme.danger : Theme.muted
        font.pixelSize: Theme.textMd
      }

      // Which desktop starts; a click (or Ctrl+Left/Right) takes the next one.
      Label {
        visible: win.main && root.sessions.length > 1
        anchors { left: parent.left; bottom: parent.bottom; margins: 24 }
        text: "‹  " + root.session.name + "  ›"
        textFormat: Text.PlainText
        color: choice.containsMouse ? Theme.foreground : Theme.muted
        font.pixelSize: Theme.textMd
        MouseArea {
          id: choice
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.nextSession(1)
        }
      }

      Row {
        visible: win.main
        anchors { right: parent.right; bottom: parent.bottom; margins: 24 }
        spacing: 22
        Repeater {
          model: [
            { glyph: 0xF0709, label: "Reboot", command: ["systemctl", "reboot"] },
            { glyph: 0xF0425, label: "Shut down", command: ["systemctl", "poweroff"] }
          ]
          Label {
            required property var modelData
            text: Theme.glyph(modelData.glyph) + "  " + modelData.label
            color: power.containsMouse ? Theme.foreground : Theme.muted
            font.pixelSize: Theme.textMd
            MouseArea {
              id: power
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: Quickshell.execDetached(parent.modelData.command)
            }
          }
        }
      }

      MouseArea { anchors.fill: parent; z: -1; onClicked: input.forceActiveFocus() }
    }
  }
}
