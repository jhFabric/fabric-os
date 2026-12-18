# ADR 0013 — Keep every packaged plugin available through Update

Status: accepted (2026-12-18), extends ADR 0012

## Context

Update covers every plugin in the Fabric repository. Setup › Plugins
owns the user's decision to install, enable, disable or remove one.
Installing all packages would also install unwanted applications.

## Decision

The repository upgrade handles installed plugins, including disabled ones.
Afterwards `fabric-plugin adopt` asks pacman to download the remaining
archives in the Fabric index into its package cache. Dependency checking
is skipped only for this download. Installation through Setup retains
pacman's normal dependency resolution and signature policy. A user fork
continues to override its packaged counterpart.

Update runs this step even when the core version stays the same, so the
next run retries a failed download. The read-only login check does no
downloads. New defaults still follow ADR 0012. A disabled entry in the
user configuration takes precedence even before the first delivery.

## Consequences

The cache is disposable. Setup may need network access for dependencies
or after cache cleanup. Unselected plugins contribute no commands,
bindings, startup services or overlays. Updating leaves the selected set
intact apart from initial defaults and migrations.
