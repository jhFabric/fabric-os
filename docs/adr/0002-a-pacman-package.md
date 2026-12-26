# ADR 0002 — Fabric OS is a pacman package; activation is a separate step

Status: accepted (2026-12-09); building on every machine from its checkout
is superseded by [ADR 0009](0009-updates-from-the-fabric-repository.md)

## Context

Copy scripts left files pacman did not know: no owner, no clean removal, no
version, and `/usr/local/bin` shadowed `/usr/bin`. Package lists in text files
duplicated what a package's `depends` says.

## Decision

- `pkg/fabric-os/PKGBUILD` builds the package from the checkout
  (`make install DESTDIR=$pkgdir`). Its version is `VERSION` plus the commit
  count, so every commit is an upgrade.
- `depends` holds what Fabric OS itself needs; features that need a certain
  disk layout or hardware are `optdepends` (Snapper, efibootmgr, …) and show
  themselves only when present.
- The package enables nothing and writes into no home (Arch's packaging rule).
  `fabric-setup` (root) is the one deliberate step that switches a system
  over: greetd, services, firewall, the boot splash. `./install.sh` runs it
  once; an update (`./install.sh --update`) does not.
- `fabric-user-init` gives a user the per-user defaults that cannot be read
  from `/usr/share` at run time (a stub `hyprland.lua`, one line in
  `~/.bashrc`, the first colour theme, a keyring). It only creates what is
  missing; Hyprland runs it at every login, so new users get it too.
- Generated files under `/usr/share/plymouth/themes/fabric` are the one place
  Fabric writes below `/usr` at run time (like icon caches): the boot splash
  is recoloured with the colour theme and baked into the initramfs.

## Consequences

- `pacman -Ql fabric-os` lists every system file; `pacman -R fabric-os`
  removes them.
- Nothing Fabric needs comes from the AUR (since 2026-12-26): the icon theme
  is in `[fabric]`, `yay` is optional and built when someone first installs
  from the AUR (`fabric-yay`). Before, `./install.sh` bootstrapped `yay`.
- Personal and per-machine package lists are not part of Fabric OS; they
  live in the user's own dotfiles.
