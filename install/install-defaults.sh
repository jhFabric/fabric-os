#!/usr/bin/env bash
# Fabric OS :: stage 3 — put the Fabric OS defaults in place.
#
# Runs as the normal user after stage 2. Never overwrites a file that differs
# from the default without keeping a copy (<file>.pre-fabric).
#
#   install/install-defaults.sh
#
# Today: greetd autologin into Hyprland (via uwsm), the Hyprland config, the
# Base16 palette and the shell (bar).
set -euo pipefail

die() { echo "install-defaults: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }
[[ $EUID != 0 ]] || die "run as the normal user; sudo is used where needed"

REPO=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
D=$REPO/defaults

# place <src> <dest> [sudo]: copy, keeping a differing existing file.
place() {
  local src=$1 dest=$2 run=()
  [[ ${3:-} == sudo ]] && run=(sudo)
  if "${run[@]}" test -f "$dest" && ! "${run[@]}" cmp -s "$src" "$dest"; then
    "${run[@]}" cp -a "$dest" "$dest.pre-fabric"
  fi
  "${run[@]}" install -Dm644 "$src" "$dest"
  echo "  $dest"
}

step "greetd: autologin $USER into Hyprland"
tmp=$(mktemp)
sed "s/@USER@/$USER/" "$D/greetd/config.toml" > "$tmp"
place "$tmp" /etc/greetd/config.toml sudo
rm -f "$tmp"
sudo systemctl enable greetd.service
sudo systemctl set-default graphical.target

step "Palette and shell"
place "$D/theme/jhplateau.yaml" "$HOME/.config/fabric/palette.yaml"
# The shell is replaced as a whole: it is code, not user configuration.
rm -rf "$HOME/.config/quickshell/fabric"
mkdir -p "$HOME/.config/quickshell"
cp -r "$REPO/shell" "$HOME/.config/quickshell/fabric"
echo "  $HOME/.config/quickshell/fabric"

step "Hyprland config"
place "$D/hypr/hyprland.lua" "$HOME/.config/hypr/hyprland.lua"

echo
echo "Done. Takes effect at the next boot (or: sudo systemctl restart greetd)."
