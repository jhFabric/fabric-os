# ADR 0011 — Shared shell functions (fabric.sh)

Status: accepted (2026-12-16)

## Context

Fabric's commands and its plugins' scripts are bash. Before this decision
none of them sourced a shared file, so each carried its own copy of the same
small methods: an error exit (15 variants: with or without the command's
name, red or plain, `$1` or `$*`), a notification (45 calls, three app names
and four ways of ignoring a failure), help printed from fixed header line
ranges (41 of them, eight of which printed code or cut a sentence), a
`.tmp` + `mv` write (which left junk behind and raced), y/N questions,
package installs (one of which bypassed `fabric-yay` and so the AUR check),
and the lock check over IPC (two of three without the locale guard).
The QML side already shares its parts (`Theme`, `qs.components`, the
legend); Python has `fabric_legend`.

## Decision

`share/sh/fabric.sh`, installed as `/usr/share/fabric/sh/fabric.sh`, holds
the methods every script needs. A script sources it right after its `set`
line:

```bash
. "${FABRIC_SH:-/usr/share/fabric/sh}/fabric.sh"
```

- Functions are `fab_*`, variables `FABRIC_*`; the file's header is the
  reference. A script keeps a helper of its own only when it means
  something else (fabric-doctor's `fail` counts a finding).
- Help is the script's header comment, always whole (`fab_usage`): no line
  ranges. An unknown command exits 2.
- The file is an API: plugins in `~/.local/share/fabric/plugins` use it.
  A function changes its meaning only with a CHANGELOG entry; new functions
  may be added.
- `make check` runs `tests/fabric-sh.sh` and shellchecks the file.
- `FABRIC_SH` points at a checkout's `share/sh` for tests; `install.sh`
  sources the checkout's copy (it runs before the package exists).
- Not sourced: `contrib/` (runs on a live ISO or another system) and the
  initcpio hook (ash).

## Consequences

One place to fix a method. Error lines now always carry the command's name;
notifications from a failed command carry a title and the message. Help
texts may be longer, since they show the whole header.
