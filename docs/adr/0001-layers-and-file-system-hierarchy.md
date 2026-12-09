# ADR 0001 — Three layers, laid out by the file system hierarchy

Status: accepted (2026-12-09)

## Context

Fabric OS began as a migration of one person's Omarchy desktop to plain Arch.
Its installer copied the system into `/usr/local` and into each user's home,
so system code, the user's configuration and machine-specific state were mixed,
and a re-run of the installer replaced files the user may have edited.

## Decision

Fabric OS has three layers, each with one owner, placed where the Filesystem
Hierarchy Standard and Arch put such things:

| Layer | Where | Owner | Changed by |
|---|---|---|---|
| System | `/usr/bin` (commands), `/usr/lib/fabric` (helpers that are not commands), `/usr/share/fabric` (shell, Hyprland and bash defaults, themes, boot splash sources), `/usr/lib/systemd/*.conf.d` (vendor drop-ins), `/etc/sudoers.d`, `/etc/skel`, `/etc/xdg/quickshell/fabric` (a link) | the `fabric-os` package | pacman only |
| Machine | `/etc` (greetd, mkinitcpio drop-in, enabled units, firewall) | the administrator | `fabric-setup`, run deliberately; never an update |
| User | `~/.config/hypr/hyprland.lua` (a stub), `~/.config/hypr/user.lua`, `~/.config/fabric/*.json`, `~/.config/bash/user.bash`, `~/.local/share/fabric/plugins/`, `~/.local/state/fabric/` | the user | the user, and the menu writing the user's own files |

The repository mirrors this: one folder per destination (`bin/`, `libexec/`,
`shell/`, `share/`, `skel/`, `system/`, `docs/`; see the `Makefile`).
`contrib/`, `vm/` and `pkg/` are not installed.

## Consequences

- Nothing of Fabric OS lives in `/usr/local` any more; `./install.sh` removes
  what an earlier install put there (only files no package owns).
- `qs -c fabric` finds the shell through `/etc/xdg/quickshell/fabric`; a copy
  in `~/.config/quickshell/fabric` is the user's own fork and wins.
- The Plymouth theme folder is generated (recoloured with the colour theme),
  so it is not a package file; `fabric-setup` creates it, see ADR 0002.
