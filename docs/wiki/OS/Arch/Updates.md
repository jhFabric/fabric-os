# Updates

Menu › Update › All runs `fabric-update`: a snapshot of `/` first (see
[Snapshots](Snapshots.md)), then the Arch repositories with Fabric's own
`[fabric]`, the AUR (with `yay` installed) and Flatpak apps. When an update of
Qt left Quickshell behind, the matching build comes from `[fabric]`. The single rows update one source; firmware has a row
of its own (fwupd, `fabric-firmware`).

## What to watch

- **Read what pacman prints.** A `.pacnew` file means a package brought a
  new default config next to one you changed; merge the two
  (`pacdiff` from `pacman-contrib` compares them).
- **Arch news.** A handful of times a year an update needs a manual step;
  the news page says which: <https://archlinux.org/news/>.
- **Reboot after a kernel update.** The running kernel's modules are gone
  from disk once the new kernel is installed, so plugging in new hardware
  can fail until the reboot.
- **Update regularly.** Weeks without updates make the next one larger and
  the chance of a manual step higher; it does not make it safer.

## When something breaks

1. Reboot into the previous snapshot (Menu › Toolbox › System Manager › Snapshots), or put the
   old package back from the cache (`sudo pacman -U …`).
2. Look at what changed: `/var/log/pacman.log`.
3. Search the ArchWiki and the forums for the package name and the error.

Sources: <https://wiki.archlinux.org/title/System_maintenance>,
<https://wiki.archlinux.org/title/Pacman/Pacnew_and_Pacsave>.
