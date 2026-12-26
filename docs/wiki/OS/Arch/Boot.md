# Boot

From power-on to the desktop, a Fabric OS machine goes through:

1. **UEFI firmware** starts the boot loader from the EFI partition.
2. **systemd-boot** shows the boot entries (one per kernel) and loads the
   kernel with its initramfs and command line.
3. **The initramfs** (built by `mkinitcpio`) asks for the disk password when
   the root partition is encrypted with LUKS, unlocks it and mounts `/`.
   Plymouth draws the Fabric splash over this (`quiet splash` on the kernel
   command line). On a desktop, num lock is already on at the password
   prompt (the `fabric-numlock` hook; Menu › Setup › Control Center › Keyboard ›
   Num lock decides, `fabric-setup` copies the choice into the image).
4. **systemd** starts the services, then **greetd** signs the user in:
   the disk password is the login, so after unlocking the desktop starts
   without a second password. After a logout greetd shows Fabric's login
   screen: the splash's logo and field in a Hyprland of its own, the user
   below the field (Up and Down choose another), Reboot and Shut down at
   the bottom right (`fabric-greeter`, `shell/greeter.qml`). When another
   desktop is installed, the bottom left shows the session: a click, or
   Ctrl+Left and Ctrl+Right, choose; Fabric is preselected. If it cannot
   start, greetd's text greeter asks instead.
5. `fabric-session` runs **uwsm**, which starts Hyprland as a systemd user
   session; Hyprland starts the Quickshell shell.

No text shows between the password and the desktop: Plymouth leaves its
last frame when it quits (a drop-in for `plymouth-quit.service`), greetd
sends uwsm's progress output to the journal, and tty1's text cursor is
hidden. At shutdown the mouse pointer is hidden before the splash comes
back (`fabric-pointer-off`, a user service). `sudo fabric-setup` places the
drop-in and the num lock hook and rebuilds the initramfs.

## Useful commands

| Command | What it shows |
|---|---|
| `bootctl status` | The boot loader and its entries |
| `systemd-analyze` / `systemd-analyze blame` | How long the boot took, per unit |
| `journalctl -b` | Everything logged since this boot |
| `cat /proc/cmdline` | The kernel command line |
| `sudo mkinitcpio -P` | Rebuild every initramfs (after editing `/etc/mkinitcpio.conf`) |

Sources: <https://wiki.archlinux.org/title/Arch_boot_process>,
<https://wiki.archlinux.org/title/Systemd-boot>,
<https://wiki.archlinux.org/title/Dm-crypt/Encrypting_an_entire_system>,
<https://wiki.archlinux.org/title/Plymouth>, <https://wiki.archlinux.org/title/Greetd>.
