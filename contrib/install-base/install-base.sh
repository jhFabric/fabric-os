#!/usr/bin/env bash
# Fabric OS :: stage 1 — a bootable, encrypted plain-Arch base.
#
# Runs as root in the Arch live ISO. It WIPES the whole target disk, so it
# refuses to run anywhere but the live ISO, and only with --wipe-disk.
# (helios keeps Windows on the same NVMe: its reinstall needs a partition-
# preserving mode, which this first version does not have yet.)
#
# Layout, matching helios today:
#   ESP      2 GiB  vfat, label FABRIC_EFI, mounted at /boot (kernels live here)
#   root     rest   LUKS2 → btrfs with @ @home @log @pkg @snapshots @swap, zstd;
#            @ is the default subvolume and / is mounted without subvol=, so
#            `snapper rollback` (which changes the default) takes effect
#   swap     zram (zram-generator) as the swap in use, and /swap/swapfile the
#            size of RAM (priority 0, in @swap, outside every snapshot) for
#            hibernation: `resume` hook, resume= and resume_offset= on the
#            kernel command line
#   boot     systemd-boot (bootctl: NVRAM entry "Linux Boot Manager" and the
#            removable fallback path); entries for linux and linux-lts
#   initrd   mkinitcpio, busybox hooks with `encrypt` (so dropbear/encryptssh
#            remote unlock can be added per machine)
#   snapper  config "root" for /: numbered snapshots only, the last 5 kept
#
# Usage (in the live ISO):
#   DISK=/dev/vda LUKS_PASSPHRASE=… USER_PASSWORD=… ./install-base.sh --wipe-disk
#
# Optional environment, with defaults:
#   FABRIC_HOSTNAME=fabric   FABRIC_USER=jonas   KEYMAP=de   XKBLAYOUT=de
#   TIMEZONE=Europe/Berlin   LANG_DEFAULT=en_US.UTF-8   LC_TIME=de_DE.UTF-8
#   AUTHORIZED_KEY="ssh-ed25519 …"   enables sshd and lets that key in as the user
#   EXTRA_PACKAGES="…"               added to the pacstrap set
set -euo pipefail

die() { echo "install-base: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }

[[ ${1:-} == --wipe-disk ]] || die "this wipes \$DISK completely; pass --wipe-disk to confirm"
[[ $EUID == 0 ]] || die "run as root"
[[ $(cat /etc/hostname 2>/dev/null) == archiso ]] || die "run this from the Arch live ISO only"
[[ -d /sys/firmware/efi ]] || die "boot the live ISO in UEFI mode"

DISK=${DISK:?set DISK, e.g. /dev/vda}
LUKS_PASSPHRASE=${LUKS_PASSPHRASE:?set LUKS_PASSPHRASE}
USER_PASSWORD=${USER_PASSWORD:?set USER_PASSWORD}
FABRIC_HOSTNAME=${FABRIC_HOSTNAME:-fabric}
FABRIC_USER=${FABRIC_USER:-jonas}
KEYMAP=${KEYMAP:-de}
XKBLAYOUT=${XKBLAYOUT:-de}
TIMEZONE=${TIMEZONE:-Europe/Berlin}
LANG_DEFAULT=${LANG_DEFAULT:-en_US.UTF-8}
LC_TIME=${LC_TIME:-de_DE.UTF-8}
AUTHORIZED_KEY=${AUTHORIZED_KEY:-}
EXTRA_PACKAGES=${EXTRA_PACKAGES:-}

[[ -b $DISK ]] || die "$DISK is not a block device"
part() { [[ $DISK == *[0-9] ]] && echo "${DISK}p$1" || echo "${DISK}$1"; }
ESP=$(part 1)
ROOT=$(part 2)

case $(grep -m1 vendor_id /proc/cpuinfo | awk '{print $3}') in
  AuthenticAMD) UCODE=amd-ucode ;;
  GenuineIntel) UCODE=intel-ucode ;;
  *) UCODE="" ;;
esac

PACKAGES=(base linux linux-lts linux-firmware ${UCODE:+"$UCODE"} btrfs-progs cryptsetup efibootmgr
  snapper networkmanager sudo neovim git zram-generator man-db bash-completion)
[[ -n $AUTHORIZED_KEY ]] && PACKAGES+=(openssh)
# shellcheck disable=SC2206
PACKAGES+=($EXTRA_PACKAGES)

step "Partitioning $DISK (everything on it is erased)"
umount -R /mnt 2>/dev/null || true
cryptsetup close root 2>/dev/null || true
wipefs -af "$DISK"
sgdisk --zap-all "$DISK"
sgdisk -n1:0:+2G -t1:ef00 -c1:FABRIC_EFI -n2:0:0 -t2:8309 -c2:FABRIC_ROOT "$DISK"
partprobe "$DISK"; udevadm settle

