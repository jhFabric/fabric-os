# Fabric OS shell

The desktop shell (Quickshell, QML): one top bar per monitor and the menu. Installed
to `~/.config/quickshell/fabric` by `install/install-defaults.sh`, started by
Hyprland as `uwsm app -- qs -c fabric`. While developing, run it straight
from the repo with `qs -p shell`.

| Path | What |
|---|---|
| `shell.qml` | Entry: one `Bar` per screen, loads the menu |
| `Bar.qml` | Bar layout: left menu + workspaces, center notebook + todo + clock, right media + TIDAL |
| `Theme.qml` | Colours from the Base16 palette `~/.config/fabric/palette.yaml` (live reload), sizes, font |
| `components/` | `BarButton` (icon or text slot, recoloured icons), `Run` (detached commands, Hyprland dispatch) |
| `menu/` | The menu: `Menu.qml` (card, search, keys, IPC) and `menu.json` (its rows; `~/.config/fabric/menu.json` merges on top) |
| `widgets/` | `Workspaces`, `Clock`, `Media`, `ScriptButton` |
| `icons/` | Jonas's own icons, from jh-desktop-kit |

The bar's behaviour stays in the jh-desktop-kit scripts (`jh-notebook`,
`jh-todo`, `jh-tidal`): a bar button only calls them, so the button and the
key binding can never drift apart.

## Menu

`qs -c fabric ipc call menu toggle <path>` opens it (`root`, `apps`,
`install`, `system`, or a dotted path such as `install.webapp`); Hyprland binds
SUPER+SPACE, SUPER+ALT+SPACE and SUPER+ESCAPE to it. Type to search: from the
top menu the search covers every row and every app. Interactive actions run
through `fabric-dialog` (`bin/`), a floating terminal that stays open until a
key is pressed.

## Not yet ported (from the bar on helios)

- Clock: calendar popup with khal events
- Menu: Setup and Learn sections (keybinding viewer, SUPER+K), snapshots,
  power-key menu, tapping SUPER alone for the apps
- Right side: tray, WireGuard, Bluetooth, audio output, the monitor/display
  panel, claude-code usage, lid-awake (venus)
- Indicator toggles, notifications, OSD, emoji picker (Super+.)
- Tooltips (`BarButton.tooltip` is set but not shown yet)
