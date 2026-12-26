import QtQuick
import Quickshell.Io
import qs
import qs.components
import qs.menu
import qs.notify

// Small icons for desktop states: screen recording, a remote session, pending
// reminders, do-not-disturb, night light, stay awake, lid awake. An icon shows
// while its state is on; a click switches it off (recording: stops and saves
// it; reminders: lists them).
//
// The states that can be switched on from here stay hidden while off and
// appear dimmed when the pointer comes to the spot left of the shown icons;
// a click there switches the state on (reminder: opens Menu › Toolbox ›
// Reminder › Set one). Recording and the remote session only ever show
// while on: a recording starts with META+SHIFT+B
// (fabric-screenrecord), a remote session is not switched on from here.
//
// The bar anchors this widget's right edge to the centred group, so it grows
// leftwards and nothing in the middle moves. The dimmed
// icons come in a block left of the active ones, so those keep their place
// too. The spot that reveals them sits in Bar.qml: hover does not reach a
// child that sticks out of its widget.
//
// Remote session: someone is connected in through RustDesk (its connection
// manager, `rustdesk --cm`, runs for exactly that time). Lid awake: a command
// that keeps a laptop running with the lid closed (`lidAwakeCmd on|off`, its
// state from `lidAwakeCmd status`, which prints "on" while on), set in bar.json
// as "indicators": {"lidAwake": "<command>"}; offered only when it is set and
// executable.
Item {
  id: root

  property bool recording: false
  property bool nightlight: false
  property bool stayAwake: false
  property bool remote: false
  property int reminders: 0
  property bool lidAwake: false
  property bool lidAwakeAvailable: false

  property string lidAwakeCmd: ""

  // ------------------------------------------------------------ indicators

  readonly property var entries: [
    { id: "recording", glyph: 0xF044A, alert: true, offerable: false,
      onTip: "Screen recording — click stops and saves it" },
    { id: "remote", glyph: 0xF08B9, alert: true, offerable: false,
      onTip: "Remote session: someone is connected through RustDesk" },
    { id: "reminder", glyph: 0xF0020, offerable: "reminders",
      offTip: "Set a reminder" },
    { id: "dnd", glyph: 0xF009B, offerable: true,
      onTip: "Do not disturb — click allows notifications", offTip: "Silence notifications" },
    { id: "nightlight", glyph: 0xF0594, offerable: true,
      onTip: "Night light — click switches off", offTip: "Night light" },
    { id: "stay-awake", glyph: 0xF0176, offerable: true,
      onTip: "Stay awake — click allows idle lock again", offTip: "Stay awake (no idle lock or screensaver)" },
    { id: "lid-awake", glyph: 0xF0322, offerable: "lid",
      onTip: "Lid awake: keeps running with the lid closed — click switches off",
      offTip: "Keep running with the lid closed" },
  ]

  function isOn(id) {
    switch (id) {
      case "recording":  return recording
      case "remote":     return remote
      case "reminder":   return reminders > 0
      case "dnd":        return Notifications.dnd
      case "nightlight": return nightlight
      case "stay-awake": return stayAwake
      case "lid-awake":  return lidAwake
    }
    return false
  }
  // The reminder indicator belongs to the reminders plugin: offered while it is on.
  readonly property bool remindersOn: !!Plugins.registry.reminders && Plugins.registry.reminders.enabled === true
  function offerable(e) {
    if (e.offerable === "lid") return lidAwakeAvailable
    if (e.offerable === "reminders") return remindersOn
    return e.offerable === true
  }
  function onTip(e) {
    if (e.id === "reminder")
      return reminders === 1 ? "1 reminder pending — click to list" : reminders + " reminders pending — click to list"
    return e.onTip || ""
  }

  function switchOn(id) {
    switch (id) {
      case "reminder":   Menu.open("toolbox.reminder.set"); break
      case "dnd":        Notifications.setDnd(true); break
      case "nightlight": after("fabric-toggle nightlight on"); break
      case "stay-awake": after("fabric-toggle stay-awake on"); break
      case "lid-awake":  after(lidAwakeCmd + " on"); break
    }
  }
  function switchOff(id) {
    switch (id) {
      case "recording":  after("fabric-screenrecord stop"); break
      case "reminder":   Run.cmd("fabric-reminder notify"); break
      case "dnd":        Notifications.setDnd(false); break
      case "nightlight": after("fabric-toggle nightlight off"); break
      case "stay-awake": after("fabric-toggle stay-awake off"); break
      case "lid-awake":  after(lidAwakeCmd + " off"); break
    }
  }

  // ------------------------------------------------------------ hover reveal

  // Held a moment after the pointer leaves, so crossing from the spot onto an
  // icon does not flicker.
  property bool revealed: false
  // Set by the bar, which holds the spot left of the icons (Bar.qml).
  property bool zoneHovered: false
  readonly property bool buttonHovered: {
    const rows = [offRow, onRow]
    for (const r of rows)
      for (let i = 0; i < r.children.length; i++)
        if (r.children[i].hovered === true) return true
    return false
  }
  readonly property bool pointerInside: zoneHovered || buttonHovered
  onPointerInsideChanged: {
    if (pointerInside) { hideDelay.stop(); revealed = true }
    else hideDelay.restart()
  }
  Timer { id: hideDelay; interval: 150; onTriggered: if (!root.pointerInside) root.revealed = false }

  // Width of the dimmed block once shown; the bar's spot reaches that far left
  // of the active icons.
  readonly property real hiddenWidth: {
    let w = 0
    for (let i = 0; i < offRow.children.length; i++) {
      const b = offRow.children[i]
      if (b.offered === true) w += b.implicitWidth
    }
    return w
  }
  readonly property real activeWidth: onRow.implicitWidth

  implicitWidth: offRow.implicitWidth + onRow.implicitWidth
  implicitHeight: Theme.barHeight

  Row {
    height: parent.height

    Row {
      id: offRow
      height: parent.height
      Repeater {
        model: root.entries
        BarButton {
          required property var modelData
          readonly property bool offered: root.offerable(modelData) && !root.isOn(modelData.id)
          visible: offered && root.revealed
          opacity: 0.45
          text: Theme.glyph(modelData.glyph)
          tooltip: modelData.offTip || ""
          onClicked: (button) => { if (button === Qt.LeftButton) root.switchOn(modelData.id) }
        }
      }
    }

    Row {
      id: onRow
      height: parent.height
      Repeater {
        model: root.entries
        BarButton {
          required property var modelData
          visible: root.isOn(modelData.id)
          text: Theme.glyph(modelData.glyph)
          textColor: modelData.alert ? Theme.base08 : Theme.foreground
          tooltip: root.onTip(modelData)
          onClicked: (button) => { if (button === Qt.LeftButton) root.switchOff(modelData.id) }
        }
      }
    }
  }

  // ------------------------------------------------------------ state probe

  Process {
    id: probe
    // One pass over the process list (each pgrep is a pass of its own). The
    // list cuts a name at 15 characters: gpu-screen-reco(rder).
    command: ["bash", "-c", "ps -eo comm=,args= | awk '$1 == \"gpu-screen-reco\" { print \"recording on\" } "
      + "$1 == \"hyprsunset\" { print \"nightlight on\" } $2 == \"rustdesk\" && $3 == \"--cm\" { print \"remote on\" }'; "
      + "command -v fabric-reminder >/dev/null && echo reminders $(fabric-reminder count); "
      + (root.lidAwakeCmd === "" ? "" :
         "c=" + JSON.stringify(root.lidAwakeCmd) + "; [ -x \"$c\" ] && echo lid-awake available"
         + " && \"$c\" status 2>/dev/null | grep -qiw on && echo lid-awake on; ")
      + "fabric-toggle status stay-awake"]
    stdout: StdioCollector {
      onStreamFinished: {
        root.recording = /recording on/.test(text)
        root.nightlight = /nightlight on/.test(text)
        root.stayAwake = /stay-awake on/.test(text)
        root.remote = /remote on/.test(text)
        root.lidAwake = /lid-awake on/.test(text)
        root.lidAwakeAvailable = /lid-awake available/.test(text)
        const m = /reminders (\d+)/.exec(text)
        root.reminders = m ? parseInt(m[1]) : 0
      }
    }
  }
  // States changed from here are probed when their command ends (after()),
  // on every screen's bar; the timer catches the rest (a recording or remote
  // session started elsewhere, a reminder due).
  Timer { interval: 5000; running: true; repeat: true; triggeredOnStart: true; onTriggered: probe.running = true }

  // While a probe runs, asking for one makes Quickshell start another after it
  // (tests/toggles.py), so a result read before the command ended does not stay.
  Connections {
    target: Run
    function onFinished() { probe.running = true }
  }

  function after(cmd) { Run.watch(cmd) }
}
