#!/usr/bin/env bash
# Fabric OS test VM :: download and verify the current Arch ISO, create the
# VM disk and its own UEFI variable store. Safe to re-run: nothing that exists
# is overwritten unless --fresh-disk is given.
#
#   vm/create.sh                 ISO (if missing or outdated) + disk + UEFI vars
#   vm/create.sh --fresh-disk    also replace the disk with an empty one
#
# Everything lives in $FABRIC_VM_DIR (default ~/.local/share/fabric-os/vm),
# never in the repository.
set -euo pipefail

DIR=${FABRIC_VM_DIR:-$HOME/.local/share/fabric-os/vm}
MIRROR=${FABRIC_ARCH_MIRROR:-https://geo.mirror.pkgbuild.com/iso/latest}
DISK_SIZE=${FABRIC_VM_DISK_SIZE:-60G}
OVMF_VARS_TEMPLATE=/usr/share/edk2/x64/OVMF_VARS.4m.fd

fresh=0
[[ ${1:-} == --fresh-disk ]] && fresh=1

command -v qemu-img >/dev/null || { echo "qemu-img missing: install qemu-desktop" >&2; exit 1; }
[[ -f $OVMF_VARS_TEMPLATE ]] || { echo "$OVMF_VARS_TEMPLATE missing: install edk2-ovmf" >&2; exit 1; }
mkdir -p "$DIR"
cd "$DIR"

# --- ISO: fetch the checksum list first, download only when it changed -------
curl -fsSL "$MIRROR/sha256sums.txt" -o sha256sums.txt.new
expected=$(awk '$2 == "archlinux-x86_64.iso" {print $1}' sha256sums.txt.new)
[[ -n $expected ]] || { echo "no archlinux-x86_64.iso in $MIRROR/sha256sums.txt" >&2; exit 1; }
if [[ -f archlinux-x86_64.iso ]] && echo "$expected  archlinux-x86_64.iso" | sha256sum -c --quiet 2>/dev/null; then
  echo "ISO is current."
else
  echo "Downloading the Arch ISO from $MIRROR"
  curl -fL --progress-bar "$MIRROR/archlinux-x86_64.iso" -o archlinux-x86_64.iso.part
  echo "$expected  archlinux-x86_64.iso.part" | sha256sum -c --quiet
  mv archlinux-x86_64.iso.part archlinux-x86_64.iso
  echo "ISO verified."
fi
mv sha256sums.txt.new sha256sums.txt

# --- Disk and UEFI variables ----------------------------------------------------
if [[ ! -f disk.qcow2 || $fresh == 1 ]]; then
  rm -f disk.qcow2 OVMF_VARS.fd
  qemu-img create -q -f qcow2 disk.qcow2 "$DISK_SIZE"
  echo "Created disk.qcow2 ($DISK_SIZE, grows on use)."
fi
[[ -f OVMF_VARS.fd ]] || cp "$OVMF_VARS_TEMPLATE" OVMF_VARS.fd

echo "Ready in $DIR. Boot the installer with: vm/run.sh --iso"
