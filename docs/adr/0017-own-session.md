# ADR 0017 — A session of its own

Status: accepted (Jonas, 2026-12-26)

## Context

Fabric started through a stub in `~/.config/hypr/hyprland.lua`. Every Hyprland
session of that user was Fabric, a user who had a Hyprland config never got
Fabric, and Fabric's user units and default apps also applied in other
desktops of the same user.

## Decision

- `/usr/share/wayland-sessions/fabric.desktop` offers the session *Fabric* to
  every display manager. It, the login screen and the autologin run one
  command, `/usr/lib/fabric/fabric-session`.
- Hyprland gets Fabric's config by path (`--config`), through one line in
  `$XDG_RUNTIME_DIR`: Hyprland rereads its own file when it changes, and a
  package update would make the packaged one vanish for a moment. Fabric neither reads nor
  writes `~/.config/hypr/hyprland.lua` and puts nothing into `/etc/skel`; a
  plain Hyprland session stays plain.
- The user's own file is `~/.config/fabric/hypr/user.lua`. While it does not
  exist, `~/.config/hypr/user.lua` is read, so existing setups keep working.
- `XDG_CURRENT_DESKTOP` is `Fabric:Hyprland`: Fabric's own default apps
  (`fabric-mimeapps.list`) come first, Hyprland's portals still match.
- User units are wanted by `fabric-session.target`, which Fabric's
  `hyprland.lua` starts, not by `graphical-session.target`.

## Consequences

A machine whose greetd config still starts `hyprland.desktop` keeps working
through the stub in the home folder until `sudo fabric-setup` runs again. Fabric's
login screen offers the other installed Wayland desktops, with Fabric
preselected.
Lines a user added to the stub itself are not read in the Fabric session; they
belong in `user.lua`. This replaces the stub described in ADRs 0001 and 0003.
