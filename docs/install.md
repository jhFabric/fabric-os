# Install, update, remove

## What a machine needs

Arch Linux on x86_64 with a user in the group `wheel`. Another desktop may be
installed and stays as it is: Fabric OS is one more session at its login screen
(ADR 0017). Some features need a particular layout and are left out without it:

| Feature | Needs |
|---|---|
| Boot splash, password prompt for the disk | systemd-boot and the `encrypt` hook |
| Snapshots in the menu | btrfs, snapper with a configuration for `/` |
| Automatic login | an encrypted disk and one user |
| Hibernation | a swapfile or partition the size of the memory |

## From the packages

Everything comes from Arch's repositories and the signed repository `[fabric]`;
nothing is built and nothing comes from the AUR. As root:

```bash
cd "$(mktemp -d)"
for f in repo.asc repo.fingerprint; do curl -fsSLO https://raw.githubusercontent.com/jhFabric/fabric-os/main/share/keys/$f; done
pacman-key --add repo.asc && pacman-key --lsign-key "$(cat repo.fingerprint)"
printf '\n[fabric]\nSigLevel = Required DatabaseRequired\nServer = https://github.com/jhFabric/fabric-os/releases/download/repo\n' >>/etc/pacman.conf
pacman -Syu fabric-os
pacman -S --needed $(jq -r 'to_entries[] | select(.value.tier == "core") | "fabric-plugin-" + .key' /usr/share/fabric/plugin-index.json)
fabric-setup status
fabric-setup
```

- The second `pacman` line installs the core plugins (browser, files, editor …).
  Leave out what you do not want; without any plugin the desktop works, too.
- The packages change no setting of the machine. `fabric-setup` does, in modules:
  `status` shows first what a run would take and what it refuses, and why
  ([host modules](host-modules.md)). `--autologin USER` also signs USER in.
- `fabric-user-init` runs by itself at each user's first Fabric login. It loads Fabric's
  prompt and defaults through one line in `~/.bashrc` (your own lines stay; a link is
  left alone), sets the icon theme unless you chose one, and switches system sounds off.
  On an encrypted disk it creates a keyring without a password, so apps keep sign-ins
  without asking; an existing keyring stays as it is.

Then reboot. Beside another login screen choose the session *Fabric* there.

## From a checkout

`./install.sh` builds the packages from the working tree and runs the setup. It
is for changes that are not published yet; see the README.

## Update

Menu › Update, or `fabric-update`. It renews the packages, the desktop, the shell
and the background services of the running session; a new login is not needed.
Restart the computer for a new kernel, and log in again for a new Hyprland.

What an update may change is fixed in the
[update contract](adr/0003-configuration-layers-and-the-update-contract.md). In short:

- Your files are never rewritten. New defaults arrive where you chose nothing.
- What you removed stays removed. A new core plugin may arrive once.
- What no longer fits your settings is named after the next login and by
  `fabric-config check`; renamed rows, commands and keys are followed.
- `CHANGELOG.md` beside this page names the changes.

A failed download is tried again, twice at most.
Before each update `fabric-update` makes a snapshot where snapper is set up.
A single package goes back with `sudo pacman -U /var/cache/pacman/pkg/NAME`.

## Upgrade notes

Machines from before the host modules (r368): the first `fabric-setup` command
that needs root records what was set up. It changes nothing.

Machines with `fabric-plugin-commands`, `-firewall` or `-crash`: these are part
of `fabric-os` since r384. pacman asks to replace them; answer yes.

## Remove

The steps are in [host modules](host-modules.md#removing-fabric-os).
