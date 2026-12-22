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
| Machines | every machine with its state, memory and CPUs; Enter opens the machine's menu (Shut down, Force off and Shared clipboard only while it runs): **Open** (starts it if it is off, resumes it if it is *saved*, then its window, virt-viewer; closing the window shuts the machine down, see below), **Shut down** (asks it, through the guest agent or else ACPI; a guest may ignore that, see below; choosing it again within two minutes forces it off; a *saved* machine forgets its saved state and is off), **Force off** (at once, like pulling the plug), **Shared clipboard** (copy and paste with a logged-in Linux guest, see below), **Delete** (with its disks, NVRAM, TPM and saved state, after typing its name) |
| Create | the dialog *New virtual machine* (below); then `virt-install` starts the installation and the window opens |

The launcher has *Virtual machine: create*.

## The dialog

`fabric-vm new` opens *New virtual machine* as a regular, resizable
workspace window. Switching focus keeps your entries. Scroll to reach fields
in small tiles. Long errors wrap below the fields.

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
the form closes. The start values come from `fabric-vm form` (JSON), and
the dialog runs `fabric-vm create --iso FILE --name … --memory … --cpus …
--disk … [--usb VENDOR:PRODUCT]… [--share DIR]`, which also works in a
terminal. Without Fabric's shell (or one that does not have the form yet),
`fabric-vm new` asks the same in a terminal (`fabric-vm create`).

## The window

A machine's window (virt-viewer) runs in a user unit of its own,
`fabric-vm-<name>.service` (`fabric-vm window NAME`). Opening a machine whose
window is open brings that window up instead of a second one. A guest whose
screen went dark while idle would leave the window grey ("Waiting for
display"); the window presses Shift once it is connected, which wakes it.

Closing the window while the machine runs sends it down in the background:

1. It is asked to shut down, through the QEMU guest agent when the guest
   runs one, else with the power button (ACPI), again every 10 seconds.
2. A guest still running after 30 seconds ignores both: Fabric OS and
   Omarchy set `HandlePowerKey=ignore` (the power button opens their menu),
   a live ISO may lack `acpid`. Its state goes to disk instead (`virsh
   managedsave`): nothing is lost, *Machines* shows it as *saved*, and Open
   resumes it where it was, in a second or two.

Opening it again while it is on its way down calls that off. For a real
shutdown of a Fabric OS or Omarchy guest, install the agent in it:
`sudo pacman -S qemu-guest-agent` (it starts by itself once the channel is
there). Every machine has the channel (`org.qemu.guest_agent.0`): Create adds
it, and Open adds it to an older machine, to a running one too.

Create opens the window on the installer. When the installer reboots, the
install run of the machine ends and it stops; the window starts it once
more, now from its disk, and stays open. From then on the machine is in
*Machines* and opens from there.

## Inside the guest

`qemu-guest-agent` in a Linux guest gives it a real shutdown when its window
closes, also for Fabric OS and Omarchy, which ignore the power button. On
Arch: `sudo pacman -S qemu-guest-agent`, then restart the guest. Every
machine has its channel (`org.qemu.guest_agent.0`).

The shared clipboard (text, both ways, with the machine's window in front):
with the guest running and someone logged in, the machine's menu row
*Shared clipboard* (`fabric-vm guest NAME`). Through
the guest agent, in an Arch-based guest, it installs `spice-vdagent`, runs it
on X11 (a drop-in for its user service), and adds `fabric-clip-bridge`, a
user service that carries the clipboard between the session's Wayland and
X11 sides. Hyprland does not do that itself unless an X11 window is in focus,
and spice-vdagent has none. It stays set up across restarts.

## Graphics

A machine gets 3D graphics when this machine has a render node
(`/dev/dri/by-path/*-render`): virtio-gpu with virgl (`--video
virtio,accel3d=yes`), shown over SPICE with OpenGL and no network port
(`listen=none`); the window takes it from libvirt (`virt-viewer --attach`).
On multi-GPU hosts, Fabric prefers amdgpu, i915, xe or nouveau over the
proprietary NVIDIA driver because QEMU can fail to initialize EGL on it.
Without 3D the guest draws in software on QXL, and a Wayland desktop in it
(Hyprland: Fabric OS, Omarchy) is so slow that its screen goes dark and
comes back late. A Windows ISO keeps what osinfo gives it (Windows has no
virgl driver). An older machine on QXL gets 3D the next time it is opened
from off (not from *saved*: a device change needs a cold boot); if the
change fails, it keeps its old graphics.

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
