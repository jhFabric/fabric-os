# Boot

From power-on to the desktop, a Fabric OS machine goes through:

1. **UEFI firmware** starts the boot loader from the EFI partition.
2. **systemd-boot** shows the boot entries (one per kernel) and loads the
   kernel with its initramfs and command line.
3. **The initramfs** (built by `mkinitcpio`) asks for the disk password when
   the root partition is encrypted with LUKS, unlocks it and mounts `/`.
   Plymouth draws the Fabric splash over this (`quiet splash` on the kernel
   command line).
4. **systemd** starts the services, then **greetd** signs the user in:
   the disk password is the login, so after unlocking the desktop starts
   without a second password. After a logout greetd asks at its text
   greeter.
5. **uwsm** starts Hyprland as a systemd user session; Hyprland starts the
   Quickshell shell.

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
