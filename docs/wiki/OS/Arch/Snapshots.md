# Snapshots

When `/` is on Btrfs, a file system that can freeze its state in a
*snapshot* in an instant and without copying data, Fabric OS manages
snapshots of it with Snapper.

- `fabric-update` takes a snapshot of `/` before every update.
- Menu › Toolbox › System Manager › Snapshots lists them, takes one by hand and rolls back:
  `/` becomes what it was in that snapshot from the next boot on.
- Only `/` is snapshotted. `/home`, the logs and the package cache are
  separate subvolumes, so a rollback never takes your files back in time.
- Snapper keeps the last five numbered snapshots.
- A rollback needs `/` to come from Btrfs's default subvolume. When the
  kernel command line or fstab names a subvolume for `/` (archinstall's
  `subvol=@` layout), the menu offers no rollback; the snapshots still help
  to copy single files back from `/.snapshots/<N>/snapshot/` (as root).

A snapshot is not a backup: it lives on the same disk. Back up `/home` to
another disk or machine.

Sources: <https://wiki.archlinux.org/title/Btrfs>,
<https://wiki.archlinux.org/title/Snapper>.
