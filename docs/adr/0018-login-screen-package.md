# ADR 0018 — The login screen is a package of its own

Status: accepted (Jonas, 2026-12-26, changed 2027-01-02)

## Context

Fabric is a session any display manager can start (ADR 0017). Its own login
screen is a choice, but it came inside `fabric-os`, together with greetd. A
machine where greetd runs Fabric's login screen must never lose it in an
update: after a logout nobody could sign in.

## Decision

`fabric-greeter` holds the login screen, its Hyprland config and the greetd
config that `fabric-setup` installs, and depends on greetd. `fabric-os` depends
on `fabric-greeter`, for good: the update that moved the files installed it on
every machine, and no later update can take it away. Where another display
manager signs people in, `fabric-setup` leaves that one in place and the
package stays unused.

Changed 2027-01-02 (Jonas): a second step was to make the dependency optional.
It would have saved two small packages beside another display manager, and a
machine without the package would have had no login screen after a logout.

## Consequences

The login screen uses the shell's components, so it needs `fabric-os` without
declaring it (pacman warns about dependency cycles). Both are built from one
commit and carry the same version.
