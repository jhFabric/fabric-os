# ADR 0004 — Installed on a plain Arch Linux; the own base installer is optional

Status: accepted (2026-12-09)

## Context

Fabric OS had its own stage 1 (`install-base.sh`): LUKS, btrfs, systemd-boot,
Snapper and a hibernation swapfile, wiping the whole disk. It could not keep
other partitions, which blocks a machine that shares its disk with Windows.

## Decision

The official way is: install Arch Linux (archinstall or by hand), clone the
repository, run `./install.sh`. The own base installer moves to
`contrib/install-base/` as an optional, opinionated layout; it is not part of
the package. Features that depend on the layout (snapshots and rollback,
hibernation, remote unlock) detect it at run time and are hidden otherwise.

## Consequences

- Dual-boot and existing partitions are archinstall's job.
- The recommended layout (LUKS2, btrfs with `@` as the default subvolume,
  systemd-boot, a swapfile for hibernation) is documented for archinstall.
