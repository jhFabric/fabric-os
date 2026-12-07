import QtQuick
import Quickshell.Io
import qs
import qs.components
import qs.notify

// Small icons that appear only while a desktop state is on: screen recording,
// a remote session, pending reminders, do-not-disturb, night light, stay
// awake, lid awake. A click switches the state off (recording: stops and saves
// it; reminders: lists them). Switching on happens in the menu (Toggle), by
// key or by command.
//
// Remote session: someone is connected in through RustDesk (its connection
// manager, `rustdesk --cm`, runs for exactly that time). Lid awake: the
// jh-desktop-kit unit jh-lid-awake (venus) keeps the laptop running with the
// lid closed.
Row {
  id: root

  property bool recording: false
  property bool nightlight: false
  property bool stayAwake: false
  property bool remote: false
  property int reminders: 0
  property bool lidAwake: false

  Process {
    id: probe
    command: ["bash", "-c", "pgrep -x gpu-screen-recorder >/dev/null && echo recording on; "
      + "pgrep -f '^rustdesk --cm' >/dev/null && echo remote on; "
      + "echo reminders $(fabric-reminder count); "
      + "systemctl --user is-active --quiet jh-lid-awake && echo lid-awake on; "
      + "fabric-toggle status"]
    stdout: StdioCollector {
      onStreamFinished: {
        root.recording = /recording on/.test(text)
        root.nightlight = /nightlight on/.test(text)
        root.stayAwake = /stay-awake on/.test(text)
        root.remote = /remote on/.test(text)
        root.lidAwake = /lid-awake on/.test(text)
        const m = /reminders (\d+)/.exec(text)
        root.reminders = m ? parseInt(m[1]) : 0
      }
    }
  }
  Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true; onTriggered: probe.running = true }

  function after(cmd) { Run.cmd(cmd); Qt.callLater(() => probe.running = true) }

  BarButton {
    visible: root.recording
    text: Theme.glyph(0xF044A)          // record
    textColor: Theme.base08
    onClicked: root.after("pkill -INT -x gpu-screen-recorder")
  }
  BarButton {
    visible: root.remote
    text: Theme.glyph(0xF08B9)          // remote desktop
    textColor: Theme.base08
    tooltip: "Remote session: someone is connected through RustDesk"
  }
  BarButton {
    visible: root.reminders > 0
    text: Theme.glyph(0xF0020)          // alarm
    tooltip: root.reminders === 1 ? "1 reminder pending — click to list"
                                  : root.reminders + " reminders pending — click to list"
    onClicked: Run.cmd("notify-send -a Reminder -i alarm 'Pending reminders' \"$(fabric-reminder show)\"")
  }
  BarButton {
    visible: Notifications.dnd
    text: Theme.glyph(0xF009B)          // bell off
    onClicked: Notifications.setDnd(false)
  }
  BarButton {
    visible: root.nightlight
    text: Theme.glyph(0xF0594)          // moon
    onClicked: root.after("fabric-toggle nightlight off")
  }
  BarButton {
    visible: root.stayAwake
    text: Theme.glyph(0xF0176)          // coffee
    onClicked: root.after("fabric-toggle stay-awake off")
  }
  BarButton {
    visible: root.lidAwake
    text: Theme.glyph(0xF0322)          // laptop
    tooltip: "Lid awake: keeps running with the lid closed — click switches off"
    onClicked: root.after("$HOME/.local/bin/jh-lid-awake off")
  }
}
