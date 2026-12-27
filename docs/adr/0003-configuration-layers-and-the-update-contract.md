# ADR 0003 — Configuration layers and the update contract

Status: accepted (2026-12-09); the update contract is replaced by
[ADR 0020](0020-configuration-rules.md)

## Context

Users must be able to customise everything, and an update must never break a
workflow they built. The reason Fabric OS exists is a desktop whose updates
kept replacing settings and workflows.

## Decision

**Defaults are read, not copied.** Every setting has its default in
`/usr/share/fabric/` and is read from there at run time; the user's files
hold only what the user changed, merged on top:

1. `/usr/share/fabric/…` — Fabric OS's defaults (package)
2. `/etc/fabric/…` — machine-wide changes by the administrator (reserved)
3. `~/.config/fabric/…` — the user's changes

Menu rows and launcher commands already merge this way (an entry with the same
`id` changes the shipped one, a new `id` adds one, `"hidden": true` removes
one). New configuration files follow the same rule.

Hyprland: the Fabric session starts it with
`/usr/share/fabric/hypr/hyprland.lua`, which loads what Menu › Setup wrote
(`~/.config/fabric/hypr/`) and last `~/.config/fabric/hypr/user.lua`
(until 2026-12-26 through a stub in the home folder, see ADR 0017).
Bash: one line in `~/.bashrc` loads `/usr/share/fabric/bash/bashrc`.

**The update contract** (from v0.1 on):

- An update changes files of the package only. It never writes to `/etc` or
  to a home folder; `fabric-setup` and `fabric-user-init` add only what is
  missing.
- New behaviour arrives as an addition: a new option, menu row, command or
  plugin. A default that users notice (a key, a menu place, an app) changes
  only in a minor version and is listed in `CHANGELOG.md`.
- A configuration file's meaning is only ever extended; a key is never
  reinterpreted. Something that goes is marked deprecated in one minor version
  and removed in a later one.
- Versions follow semantic versioning; before 1.0 the minor number carries
  what a major one would.

## Consequences

- A user who changed nothing gets every improved default.
- A user who changed something keeps it through every update.
- Shell code is not configuration: whoever wants to change the shell itself
  forks it into `~/.config/quickshell/fabric` and gives up its updates.
