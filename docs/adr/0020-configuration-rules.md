# ADR 0020 — Configuration rules and the update contract, version 2

Status: accepted (2026-12-27). Replaces the update contract of
[ADR 0003](0003-configuration-layers-and-the-update-contract.md); its layers stay.

## Context

ADR 0003 promised that an update never writes to a home folder or to `/etc`.
Three things have to happen with an update all the same. It also left open
what happens to a personal setting whose counterpart in Fabric OS changes: it
silently did nothing.

## Decision

**What an update may do beyond its own files:**

1. deliver a new default plugin, once per machine;
2. rebuild the boot image when num lock at the disk password is on;
3. regenerate the theme, only into files Fabric OS wrote and nobody changed
   since (checked by checksum). A file that was changed belongs to the user
   from then on; that is also how one app is taken out of the theme.

Everything else of the old contract holds: defaults change in a minor version
only and are listed in the changelog, a key's meaning is only ever extended.

**Defaults are data in one place**, `/usr/share/fabric/config/`: `bar.json`,
`menu.json`, `renames.json`. A personal copy of the shell reads them too.

**Merging.** Entries merge by id. The bar's sections also take changes
(`add`, `remove`). A list replaces the section, as before.

**Renames are followed, files are not migrated.** `renames.json` maps old names
of menu rows, commands and key binding descriptions to new ones. They are
applied when a file is read. A personal file, which may be a link into a
repository, is not touched. A binding's description is its id: it is
unique, users see it, and no second name has to be kept.

**Who wins.** On a key, a choice made in the menu (META+K) wins over
`user.lua`. The menu marks such a key "set by your profile".

**Nothing fails silently.** `fabric-config check` lists what does not fit. It
runs at every login, reports a finding once, and `fabric-doctor` shows it.

**The keyboard layout** comes from the system (`localectl`), else `us`.

## Consequences

- A name may not disappear without an entry in `renames.json`;
  `tests/names.py` checks it.
- There is no framework for rewriting personal files. If one format ever has to
  change, the reader accepts both for as long as ADR 0003 asks for.
- A profile that wants new widgets automatically has to use `add`/`remove`
  instead of whole lists.
