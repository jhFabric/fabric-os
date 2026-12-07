#!/usr/bin/env bash
# Fabric OS test VM :: copy the working tree's shell, bin and Hyprland config
# into the running VM and restart the shell. Prints the shell's warnings.
#
#   vm/deploy.sh            shell + bin + defaults/hypr/hyprland.lua
#
# Needs `ssh fabric-vm` (see vm/run.sh for the port and key). On a VM
# without passwordless sudo, FABRIC_VM_PASSWORD gives the VM user's password.
set -euo pipefail
cd "$(dirname "$0")/.."
pw=$(printf %q "${FABRIC_VM_PASSWORD:-}")
tar cf - shell bin defaults | ssh -l "${FABRIC_VM_USER:-$USER}" fabric-vm "PW=$pw"'
  set -e
  mkdir -p ~/fabric-os && cd ~/fabric-os && tar xf -
  mkdir -p ~/.config/quickshell/fabric
  cp -r shell/. ~/.config/quickshell/fabric/
  if [ -n "$PW" ]; then printf "%s\n" "$PW" | sudo -S -p "" install -m755 -t /usr/local/bin bin/fabric-*
  else sudo install -m755 -t /usr/local/bin bin/fabric-*; fi
  cp defaults/hypr/hyprland.lua ~/.config/hypr/hyprland.lua      # in place
  export XDG_RUNTIME_DIR=/run/user/$(id -u) WAYLAND_DISPLAY=wayland-1
  export HYPRLAND_INSTANCE_SIGNATURE=$(ls -t "$XDG_RUNTIME_DIR/hypr/" | head -1)
  sleep 1
  errors=$(hyprctl configerrors | tr -d "\n")
  [ -z "$errors" ] || echo "hyprland config errors: $errors"
  pkill -x qs || true; sleep 0.5
  hyprctl dispatch "hl.dsp.exec_cmd(\"uwsm app -- qs -c fabric\")" >/dev/null
  sleep 2.5
  qs -c fabric log 2>/dev/null | grep -E "WARN|ERROR|Configuration Loaded" | grep -v org.bluez | tail -8 || true'
