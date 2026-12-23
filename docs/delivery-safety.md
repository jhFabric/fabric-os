# Plugin delivery across accounts

The installed set belongs to pacman. The enabled set belongs to the account
running Fabric. Its settings, availability of required applications and
personal forks remain independent. Switching a plugin off writes that
account's configuration. Removing a package affects everyone. A personal
fork can still contribute its own files, although the removed package's
commands may no longer be available.

## Migration and maintenance

The core package initializes a root-owned journal at
`/var/lib/fabric/plugin-delivery.json`. Its three lists hold catalogue IDs
already seen, defaults already offered and explicit removals. The helper
checks ownership, type and write permissions before replacing the journal
atomically. Missing state on upgrade is ambiguous. The migration treats
the whole incoming catalogue as seen and offered, including optional IDs
that might have been removed before their promotion. It preserves the
installed set and leaves personal `plugins-chosen`, `plugins-known` and
`plugins-delivered` intact. These files cannot authorize a machine change.
A user who skipped releases might need to install an older default through
Setup. A fresh installation records only the initial flagged defaults as
offered, so later promotions can still arrive.

The [ALPM hook](https://man.archlinux.org/man/alpm-hooks.5.en)
`79-fabric-removal.hook` records removal intent before pacman removes a
plugin package, even for direct package operations. Failure to save intent
aborts removal. A later transaction failure can leave a removal recorded
with the package still installed. Pacman continues to upgrade installed
packages and Setup can explicitly install a removed package. The record
only suppresses unattended reinstallation. The existing stamp hook
continues to notify running shells.

## Renamed plugins

A plugin that changes its ID lists every former one in `renamedFrom` in its
`plugin.json`. `make plugin-index` copies the list into the packaged
catalogue, the only source the helper and the accounts read it from. A
manifest in a home folder cannot declare a rename. `package.replaces` stays
a pacman relation: it lets the upgrade swap the packages and says nothing
about identity. `make check` requires both to agree. A former ID has one
successor and is not in use any more, which rules out chains and cycles.
A catalogue that breaks this, is empty or repeats a key stops adoption.
`fabric-plugin adopt` first applies the account's stricter
[check against the installed manifests](config-safety.md#renamed-plugins).
The root helper does not read them and validates on its own. It refuses
to deliver an entry without the `renamedFrom` field, which the packaged
rule always writes, while the journal or the account holds a removed or
disabled ID that the catalogue does not explain.

The successor continues the machine history of its former IDs. An ID seen,
offered or removed before counts as seen, offered or removed under the new
one, so a rename alone never installs anything. pacman runs the removal hook
for a replaced package too. An installed successor therefore clears the
recorded removal of its former ID. An installed former package is left to
pacman's upgrade. If a transaction dies after the old package went and
before the new one arrived, the journal cannot tell this from a removal and
nothing is installed. Install the plugin through Setup in that case.

What an account chose carries over as described in
[configuration recovery](config-safety.md#renamed-plugins).

## Updates

- Repository updates upgrade installed packages, including disabled ones.
  `fabric-plugin adopt --check` previews pending defaults without a package
  operation. Login can notify about pending delivery. Only an administrator
  action applies changes.
- Under a nonblocking lock the root helper reads the installed catalogue
  and package list again. A new extraction or a newly flagged core default
  may be installed once. A missing required plugin blocks automatic
  delivery unless that prerequisite is already being delivered. The
  invoking account's disabled IDs are excluded. Other accounts' choices
  stay in their own files. Invalid personal configuration prevents adoption.
- Failed deliveries are retried by the next update. If installation succeeded
  before the process stopped, the package database supplies the result on
  retry. Unselected archives are downloaded separately without installation.
  Automatic delivery never calls the plugin service activation step. Explicit
  plugin installation can enable units declared by the packaged manifest.
- Checkout updates use the same preview against the local catalogue and
  preserve installed packages even with an empty home. Explicit package
  selection records the resulting offer through the installed helper.
  Avoid concurrent checkout installs and package transactions. Checkout
  selection precedes the local build and can become stale during it.
- A checkout update that must replace a renamed plugin package declines the
  package conflict safely when run as `./install.sh --update --yes` and
  changes nothing. Start it without `--yes` and confirm the replacement
  with `y`; the default answer is No.
- An unsafe or malformed journal stops adoption. Inspect ownership, access
  and the schema before retrying. Recover only from verified machine records.
  Disabling the removal hook or restoring mismatched package and journal
  snapshots can lose removal history.
- A pacman run that was killed hard can leave `/var/lib/pacman/db.lck`
  behind. Remove it only when no package manager is running any more, then
  repeat the update.

## Verification

Run `FABRIC_SH=share/sh bash tests/plugin-adopt.sh` in the repository.
The test uses temporary homes, an isolated helper and a fake pacman.
In the test VM upgrade from the previous release, inspect the journal,
remove a plugin through pacman and update from a second account twice.
Check package absence, independent activation, fork precedence and service
state. Repeat with a checkout update and a blocked package download.
