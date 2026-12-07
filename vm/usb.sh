#!/usr/bin/env bash
# Fabric OS test VM :: plug a disk image into the running VM as a USB stick.
#
#   vm/usb.sh plug [size]   create (if missing) and plug in $DIR/usb.img
#                           (default 2G, sparse); the guest sees a USB disk
#   vm/usb.sh unplug        pull it out again
#
# FABRIC_VM_USB=<file> uses another image, e.g. one stick for two VMs.
#
# Needs the USB controller vm/run.sh adds (qemu-xhci); a VM started before
# that has to be restarted once.
set -euo pipefail

DIR=${FABRIC_VM_DIR:-$HOME/.local/share/fabric-os/vm}
SOCK=$DIR/monitor.sock
IMG=${FABRIC_VM_USB:-$DIR/usb.img}   # FABRIC_VM_USB: one image for several VMs
[[ -S $SOCK ]] || { echo "no monitor socket: is the VM running (vm/run.sh)?" >&2; exit 1; }

mon() { { printf '%s\n' "$@"; sleep 0.3; } | socat - "UNIX-CONNECT:$SOCK" | grep -v -E '^QEMU|^\(qemu\)|^\s*$' || true; }

case ${1:-} in
  plug)
    [[ -f $IMG ]] || truncate -s "${2:-2G}" "$IMG"
    mon "drive_add 0 if=none,id=usbstick,format=raw,file=$IMG" \
        "device_add usb-storage,bus=xhci.0,drive=usbstick,id=usbstick,serial=FABRICTEST,removable=on"
    ;;
  unplug)
    mon "device_del usbstick"
    ;;
  *) sed -n '2,9s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
esac
