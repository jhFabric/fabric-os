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

Without a usable snapshot, damaged plugin choices disable all registry
plugins. Damaged features disable plugins declaring settings. Missing
previously saved feature keys are ambiguous and count as damage. Choose
an explicit supported value to reset a feature. A damaged personal bar
uses built-in controls, the menu keeps the core tree and a damaged
launcher command list suppresses contributed commands. Installed
applications remain searchable.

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
