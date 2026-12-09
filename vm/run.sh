#!/usr/bin/env bash
# shellcheck disable=SC2054  # qemu options are comma lists
# Fabric OS test VM :: boot it under KVM with UEFI, like a real machine.
#
#   vm/run.sh            boot from the VM disk
#   vm/run.sh --iso      boot the Arch installer ISO (disk attached)
#   vm/run.sh --no-gl    no virgl 3D acceleration (if the GL display fails)
#
# SSH into the VM: ssh -p 2222 <user>@localhost   (port 2222 -> guest 22)
# Drive the screen from outside: vm/ctl.sh (monitor socket in the VM dir).
# The VM gets 4 cores and 8 GiB by default; FABRIC_VM_CPUS / FABRIC_VM_MEM.
set -euo pipefail

DIR=${FABRIC_VM_DIR:-$HOME/.local/share/fabric-os/vm}
CPUS=${FABRIC_VM_CPUS:-4}
MEM=${FABRIC_VM_MEM:-8G}
OVMF_CODE=/usr/share/edk2/x64/OVMF_CODE.4m.fd

iso=0 gl=1
for arg in "$@"; do
  case $arg in
    --iso) iso=1 ;;
    --no-gl) gl=0 ;;
    *) sed -n '2,10s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
  esac
done

[[ -f $DIR/disk.qcow2 && -f $DIR/OVMF_VARS.fd ]] || { echo "run vm/create.sh first" >&2; exit 1; }

args=(
  -name fabric-os-test
  -enable-kvm -machine q35 -cpu host -smp "$CPUS" -m "$MEM"
  -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE"
  -drive if=pflash,format=raw,file="$DIR/OVMF_VARS.fd"
  -drive file="$DIR/disk.qcow2",if=virtio,format=qcow2,discard=unmap
  -nic user,model=virtio-net-pci,hostfwd=tcp::2222-:22
  -device virtio-tablet -device virtio-keyboard
  # USB controller: vm/usb.sh plugs a disk image in as a USB stick.
  -device qemu-xhci,id=xhci
  -audiodev pipewire,id=snd -device ich9-intel-hda -device hda-duplex,audiodev=snd
  # QEMU monitor for vm/ctl.sh: type text, send keys, take screenshots.
  -monitor unix:"$DIR/monitor.sock",server,nowait
)
# Hyprland needs a GPU: virgl gives the guest OpenGL through the host.
if (( gl )); then
  args+=(-device virtio-vga-gl -display gtk,gl=on)
else
  args+=(-device virtio-vga -display gtk)
fi
if (( iso )); then
  [[ -f $DIR/archlinux-x86_64.iso ]] || { echo "no ISO: run vm/create.sh" >&2; exit 1; }
  # bootindex, not -boot order=d: OVMF puts saved NVRAM entries (an installed
  # system's "Linux Boot Manager") before -boot order, but not before bootindex.
  args+=(-drive "file=$DIR/archlinux-x86_64.iso,media=cdrom,if=none,id=iso,readonly=on"
         -device ide-cd,drive=iso,bootindex=0)
fi

exec qemu-system-x86_64 "${args[@]}"
