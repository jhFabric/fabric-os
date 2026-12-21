import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs
import qs.osd

// A panel that drops down under a bar button, in the menu's look (square card,
// teal border, Theme.panelBorder). A click outside it, Escape (handled by the bar, which holds
// the keyboard while a panel is open), or the button again closes it.
//
//   Popup { owner: someBarButton; Column { … } }
PopupWindow {
  id: popup

  required property Item owner
  property string name: ""          // for `qs ipc call bar toggle <name>`
  // A picker (a choice without a search field) names itself here: `f` on
  // a row with `favKey` makes it the favourite, and the key cursor starts
  // on the favourite when the panel opens (Favourites.qml); the legend
  // says "F Favourite" while it is open.
  property string favourites: ""
  // Panels with an internal selector may consume Tab and advertise their keys.
  property var cycleOption: null
  // Panels whose selector sits on the arrow keys instead: Left/Right cycle
  // the option rather than moving the key cursor (the Agents provider).
  property var cycleArrow: null
  property var legendKeys: favourites !== "" ? ["F Favourite"] : []
  readonly property bool legendOn: opened && legendKeys.length > 0
  onLegendOnChanged: if (legendOn) Legend.show(popup, legendKeys); else Legend.hide(popup)
  readonly property string screenName: owner.QsWindow.window && owner.QsWindow.window.screen
    ? owner.QsWindow.window.screen.name : ""
  property int contentWidth: 320
  readonly property bool opened: Popups.current === popup
  readonly property int pad: 16
  default property alias content: body.data

  // Keys reach the panel through whichever window the compositor focuses:
  // the bar's key item forwards to popup.key, and this popup itself when
  // follow_mouse focuses its surface while the pointer crosses the card
  // (Hyprland hit-tests a layer's popups as that layer and focuses the
  // popup surface). The body takes focus at open so the popup window can
  // receive keys on its own; a field focused later keeps it, because
  // activeFocus also covers focused descendants.
  onOpenedChanged: if (opened) Qt.callLater(() => { if (!body.activeFocus) body.forceActiveFocus() })

  signal aboutToOpen()

  Component.onCompleted: {
    Popups.all = Popups.all.concat([popup])
    if (name !== "") Popups.named = Popups.named.concat([popup])
  }
  Component.onDestruction: {
    Popups.all = Popups.all.filter(p => p !== popup)
    Popups.named = Popups.named.filter(p => p !== popup)
  }

  function toggle() {
    if (!opened) aboutToOpen()
    Popups.toggle(popup)
  }

  // Keys in the panel: a field that has the keyboard gets them first; an
  // Escape it leaves alone ends up here and closes the panel. A panel that
  // hides its focused field calls takeKeys() so Escape keeps working.
  function takeKeys() { body.forceActiveFocus() }

  // Arrow keys and Enter: a key cursor over the panel's controls (drawn by
  // each control, rows as a lighter ground). Anything
  // with `navigable: true`, `keyFocus` and `activate()` takes part (Row2,
  // Button2, Switch, Slider, IconButton, BarButton, and a few links); a
  // control with `step(direction)` (Slider) takes Left/Right itself. The
  // order is the reading order on screen. The cursor starts on the chosen
  // row (`active`), else on the first control. The bar passes the keys
  // (Bar.qml); once a click has given the panel the keyboard, its body does.
  property Item navItem: null
  function navItems() {
    const out = []
    const walk = (it) => {
      for (const c of it.children) {
        if (!c.visible) continue
        if (c.navigable === true && c.enabled !== false) out.push(c)
        walk(c)
      }
    }
    walk(body)
    const at = new Map(out.map(i => [i, i.mapToItem(body, 0, 0)]))
    return out.sort((a, b) => {
      const p = at.get(a), q = at.get(b)
      return Math.abs(p.y - q.y) > 6 ? p.y - q.y : p.x - q.x
    })
  }
  // The key cursor on the favourite row, else the chosen one (`active`),
  // else the first; a picker calls this once its rows are there.
  function preselect() {
    const items = navItems()
    if (!items.length) return
    const fav = favourites !== "" ? Favourites.get(favourites) : ""
    setNav(items.find(i => fav !== "" && i.favKey === fav) || items.find(i => i.active === true) || items[0])
  }
  function setNav(it) {
    if (navItem && navItem !== it) navItem.keyFocus = false
    navItem = it
    if (it) it.keyFocus = true
  }
  // A text field that takes typing while the bar holds the keyboard (a
  // panel opened and used by keys alone): letters, Backspace, Delete, the
  // cursor keys, Home/End and Enter go into it; Escape goes to its `key`
  // handler first (Field), which may keep the panel open. Set it to the
  // Field while it is the panel's point (the todo widget's entry field).
  property Item textTarget: null
  function typeInto(f, e) {
    const t = f.input, at = t.cursorPosition
    switch (e.key) {
      case Qt.Key_Escape: f.key(e); return e.accepted
      case Qt.Key_Return: case Qt.Key_Enter: f.accepted(); return true
      case Qt.Key_Backspace: if (at > 0) t.remove(at - 1, at); return true
      case Qt.Key_Delete: if (at < t.length) t.remove(at, at + 1); return true
      case Qt.Key_Left: t.cursorPosition = Math.max(0, at - 1); return true
      case Qt.Key_Right: t.cursorPosition = Math.min(t.length, at + 1); return true
      case Qt.Key_Home: t.cursorPosition = 0; return true
      case Qt.Key_End: t.cursorPosition = t.length; return true
    }
    if (e.text !== "" && e.text.charCodeAt(0) >= 32 && !(e.modifiers & (Qt.ControlModifier | Qt.MetaModifier))) {
      t.insert(at, e.text)
      return true
    }
    return false
  }

  function key(e) {
    // Tab / Shift+Tab: on to the next widget's panel (a field that uses Tab
    // itself, like the calendar's form, takes it before it gets here).
    if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
      const direction = e.key === Qt.Key_Backtab || (e.modifiers & Qt.ShiftModifier) ? -1 : 1
      if (cycleOption && !(e.modifiers & Qt.ControlModifier)) cycleOption(direction)
      else Popups.step(direction)
      return true
    }
    if (textTarget && textTarget.visible) return typeInto(textTarget, e)
    const items = navItems()
    if (items.length === 0) return false
    const at = items.indexOf(navItem)
    const move = (d) => {
      if (at < 0) { preselect(); return }
      setNav(items[Math.max(0, Math.min(items.length - 1, at + d))])
    }
    switch (e.key) {
      case Qt.Key_Down: move(1); return true
      case Qt.Key_Up: move(-1); return true
      case Qt.Key_Left: case Qt.Key_Right: {
        const d = e.key === Qt.Key_Right ? 1 : -1
        if (cycleArrow && !(e.modifiers & Qt.ControlModifier)) cycleArrow(d)
        else if (at >= 0 && typeof navItem.step === "function") navItem.step(d)
        else move(d)
        return true
      }
      case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space:
        if (at >= 0) navItem.activate()
        else move(1)
        return true
      case Qt.Key_F:
        if (favourites === "" || (e.modifiers & ~Qt.KeypadModifier) !== Qt.NoModifier) return false
        if (at < 0 || !navItem.favKey) return false
        Favourites.toggle(favourites, navItem.favKey)
        return true
    }
    return false
  }

  anchor.item: owner
  anchor.rect.x: 0
  anchor.rect.y: 0
  anchor.rect.width: owner.width
  anchor.rect.height: owner.height + 4
  anchor.edges: Edges.Bottom
  anchor.gravity: Edges.Bottom
  anchor.adjustment: PopupAdjustment.Slide

  implicitWidth: contentWidth + 2 * pad
  implicitHeight: body.childrenRect.height + 2 * pad
  visible: opened
  color: "transparent"

  Rectangle {
    anchors.fill: parent
    color: Theme.background
    border.color: Theme.panelBorder
    border.width: Theme.panelBorderWidth

    Item {
      id: body
      anchors { fill: parent; margins: popup.pad }
      Keys.onEscapePressed: Popups.close()
      Keys.onPressed: (e) => { if (popup.key(e)) e.accepted = true }
    }
  }

  // Clicks on the bar keep the panel open, so the button can close it and
  // another button can take over. The grab is armed a moment after the panel
  // maps: armed in the same instant, the panel's surface does not exist yet,
  // is left off the grab's list, and then gets no pointer input at all (no
  // hover, no clicks) while the grab holds.
  property bool grabArmed: false
  onVisibleChanged: if (visible) armGrab.restart(); else { armGrab.stop(); grabArmed = false; setNav(null) }
  Timer { id: armGrab; interval: 60; onTriggered: popup.grabArmed = popup.visible }

  // While a screenshot is taken (Popups.held) the grab is off, so the
  // region picker taking the focus does not close the panel.
  HyprlandFocusGrab {
    active: popup.grabArmed && !Popups.held
    windows: [popup, popup.owner.QsWindow.window]
    onCleared: if (Popups.current === popup && !Popups.held) Popups.close()
  }
}
