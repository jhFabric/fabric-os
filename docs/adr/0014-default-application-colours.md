# ADR 0014 — Default applications follow the system palette

Status: accepted (2026-12-18). Extends ADR 0003, 0007 and 0010.

## Context

A new desktop should use the selected colours without installing a particular
user's profile. Some applications inherit their colours from the terminal,
GTK or Qt. Others need their own configuration.

## Decision

Every application shipped by default should follow the selected Base16
scheme and mode automatically wherever the application supports it.
Check inherited colours first. When separate integration is necessary,
the core owns it through `fabric-theme`. Use the same semantic roles across
applications and derive additional colours from the active scheme.

Keep removable software removable. A colour integration for software
supplied by a default plugin must work without that plugin installed and
must not add a core dependency on it. Personal software can use the
existing theme hooks. Preserve explicit user settings under ADR 0003.

## Consequences

When adding software to the default configuration, check both modes and
a second scheme in a clean profile. Document which colours are inherited,
which are generated, any unsupported surfaces and when changes take effect.
