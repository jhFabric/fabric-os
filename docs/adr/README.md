# Architecture decisions

Each record states one decision, why it was taken and what follows from it.
A decision is changed by a new record that supersedes the old one, never by
editing history away.

| ADR | Decision | Status |
|---|---|---|
| [0001](0001-layers-and-file-system-hierarchy.md) | Three layers (system, machine, user), laid out by the FHS | accepted |
| [0002](0002-a-pacman-package.md) | A pacman package; `fabric-setup` and `fabric-user-init` as explicit steps | accepted |
| [0003](0003-configuration-layers-and-the-update-contract.md) | Defaults are read, not copied; updates only add | accepted |
| [0004](0004-installation-on-plain-arch.md) | Installed on plain Arch (archinstall); own base installer optional | accepted |
| [0005](0005-core-and-plugins.md) | Core and plugins, `plugin.json`, the bar as configuration | proposed |
| [0006](0006-license.md) | MIT license | accepted |
