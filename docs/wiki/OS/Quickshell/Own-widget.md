# Your own widget

A widget belongs to a plugin. `fabric-plugin new myplugin` (or Menu › Setup
› Plugins › User plugins › Create a plugin, which also writes `PROMPT.md`, a
prompt for a coding agent) creates one in
`~/.local/share/fabric/plugins/myplugin/` with everything a plugin can have:

| File | What |
|---|---|
| `plugin.json` | What the plugin adds: widgets, launcher commands, menu rows, settings, keys |
| `Widget.qml` | The bar widget |
| `hypr.lua` | Its keys and window rules, loaded while the plugin is on |
| `README.md` | What it does, for you and others |

The generated widget is a button:

```qml
import QtQuick
import qs
import qs.components

BarButton {
  text: Theme.glyph(0xF0431)          // a Nerd Font icon
  tooltip: "myplugin"
  onClicked: Run.cmd("notify-send 'myplugin' 'Clicked'")
}
```

`Theme` holds the colours of the current theme and the sizes; `Run.cmd`
starts a command detached from the shell. Add `"myplugin"` to a group in
`~/.config/fabric/bar.json`, then `fabric-shell-restart`.

To change a shipped plugin instead, `fabric-plugin fork <id>` copies it
into the same folder; your copy then wins over the shipped one. The shipped
plugins in `/usr/share/fabric/plugins/` show panels, polling and settings.

QML in short: an object is a type name with properties in braces; a
property bound to an expression (`color: hovered ? Theme.accent : Theme.foreground`)
follows that expression by itself. See
<https://doc.qt.io/qt-6/qmlreference.html> and
<https://quickshell.org/docs/>.
