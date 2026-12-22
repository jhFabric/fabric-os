import QtQuick
import qs
import qs.widgets

// One entry of bar.json: a built-in widget by id, a command button
// ({"type": "button"}), or a plugin's widget ("<plugin>.<widget>", or just
// "<plugin>" for the widget named like its plugin, e.g. "weather"). The
// entry's other keys are set as the widget's properties (a leading ~/ is the
// home folder); keys the widget does not have are ignored with a warning.
//
// The bar's rows have no spacing of their own: each entry brings `gap` around
// itself, and an entry whose widget is hidden takes no room at all, so a
// widget that has nothing to show (no battery, no tray icons) leaves no hole.
Item {
  id: cell

  required property var spec          // string id or object
  required property var screen        // this bar's ShellScreen
  property real gap: 0                // room around the widget, half each side

  readonly property bool shown: slot.item !== null && slot.item.visible
  width: shown ? slot.width + gap : 0
  height: slot.height

  readonly property var entry: typeof spec === "string" ? { id: spec } : (spec || {})
  readonly property string kind: entry.type === "button" ? "button" : (entry.id || "")

  readonly property var builtin: ({
    "menu": menuC, "workspaces": workspacesC, "clock": clockC, "tray": trayC,
    "keyboard": keyboardC, "media": mediaC, "bluetooth": bluetoothC,
    "displays": displaysC, "audio": audioC, "network": networkC, "power": powerC,
    "button": buttonC
  })

  readonly property string pluginUrl: builtin[kind] || BarLayout.redundant(kind) ? "" : Plugins.widget(kind)
  // Warn once the plugin list is in and the id is still unknown.
  readonly property bool unknown: kind !== "" && !builtin[kind] && pluginUrl === "" && !BarLayout.redundant(kind)
                                  && Object.keys(Plugins.registry).length > 0
  // Information, not a warning: the shipped layout names Fabric's plugins,
  // which a system may leave out.
  onUnknownChanged: if (unknown) console.log("bar.json: no widget", JSON.stringify(kind),
                                             "(not built in; plugin not installed or off)")

  Loader {
    id: slot
    x: cell.gap / 2
    sourceComponent: {
      if (builtin[kind]) return builtin[kind]
      if (!pluginUrl) return null
      const component = Qt.createComponent(pluginUrl)
      if (component.status === Component.Error) {
        console.warn("Widget component failed", kind, pluginUrl)
        return null
      }
      return component
    }

    onStatusChanged: if (status === Loader.Error) console.warn("Widget load failed", cell.kind)
    onLoaded: {
      // Plugin widgets get the screen as a plain property when they have one.
      if (!builtin[kind] && "screen" in slot.item) slot.item.screen = cell.screen
      const skip = ["id", "type"]
      const map = { left: "onLeft", right: "onRight" }      // button keys
      for (const key in entry) {
        if (skip.includes(key) || key.startsWith("_")) continue
        let prop = kind === "button" && map[key] ? map[key] : key
        let value = BarLayout.expand(entry[key])
        if (kind === "button" && key === "icon" && typeof value === "string" && !value.includes("/"))
          value = Qt.resolvedUrl("icons/" + value)
        else if (kind === "button" && key === "icon")
          value = "file://" + value
        try {
          if (prop in slot.item) slot.item[prop] = value
          else console.warn("bar.json:", kind, "unknown setting")
        } catch (e) { console.warn("bar.json:", kind, "invalid setting") }
      }
    }

  }

  Component { id: menuC; MenuButton {} }
  Component { id: workspacesC; Workspaces { screen: cell.screen } }
  Component { id: clockC; Clock {} }
  Component { id: trayC; Tray {} }
  Component { id: keyboardC; KeyboardLayout {} }
  Component { id: mediaC; Media {} }
  Component { id: bluetoothC; Bluetooth {} }
  Component { id: displaysC; Displays {} }
  Component { id: audioC; Audio {} }
  Component { id: networkC; Network {} }
  Component { id: powerC; Power {} }
  Component { id: buttonC; ScriptButton {} }
}
