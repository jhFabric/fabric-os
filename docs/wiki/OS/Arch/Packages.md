# Packages

## pacman

pacman installs packages from the official repositories (`core`, `extra`,
`multilib`) and from Fabric's own signed repository `[fabric]`. The usual
commands:

| Command | What it does |
|---|---|
| `sudo pacman -Syu` | Update everything (always the whole system) |
| `sudo pacman -S name` | Install a package (after a `-Syu`, not instead of one) |
| `sudo pacman -Rns name` | Remove a package with its now unused dependencies |
| `pacman -Ss word` | Search the repositories |
| `pacman -Qi name` | Information on an installed package |
| `pacman -Ql name` | The files a package installed |
| `pacman -Qo /path` | Which package owns a file |
| `pacman -Qdtq` | Orphans: dependencies nothing needs any more |

Arch supports only full updates. Installing one package with `-Sy` but
without `-u` mixes old and new libraries (a *partial upgrade*) and can
break programs; Menu › Update always updates everything.

The package cache (`/var/cache/pacman/pkg/`) keeps old versions, so a
package can be put back with `sudo pacman -U /var/cache/pacman/pkg/<file>`.

## AUR

The Arch User Repository holds build recipes (PKGBUILDs) written by users,
not packages. An AUR package is only as trustworthy as its maintainer.
Fabric OS builds them through `fabric-yay`, which runs `yay` after
`fabric-aur-check` has looked through the build files for anything
unusual, so it asks only for the sudo password. Fabric OS itself needs
nothing from the AUR; without `yay`, the first install from it offers to
build `yay`.

## Flatpak

Flatpak apps run in a sandbox with their own libraries, independent of the
system's, and come from Flathub. They appear in the launcher like any other
app and are updated by Menu › Update when Flatpak is installed.

## In Fabric OS

- Menu › Apps › Install / Remove: one row per source, the Arch repositories,
  the AUR, Flathub and web apps (`fabric-pkg-install`, `fabric-pkg-remove`).
  Tab marks several packages at once.
- Fabric never removes an app the user installed. Its own packages
  (`fabric-os`, `fabric-plugin-*`) are managed like any other.

Sources: <https://wiki.archlinux.org/title/Pacman>,
<https://wiki.archlinux.org/title/Arch_User_Repository>,
<https://wiki.archlinux.org/title/System_maintenance>.
