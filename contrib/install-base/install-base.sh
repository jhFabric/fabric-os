#!/usr/bin/env bash
# Fabric OS :: stage 1 — a bootable, encrypted plain-Arch base.
#
# Runs as root in the Arch live ISO, and refuses to run anywhere else. Two
# modes:
#   --wipe-disk        WIPES the whole of $DISK and partitions it anew
#   --keep-partitions  keeps the partition table (a disk shared with Windows):
#                      formats only the partitions named in ESP= and ROOT=,
#                      after you type ROOT's name to confirm; every other
#                      partition stays untouched. Boot entries left in NVRAM
#                      for the old system on that ESP are removed.
#
# Layout:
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
#   ESP=/dev/nvme0n1p4 ROOT=/dev/nvme0n1p5 ./install-base.sh --keep-partitions
# LUKS_PASSPHRASE and USER_PASSWORD are asked for (twice, hidden) when unset.
#
# Optional environment, with defaults:
#   FABRIC_HOSTNAME=fabric   KEYMAP=de   XKBLAYOUT=de
#   FABRIC_USER=…                    the login name; asked for when unset
#   TIMEZONE=Europe/Berlin   LANG_DEFAULT=en_US.UTF-8   LC_TIME=de_DE.UTF-8
#   AUTHORIZED_KEY="ssh-ed25519 …"   enables sshd and lets that key in as the user
#   EXTRA_PACKAGES="…"               added to the pacstrap set
set -euo pipefail

die() { echo "install-base: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }

MODE=${1:-}
[[ $MODE == --wipe-disk || $MODE == --keep-partitions ]] ||
  die "pass --wipe-disk (erases \$DISK completely) or --keep-partitions (formats only \$ESP and \$ROOT)"
[[ $EUID == 0 ]] || die "run as root"
[[ $(cat /etc/hostname 2>/dev/null) == archiso ]] || die "run this from the Arch live ISO only"
[[ -d /sys/firmware/efi ]] || die "boot the live ISO in UEFI mode"

ask_secret() {  # ask_secret VAR "prompt": read twice, hidden, unless VAR is set
  local a b
  [[ -n ${!1:-} ]] && return
  while :; do
    read -rsp "$2: " a; echo
    read -rsp "$2 (again): " b; echo
    [[ -n $a && $a == "$b" ]] && break
    echo "Empty or not the same, once more."
  done
  printf -v "$1" '%s' "$a"
}
FABRIC_HOSTNAME=${FABRIC_HOSTNAME:-fabric}
FABRIC_USER=${FABRIC_USER:-}
KEYMAP=${KEYMAP:-de}
XKBLAYOUT=${XKBLAYOUT:-de}
TIMEZONE=${TIMEZONE:-Europe/Berlin}
LANG_DEFAULT=${LANG_DEFAULT:-en_US.UTF-8}
LC_TIME=${LC_TIME:-de_DE.UTF-8}
AUTHORIZED_KEY=${AUTHORIZED_KEY:-}
EXTRA_PACKAGES=${EXTRA_PACKAGES:-}

if [[ $MODE == --wipe-disk ]]; then
  DISK=${DISK:?set DISK, e.g. /dev/vda}
  [[ -b $DISK ]] || die "$DISK is not a block device"
  part() { [[ $DISK == *[0-9] ]] && echo "${DISK}p$1" || echo "${DISK}$1"; }
  ESP=$(part 1)
  ROOT=$(part 2)
else
  ESP=${ESP:?set ESP, e.g. /dev/nvme0n1p4}
  ROOT=${ROOT:?set ROOT, e.g. /dev/nvme0n1p5}
  for p in "$ESP" "$ROOT"; do
    [[ $(lsblk -dno TYPE "$p" 2>/dev/null) == part ]] || die "$p is not a partition"
    ! findmnt -S "$p" >/dev/null || die "$p is mounted"
  done
  [[ $ESP != "$ROOT" ]] || die "ESP and ROOT are the same partition"
  DISK=/dev/$(lsblk -dno PKNAME "$ROOT")
  [[ /dev/$(lsblk -dno PKNAME "$ESP") == "$DISK" ]] || die "ESP and ROOT are not on the same disk"
  # The ESP's GPT identity survives mkfs: its boot entries are found by it.
  ESP_PARTUUID=$(lsblk -dno PARTUUID "$ESP")
  echo; lsblk -o NAME,SIZE,FSTYPE,PARTLABEL,LABEL "$DISK"; echo
  echo "Formats ESP $ESP (vfat) and ROOT $ROOT (LUKS2 + btrfs); every other partition stays."
  read -rp "Type the ROOT partition ($ROOT) to go on: " confirm
  [[ $confirm == "$ROOT" ]] || die "not confirmed, nothing changed"
fi
while [[ ! $FABRIC_USER =~ ^[a-z_][a-z0-9_-]{0,31}$ ]]; do
  read -rp "Login name for the new system (lowercase, e.g. alex): " FABRIC_USER
done
ask_secret LUKS_PASSPHRASE "LUKS passphrase for $ROOT"
ask_secret USER_PASSWORD "Password for $FABRIC_USER"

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

umount -R /mnt 2>/dev/null || true
cryptsetup close root 2>/dev/null || true
if [[ $MODE == --wipe-disk ]]; then
  step "Partitioning $DISK (everything on it is erased)"
  wipefs -af "$DISK"
  sgdisk --zap-all "$DISK"
  sgdisk -n1:0:+2G -t1:ef00 -c1:FABRIC_EFI -n2:0:0 -t2:8309 -c2:FABRIC_ROOT "$DISK"
else
  step "Reusing $ESP and $ROOT on $DISK (the partition table stays)"
  pnum() { cat "/sys/class/block/${1#/dev/}/partition"; }
  # Only the names and the type codes of these two entries change.
  sgdisk -t"$(pnum "$ESP")":ef00 -c"$(pnum "$ESP")":FABRIC_EFI \
         -t"$(pnum "$ROOT")":8309 -c"$(pnum "$ROOT")":FABRIC_ROOT "$DISK"
  wipefs -af "$ESP"
  wipefs -af "$ROOT"
fi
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
# [multilib]: 32-bit libraries for Steam and Proton (lib32-*).
sed -i '/^#\[multilib\]/,/^#Include/ s/^#//' /mnt/etc/pacman.conf
# pacstrap synced only core and extra: without this, the first pacman -S on
# the new system fails with "could not find database" for multilib.
arch-chroot /mnt pacman -Sy >/dev/null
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
# writes an entry with a zeroed device path (both seen with systemd
# 262). systemd-boot-update.service brings the binary up to the installed
# systemd's version on boot.
bootctl --esp-path=/mnt/boot install
if [[ $MODE == --keep-partitions && -n $ESP_PARTUUID ]]; then
  # The old system's entries on this ESP point at files that are gone now.
  efibootmgr | grep -i "$ESP_PARTUUID" | grep -v 'Linux Boot Manager' |
    sed -n 's/^Boot\([0-9A-Fa-f]\{4\}\).*/\1/p' | while read -r n; do
      efibootmgr -q -b "$n" -B && echo "  removed the stale boot entry Boot$n"
    done || true
fi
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
