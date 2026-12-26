pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.components

// The states behind the bar's indicators (Indicators.qml), probed once for
// the bars of all screens.
Singleton {
  id: root

  property bool recording: false
  property bool nightlight: false
  property bool stayAwake: false
  property bool remote: false
  property int reminders: 0
  property bool lidAwake: false
  property bool lidAwakeAvailable: false

  // bar.json: "indicators": {"lidAwake": "<command>"}
  readonly property string lidAwakeCmd: BarLayout.expand(BarLayout.indicators.lidAwake || "")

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
  // States changed from here are probed when their command ends (Run.watch),
  // for every screen's bar at once; the timer catches the rest (a recording or
  // remote session started elsewhere, a reminder due).
  Timer { interval: 5000; running: true; repeat: true; triggeredOnStart: true; onTriggered: probe.running = true }

  // While a probe runs, asking for one makes Quickshell start another after it
  // (tests/toggles.py), so a result read before the command ended does not stay.
  Connections {
    target: Run
    function onFinished() { probe.running = true }
  }
}
