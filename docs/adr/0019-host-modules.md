# ADR 0019 — Changes to the machine are modules with a way back

Status: accepted (Jonas, 2026-12-26)

## Context

`fabric-setup` made all its changes in one go, switched services on again that
the administrator had switched off, failed beside another display manager and
had no way back.

## Decision

The same script holds one set of functions per module: a conflict check, a
suggestion for a first run, `on`, `off`, and the recognition of what an older
version did. There is no framework and no configuration file; the state is
plain files in `/var/lib/fabric/setup`.

- A first run takes the suggested modules that meet no conflict. Later runs
  repeat what is on and add nothing.
- Everything a module replaces is kept before the first change. Undo never
  overwrites a file that changed since.
- Files with lines of others (`pacman.conf`, ufw's rules) are edited back, not
  restored.
- Automatic login needs an encrypted disk and a single user.
- The pacman colours and `logid.service` are no longer Fabric's business;
  existing settings stay.

## Consequences

The logind files and sudo rules still come with the package, and `fabric-os`
still depends on `fabric-greeter`. Moving them into modules is a step of its
own (ADR 0018), because an update must not take them from a machine in use.
Printing stays in `services` until plugins can name their units.
