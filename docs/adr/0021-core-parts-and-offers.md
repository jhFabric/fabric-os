# ADR 0021 — What is core, and how the core offers plugins

Status: accepted (2026-12-28). Changes the list of core plugins of
[ADR 0010](0010-core-plugins-add-ons-third-party-userspace.md).

## Context

Three core plugins were no applications: Fabric's own launcher commands, the
menu rows for the firewall that `fabric-setup` switches on, and the notices
about crashed programs. And the core's menu named three plugins to offer them.

## Decision

- **Commands, the firewall rows and the crash notices belong to `fabric-os`.** The
  package replaces `fabric-plugin-commands`, `fabric-plugin-firewall` and
  `fabric-plugin-crash`; `pacman -Syu` does it without further steps. The
  commands are in `share/config/commands.json`. The crash watcher is the user
  unit `fabric-crash`, which can be masked. It respects an earlier switch-off.
- **A plugin offers itself.** `"offer"` in its `plugin.json` is the description
  of a row *Install* in the menu its `setup` names. The row and the menus above
  it go into the packaged index, and the menu shows them while the plugin is
  not on. The core names no plugin there.
- **The plugin list says what is missing**: not set up, log out to finish, needs
  another plugin, your copy is used.

## Consequences

- These three cannot be uninstalled any more. Single commands can be hidden,
  the crash notices masked.
- A personal copy of one of them goes on as a plugin of the user's own. Its
  commands win over Fabric's.
- The key `keybindCommands` has no effect any more and is still accepted.
