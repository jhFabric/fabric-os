import QtQuick
import qs
import qs.components
import qs.menu
import qs.notify

// Small icons for desktop states: a remote session, do-not-disturb, night
// light, stay awake, lid awake, and those of the plugins that are on
// ("indicators" in plugin.json: a screen recording, pending reminders). An
// icon shows while its state is on; a click switches it off (recording: stops
// and saves it; reminders: lists them).
//
// The states that can be switched on from here stay hidden while off and
// appear dimmed when the pointer comes to the spot left of the shown icons;
// a click there switches the state on (a plugin's "on" command, or the menu
// "open" names). The remote session, and a plugin's indicator without either,
// only ever show while on.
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
//
// The states come from IndicatorStates, one probe for the bars of all screens.
Item {
  id: root

  // ------------------------------------------------------------ indicators

  // "order" places them; a plugin's come in between by theirs.
  readonly property var core: [
    { id: "remote", order: 20, glyph: 0xF08B9, alert: true, offerable: false,
      onTip: "Remote session: someone is connected through RustDesk" },
    { id: "dnd", order: 40, glyph: 0xF009B, offerable: true,
      onTip: "Do not disturb — click allows notifications", offTip: "Silence notifications" },
    { id: "nightlight", order: 50, glyph: 0xF0594, offerable: true,
      onTip: "Night light — click switches off", offTip: "Night light" },
    { id: "stay-awake", order: 60, glyph: 0xF0176, offerable: true,
      onTip: "Stay awake — click allows idle lock again", offTip: "Stay awake (no idle lock or screensaver)" },
    { id: "lid-awake", order: 70, glyph: 0xF0322, offerable: "lid",
      onTip: "Lid awake: keeps running with the lid closed — click switches off",
      offTip: "Keep running with the lid closed" },
  ]
  readonly property var entries: core.concat(IndicatorStates.contributed).sort((a, b) => a.order - b.order)

  function isOn(id) {
    switch (id) {
      case "remote":     return IndicatorStates.remote
      case "dnd":        return Notifications.dnd
      case "nightlight": return IndicatorStates.nightlight
      case "stay-awake": return IndicatorStates.stayAwake
      case "lid-awake":  return IndicatorStates.lidAwake
    }
    return (IndicatorStates.counts[id] || 0) > 0
  }
  function offerable(e) {
    if (e.offerable === "lid") return IndicatorStates.lidAwakeAvailable
    return e.offerable === true
  }
  function onTip(e) {
    const n = IndicatorStates.counts[e.id] || 0
    if (n > 1 && e.onTipMany) return e.onTipMany.replace("%n", n)
    return e.onTip || ""
  }
  function plugin(id) { return IndicatorStates.contributed.find(e => e.id === id) || {} }

  function switchOn(id) {
    switch (id) {
      case "dnd":        Notifications.setDnd(true); return
      case "nightlight": Run.watch("fabric-toggle nightlight on"); return
      case "stay-awake": Run.watch("fabric-toggle stay-awake on"); return
      case "lid-awake":  Run.watch(IndicatorStates.lidAwakeCmd + " on"); return
    }
    const e = plugin(id)
    if (e.open) Menu.open(e.open)
    else if (e.on) Run.watch(e.on)
  }
  function switchOff(id) {
    switch (id) {
      case "remote":     return
      case "dnd":        Notifications.setDnd(false); return
      case "nightlight": Run.watch("fabric-toggle nightlight off"); return
      case "stay-awake": Run.watch("fabric-toggle stay-awake off"); return
      case "lid-awake":  Run.watch(IndicatorStates.lidAwakeCmd + " off"); return
    }
    const e = plugin(id)
    if (e.off) Run.watch(e.off)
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
          text: modelData.icon || Theme.glyph(modelData.glyph)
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
          text: modelData.icon || Theme.glyph(modelData.glyph)
          textColor: modelData.alert ? Theme.danger : Theme.foreground
          tooltip: root.onTip(modelData)
          onClicked: (button) => { if (button === Qt.LeftButton) root.switchOff(modelData.id) }
        }
      }
    }
  }
}
