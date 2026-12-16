# ADR 0005 — Core and plugins

Status: accepted (2026-12-09) — bar layout and plugin widgets in v0.1; the
first plugin packages and plugin launcher commands in 0.2; key bindings and
units from plugins follow; terms, tiers and plugin key bindings in ADR 0010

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
widgets (QML), overlays (QML cards of the shell, since 2026-12-16), menu
rows, launcher commands, suggested key bindings, user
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
- Not yet split out in v0.1: the widgets named plugins above still shipped
  in the core package as built-ins.

## Plugin packages (0.2)

- `plugins/<id>/` in this repository is one plugin; `pkg/fabric-os/PKGBUILD`
  is a split package that builds `fabric-os` and `fabric-plugin-<id>` from
  the same checkout and version (since 2026-12-15: each plugin is a package
  of its own, built by `pkg/fabric-plugin/PKGBUILD` from its `plugin.json`,
  with the plugin's own version, so an update brings only the plugins that
  changed). First out: `obsidian`, `weather`,
  `claude`, `wireguard` — each a bar widget with its own commands and no
  hold on the rest of the shell. Media, display modes and reminders stay in
  the core while the OSD, key bindings and indicators depend on them.
- Then `reminders` and `webapps`. Media and display modes stay in the core
  for good: the media keys (OSD, `Players.qml`) and the monitor layout
  (`display-mode.lua`, read by Hyprland at start) are the desktop managing
  itself, not an integration; the TIDAL button is the user's own (bar.json).
- A plugin cut out of the core carries `"fromCore": true`. `./install.sh`
  remembers which plugins a system has seen
  (`~/.local/state/fabric/plugins-known`); one it has not seen and that
  comes from the core is installed with the update, because the system had
  it as part of `fabric-os` — otherwise splitting a feature out would take
  it away. A new plugin without the mark is only named.
- A core part that a plugin owns asks for it: the reminder indicator is
  offered while the `reminders` plugin is on.
- A plugin's menu rows are its own: `plugin.json` "menu" is merged into the
  menu by id between the shipped `menu.json` and the user's, the same way
  the user's file is ("after"/"before" place a new row). Its launcher
  commands reach the menu's search the same way. Both follow the plugin
  list live, so a plugin switched off takes its rows and commands along.
- A plugin's settings are its own too: `plugin.json` "settings" names the
  values and the default, `fabric-feature` checks against them, and the
  shell's `Features.values` hands the plugin the raw file. The core knows
  no plugin by name.
- A bar entry without a dot names the plugin widget called like its plugin
  (`"weather"` = `"weather.weather"`), so a `bar.json` written for v0.1
  stays valid. An entry whose plugin is missing is left out with a log line.
- A plugin brings launcher commands in `plugin.json` (`commands`); the
  shell's menu kept a plugin's rows and showed them only while
  `fabric-plugin on <id>` held (since then: rows from plugin.json, below).
- `./install.sh` installs every plugin the first time and afterwards only
  the ones installed, so a plugin its user removed is not brought back by
  an update (ADR 0003); `--plugins` chooses explicitly.
- Apps that run without Fabric OS and are fetched per user (the translator)
  keep their sources in `~/.local/share/fabric/sources/`; the `plugins/`
  folder there is for Fabric plugins only. *Superseded 2026-12-16:* the
  translator is a plugin like any other (`plugins/translator/`, its history
  merged), a card of the shell through the manifest key `overlays`, and
  uses the shell's Theme, function bar and legend; no app is fetched per
  user any more.
