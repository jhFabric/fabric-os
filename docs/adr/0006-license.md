# ADR 0006 — MIT license

Status: accepted (2026-12-09)

## Decision

Fabric OS is released under the MIT license (`LICENSE`).

## Why

- Fabric OS is configuration and glue: users copy snippets into their own
  dotfiles, which should carry no obligations.
- Plugins should be free to choose their own license; a copyleft core would
  raise the question whether a plugin loaded into the shell is a derived work.
- It matches the projects Fabric OS stands next to (Hyprland is BSD-3-Clause;
  most desktop dotfile projects are MIT); Quickshell is LGPL-3.0 and is only
  used, not modified.

The trade-off: someone may ship a closed fork. For a desktop configuration
that costs little, and the update contract (ADR 0003) is what protects users.
