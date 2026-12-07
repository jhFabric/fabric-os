# Fabric OS

A personal daily-driver desktop on **Arch Linux, Hyprland and Quickshell**.

## Principles

- **Nothing changes unless Jonas decides it.** No unattended migrations, no
  packages installed or removed by an update, no swapped display manager or
  boot splash. An update is `pacman -Syu` after a snapshot, nothing more.
- **No Omarchy code.** Omarchy is only the reference for which features and
  which look are wanted; everything here is written anew.
- **Arch repositories and the AUR only.** No third-party package repository.
- **No downtime.** Every change is proven in the test VM against the
  acceptance checklist before a real machine is reinstalled.

## Layout

| Path | What it holds |
|---|---|
| `packages/` | `core.packages` (the OS and its UX; the test VM gets only this plus the kit's dependencies), `apps.packages` (applications), `helios.packages` (helios hardware), `helios-user.packages` (what Jonas installed on helios), `omarchy-base-review.packages` (the confirmed triage the base list came from). All resolve in Arch repos or the AUR |
| `install/` | `install-base.sh`: stage 1, a bootable LUKS + btrfs + systemd-boot plain Arch (linux and linux-lts, Snapper config for /) from the live ISO (wipes the whole disk; no dual-boot mode yet) |
| `bin/` | Fabric OS commands, installed to `/usr/local/bin`: package install/remove (repos, AUR, Flatpak), web apps, system and firmware update, screenshots, clipboard history, emoji picker, volume/brightness, toggles, reminders, wallpaper, Claude Code launcher, the Setup menu's commands (defaults, security, git, keyboard, region, network, `fabric-edit`), `fabric-dialog` |
| `defaults/` | System and user defaults: greetd autologin into Hyprland, the Hyprland config, logind (power key → system menu), Fabric's own app launchers and icons; placed by `install/install-defaults.sh` (stage 3) |
| `shell/` | The Quickshell shell: bar and menu (see `shell/README.md`) |
| `vm/` | Scripts for the plain-Arch test VM (QEMU/KVM, UEFI); `ssh fabric-vm` reaches it on port 2222 |



## Planning

The plan, decisions and the acceptance checklist live in the wiki under
`tasks/fabric-os/` (`plan.md`, `decisions.md`, `acceptance-checklist.md`).
The live software inventory of each machine is written hourly by
`jh-config-snapshot` into `jhFabric/<host>-config`, under `inventory/`.

## Test VM

```bash
vm/create.sh   # once: download and verify the Arch ISO, create the disk
vm/run.sh      # boot the VM (add --iso to boot the installer ISO)
vm/ctl.sh type 121212; vm/ctl.sh key ret   # type into the VM from outside
```

## Your own config

Fabric OS loads `~/.config/hypr/user.lua` at the end of its Hyprland config,
with `~/.config` on the Lua path (`require("hypr.x")` finds
`~/.config/hypr/x.lua`). Fabric OS never writes that file; what *Menu › Setup*
changes goes to `~/.config/fabric/hypr/`, loaded before it. Hyprland reloads by
itself only when its own config changes: after editing `user.lua`, run
`hyprctl reload`. `bin/fabric-launch-or-focus` and `bin/fabric-terminal-cwd`
are there for such bindings.

## Claude Code

As Omarchy's agent launcher had it: SUPER+SHIFT+CTRL+A, the apps menu
(*Claude Code*, with *Continue last session* and *Choose a past session*) and
the bar's Claude panel (*New session*, *Continue*) open Claude Code in a terminal
window of its own (`fabric-claude`, class `fabric.claude`), with
`--permission-mode auto`. Started from the home folder it opens in `~/Work`,
since Claude Code does not remember trust for `$HOME`. `fabric-claude --inline`
runs it in the current terminal; `--prompt "<text>"` starts with a prompt.
The launcher and its icon are installed to `/usr/local/share`; Claude Code
itself is the `claude-code` package (`packages/helios-user.packages`).

## Web apps

`fabric-webapp-install` makes a Chromium app window launcher
(`Exec=fabric-webapp-launch "URL"`, marked `X-Fabric-WebApp=true` so
*Remove › Web App* finds it); the menu's *Install › Web App* runs it.
`fabric-webapp-zoom` opens `zoommtg://` and `zoomus://` meeting links in
Zoom's web client.

A home restored from Omarchy brings its launchers along: the installer's
stage 3 runs `fabric-webapp-adopt`, which points Omarchy web apps
(`omarchy-launch-webapp`) and the Zoom link handler at these commands and
moves launchers of Omarchy-only programs (Browser, Terminal, Editor, agents,
Game Vibes) to `~/.local/share/fabric/omarchy-launchers/`, out of the apps
menu. `--dry-run` shows what it would do; a second run changes nothing.
