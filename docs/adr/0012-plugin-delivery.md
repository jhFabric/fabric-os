# ADR 0012 — Deliver a new core plugin through Update

Status: accepted (2026-12-18), extends ADR 0010

## Context

An existing desktop can already know a plugin as an optional add-on.
Changing its tier affects new installations. The existing `fromCore`
flag describes functionality previously shipped inside the core.

## Decision

A core plugin can declare `"installOnUpdate": true`. The package index
carries the flag. After the core package changes, `fabric-plugin adopt`
includes missing flagged packages in its existing pacman transaction.
This requires no separate installation dialog. Other plugins keep the
previous policy. The core contains no plugin IDs.

## Consequences

The per-user state file `plugins-delivered` records flagged IDs after
successful adoption, including packages already present. The catalogue
history in `plugins-known` stays independent. A failed installation can
be retried. Disabling a plugin remains effective. Removing it after
delivery keeps it removed. A removal before first delivery cannot be
distinguished from an add-on that was never installed.
