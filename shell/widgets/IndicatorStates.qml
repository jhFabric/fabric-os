pragma Singleton

import QtQuick
import Quickshell
import qs
import qs.components

// The states behind the bar's indicators (Indicators.qml), probed once for
// the bars of all screens.
Singleton {
  id: root

  property bool nightlight: false
  property bool stayAwake: false
  property bool remote: false
  // What the plugins that are on add (plugin.json "indicators"), under
  // "<plugin>.<id>", and how many of each there are now: the number their
  // "state" command prints, "on" counts as one.
  property var counts: ({})
  readonly property var contributed: {
    const out = [], reg = Plugins.registry
    for (const p in reg) {
      if (reg[p].enabled !== true) continue
      for (const e of reg[p].indicators || [])
        out.push(Object.assign({ order: 100 }, e, { id: p + "." + e.id, offerable: !!(e.on || e.open) }))
    }
    return out
  }
  // A plugin came or went; the first reading is the timer's.
  property bool started: false
  onContributedChanged: if (started) probe.refresh()
  Component.onCompleted: started = true
  property bool lidAwake: false
  property bool lidAwakeAvailable: false

  // bar.json: "indicators": {"lidAwake": "<command>"}
  readonly property string lidAwakeCmd: BarLayout.expand(BarLayout.indicators.lidAwake || "")

  Command {
    id: probe
    // One pass over the process list (each pgrep is a pass of its own).
    command: ["bash", "-c", "ps -eo comm=,args= | awk '$1 == \"hyprsunset\" { print \"nightlight on\" } $2 == \"rustdesk\" && $3 == \"--cm\" { print \"remote on\" }'; "
      + root.contributed.map(e => "echo \"plugin " + e.id + " $(" + e.state + "\n)\"; ").join("")
      + (root.lidAwakeCmd === "" ? "" :
         "c=" + JSON.stringify(root.lidAwakeCmd) + "; [ -x \"$c\" ] && echo lid-awake available"
         + " && \"$c\" status 2>/dev/null | grep -qiw on && echo lid-awake on; ")
      + "fabric-toggle status stay-awake"]
    onOutput: (text) => {
      root.nightlight = /nightlight on/.test(text)
      root.stayAwake = /stay-awake on/.test(text)
      root.remote = /remote on/.test(text)
      root.lidAwake = /lid-awake on/.test(text)
      root.lidAwakeAvailable = /lid-awake available/.test(text)
      const counts = {}
      for (const line of text.split("\n")) {
        const m = /^plugin (\S+) (\d+|on)$/.exec(line)
        if (m) counts[m[1]] = m[2] === "on" ? 1 : parseInt(m[2])
      }
      root.counts = counts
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
