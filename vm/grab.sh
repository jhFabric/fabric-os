#!/usr/bin/env bash
# Fabric OS test VM :: screenshot of the VM's screen, taken with grim inside
# the guest (QEMU's own screendump has no surface under virgl).
#
#   vm/grab.sh <out.png> [command run in the session first]
set -euo pipefail
out=${1:?output png}; cmd=${2:-}
ssh -l "${FABRIC_VM_USER:-$USER}" fabric-vm "
  export XDG_RUNTIME_DIR=/run/user/\$(id -u) WAYLAND_DISPLAY=wayland-1 LANG=C.UTF-8
  export HYPRLAND_INSTANCE_SIGNATURE=\$(ls -t \"\$XDG_RUNTIME_DIR/hypr/\" | head -1)
  ${cmd:+$cmd >/dev/null 2>&1; sleep 1.2}
  grim /tmp/fabric-grab.png && cat /tmp/fabric-grab.png" > "$out"
