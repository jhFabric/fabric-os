# Recovering personal configuration

The shell's JsonFile reader and the command-line tools use
`share/python/fabric_config.py`. The helper checks the personal JSON
before applying any plugin or user overrides. It rejects duplicate keys,
invalid structures and non-finite numbers. Each config home has a private
directory under `$XDG_STATE_HOME/fabric/config/`, with one snapshot per
observed file. The directory name is derived from the absolute Fabric
config path. Snapshots can contain personal commands. Keep them private.

A missing file without history selects shipped defaults. Once a file has
been seen, an unreadable, missing, empty or invalid file uses its most
recent validated snapshot. A null snapshot records a broken first read.
Only files observed by this version have history. Losing both a file and
its state is indistinguishable from first use. A syntactically valid edit
such as an empty disabled list is an explicit choice.

For `features.json` and `bar.json`, a stored empty object `{}` is invalid,
not an explicit empty choice. Only a missing file with no history returns the
internal fresh value `{}` and selects defaults. A stored `{}` uses a valid
last-good snapshot when one exists. Without a usable snapshot, plugins
declaring settings are disabled and the bar uses its built-in fallback
without plugin widgets; the damaged original is preserved. A null snapshot
counts as history, so a later missing file does not select first-use defaults.

Without a usable snapshot, damaged plugin choices disable all registry
plugins. Damaged features disable plugins declaring settings. Missing
previously saved feature keys are ambiguous and count as damage. Choose
an explicit supported value to reset a feature. A damaged personal bar
uses built-in controls, the menu keeps the core tree and a damaged
launcher command list suppresses contributed commands. Installed
applications remain searchable.

## Renamed plugins

The registry reads renames from the packaged plugin index (see
[delivery](delivery-safety.md#renamed-plugins)) and applies them while
reading. No personal file or folder is rewritten.

- A former ID in `disabled` keeps the renamed plugin off. `fabric-plugin
  enable` then records the current ID in an additional list, `enabled`,
  because the disabled list alone cannot tell an old disable from a later
  choice. Without that record the plugin stays off, also for someone who
  enabled it before this record existed. An ID in both lists is off.
- A personal plugin under a former ID replaces the packaged successor, even
  when it is damaged. `enable` refuses the successor while the copy is on.
  Once the copy is disabled, enabling the successor uses the packaged one.
  Of two decisions about the two IDs the later one counts.
- Personal plugins under both IDs are both the user's. Neither is preferred.
  While both are on, the registry reports it on stderr until one is disabled.
- A bar entry finds its widget under either ID. If a layout names both, the
  widget shows once, at the entry with the ID in use.
- Without a reliable index, renames are unknown. All plugins stay off, as with
  damaged plugin choices, and choices cannot be written, nor plugins forked,
  created or removed from the menu. Nothing personal changes, so everything
  returns once the index is repaired, usually by reinstalling `fabric-os`.

An index is reliable when it is not empty, is well-formed and explains every
rename that the manifests of the installed packages declare. It may list
plugins that are not installed. An installed plugin it does not list is fine
as long as that plugin declares no rename, and personal plugins are never
compared. The packaged rule always writes `renamedFrom`, empty for a plugin
that was never renamed. If an entry lacks the field and the installed
package replaces another plugin package, the index does not count as
reliable. A newer plugin package beside an older `fabric-os` can cause this
until the update is complete.

The check needs an installed witness. If the index and the installed
manifest both lack a rename, or only a personal copy of the renamed plugin
exists, the plugin looks like one that was never renamed.

## Settings that no longer fit

`fabric-config check` lists what does not fit the installed Fabric OS. It runs
at every login and reports each finding once as a notification; `fabric-doctor`
shows all of them. It changes nothing. It finds:

- a key bound twice, for example by a new default and by `user.lua`; both
  bindings run
- a choice from META+K whose binding is gone, and a key that both META+K and
  `user.lua` set; META+K wins
- menu rows, commands and bar entries that name something that is not there
- broken files, plugins with unknown keys and Lua files that ended in an error
- copies that hide newer ones: a plugin fork from another version, a theme with
  a shipped name, a copy of the whole shell

When Fabric OS renames a menu row, a launcher command or a key binding's
description, `share/config/renames.json` maps the old name to the new one. Personal
choices follow in memory, the files stay as they are. `tests/names.py` fails
when a name disappears without an entry there.

A plugin copy made for another plugin API is skipped and the packaged plugin
runs in its place. A theme hook is ended after 60 seconds.

## Repair

1. Inspect stderr or the shell journal for the file name or plugin ID.
   The helper does not print file contents. Running
   `python3 /usr/share/fabric/python/fabric_config.py strict plugins >/dev/null`
   checks the original even during fallback. Substitute `features`, `menu`,
   `commands` or `bar` for another file. Successful reads refresh snapshots.
2. Keep the damaged original for comparison. Repair the source of a linked
   profile. Fabric's settings writers refuse to replace symlinks or
   damaged originals. They serialize changes and rename complete private
   files atomically. Do not copy a snapshot from another profile.
3. Save the corrected JSON. The shell follows file changes. After changing
   a plugin manifest, check `fabric-plugin list --json` locally. Regenerate
   bindings with `fabric-plugin hypr --reload` in the session. A deliberate
   shell restart may be needed after changing a plugin's QML or manifest.

## Boundaries

A personal plugin folder takes precedence even while its manifest is
broken. Manifest IDs must match their directories. The registry checks
API compatibility, file references and the types consumed by the shell.
Individual bad rows, commands and asset references are skipped. Invalid
setup or settings prevent activation. A missing or invalid manifest
has no executable fallback. Each overlay and widget has its own loader.
QML parse errors are reported by Qt with the source path. Each menu guard
runs with a separate syntax context and a bounded runtime.

Hyprland reads scales and the keybinding overrides during registration.
It then loads keyboard, numlock, theme, cursor, generated plugin bindings,
personal user.lua, remaining custom bindings, display mode and saved
scales in the established order. Each optional file is protected. Failures
leave later layers eligible to load. Personal modules inside user.lua are
controlled by that profile. A profile should protect independent imports
individually if later imports must run after a failure.

These checks do not sandbox trusted code. Side effects before a Lua
failure remain. An infinite loop, process crash or faulty shared state in
a plugin can affect the entire compositor or shell. A syntactically valid
shell command can still fail at execution. Validation never runs commands
to test them.
