import QtQuick
import Quickshell
import Quickshell.Io
import QtQuick.Controls as Controls
import qs
import qs.components
import qs.osd

// A regular workspace window loaded through the plugin overlay registry.
// `fabric-vm new` opens it over IPC (fabric-ipc vmcreate open | hide).
//   ISO     a path; the ISOs under your home below it while it has the focus
//           (newest first; typing filters, Up/Down chooses)
//   Name    from the ISO's name until it is typed in
//   Memory, CPUs, Disk   start values from `fabric-vm form`
//   USB     the devices to pass through (Space marks)
//   Folder  shared as virtiofs tag "host" (only with virtiofsd)
// Enter creates (`fabric-vm create --iso … `), which opens the machine's
// window; the card closes then. Tab / Shift+Tab move between the fields,
// Escape closes.
Scope {
  id: root

  property bool shown: false

  IpcHandler {
    target: "vmcreate"
    function open(): void { root.shown = true }
    function hide(): void { root.shown = false }
  }
  Window {
    id: win
    visible: root.shown
    title: "New virtual machine"
    color: Theme.background
    width: 620
    height: 680
    onClosing: event => {
      event.accepted = false
      root.shown = false
    }

    readonly property string bin: "fabric-vm"
    readonly property int labelWidth: 84

    // --- state
    property var form: ({ isos: [], usb: [], names: [], ramMb: 0, memory: 4096, nproc: 1,
                          cpus: 1, freeGb: 0, disk: 40, share: false })
    property var marked: ({})          // USB id → true
    property int usbCursor: 0
    property bool nameTyped: false     // the name no longer follows the ISO
    property bool settingName: false
    property bool busy: false
    property bool failed: false
    property string status: ""

    // --- the start values
    Process {
      id: loader
      command: [win.bin, "form"]
      stdout: StdioCollector {
        onStreamFinished: {
          try { win.apply(JSON.parse(text)) } catch (e) { win.fail("fabric-vm form: " + e) }
        }
      }
    }
    function apply(f) {
      form = f
      memField.text = String(f.memory)
      cpusField.text = String(f.cpus)
      diskField.text = String(f.disk)
      isoField.text = f.isos.length ? f.isos[0].path : ""
      nameFromIso()
      isoField.selectAll()
    }

    function baseName(path) { return path.split("/").pop() }
    function dirName(path) { const i = path.lastIndexOf("/"); return i > 0 ? path.slice(0, i) : "/" }
    function nameFor(path) {
      return baseName(path).replace(/\.iso$/i, "").replace(/[^A-Za-z0-9._-]/g, "-").slice(0, 40)
    }
    function nameFromIso() {
      if (nameTyped) return
      settingName = true
      nameField.text = nameFor(isoField.text.trim())
      settingName = false
    }
    function gb(bytes) { return (bytes / 1073741824).toFixed(1) + " GB" }

    // The ISOs below the field: all of them while the field holds one of
    // them, else those whose path contains what is typed.
    readonly property var isoChoices: {
      const t = isoField.text.trim()
      const all = form.isos
      if (t === "" || all.some(i => i.path === t)) return all
      const low = t.toLowerCase()
      return all.filter(i => i.path.toLowerCase().indexOf(low) >= 0)
    }
    function chooseIso(step) {
      const c = isoChoices
      if (!c.length) return
      const i = c.findIndex(x => x.path === isoField.text.trim())
      const n = i < 0 ? (step > 0 ? 0 : c.length - 1) : Math.max(0, Math.min(c.length - 1, i + step))
      isoField.text = c[n].path
      isoField.input.cursorPosition = isoField.text.length
    }

    // --- create
    Process {
      id: creator
      stdout: SplitParser { onRead: line => win.say(line) }
      stderr: SplitParser { onRead: line => win.say(line) }
      onExited: (code) => {
        win.busy = false
        if (code === 0) { root.shown = false; return }
        win.failed = true
        if (!root.shown) {
          notifier.command = ["notify-send", "-a", "Virtual machines", "-u", "critical", "No new machine", win.status]
          notifier.running = true
        }
      }
    }
    Process { id: notifier }
    function say(line) {
      const l = line.replace(/^fabric-vm: /, "").trim()
      if (l !== "") status = l
    }
    function fail(text) { failed = true; status = text }

    function create() {
      if (busy) return
      const iso = isoField.text.trim()
      if (iso === "") { fail("An ISO file"); isoField.takeFocus(); return }
      const cmd = [bin, "create", "--iso", iso.replace(/^~(?=\/)/, Quickshell.env("HOME")),
                   "--name", nameField.text.trim(), "--memory", memField.text.trim(),
                   "--cpus", cpusField.text.trim(), "--disk", diskField.text.trim()]
      for (const id in marked) if (marked[id]) cmd.push("--usb", id)
      const share = folderField.text.trim()
      if (form.share && share !== "") cmd.push("--share", share.replace(/^~(?=\/|$)/, Quickshell.env("HOME")))
      failed = false
      status = "…"
      busy = true
      creator.command = cmd
      creator.running = true
    }

    function toggleUsb(id) {
      const m = Object.assign({}, marked)
      m[id] = !m[id]
      marked = m
    }

    // --- focus: Tab / Shift+Tab through the fields
    function fields() {
      return [isoField, nameField, memField, cpusField, diskField]
        .concat(form.usb.length ? [usbList] : [])
        .concat(form.share ? [folderField] : [])
    }
    function focusedIndex() {
      return fields().findIndex(f => f === usbList ? usbList.activeFocus : f.focused)
    }
    function move(step) {
      const f = fields()
      const i = focusedIndex()
      const next = f[((i < 0 ? 0 : i) + step + f.length) % f.length]
      next.takeFocus()
      if (next !== usbList) next.selectAll()
      Qt.callLater(ensureVisible, next)
    }
    // Keys every field shares; true when taken.
    function keys(event, field) {
      if (event.key === Qt.Key_Escape) root.shown = false
      else if (event.key === Qt.Key_Tab) move(1)
      else if (event.key === Qt.Key_Backtab) move(-1)
      else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) create()
      else if (event.key === Qt.Key_Up) field === isoField ? chooseIso(-1) : move(-1)
      else if (event.key === Qt.Key_Down) field === isoField ? chooseIso(1) : move(1)
      else return false
      event.accepted = true
      return true
    }

    // --- the legend: the keys of the field with the focus
    readonly property var legendKeys: busy ? ["Esc Close"]
      : ["Esc Close", "Tab Cycle", "⏎ Create"]
          .concat(isoField.focused && isoChoices.length > 1 ? ["↑↓ Choose"] : [])
          .concat(usbList.activeFocus ? ["Space Mark"] : [])
    function showLegend() { if (visible && active) Legend.show(win, legendKeys); else Legend.hide(win) }
    onActiveChanged: showLegend()
    onLegendKeysChanged: showLegend()

    // --- opening
    onVisibleChanged: { if (visible) opened(); showLegend() }
    function opened() {
      if (busy) return                     // still creating: show its progress
      view.contentY = 0
      status = ""
      failed = false
      marked = ({})
      usbCursor = 0
      nameTyped = false
      folderField.text = ""
      isoField.takeFocus()
      loader.running = true
    }

    function ensureVisible(field) {
      const item = field === usbList ? usbColumn.children[usbCursor] : field
      if (!item) return
      const y = item.mapToItem(column, 0, 0).y
      if (y < view.contentY) view.contentY = Math.max(0, y - 8)
      else if (y + item.height > view.contentY + view.height)
        view.contentY = y + item.height + 8 - view.height
    }
    onUsbCursorChanged: if (usbList.activeFocus) ensureVisible(usbList)
    onStatusChanged: if (status) Qt.callLater(ensureVisible, result)

    // --- layout
    Flickable {
      id: view
      anchors.fill: parent
      contentWidth: width
      contentHeight: column.implicitHeight
      boundsBehavior: Flickable.StopAtBounds
      Controls.ScrollBar.vertical: Controls.ScrollBar {}

      Column {
        id: column
        width: parent.width
        spacing: -fbar.overlap

        FunctionBar {
          id: fbar
          tabs: [{ key: "new", icon: Theme.glyph(0xF0379), label: "New virtual machine" }]
        }

        Rectangle {
          width: parent.width
          height: body.implicitHeight + 32
          color: Theme.background
          border.color: Theme.panelBorder
          border.width: Theme.panelBorderWidth

          Column {
            id: body
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            spacing: 8
            enabled: !win.busy

            // ISO, with the ISOs found below it while it has the focus
            FormRow {
              label: "ISO"
              Field {
                id: isoField
                width: parent.width
                placeholder: "Path to an ISO file"
                onKey: e => win.keys(e, isoField)
                onTextChanged: win.nameFromIso()
              }
            }
            Column {
              x: win.labelWidth
              width: parent.width - win.labelWidth
              visible: isoField.focused && win.isoChoices.length > 0
              Repeater {
                model: win.isoChoices.slice(0, 5)
                delegate: Row2 {
                  required property var modelData
                  width: parent.width
                  icon: Theme.glyph(0xF0B38)
                  text: win.baseName(modelData.path)
                  detail: win.dirName(modelData.path)
                  value: win.gb(modelData.size)
                  active: modelData.path === isoField.text.trim()
                  onClicked: { isoField.text = modelData.path; isoField.takeFocus() }
                }
              }
            }

            FormRow {
              label: "Name"
              Field {
                id: nameField
                width: parent.width
                onKey: e => win.keys(e, nameField)
                onTextChanged: if (!win.settingName && focused) win.nameTyped = true
              }
            }
            FormRow {
              label: "Memory"
              suffix: "MB  of " + win.form.ramMb
              Field { id: memField; width: 120; onKey: e => win.keys(e, memField) }
            }
            FormRow {
              label: "CPUs"
              suffix: "of " + win.form.nproc
              Field { id: cpusField; width: 120; onKey: e => win.keys(e, cpusField) }
            }
            FormRow {
              label: "Disk"
              suffix: "GB  " + win.form.freeGb + " free"
              Field { id: diskField; width: 120; onKey: e => win.keys(e, diskField) }
            }

            // USB devices to pass through
            FormRow {
              label: "USB"
              visible: win.form.usb.length > 0
              Item {
                id: usbList
                width: parent.width
                height: usbColumn.implicitHeight
                function takeFocus() { forceActiveFocus() }
                Keys.onPressed: event => {
                  if (event.key === Qt.Key_Space) {
                    win.toggleUsb(win.form.usb[win.usbCursor].id)
                    event.accepted = true
                  } else if (event.key === Qt.Key_Up && win.usbCursor > 0) {
                    win.usbCursor--
                    event.accepted = true
                  } else if (event.key === Qt.Key_Down && win.usbCursor < win.form.usb.length - 1) {
                    win.usbCursor++
                    event.accepted = true
                  } else win.keys(event, usbList)
                }
                Rectangle {
                  anchors.fill: parent
                  color: "transparent"
                  border.width: 1
                  border.color: usbList.activeFocus ? Theme.accent : Theme.border
                  radius: 4
                }
                Column {
                  id: usbColumn
                  width: parent.width
                  Repeater {
                    model: win.form.usb
                    delegate: Item {
                      id: usbRow
                      required property var modelData
                      required property int index
                      width: usbColumn.width
                      height: 30
                      Row2 {
                        anchors.fill: parent
                        text: usbRow.modelData.name || usbRow.modelData.id
                        keyFocus: usbList.activeFocus && win.usbCursor === usbRow.index
                        onClicked: { win.usbCursor = usbRow.index; usbList.takeFocus(); win.toggleUsb(usbRow.modelData.id) }
                      }
                      Switch {
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        checked: !!win.marked[usbRow.modelData.id]
                        onToggled: { win.usbCursor = usbRow.index; win.toggleUsb(usbRow.modelData.id) }
                      }
                    }
                  }
                }
              }
            }

            FormRow {
              label: "Folder"
              visible: win.form.share
              Field {
                id: folderField
                width: parent.width
                placeholder: "none"
                onKey: e => win.keys(e, folderField)
              }
            }

            // the result of Create, and the buttons
            Item {
              id: result
              width: parent.width
              height: Math.max(30, message.implicitHeight)
              Label {
                id: message
                textFormat: Text.PlainText
                elide: Text.ElideNone
                wrapMode: Text.Wrap
                anchors { left: parent.left; right: buttons.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                text: win.status
                color: win.failed ? Theme.danger : Theme.muted
              }
              Row {
                id: buttons
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 8
                Button2 { text: "Cancel"; onClicked: root.shown = false }
                Button2 { text: "Create"; active: true; enabled: !win.busy; onClicked: win.create() }
              }
            }
          }
        }
      }
    }

    // A row of the form: the label left, the field (and a dim unit or
    // limit after a short one) right.
    component FormRow: Row {
      id: frow
      property string label: ""
      property string suffix: ""
      default property alias content: holder.data
      width: parent ? parent.width : 400
      spacing: 0
      Label {
        width: win.labelWidth
        height: 30
        verticalAlignment: Text.AlignVCenter
        text: frow.label
        color: Theme.muted
      }
      Item {
        id: holder
        width: frow.suffix !== "" ? childrenRect.width : frow.width - win.labelWidth
        height: childrenRect.height
      }
      Label {
        id: suffixLabel
        visible: frow.suffix !== ""
        height: 30
        verticalAlignment: Text.AlignVCenter
        leftPadding: 10
        text: frow.suffix
        color: Theme.muted
      }
    }
  }
}
