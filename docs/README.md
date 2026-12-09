# Fabric OS

Fabric OS is a desktop system on plain Arch Linux, Hyprland and Quickshell.
It changes only when its user decides it should: nothing installs apps that
were not asked for, and nothing removes the user's apps.

This folder is the system's own documentation, the one *Menu › Wiki* opens.
It describes Fabric OS itself, independent of any particular machine.

> Status: a start. The architecture (one source of truth per setting, the
> Unix file system hierarchy, Hyprland and Quickshell conventions, how
> updates reach a machine) is still to be designed; until then the pages
> here stay short.

## The menu (META + SPACE)

| Section | What it holds |
|---|---|
| Apps | Install and remove packages (Arch, AUR, Flatpak, web apps); the launcher |
| Setup | Control Center (audio, Bluetooth, power, network, displays, keyboard, region), Cosmetics (light/dark, colour theme, icons, wallpaper, fonts, cursor), Defaults, Launcher, Security, Config, User |
| Tools | Toggles, optional features, reminders |
| Updates | Everything at once, or one source: Arch repositories, AUR, Flatpak, firmware |
| Wiki | This documentation |
| System | About, snapshots, and Control: lock, suspend, log out, reboot, shut down |

Typing in the menu or in the launcher (tapping META) searches the same
things: apps, commands and every menu entry.

## Colour themes

A theme is two Base16 schemes, `dark.yaml` and `light.yaml`. Fabric OS ships
its themes in `/usr/local/share/fabric/themes/`; own themes live in
`~/.config/fabric/themes/<name>/`. `fabric-theme` writes the chosen variant
to `~/.config/fabric/palette.yaml` and generates the colours of the shell,
Hyprland, foot, btop, Neovim, GTK, Qt/KDE and the boot splash from it.
Other programs follow through hooks in `~/.config/fabric/hooks/theme.d/`.

## Commands

Every menu action is a `fabric-*` command in `/usr/local/bin`; each prints
its usage when run without arguments.