step "Encrypting the root partition (LUKS2)"
printf '%s' "$LUKS_PASSPHRASE" | cryptsetup luksFormat --type luks2 --batch-mode --key-file - "$ROOT"
printf '%s' "$LUKS_PASSPHRASE" | cryptsetup open --key-file - "$ROOT" root

step "Filesystems and btrfs subvolumes"
mkfs.fat -F32 -n FABRIC_EFI "$ESP"
mkfs.btrfs -f -L fabric_root /dev/mapper/root
mount /dev/mapper/root /mnt
for sv in @ @home @log @pkg @snapshots @swap; do btrfs subvolume create "/mnt/$sv" >/dev/null; done
# / is whatever the default subvolume is: @ now, a snapshot after a rollback.
btrfs subvolume set-default "$(btrfs subvolume list /mnt | awk '$NF == "@" {print $2}')" /mnt
umount /mnt
OPTS=noatime,compress=zstd
mount -o "$OPTS" /dev/mapper/root /mnt
mkdir -p /mnt/{boot,home,var/log,var/cache/pacman/pkg,.snapshots,swap}
mount -o "$OPTS,subvol=@home" /dev/mapper/root /mnt/home
mount -o "$OPTS,subvol=@log" /dev/mapper/root /mnt/var/log
mount -o "$OPTS,subvol=@pkg" /dev/mapper/root /mnt/var/cache/pacman/pkg
mount -o "$OPTS,subvol=@snapshots" /dev/mapper/root /mnt/.snapshots
# Its own subvolume keeps the swapfile out of every snapshot of / (a
# subvolume with an active swapfile cannot be snapshotted). The file itself is
# NOCOW (mkswapfile), so btrfs never compresses it.
mount -o "$OPTS,subvol=@swap" /dev/mapper/root /mnt/swap
mount -o fmask=0077,dmask=0077 "$ESP" /mnt/boot

step "Swapfile for hibernation (the size of RAM)"
# The live ISO runs on the machine being installed, so its RAM is the target's.
chattr +C /mnt/swap
btrfs filesystem mkswapfile --size "$(awk '/MemTotal/ {print $2}' /proc/meminfo)k" /mnt/swap/swapfile >/dev/null
chmod 600 /mnt/swap/swapfile
RESUME_OFFSET=$(btrfs inspect-internal map-swapfile -r /mnt/swap/swapfile)

step "Installing packages: ${PACKAGES[*]}"
pacstrap -K /mnt "${PACKAGES[@]}"
genfstab -U /mnt >> /mnt/etc/fstab
# genfstab names the subvolume / was mounted from; drop it so / follows the
# default subvolume.
awk 'BEGIN { OFS = "\t" }
     $2 == "/" && $3 == "btrfs" {
       n = split($4, o, ","); out = ""
       for (i = 1; i <= n; i++) if (o[i] !~ /^subvol(id)?=/) out = out (out ? "," : "") o[i]
       $4 = out }
     { print }' /mnt/etc/fstab > /mnt/etc/fstab.new && mv /mnt/etc/fstab.new /mnt/etc/fstab
# Priority 0: zram (100) is used first; the swapfile is there for hibernation.
printf '\n# Swapfile for hibernation\n/swap/swapfile\tnone\tswap\tdefaults,pri=0\t0 0\n' >> /mnt/etc/fstab

ROOT_UUID=$(blkid -s UUID -o value "$ROOT")

step "System configuration"
# [multilib]: 32-bit libraries for Steam and Proton (lib32-*), as on helios and
# venus under Omarchy.
sed -i '/^#\[multilib\]/,/^#Include/ s/^#//' /mnt/etc/pacman.conf
ln -sf "/usr/share/zoneinfo/$TIMEZONE" /mnt/etc/localtime
arch-chroot /mnt hwclock --systohc
sed -i -e "s/^#\(${LANG_DEFAULT} UTF-8\)/\1/" -e "s/^#\(${LC_TIME} UTF-8\)/\1/" /mnt/etc/locale.gen
arch-chroot /mnt locale-gen >/dev/null
printf 'LANG=%s\nLC_TIME=%s\n' "$LANG_DEFAULT" "$LC_TIME" > /mnt/etc/locale.conf
printf 'KEYMAP=%s\nXKBLAYOUT=%s\n' "$KEYMAP" "$XKBLAYOUT" > /mnt/etc/vconsole.conf
echo "$FABRIC_HOSTNAME" > /mnt/etc/hostname
printf '[zram0]\nzram-size = ram / 2\ncompression-algorithm = zstd\n' > /mnt/etc/systemd/zram-generator.conf

