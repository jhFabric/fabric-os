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
| Set up | (until it is done) once, in a terminal: `libvirtd.socket` on, you into the `libvirt` group, libvirt's NAT network `default` started and set to start at boot, and the ufw rules it needs. The rows below appear right after it: no new login, since libvirt asks polkit, and polkit reads the groups from `/etc/group`, not from the running session |
| Machines | every machine with its state, memory and CPUs; Enter opens the machine's menu: **Open** (starts it if it is off, then its window, virt-viewer; closing the window shuts the machine down, see below), **Shut down** (asks it, ACPI; a guest may ignore that — a live ISO without `acpid` does — choosing it again within two minutes forces it off), **Force off** (at once, like pulling the plug), **Delete** (with its disks, NVRAM and TPM state, after typing its name) |
| Create | the dialog *New virtual machine* (below); then `virt-install` starts the installation and the window opens |

The launcher has *Virtual machine: create*.

## The dialog

*New virtual machine* is a card of Fabric's shell (`VmCreate.qml`, an
overlay of this plugin), opened by `fabric-vm new`:

| Field | |
|---|---|
| ISO | a path; while it has the focus, the `*.iso` files under your home (four folders deep, hidden ones left out) below it, newest first: typing filters them, Up and Down choose |
| Name | follows the ISO's name until you type one: letters, digits, `.` `_` `-` |
| Memory, CPUs, Disk | in MB, CPUs and GB, with this machine's memory, CPUs and free space beside them; a quarter of the memory (at most 4096 MB), 2 CPUs (1 below 4), 40 GB |
| USB | the devices `lsusb` lists, root hubs left out; Space or a click marks one to pass through |
| Folder | (with `virtiofsd`) a folder to share |

Tab and Shift+Tab move between the fields, Enter creates, Escape closes;
the keys are in the legend. What is wrong (a name in use, memory over the
limit) shows in red under the fields; once the machine runs in its window,
the card closes. The start values come from `fabric-vm form` (JSON), and
the dialog runs `fabric-vm create --iso FILE --name … --memory … --cpus …
--disk … [--usb VENDOR:PRODUCT]… [--share DIR]`, which also works in a
terminal. Without Fabric's shell (or one that does not have the card yet),
`fabric-vm new` asks the same in a terminal (`fabric-vm create`).

## The window

A machine's window (virt-viewer) runs in a user unit of its own,
`fabric-vm-<name>.service` (`fabric-vm window NAME`). Opening a machine whose
window is open brings that window up instead of a second one. Closing the
window while the machine runs asks it to shut down (ACPI), and it goes down
in the background; a guest that ignores that (a live ISO without `acpid`)
gets a notice after two minutes, and *Force off* in its menu ends it.

Create opens the window on the installer. When the installer reboots, the
install run of the machine ends and it stops; the window starts it once
more, now from its disk, and stays open. From then on the machine is in
*Machines* and opens from there.

## What Create sets

`virt-install` with UEFI (`--boot uefi`), the OS detected from the ISO
(`--osinfo detect=on`, which also picks disk and video buses Windows can
use), SPICE graphics, the `default` network, a qcow2 disk in
`/var/lib/libvirt/images` that grows as it fills, and a TPM (swtpm) when
the ISO's name contains "win".

libvirt's QEMU runs as `libvirt-qemu`, which cannot read your home folder,
so the ISO goes into libvirt's storage pool `default`
(`/var/lib/libvirt/images/<name>.iso`) first, streamed by libvirt itself
(`virsh vol-upload`: no sudo, seconds even for a large ISO); Create defines
that pool when it is missing. virt-install takes the ISO out of the stored machine once the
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
