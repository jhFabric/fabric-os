# Fabric OS

Fabric OS is a desktop built from four public projects and a thin layer of
its own:

| Layer | Project | What it does here |
|---|---|---|
| Base system | [Arch Linux](Arch/README.md) | Packages, kernel, boot, services (systemd) |
| Compositor | [Hyprland](Hyprland/README.md) | Draws the windows, tiles them, handles keys and screens |
| Shell | [Quickshell](Quickshell/README.md) | Bar, menu, launcher, notifications, lock screen, written in QML |
| Command line | [Bash](Bash/README.md) | Every menu action is a `fabric-*` command you can also type |
| Fabric OS | the `fabric-os` package | The configuration and the commands that tie the four together |

## The idea

Fabric OS changes only when its user decides it should. Nothing installs
apps that were not asked for, and nothing removes the user's apps. An
update replaces Fabric's own files and never the user's: Fabric's defaults
live under `/usr/share/fabric/`, the user's choices under
`~/.config/fabric/` and the user's own settings in files Fabric never
writes (`~/.config/fabric/hypr/user.lua`, `~/.config/bash/user.bash`).

Everything the menu does is a plain command (`fabric-theme`,
`fabric-update`, `fabric-plugin` …), each printing its usage when run
without arguments. The menu is a way to find them, not the only way in.

## Three levels

- **Core**: the `fabric-os` package. It runs on its own: bar, menu,
  launcher, updates, themes, screenshots, snapshots.
- **Plugins**: optional parts, one package each. *Core plugins* come with a
  new install and can be removed (Menu › Setup › Plugins warns first);
  *add-ons* are installed by choice; *third party* is the outside software
  a plugin brings, such as Firefox for the browser plugin. See
  [Fabric-Plugins](Fabric-Plugins/README.md).
- **Userspace**: what the user makes. Own settings, own keys, own plugins
  in `~/.local/share/fabric/plugins/` (a fork of a shipped plugin, or a new
  one from `fabric-plugin new`). A plugin there wins over the shipped one
  with the same id.

## Where things are

| Path | What |
|---|---|
| `/usr/bin/fabric-*` | Fabric's commands |
| `/usr/share/fabric/` | Shell, Hyprland defaults, themes, plugins |
| `/usr/share/doc/fabric-os/` | This wiki, the decision records (`adr/`), the changelog |
| `~/.config/fabric/` | What Menu › Setup chose: theme, keyboard, bar layout, disabled plugins |
| `~/.config/fabric/hypr/user.lua` | Your own Hyprland settings, loaded last |
| `~/.local/share/fabric/plugins/` | Your own plugins |
| `/var/lib/fabric/hardware.md` | This machine's hardware (Menu › Knowledge › Hardware), rewritten at every boot |

## Help

- `fabric-doctor` (Menu › Toolbox › System Manager › System check) lists failed units, errors since boot and
  config errors.
- META+K shows every key Hyprland has loaded.
- The source and its issues: <https://github.com/jhFabric/fabric-os>.
