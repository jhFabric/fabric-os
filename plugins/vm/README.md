# Virtual machines

A core plugin (installed by default): virtual machines on
[libvirt](https://libvirt.org/) with QEMU, in libvirt's system instance
(`qemu:///system`, the one virt-manager shows too). Menu › Toolbox ›
Virtual machines is there on every system: while the plugin is missing or
off, its one row *Install* runs `fabric-plugin act on vm` (installs or
switches it on); then the rows below follow. A QEMU started by hand (the
Fabric OS test VM's `vm/ctl.sh`) is not a libvirt machine and is not
listed.

## Menu › Toolbox › Virtual machines

| Row | What it does |
|---|---|
| Set up | (until it is done) once, in a terminal: `libvirtd.socket` on, you into the `libvirt` group, libvirt's NAT network `default` started and set to start at boot, and the ufw rules it needs |
| Log out to finish | (after the setup, until the next login) the `libvirt` group counts from the next login; the other rows appear then |
| Machines | every machine with its state, memory and CPUs; Enter opens the machine's menu: **Open** (starts it if it is off, then its window, virt-viewer), **Shut down** (asks it, ACPI; a guest may ignore that — a live ISO without `acpid` does — choosing it again within two minutes forces it off), **Force off** (at once, like pulling the plug), **Delete** (with its disks, NVRAM and TPM state, after typing its name) |
| Create | in a terminal: an ISO (the newest `*.iso` under your home first, or a path), name, memory, CPUs, disk, USB devices to pass through (picked from `lsusb`), a folder to share (virtiofs, with `virtiofsd` installed); then `virt-install` starts the installation and the window opens |

The launcher has *Virtual machine: create*.

## What Create sets

`virt-install` with UEFI (`--boot uefi`), the OS detected from the ISO
(`--osinfo detect=on`, which also picks disk and video buses Windows can
use), SPICE graphics, the `default` network, a qcow2 disk in
`/var/lib/libvirt/images` that grows as it fills, and a TPM (swtpm) when
the ISO's name contains "win".

libvirt's QEMU runs as `libvirt-qemu`, which cannot read your home folder,
so the ISO is copied to `/var/lib/libvirt/images/<name>.iso` first (sudo;
on btrfs `cp --reflink` shares the blocks, so it takes no time and no
space). virt-install takes the ISO out of the stored machine once the
install runs; Create puts it back behind the disk (boot order disk, then
CD), so an install cut short boots the ISO again and an installed system
boots from its disk. Take it out with
`virsh -c qemu:///system change-media NAME sda --eject --config`.

A shared folder appears in a Linux guest as
the virtiofs tag `host` (`mount -t virtiofs host /mnt`).

Passing through PCI devices (a GPU) needs IOMMU and vfio set up on the
host and is not offered.

## Network and firewall

Machines sit behind NAT on `virbr0` (libvirt's `default` network). ufw
drops forwarded traffic by default, so the setup adds three rules, each
with the comment `fabric-vm`: DHCP (udp 67) and DNS (53) from `virbr0` to
this machine, and `route allow in on virbr0` for the machines' traffic out;
the answers come back through ufw's connection tracking. Remove them with
`sudo ufw status numbered` and `sudo ufw delete N`.

## Removing

Removing the plugin keeps libvirt's packages only if something else needs
them; the machines and their disks in `/var/lib/libvirt` stay until they are
deleted (here or with `virsh undefine --remove-all-storage`).
