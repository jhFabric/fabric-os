# ADR 0005 — Core and plugins

Status: accepted (2026-12-09) — bar layout and plugin widgets in v0.1; menu
rows, commands, key bindings and units from plugins follow

## Context

Features grew as they were needed, each wired into the shell by hand. The bar
calls a dotfiles repository's scripts by path; an optional feature is a
hard-coded entry in `fabric-feature`. Others could neither leave a feature
out nor add their own.

## Decision

**Core** is what a desktop needs to be usable and to manage itself: menu and
launcher, the bar with workspaces, clock, tray, audio, network, Bluetooth,
power, indicators and keyboard layout, notifications, OSD, lock and idle,
polkit, wallpaper, packages and updates, snapshots, firmware, Setup, colour
themes, screenshot, clipboard, emoji picker, pipette.

Everything else is a **plugin**: an integration of other software that most
users want (calendar and tasks, Obsidian, weather, web apps) or a feature of
its own (translator, WireGuard, media, Claude Code, reminders, display modes).

A plugin is a folder with a `plugin.json` that declares its `id`, `version`,
the Fabric plugin `api` it was written for, and what it contributes: bar
widgets (QML), menu rows, launcher commands, suggested key bindings, user
units, theme hooks, package dependencies. Plugins come from
`/usr/share/fabric/plugins/` (packages, `fabric-plugin-<id>`) and
`~/.local/share/fabric/plugins/` (the user's own). The bar's layout is a
configuration file (`bar.json`, layered as in ADR 0003) that names widgets
by id, so a user's bar is a file in the user's dotfiles.

## Consequences

- Fabric OS stops knowing any personal script; a dotfiles repository brings
  its own widgets as a plugin.
- New features arrive as plugins and never replace a user's workflow
  (ADR 0003).

## Implementation in v0.1

- `shell/bar.json` is the shipped layout; `~/.config/fabric/bar.json` replaces
  any of its keys (`left`, `center`, `right`, `indicators`). Entries are
  built-in ids, objects with an `id` and widget settings, command buttons
  (`{"type": "button", …}`) or plugin widgets (`"<plugin>.<widget>"`).
- Personal commands are settings, never code: the clock's calendar provider
  (`calendarCommand`), the Obsidian overlay (`overlay`), the lid-awake
  indicator (`indicators.lidAwake`).
- `fabric-plugin list --json` is the registry the shell reads; plugins with
  another `api` than the running one are listed, not loaded. Switching a
  plugin off is `~/.config/fabric/plugins.json`, which the shell follows.
- Not yet split out: the widgets named plugins above still ship in the core
  package as built-ins; moving them into `fabric-plugin-<id>` packages is a
  later release and changes no user's `bar.json`, only where a widget's
  file lives.
