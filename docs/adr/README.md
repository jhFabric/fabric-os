# Architecture decisions

Each record states one decision, why it was taken and what follows from it.
A decision is changed by a new record that supersedes the old one, never by
editing history away.

| ADR | Decision | Status |
|---|---|---|
| [0001](0001-layers-and-file-system-hierarchy.md) | Three layers (system, machine, user), laid out by the FHS | accepted |
| [0002](0002-a-pacman-package.md) | A pacman package; `fabric-setup` and `fabric-user-init` as explicit steps | accepted; the build on every machine superseded by 0009 |
| [0003](0003-configuration-layers-and-the-update-contract.md) | Defaults are read, not copied; updates only add | accepted |
| [0004](0004-installation-on-plain-arch.md) | Installed on plain Arch (archinstall); own base installer optional | accepted |
| [0005](0005-core-and-plugins.md) | Core and plugins, `plugin.json`, the bar as configuration | accepted; terms and tiers refined by 0010 |
| [0006](0006-license.md) | MIT license | accepted |
| [0007](0007-where-a-change-goes.md) | Where a change goes (core, plugin, dependency, `fabric-setup`, user, machine) and how it is made | accepted |
| [0008](0008-secure-boot-with-own-keys.md) | Secure Boot with own keys (UKIs, sbctl, Microsoft keys kept) as a `fabric-security` opt-in | rejected |
| [0009](0009-updates-from-the-fabric-repository.md) | Updates from the signed `[fabric]` pacman repository, built from every push to main | accepted; channels and releases by 0022 |
| [0010](0010-core-plugins-add-ons-third-party-userspace.md) | Core, core plugins, add-ons, third party, userspace; applications out of the core; plugins bring key bindings; remove, fork, new | accepted |
| [0011](0011-shared-shell-functions.md) | Shared shell functions: `/usr/share/fabric/sh/fabric.sh`, sourced by every bash command and plugin script | accepted |
| [0012](0012-plugin-delivery.md) | Deliver a new core plugin once through Menu › Update › All | accepted |
| [0013](0013-plugin-updates.md) | Update all packaged plugins and keep selection in Setup | accepted |
| [0014](0014-default-application-colours.md) | Default applications follow the selected Base16 palette through the core | accepted |
| [0015](0015-one-desktop.md) | One desktop, first-session guidance and personal choices across updates | accepted |
| [0016](0016-phase-zero-recovery.md) | Configuration recovery, machine delivery records and confirmed sleep | accepted in the test VM; hardware acceptance open |
| [0017](0017-own-session.md) | A session of its own: `fabric.desktop`, `fabric-session`, the user's file in `~/.config/fabric/hypr/` | accepted |
| [0018](0018-login-screen-package.md) | The login screen is the package `fabric-greeter`, which `fabric-os` always brings along | accepted |
| [0019](0019-host-modules.md) | Changes to the machine are modules of `fabric-setup` with a way back | accepted |
| [0020](0020-configuration-rules.md) | Configuration rules: merging by id, followed renames, a conflict report; the update contract, version 2 | accepted |
| [0021](0021-core-parts-and-offers.md) | Commands, firewall rows and crash notices are core; plugins offer themselves in the menu | accepted |
| [0022](0022-two-channels.md) | Every push to main goes to `[fabric-testing]`, a tag releases it to `[fabric]`; signing keys in `fabric-keyring` | accepted |