step "Initramfs (busybox hooks with encrypt and resume)"
cat > /mnt/etc/mkinitcpio.conf.d/fabric.conf <<'EOF'
# Fabric OS: busybox initramfs, LUKS unlocked by the encrypt hook, so a machine
# can swap it for netconf + dropbear + encryptssh (remote unlock). resume comes
# after encrypt: the hibernation image is in the swapfile on the LUKS root.
HOOKS=(base udev autodetect microcode modconf kms keyboard keymap consolefont block encrypt resume filesystems fsck)
EOF
arch-chroot /mnt mkinitcpio -P

step "Snapper (config root for /)"
# create-config makes /.snapshots a subvolume inside /; Fabric keeps the
# snapshots in @snapshots instead, so they survive a rollback of /.
umount /mnt/.snapshots && rmdir /mnt/.snapshots
arch-chroot /mnt snapper --no-dbus -c root create-config /
btrfs subvolume delete /mnt/.snapshots >/dev/null
mkdir /mnt/.snapshots
mount -o "$OPTS,subvol=@snapshots" /dev/mapper/root /mnt/.snapshots
chmod 750 /mnt/.snapshots
sed -i -e 's/^TIMELINE_CREATE=.*/TIMELINE_CREATE="no"/' \
       -e 's/^NUMBER_MIN_AGE=.*/NUMBER_MIN_AGE="0"/' \
       -e 's/^NUMBER_LIMIT=.*/NUMBER_LIMIT="5"/' \
       -e 's/^NUMBER_LIMIT_IMPORTANT=.*/NUMBER_LIMIT_IMPORTANT="5"/' /mnt/etc/snapper/configs/root
arch-chroot /mnt systemctl enable snapper-cleanup.timer >/dev/null

step "systemd-boot"
# No rootflags=subvol=: / is the default subvolume (see above).
CMDLINE="cryptdevice=UUID=$ROOT_UUID:root root=/dev/mapper/root rootfstype=btrfs rw resume=/dev/mapper/root resume_offset=$RESUME_OFFSET"
# From the live system, not the chroot: inside arch-chroot bootctl skips the
# EFI variables, and with --variables=yes it cannot see the partition and
# writes an entry with a zeroed device path (both seen 2026-12-07, systemd
# 262). systemd-boot-update.service brings the binary up to the installed
# systemd's version on boot.
bootctl --esp-path=/mnt/boot install
printf '%s\n' 'default fabric.conf' 'timeout 3' 'editor no' > /mnt/boot/loader/loader.conf
printf '%s\n' 'title   Fabric OS' 'linux   /vmlinuz-linux' 'initrd  /initramfs-linux.img' \
  "options $CMDLINE" > /mnt/boot/loader/entries/fabric.conf
# The second kernel is the way back when an update breaks the first.
printf '%s\n' 'title   Fabric OS (LTS kernel)' 'linux   /vmlinuz-linux-lts' 'initrd  /initramfs-linux-lts.img' \
  "options $CMDLINE" > /mnt/boot/loader/entries/fabric-lts.conf
arch-chroot /mnt systemctl enable systemd-boot-update.service >/dev/null

step "User $FABRIC_USER"
arch-chroot /mnt useradd -m -G wheel -s /bin/bash "$FABRIC_USER"
printf '%s:%s\n' "$FABRIC_USER" "$USER_PASSWORD" | arch-chroot /mnt chpasswd
printf '%%wheel ALL=(ALL:ALL) ALL\n' > /mnt/etc/sudoers.d/10-wheel
chmod 440 /mnt/etc/sudoers.d/10-wheel
passwd -R /mnt -l root >/dev/null

if [[ -n $AUTHORIZED_KEY ]]; then
  install -d -m700 -o 1000 -g 1000 "/mnt/home/$FABRIC_USER/.ssh"
  echo "$AUTHORIZED_KEY" > "/mnt/home/$FABRIC_USER/.ssh/authorized_keys"
  chown 1000:1000 "/mnt/home/$FABRIC_USER/.ssh/authorized_keys"
  chmod 600 "/mnt/home/$FABRIC_USER/.ssh/authorized_keys"
  arch-chroot /mnt systemctl enable sshd >/dev/null
fi
arch-chroot /mnt systemctl enable NetworkManager systemd-timesyncd >/dev/null

step "Done"
sync
echo "Installed. Power off with 'poweroff', then boot without the ISO."
