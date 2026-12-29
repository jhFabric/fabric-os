# Your own layer

*Userspace* is everything one user chooses on top of Fabric OS: usually one
private repository, linked into the home folder.

## Three layers, one of them a repository

| Layer | What it is | Where it is kept |
|---|---|---|
| Fabric OS | core and plugins, the same for every user | the `fabric-os` packages; never edited in a home folder |
| **The profile** | what one user writes by hand: keys, menu and bar overlays, own themes and plugins, scripts, user units, package lists, and each machine's own parts | one private git repository per user, `Fabric-Userspace-<Name>` |
| Machine state | what the menu and Setup write (`~/.config/fabric/palette.yaml`, `theme.conf`, `wallpaper`, `weather.json`, `plugins.json`, `features.json`, `hypr/*.lua`), and `~/.local/state/fabric/` | nowhere by hand; optionally captured by a snapshot job |

A machine's own hand-written parts (monitors, touchpad, a mount) belong to the
profile as host files, not in a repository of their own.

## The profile repository

- **One per user, private**, on GitHub, named `Fabric-Userspace-<Name>`,
  created from the private template repository
  `jhFabric/Fabric-Userspace-Template`. The template holds the layout below
  with commented examples and no personal data; a change to the standard
  changes this page and the template together.
- **Cloned to `~/dev/fabric-userspace`** on every machine of that user. The
  symlinks point into this clone, so it is never a temporary checkout.
- **Synced by git only**: commit and push on the machine where the change was
  made, `git pull` on the others, `./link.sh` when a pull added or removed a
  file. Never Syncthing.

### Layout

Fixed folders; a profile adds files inside them, not new top-level ones.

```
README.md                  whose profile, which machines, anything special
link.sh                    the template's, unchanged (the contract below)
link.dirs                  folders under home/ linked whole, one glob per line
link.d/*.sh                the profile's own steps after linking (optional)
home/                      mirrors $HOME; every file is linked into place
  .config/fabric/hypr/user.lua Fabric loads it last: require("hypr.profile")
  .config/hypr/profile.lua     loads profile/*.lua, then host-<hostname>.lua
  .config/hypr/profile/        bindings.lua, windowrules.lua, autostart.lua,
                               host-<hostname>.lua per machine (linked whole)
  .config/fabric/              bar.json, menu.json, commands.json — overlays
                               only; hooks/theme.d/ theme hooks
  .config/fabric/themes/       own colour themes (linked whole: Menu › New
                               theme lands in the repository)
  .local/share/fabric/plugins/ own and forked plugins (linked whole: Fork
                               and New land in the repository)
  .local/bin/                  own scripts
  .config/systemd/user/        own units; drop-ins for packages' units
packages/
  apps.packages              applications on every machine
  dependencies.packages      what the profile's own scripts need
  <host>.packages            the machine's hardware
  <host>-user.packages       what the user wants on that machine only
  install, check             install the lists; does this machine match them?
```

### The link.sh contract

- Every file under `home/` becomes a symlink at the same path under `$HOME`; a
  folder matching a line of `link.dirs` is linked whole, so a file added inside
  it shows up in `git status` without re-running.
- It never deletes a real file: whatever it replaces is moved to
  `~/.local/state/fabric-userspace/backup/<stamp>/` first.
- It removes links that point into the repository at a file that is gone, also
  in a folder whose last file left the repository (it keeps the folders it
  linked into in `~/.local/state/fabric-userspace/linked-dirs`).
- It enables no unit and installs no package; it re-reads user units and the
  MIME database when it linked one.
- `--dry-run` shows what would change. It refuses to link from a temporary
  checkout (`/tmp`, `.claude/worktrees`).
- A profile's own steps (registering a VS Code extension, say) are scripts in
  `link.d/`, run in name order with the same `--dry-run` argument.
- `./link.sh --dry-run` showing nothing to change is the proof that a machine
  matches its profile.

### Hyprland and host files

Fabric loads `~/.config/fabric/hypr/user.lua` after its defaults, the menu's
choices and the plugins' keys, so the profile has the last word. The template's
`user.lua` only requires `hypr.profile`. `profile.lua` loads the shared files
of `profile/`, then `profile/host-<hostname>.lua` when it exists, so a
machine's file overrides the shared ones.

### Package lists

Every explicitly installed package is in exactly one place: Fabric OS (a
dependency of `fabric-os` or an installed `fabric-plugin-*`), or exactly one of
the four lists. A package group counts for its members, and `#local <name>`
lists a locally built package. `packages/install` installs this machine's four
lists (`yay -S --needed`); `packages/check` exits non-zero when a package is in
two places, in none, or listed but missing.

## What never goes into the profile

- **Credentials**: GNOME Keyring only. A profile's script reads them from there
  (`secret-tool`).
- **Machine state**, the files the menu writes (table above): copied into the
  repository, they would fight the menu on every change.
- **Copies of Fabric's defaults**: overlays hold only what differs, and a
  package's unit is changed with a drop-in, never copied whole (ADR 0003 of
  fabric-os: defaults are read, not copied).
- **Shell code**: a fork of the shell (`~/.config/quickshell/fabric`) gives up
  Fabric's updates and is not part of the standard.

## What wins

The bar, the menu, the launcher commands and the settings all follow one
pattern: what ships, then what the plugins add, then the user's file, merged by
id.

- **Bar:** `share/config/bar.json`, overridden by `~/.config/fabric/bar.json`.
  An entry is a widget id (`"clock"`), a plugin id (`"weather"`), a
  `plugin.widget` pair, or an object whose keys become widget properties, e.g.
  `{"id": "tray", "hidden": ["<tray item id>"]}` or a `button` with its own
  command. A half-written file is ignored and the last valid state kept.
- **Menu:** `share/config/menu.json`, then every enabled plugin's `menu`, then
  `~/.config/fabric/menu.json`. A row with an existing id changes it; a new row
  goes to the end or next to the sibling named in `after` / `before`. `when`
  and `checked` hold shell conditions, evaluated in one bash call each time the
  menu opens.
- **Commands:** `share/config/commands.json`, the plugins' `commands` while
  their plugin is on, then `~/.config/fabric/commands.json` (`"hidden": true`
  removes a shipped one; a new id is the user's own, shown as *Your command*).
- **Settings:** a plugin brings either functions, whose rows go under Toolbox
  (`menu`), or settings, whose rows go into its own menu under Setup › Plugins
  (`setupMenu`); the core also provides selected installation prompts. Choices
  a plugin declares (`settings`) are checked by `fabric-feature get|set|is`
  against the declaration and written to `~/.config/fabric/features.json`,
  which the shell reads live (`Features.values`).
