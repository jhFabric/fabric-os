import QtQuick
import Quickshell.Io
import Quickshell.Services.UPower
import qs
import qs.components

// The battery, on machines that have one, and a panel with the
// battery, the three power profiles, and CPU and memory use.
BarButton {
  id: root

  readonly property var battery: UPower.displayDevice
  readonly property bool hasBattery: battery && battery.ready && battery.isLaptopBattery
  readonly property bool charging: hasBattery && (battery.state === UPowerDeviceState.Charging
                                                  || battery.state === UPowerDeviceState.FullyCharged)
  readonly property int percent: hasBattery ? Math.round(battery.percentage * 100) : 0

  property real cpu: 0
  property real mem: 0
  property var lastCpu: null
  // PowerProfiles starts its daemon at the first look, which would stop another
  // power manager: nothing below names it before this is true.
  property bool profiles: false
  Process {
    command: ["/usr/lib/fabric/fabric-power-profiles"]
    running: true
    onExited: (code) => root.profiles = code === 0
  }

  function profileGlyph(p) {
    return p === PowerProfile.Performance ? Theme.glyph(0xF04C5)
         : p === PowerProfile.PowerSaver ? Theme.glyph(0xF0F86) : Theme.glyph(0xF0F85)
  }
  // The battery fills in tenths, empty below 10 %, on battery and while
  // charging alike; charging adds the bolt.
  function batteryGlyph() {
    const steps = charging
      ? [0xF089F, 0xF089C, 0xF0086, 0xF0087, 0xF0088, 0xF089D, 0xF0089, 0xF089E, 0xF008A, 0xF008B, 0xF0085]
      : [0xF008E, 0xF007A, 0xF007B, 0xF007C, 0xF007D, 0xF007E, 0xF007F, 0xF0080, 0xF0081, 0xF0082, 0xF0079]
    return Theme.glyph(steps[Math.min(10, Math.floor(percent / 10))])
  }
  function duration(s) { const m = Math.round(s / 60); return Math.floor(m / 60) + " h " + (m % 60) + " min" }

  // Only machines with a battery show it.
  visible: hasBattery
  // Glyph only; the percentage is in the panel.
  text: batteryGlyph()
  textColor: hasBattery && !charging && percent <= 15 ? Theme.danger : Theme.foreground
  active: popup.opened
  // Right: the next power profile (power saver, balanced, performance where
  // the machine has it, and around).
  onClicked: (button) => {
    if (button === Qt.LeftButton) popup.toggle()
    else if (button === Qt.RightButton && profiles) {
      const order = [PowerProfile.PowerSaver, PowerProfile.Balanced]
      if (PowerProfiles.hasPerformanceProfile) order.push(PowerProfile.Performance)
      PowerProfiles.profile = order[(order.indexOf(PowerProfiles.profile) + 1) % order.length]
    }
  }

  Process {
    id: stats
    command: ["bash", "-c", "head -1 /proc/stat; grep -E '^(MemTotal|MemAvailable):' /proc/meminfo"]
    stdout: StdioCollector {
      onStreamFinished: {
        const lines = text.trim().split("\n")
        const t = lines[0].split(/\s+/).slice(1).map(Number)
        const idle = t[3] + t[4], total = t.reduce((a, b) => a + b, 0)
        if (root.lastCpu) root.cpu = 1 - (idle - root.lastCpu.idle) / Math.max(1, total - root.lastCpu.total)
        root.lastCpu = { idle: idle, total: total }
        const kb = (k) => Number((lines.find(l => l.startsWith(k)) || "0 0").split(/\s+/)[1])
        root.mem = 1 - kb("MemAvailable") / Math.max(1, kb("MemTotal"))
      }
    }
  }
  Timer { interval: 2000; running: popup.opened; repeat: true; triggeredOnStart: true; onTriggered: stats.running = true }

  Popup {
    id: popup
    owner: root
    name: "power"
    contentWidth: 260
    onAboutToOpen: root.lastCpu = null

    Column {
      width: parent.width
      spacing: 4

      Heading { visible: root.hasBattery; text: "Battery" }
      Row2 {
        visible: root.hasBattery
        icon: root.batteryGlyph()
        text: root.percent + "%" + (root.charging ? " · charging" : "")
        detail: !root.hasBattery ? ""
              : root.charging && root.battery.timeToFull > 0 ? "full in " + root.duration(root.battery.timeToFull)
              : !root.charging && root.battery.timeToEmpty > 0 ? root.duration(root.battery.timeToEmpty) + " left" : ""
      }

      Heading { text: "Power profile"; visible: root.profiles }
      Repeater {
        model: !root.profiles ? [] : [
          { p: PowerProfile.PowerSaver, name: "Power saver" },
          { p: PowerProfile.Balanced, name: "Balanced" },
          { p: PowerProfile.Performance, name: "Performance" }
        ]
        Row2 {
          required property var modelData
          visible: modelData.p !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile
          icon: root.profileGlyph(modelData.p)
          text: modelData.name
          active: PowerProfiles.profile === modelData.p
          onClicked: PowerProfiles.profile = modelData.p
        }
      }

      Heading { text: "System" }
      Row2 { icon: Theme.glyph(0xF0EE0); text: "CPU"; value: Math.round(root.cpu * 100) + "%" }
      Row2 { icon: Theme.glyph(0xF035B); text: "Memory"; value: Math.round(root.mem * 100) + "%" }
    }
  }
}
