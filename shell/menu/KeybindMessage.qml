import QtQuick
import Quickshell.Io
import qs
import qs.components

MessageBox {
  id: editor

  required property bool hasCommands
  required property var commands
  property var fixedCommand: null
  property var previous: null
  property var chord: null
  property var held: []
  property bool captured: false
  property bool cancelling: false
  readonly property bool chordOnly: !!fixedCommand || !!(previous && previous.submap)
  property bool recording: false
  property bool byCommand: false
  property string pathDraft: ""
  property string searchDraft: ""
  property int selected: 0
  property string error: ""
  readonly property var matches: {
    const words = target.text.toLowerCase().trim().split(/\s+/)
    return commands.filter(c => {
      const hay = [c.name].concat(c.aliases || []).join(" ").toLowerCase()
      return c.id && words.every(w => hay.includes(w))
    })
  }
  signal save(var binding)

  function start(command, binding) {
    fixedCommand = command || null
    previous = binding || null
    chord = previous ? { combo: previous.combo, keys: previous.keys, physical: previous.physical || "" } : null
    pathDraft = searchDraft = ""
    selected = 0
    byCommand = !!(previous && previous.command && hasCommands)
    const cmd = byCommand && commands.find(c => c.id === previous.target)
    if (previous && previous.command && !cmd) fixedCommand = { name: previous.description, id: previous.target }
    target.text = cmd ? cmd.name : previous && !previous.command ? previous.target || "" : ""
    if (cmd) selected = Math.max(0, matches.findIndex(c => c.id === cmd.id))
    error = ""
    open("", [])
  }

  function record() {
    if (recorder.running) return
    error = ""
    forceActiveFocus()
    held = []
    captured = false
    cancelling = false
    recorder.stdinEnabled = true
    recorder.running = true
  }

  function stop() {
    recording = false
    recorder.stdinEnabled = false
  }

  onVisibleChanged: if (!visible) stop()

  Process {
    id: recorder
    command: ["fabric-keybindings", "capture"]
    stdout: SplitParser { onRead: line => editor.recording = editor.visible && recorder.stdinEnabled && line === "ready" }
    stderr: StdioCollector { id: captureError }
    onExited: code => {
      editor.recording = false
      if (code) editor.error = captureError.text.trim()
    }
  }

  // Keep the submap until key-up, including the modifier that opened
  // a launcher on release. Ignore repeats and additional chords meanwhile.
  Keys.onShortcutOverride: e => { if (recorder.running) e.accepted = true }
  Keys.onReleased: e => {
    if (!recording || e.isAutoRepeat) return
    e.accepted = true
    held = held.filter(k => k !== (e.nativeScanCode || e.key))
    if (held.length) return
    if (cancelling) { cancel(); return }
    if (!captured) return
    stop()
    if (chordOnly) submit()
    else target.takeFocus()
  }

  function capture(e) {
    held = held.concat(e.nativeScanCode || e.key)
    if (e.key === Qt.Key_Escape) cancelling = true
    if (captured || cancelling) return
    if ([Qt.Key_Shift, Qt.Key_Control, Qt.Key_Meta, Qt.Key_Alt, Qt.Key_AltGr,
         Qt.Key_Super_L, Qt.Key_Super_R].includes(e.key)) return
    const mods = []
    if (e.modifiers & Qt.MetaModifier) mods.push("SUPER")
    if (e.modifiers & Qt.ControlModifier) mods.push("CTRL")
    if (e.modifiers & Qt.AltModifier) mods.push("ALT")
    if (e.modifiers & Qt.ShiftModifier) mods.push("SHIFT")
    const physical = "code:" + e.nativeScanCode
    const names = {}
    for (const name of ["Return", "Escape", "Tab", "Space", "Left", "Right", "Up", "Down",
                         "Delete", "Backspace", "Home", "End", "Print", "Comma", "Period", "Insert"])
      names[Qt["Key_" + name]] = name.toUpperCase()
    names[Qt.Key_VolumeUp] = "XF86AudioRaiseVolume"
    names[Qt.Key_VolumeDown] = "XF86AudioLowerVolume"
    names[Qt.Key_VolumeMute] = "XF86AudioMute"
    names[Qt.Key_MediaPlay] = "XF86AudioPlay"
    names[Qt.Key_MediaNext] = "XF86AudioNext"
    names[Qt.Key_MediaPrevious] = "XF86AudioPrev"
    names[Qt.Key_MonBrightnessUp] = "XF86MonBrightnessUp"
    names[Qt.Key_MonBrightnessDown] = "XF86MonBrightnessDown"
    let key = names[e.key] || physical
    if (e.key >= Qt.Key_A && e.key <= Qt.Key_Z) key = String.fromCharCode(e.key)
    if (e.key >= Qt.Key_F1 && e.key <= Qt.Key_F35) key = "F" + (1 + e.key - Qt.Key_F1)
    if (e.key === Qt.Key_Backtab) key = "TAB"
    if (e.modifiers & Qt.KeypadModifier) key = physical
    if (key === physical && !e.nativeScanCode) return
    const label = key === physical && e.text.trim() ? e.text : key
    chord = { combo: mods.concat(key).join(" + "), physical: mods.concat(physical).join(" + "),
              keys: mods.concat(label).join(" + ") }
    captured = true
  }

  function switchTarget(useCommand) {
    if (recorder.running) return
    if (byCommand) searchDraft = target.text
    else pathDraft = target.text
    byCommand = useCommand && hasCommands
    target.text = byCommand ? searchDraft : pathDraft
    selected = 0
    target.takeFocus()
  }

  function submit() {
    if (!chord) { record(); return }
    const cmd = fixedCommand || (byCommand ? matches[selected] : null)
    const binding = Object.assign({}, chord)
    if (previous) binding.previous = previous
    if (cmd || (!byCommand && target.text.trim())) {
      binding.description = cmd ? cmd.name : target.text.trim()
      binding.target = cmd ? cmd.id : target.text.trim()
      binding.command = !!cmd
    } else if (byCommand || !previous || previous.target) return
    save(binding)
  }

  onInputKey: e => {
    e.accepted = true
    if (e.isAutoRepeat) return
    if (recording) capture(e)
    else if (e.key === Qt.Key_Escape) cancel()
    else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) record()
    else if (!chordOnly && hasCommands && (e.key === Qt.Key_Left || e.key === Qt.Key_Right))
      switchTarget(e.key === Qt.Key_Right)
    else if (!chordOnly && e.key === Qt.Key_Tab) target.takeFocus()
  }

  content: [
    Rectangle {
      width: 400
      height: 32
      color: Theme.messageHighlight
      Label {
        anchors.centerIn: parent
        text: editor.recording ? "…" : editor.chord ? editor.chord.keys : "Keybind"
        color: Theme.messageHighlightText
        font.family: Theme.messageFontFamily
      }
      MouseArea { anchors.fill: parent; onClicked: editor.record() }
    },
    Row {
      visible: !editor.chordOnly && editor.hasCommands
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Theme.messageGap
      Repeater {
        model: ["Pfad", "Commands"]
        Rectangle {
          required property string modelData
          required property int index
          readonly property bool active: editor.byCommand === (index === 1)
          color: active ? Theme.messageHighlight : "transparent"
          width: title.implicitWidth + 2 * Theme.messageOptionPaddingX
          height: title.implicitHeight + 2 * Theme.messageOptionPaddingY
          Label {
            id: title
            anchors.centerIn: parent
            text: parent.modelData
            color: parent.active ? Theme.messageHighlightText : Theme.messageOption
            font.family: Theme.messageFontFamily
          }
          MouseArea { anchors.fill: parent; onClicked: editor.switchTarget(parent.index === 1) }
        }
      }
    },
    Field {
      id: target
      width: 400
      visible: !editor.chordOnly
      enabled: !editor.recording
      placeholder: editor.byCommand ? "Commands"
                   : editor.previous && !editor.previous.target ? editor.previous.description : "Pfad"
      onTextChanged: editor.selected = 0
      onAccepted: editor.submit()
      onKey: e => {
        if (e.key === Qt.Key_Escape) editor.cancel()
        else if (!target.text && editor.hasCommands && (e.key === Qt.Key_Left || e.key === Qt.Key_Right))
          editor.switchTarget(e.key === Qt.Key_Right)
        else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
          if (editor.hasCommands) editor.switchTarget(!editor.byCommand)
          else editor.forceActiveFocus()
        } else if (editor.byCommand && (e.key === Qt.Key_Down || e.key === Qt.Key_Up)) {
          const n = editor.matches.length
          if (n) editor.selected = (editor.selected + (e.key === Qt.Key_Down ? 1 : -1) + n) % n
        } else return
        e.accepted = true
      }
    },
    ListView {
      visible: editor.byCommand
      enabled: !editor.recording
      width: 400
      height: Math.min(count, 5) * 28
      clip: true
      model: editor.byCommand ? editor.matches : []
      currentIndex: editor.selected
      delegate: Rectangle {
        required property int index
        required property var modelData
        width: 400
        height: 28
        color: ListView.isCurrentItem ? Theme.messageHighlight : "transparent"
        Label { anchors.centerIn: parent; width: 380; text: parent.modelData.name; textFormat: Text.PlainText }
        MouseArea {
          anchors.fill: parent
          onClicked: { editor.selected = parent.index; editor.submit() }
        }
      }
    },
    Label {
      visible: editor.error !== ""
      width: 400
      text: editor.error
      textFormat: Text.PlainText
      color: Theme.base08
    }
  ]
}
