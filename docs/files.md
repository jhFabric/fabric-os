# Files and which one wins

Defaults are read from `/usr/share/fabric` and never copied. Your files hold only
what you chose. A `~/.config` file may be a link into your own repository; Fabric
OS then does not write through it and says so.

## Order

1. `/usr/share/fabric`: Fabric OS's defaults, replaced by every update.
2. A plugin's own files, while it is on.
3. `~/.config/fabric`: yours. It wins.

| Default | Yours | How they meet |
|---|---|---|
| `config/bar.json` | `bar.json` | per group; a list replaces it, `add` and `remove` change it |
| `config/menu.json` | `menu.json` | by row id |
| `config/commands.json` | `commands.json` | by command id |
| `hypr/hyprland.lua` | `hypr/user.lua` | runs after the defaults |
| the keys in `hypr/hyprland.lua` | `hypr/keybindings.lua` | by the key's description; wins over `user.lua` |
| `themes/NAME` | `themes/NAME` | yours hides the shipped one |
| `shell/` | `~/.config/quickshell/fabric` | a full copy; you then maintain it |

## `~/.config/fabric`: your choices

| File | Holds | Written by |
|---|---|---|
| `bar.json`, `menu.json`, `commands.json` | changes to bar, menu, launcher | you, Menu › Setup |
| `plugins.json` | plugins you switched off or on | `fabric-plugin` |
| `features.json` | the plugins' settings | `fabric-feature` |
| `theme.conf`, `palette.yaml` | chosen theme and the colours made from it | `fabric-theme` |
| `themes/`, `hooks/theme.d/` | own themes; scripts after a theme change | you |
| `wallpaper`, `nightlight` | chosen background, night light | `fabric-wallpaper`, `fabric-toggle` |
| `doctor-accepted` | points `fabric-doctor` no longer names | `fabric-doctor` |
| `hypr/user.lua` | own Hyprland configuration | you |
| `hypr/keybindings.lua` | changed keys | `fabric-keybindings` |
| `hypr/keyboard.lua`, `numlock.lua`, `cursor.lua`, `scales.lua`, `display-mode.lua`, `theme.lua` | the setting of that name | the command of that name |
| `hypr/plugins.lua` | made anew at every login | `fabric-plugin hypr` |

A plugin may keep a file of its own here; its page in Knowledge names it.

## `~/.local/state/fabric`: what the system remembers

Safe to delete while logged out; the last column says what is lost.

| File | Holds | Lost |
|---|---|---|
| `user-init` | finished steps of the first login | they run again |
| `welcome`, `look-before` | ticks of the welcome menu until *Apply*; the icons and sounds from before | the defaults are ticked again; switching off resets to GNOME's defaults |
| `config/` | the last working copy of each settings file | the fallback for a broken file |
| `config-check.json` | findings already shown | they show once more |
| `favourites.json`, `launcher*.json`, `emoji-recent` | favourites, order in the launcher, recent emojis | these |
| `plugin-units` | services a plugin switched off with itself | they stay off |
| `theme/`, `theme-generator` | colour files for other apps | made again with the next theme |
| `dnd` | do not disturb is on | it is off |
| `aur-trust` | AUR packages you accepted | asked again |
| `pre-v0.1/` | files an old install left, moved aside | the only copy |

Caches are in `~/.cache/fabric`. What lives only as long as the login is in
`$XDG_RUNTIME_DIR`, named `fabric-*`.

## The machine

| Path | Holds |
|---|---|
| `/var/lib/fabric/setup/MODULE` | what `fabric-setup` changed and the files from before ([host modules](host-modules.md)) |
| `/var/lib/fabric/plugin-delivery.json` | which core plugins were delivered, so a removed one stays removed ([delivery](delivery-safety.md)) |
| `/var/lib/fabric/hardware.md` | Menu › Knowledge › Hardware, new at each boot |

A broken file never stops the desktop: the last working copy is used and the
error is named ([configuration](config-safety.md)).
