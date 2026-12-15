# ADR 0010 — Core, core plugins, add-ons, third party, userspace

Status: accepted (2026-12-15); refines ADR 0005 and ADR 0007

## Context

ADR 0005 split Fabric OS into a core and plugins, but the core package still
depended on applications a user may not want: Firefox, Nautilus, KWrite,
Satty, Qalculate, a screen recorder, OCR tools, CUPS. A system without them
could not be installed, so "the system works without plugins" was not true.
Plugins had no way to bring key bindings, every plugin was installed on a
first install, and there was no word for the outside programs a plugin
wraps. Requests such as "put this in the core" or "make it a plugin" meant
different things to different people.

## Decision

Five terms, used with exactly this meaning in code, documentation and
requests:

| Term | What it is | Where it lives |
|---|---|---|
| **Core** | What the desktop needs to run and manage itself. Works with no plugin installed. | the `fabric-os` package: `/usr/bin`, `/usr/share/fabric`, `/usr/lib/fabric` |
| **Core plugin** | A plugin installed by default. Removable; Fabric warns and names what goes with it. | `fabric-plugin-<id>`, `plugin.json` with `"tier": "core"` |
| **Add-on** | A plugin that is not installed by default; the user adds it. | `fabric-plugin-<id>`, `plugin.json` with `"tier": "addon"` |
| **Third party** | The outside software a plugin wraps (Firefox, Nautilus, voxtype …). It is a dependency of that plugin, never of the core, and documented on its own. | the plugin's `depends`; listed in `plugin.json` `thirdParty` |
| **Userspace** | Everything one user chooses: settings the menu writes, the user's own files, the user's own and forked plugins, a profile such as a dotfiles repository. Never shipped. | `~/.config/fabric/`, `~/.config/hypr/user.lua`, `~/.local/share/fabric/plugins/` |

**The core.** Compositor, shell and session (Hyprland, Quickshell, uwsm,
greetd, Plymouth), a terminal (foot: every menu dialog runs in it),
clipboard, screenshot (grim, slurp), pipette, emoji picker, night light,
audio, Bluetooth, network, firewall, firmware, power, packages and updates,
snapshots, Setup, colour themes, fonts and icons, and the command-line
tools the scripts use. A core script that reaches a plugin's program asks
for it (`command -v`) and does without: a menu row is hidden by its `when`,
a key is simply not bound.

**Core plugins** (installed by default): `browser` (Firefox), `files`
(Nautilus with gvfs and thumbnails), `editor` (KWrite/Kate),
`screenshot-edit` (Satty), `calculator` (Qalculate!; the launcher's math
with `qalc` stays core), `screenrecord` (gpu-screen-recorder), `ocr`
(tesseract, zbar, qrencode), `printing` (CUPS), `webapps`, `todo`,
`reminders`, `weather`, `claude`, `obsidian`, `streaming`.

**Add-ons**: `wireguard`.

**`plugin.json` gains four keys:**

| Key | Meaning |
|---|---|
| `tier` | `"core"` or `"addon"`; a plugin without it is an add-on |
| `requires` | ids of plugins it needs (`webapps` requires `browser`); removing one names the plugins that go with it |
| `hypr` | a Lua file of the plugin (key bindings, window rules) that Hyprland loads while the plugin is on |
| `thirdParty` | the programs it wraps: `[{name, package, url}]`, for the documentation |

**Plugins bring key bindings.** `fabric-plugin` writes
`~/.config/fabric/hypr/plugins.lua`, which loads the `hypr` file of every
plugin that is installed and on; Hyprland reads it after the core's
defaults and the menu's choices and before `user.lua`, so the user still
has the last word. It is rewritten whenever a plugin is switched on or off,
forked or created, and by `fabric-user-init` at every login and after every
update, so an installed or removed package reaches it without a step of the
user's.

**Installing.** A first install takes the core plugins; add-ons are named
and installed with `--plugins +<id>` or from the menu. An update keeps the
installed set; a plugin new to a system is installed only if it carries
`fromCore` (unchanged from ADR 0005), so every system that had Firefox,
Nautilus and the rest through the core keeps them as core plugins.

**Removing, forking, creating.**

- `fabric-plugin remove <id>` removes the package. For a core plugin it
  first warns, names the plugins that require it, and removes them along.
- `fabric-plugin fork <id>` copies a packaged plugin into
  `~/.local/share/fabric/plugins/<id>`; the user's copy wins over the
  package from then on and survives updates.
- `fabric-plugin new <id>` creates a working skeleton there.
- All of this is visible in Menu › Setup › Plugins.

## Consequences

- `--plugins none` gives a desktop that boots, logs in, locks, updates and
  has no error in `fabric-doctor`; that is tested in the VM before a change
  to the split is pushed.
- The core's `depends` shrinks; applications move to the `depends` of their
  plugin. A user who removes `browser` has no Firefox pulled in by Fabric.
- A request that says "core", "core plugin", "add-on", "third party" or
  "userspace" names exactly one place.
- ADR 0007's table keeps its rows; row 2 ("plugin") is now one of two tiers.
