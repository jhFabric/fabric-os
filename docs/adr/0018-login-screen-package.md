# ADR 0018 — The login screen is a package of its own

Status: accepted (Jonas, 2026-12-26)

## Context

Fabric is a session any display manager can start (ADR 0017). Its own login
screen is a choice, but it came inside `fabric-os`, together with greetd. A
machine where greetd runs Fabric's login screen must never lose it in an
update: after a logout nobody could sign in.

## Decision

`fabric-greeter` holds the login screen, its Hyprland config and the greetd
config that `fabric-setup` installs, and depends on greetd. It goes in two
steps:

1. `fabric-os` depends on `fabric-greeter`. The update that moves the files
   installs the new package in the same transaction, on every machine.
2. When `fabric-setup` can set up a machine that keeps another display
   manager, the dependency becomes optional. pacman keeps an installed package
   when a dependency on it turns optional, so machines that have it stay as
   they are. The update to step 2 must check that greetd's configured login
   screen is still installed, for machines that skipped step 1.

## Consequences

The login screen uses the shell's components, so it needs `fabric-os` without
declaring it (pacman warns about dependency cycles). Both are built from one
commit and carry the same version.
