# Fabric OS

Fabric OS is a desktop system on plain Arch Linux, Hyprland and Quickshell.
It changes only when its user decides it should: nothing installs apps that
were not asked for, and nothing removes the user's apps.

This folder is the system's own documentation, the one *Menu › Knowledge* opens.
It describes Fabric OS itself, independent of any particular machine.

> Status: v0.2.0. How Fabric OS is built — the three layers, the package, the
> configuration layers and the update contract — is in `adr/`. Changes per
> version: `CHANGELOG.md`.

## The menu (META + SPACE)

| Section | What it holds |
|---|---|
| Apps | Install and remove packages (Arch, AUR, Flatpak, web apps); the launcher |
| Setup | Control Center, appearance, defaults, plugins, security, accounts, user and configuration |
| Toolbox | System Manager, commands, virtual machines, Docker, local AI and plugin tools |
| Knowledge | Hardware (this machine's parts), OS (Fabric OS, Arch, Hyprland, Quickshell, Bash, the plugins), Philosophy |
| Update | Everything at once, or one source: Fabric OS, Arch repositories, AUR, Flatpak, firmware |
| On/Off | Lock, logout, suspend, hibernate, reboot and shutdown |

Typing in the menu searches its own rows. Apps › Launcher searches apps,
commands and files in its two tabs.

## Colour themes

A theme is two Base16 schemes, `dark.yaml` and `light.yaml`. Fabric OS ships
its themes in `/usr/share/fabric/themes/`; own themes live in
`~/.config/fabric/themes/<name>/`. `fabric-theme` writes the chosen variant
to `~/.config/fabric/palette.yaml` and generates the colours of the shell,
Hyprland, foot, btop, Neovim, GTK, Qt/KDE, KWrite/Kate and the boot splash from it.
Other programs follow through hooks in `~/.config/fabric/hooks/theme.d/`.

## Commands

Every menu action is a `fabric-*` command in `/usr/bin`; each prints
its usage when run without arguments.
