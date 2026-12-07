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

## Bar panels

Every panel opens from its button and by IPC on the focused monitor:
`qs -c fabric ipc call bar toggle <name>` with `calendar`, `weather`,
`claude`, `bluetooth`, `wireguard`, `network`, `audio`, `displays`, `power`.
One panel is open at a time; a click outside or Escape closes it.

| Widget | Data | Clicks |
|---|---|---|
| Indicators | `gpu-screen-recorder`, `fabric-toggle status` | click: switch off |
| Clock | `jh-cal days` (khal) | left: calendar, right: long format |
| Weather | Open-Meteo; places in `~/.config/fabric/weather.json` (default Aachen 52074) | left: forecast and places, right: refresh |
| Tray | StatusNotifier items; TIDAL's hidden | chevron folds; left: activate, right: menu |
| Keyboard layout | `hyprctl devices`; only with 2+ layouts | click: next layout |
| Claude | `fabric-claude-usage` (Claude Code's sign-in, local logs) | left: limits, right: refresh |
| Bluetooth | BlueZ | left: devices, right: adapter on/off |
| WireGuard | NetworkManager profiles of type wireguard | left: tunnels, right: main tunnel on/off |
| Network | NetworkManager | left: connection and Wi-Fi |
| Audio | PipeWire | left: devices, wheel: volume, middle: mute |
| Displays | `hyprctl`, `brightnessctl` | left: displays, scale, brightness |
| Power | UPower, power-profiles-daemon; only with a battery | left: battery, profile, CPU/memory |
| Updates | `checkupdates`, `yay -Qua`; only with updates | click: `fabric-update` |

## Not yet ported

- Calendar: "+ New event" (`jh-cal new`, with guests)
- Shure MV7+ panel (onboard DSP, gain, monitor mix): needs its own HID tool
- Do-not-disturb indicator: comes with Fabric OS notifications
- Displays: brightness of external monitors (DDC), the laptop display modes
  (`jh-display-mode`, venus), keeping a changed scale across reloads
- Notifications, OSD, emoji picker (SUPER+.)
