# ADR 0008 — Secure Boot with own keys, as an opt-in

Status: rejected (2026-12-16) — never implemented

Jonas decided against it: Secure Boot only guards against someone who
changes the unencrypted boot partition to catch the LUKS passphrase, and
without a firmware password, which is not wanted either, that person can
switch it off. The TPM2 unlocking that would have built on it is dropped with
it. That evil-maid risk is accepted. The design below is kept as it was
proposed.

## Context

Fabric OS boots systemd-boot with classic entries
(`/boot/loader/entries/fabric*.conf`): kernel, initramfs and command line
are separate, unsigned files on the ESP. LUKS protects the data at rest,
but anyone with the machine for a few minutes can replace the initramfs and
catch the passphrase at the next boot (an evil-maid attack). Secure Boot
closes that only when everything the firmware starts is signed, and the
initramfs and the command line are part of that.

Not every machine can take part: Secure Boot needs UEFI, firmware that lets
the owner enrol keys (setup mode), and, on machines with a discrete GPU or
other option ROMs, the Microsoft keys kept, or the screen stays dark. A dual
boot with Windows needs the Microsoft keys as well.

## Decision

**Opt-in, as a `fabric-security` option** (`fabric-security secureboot`,
Menu › Setup › Security), not a `fabric-setup` default and not part of an
update. Like TPM2 unlocking, it depends on the hardware and needs the user
at the firmware once.

**The boot chain:**

1. **Unified kernel images (UKIs).** mkinitcpio builds one signed EFI file
   per kernel (`/boot/EFI/Linux/arch-linux.efi`, `arch-linux-lts.efi`) that
   holds the kernel, the microcode, the initramfs and the command line.
   The command line moves from the loader entries to `/etc/kernel/cmdline`.
   The presets (`/etc/mkinitcpio.d/linux*.preset`) get `default_uki=` in
   place of `default_image=`. systemd-boot lists UKIs by itself; the classic
   `fabric*.conf` entries are moved aside (`.pre-fabric`), because an
   unsigned kernel would no longer start. With Secure Boot on, systemd-boot
   ignores command-line edits for UKIs (`editor no` stays as well).
2. **Own keys with `sbctl`** (an `optdepends`): `sbctl create-keys`, then
   `sbctl enroll-keys --microsoft`. The Microsoft keys are kept on every
   machine: option ROMs (GPUs, network cards), firmware capsules and
   Windows need them.
3. **Signing what the firmware starts:** the UKIs, systemd-boot
   (`sbctl sign -s -o …/systemd-bootx64.efi.signed …/systemd-bootx64.efi`,
   which `bootctl install` and `systemd-boot-update.service` prefer) and
   fwupd's EFI helper (firmware updates through `fabric-firmware`). `sbctl`
   remembers them (`-s`); its pacman hook and its mkinitcpio post hook
   re-sign after every update and every `mkinitcpio -P`, including the one
   `fabric-plymouth-theme` runs.
4. **Proof before the switch:** `sbctl verify` lists every file on the ESP
   as signed before the user reboots. After the enrolment the firmware
   leaves setup mode and enforces Secure Boot; `sbctl status` and
   `bootctl status` show it on.

**Preconditions the command checks, and refuses without:** UEFI boot,
systemd-boot as the loader, firmware in setup mode (otherwise it explains
how to get there and stops), both kernels' UKIs built and signed before any
entry is moved.

**Way back:** switching Secure Boot off in the firmware boots the UKIs
unchanged; the moved `.pre-fabric` entries and presets can be restored by
`fabric-security secureboot off`, which leaves the enrolled keys alone.

**`fabric-setup`** learns that the command line can live in
`/etc/kernel/cmdline`: its "quiet splash" step edits that file when it
exists, instead of loader entries.

## Consequences

- An initramfs or command line changed by someone else no longer boots;
  the LUKS passphrase is only typed into code the owner signed.
- Every kernel, systemd and fwupd update is signed by hooks; a failed
  signature shows in `sbctl verify`, which `fabric-doctor` should run when
  Secure Boot is on.
- Remote unlocking over dropbear in a busybox initramfs keeps working: the
  initramfs is inside the UKI.
- **TPM2 unlocking is a separate opt-in after this one** and needs a
  systemd-based initramfs (`sd-encrypt`). That does not fit the busybox
  `encrypt` hook that `mkinitcpio-dropbear`/`encryptssh` need, so a machine
  with remote unlocking keeps the passphrase-only unlock unless its remote
  unlocking moves to a systemd initramfs first.
- Testable in the VM: OVMF's Secure Boot firmware
  (`OVMF_CODE.secboot.4m.fd`, which needs `-machine q35,smm=on` and
  `-global driver=cfi.pflash01,property=secure,value=on`) with the empty
  `OVMF_VARS.4m.fd` starts in setup mode.
