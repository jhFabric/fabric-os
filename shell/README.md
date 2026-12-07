# Fabric OS shell

The desktop shell (Quickshell, QML): today one top bar per monitor. Installed
to `~/.config/quickshell/fabric` by `install/install-defaults.sh`, started by
Hyprland as `uwsm app -- qs -c fabric`. While developing, run it straight
from the repo with `qs -p shell`.

| Path | What |
|---|---|
| `shell.qml` | Entry: one `Bar` per screen |
| `Bar.qml` | Bar layout: left menu + workspaces, center notebook + todo + clock, right media + TIDAL |
| `Theme.qml` | Colours from the Base16 palette `~/.config/fabric/palette.yaml` (live reload), sizes, font |
| `components/` | `BarButton` (icon or text slot, recoloured icons), `Run` (detached commands, Hyprland dispatch) |
| `widgets/` | `Workspaces`, `Clock`, `Media`, `ScriptButton` |
| `icons/` | Jonas's own icons, from jh-desktop-kit |

The bar's behaviour stays in the jh-desktop-kit scripts (`jh-notebook`,
`jh-todo`, `jh-tidal`): a bar button only calls them, so the button and the
key binding can never drift apart.

## Not yet ported (from the bar on helios)

- Clock: calendar popup with khal events
- Menu (the menu icon only shows a notice for now)
- Right side: tray, WireGuard, Bluetooth, audio output, the monitor/display
  panel, claude-code usage, lid-awake (venus)
- Indicator toggles, notifications, OSD, emoji picker (Super+.)
- Tooltips (`BarButton.tooltip` is set but not shown yet)
