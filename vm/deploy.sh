#!/usr/bin/env bash
# Fabric OS test VM :: build fabric-os and its plugin packages from the
# working tree, install them all in the running VM, refresh the VM user and
# restart the shell.
# Prints Hyprland's config errors and the shell's warnings.
#
#   vm/deploy.sh
#
# The VM gets exactly what ships: the packages (pacman -U), then
# fabric-user-init. Its dependencies must already be installed there
# (./install.sh in the VM once). Needs `ssh fabric-vm` (see vm/run.sh for the
# port and key). On a VM without passwordless sudo, FABRIC_VM_PASSWORD gives
# the VM user's password.
set -euo pipefail
cd "$(dirname "$0")/.."
build=$(mktemp -d)
trap 'rm -rf "$build"; git checkout -q -- pkg/fabric-os/PKGBUILD 2>/dev/null || true' EXIT
(cd pkg/fabric-os && BUILDDIR=$build PKGDEST=$build SRCDEST=$build makepkg -d -f >/dev/null)
pkgs=("$build"/fabric-*.pkg.tar.zst)
for p in "${pkgs[@]}"; do echo "built $(basename "$p")"; done
pw=$(printf %q "${FABRIC_VM_PASSWORD:-}")
ssh -l "${FABRIC_VM_USER:-$USER}" fabric-vm 'rm -rf /tmp/fabric-pkgs && mkdir /tmp/fabric-pkgs'
scp -q "${pkgs[@]}" "${FABRIC_VM_USER:-$USER}@fabric-vm:/tmp/fabric-pkgs/"
ssh -l "${FABRIC_VM_USER:-$USER}" fabric-vm "PW=$pw"'
  set -e
  if [ -n "$PW" ]; then printf "%s\n" "$PW" | sudo -S -p "" pacman -U --noconfirm /tmp/fabric-pkgs/*.pkg.tar.zst >/dev/null
  else sudo pacman -U --noconfirm /tmp/fabric-pkgs/*.pkg.tar.zst >/dev/null; fi
  fabric-user-init
  export XDG_RUNTIME_DIR=/run/user/$(id -u) WAYLAND_DISPLAY=wayland-1
  export HYPRLAND_INSTANCE_SIGNATURE=$(ls -t "$XDG_RUNTIME_DIR/hypr/" | head -1)
  hyprctl reload >/dev/null; sleep 1
  errors=$(hyprctl configerrors | tr -d "\n")
  [ -z "$errors" ] || echo "hyprland config errors: $errors"
  pkill -x qs || true; sleep 0.5
  hyprctl dispatch "hl.dsp.exec_cmd(\"uwsm app -- qs -c fabric\")" >/dev/null
  sleep 2.5
  qs -c fabric log 2>/dev/null | grep -E "WARN|ERROR|Configuration Loaded" | grep -v org.bluez | tail -8 || true'
