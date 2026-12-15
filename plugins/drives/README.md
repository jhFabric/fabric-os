# Format / Flash

An add-on for USB sticks and SD cards: Menu › Toolbox › Format / Flash, and
the launcher commands *Format a drive* and *Flash an image*. Only removable
or hot-pluggable devices are offered, never a disk that holds `/`, `/boot`,
`/efi`, `/home` or swap. Both run in a terminal, show the device with its
partitions, and go on only after the device's name is typed (`sdb`).

- **Format** (`fabric-format`): picks the device, then the file system —
  exFAT, FAT32, NTFS, ext4 or btrfs, each with what it suits — and a name
  (`Drive` when none is typed). It clears the start of the device (or, on
  request, all of it with zeros), writes one MBR partition over the whole
  device and makes the file system on it: a ready stick.
- **Flash** (`fabric-flash`): picks a disk image in the file chooser
  (Zenity; `.iso`, `.img`, `.raw`, also as `.xz`, `.gz`, `.zst`, `.bz2`,
  unpacked on the way), then the device, and writes it with `dd`. An
  uncompressed image is checked against the device's size first and can be
  compared with what was written afterwards (`cmp`).

Until 2026-12-15 `fabric-format` was part of the core; machines that had it
get this add-on with their next update ("fromCore"), new ones install it
from Menu › Setup › Plugins.
