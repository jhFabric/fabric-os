#!/usr/bin/env bash
# Fabric OS :: stage 2 — install package lists on an installed system.
#
# Runs as the normal user (not root) after stage 1 has booted. Bootstraps the
# AUR helper yay-bin with makepkg if yay is missing, then installs every list
# given, official and AUR packages in one yay transaction.
#
#   install/install-packages.sh packages/core.packages [packages/apps.packages …]
#
# --noconfirm is passed only with --yes (unattended runs, e.g. the test VM).
set -euo pipefail

die() { echo "install-packages: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }

yes=()
if [[ ${1:-} == --yes ]]; then yes=(--noconfirm); shift; fi
(( $# )) || die "give at least one package list"
[[ $EUID != 0 ]] || die "run as the normal user; sudo is used where needed"
for f in "$@"; do [[ -f $f ]] || die "no such list: $f"; done

# Package names: strip comments and blanks.
mapfile -t pkgs < <(sed 's/#.*//' "$@" | tr -d '[:blank:]' | grep -v '^$' | sort -u)
echo "${#pkgs[@]} packages from: $*"

step "Base tools for AUR builds"
sudo pacman -Syu --needed "${yes[@]}" base-devel git

if ! command -v yay >/dev/null; then
  step "Bootstrapping yay-bin from the AUR"
  tmp=$(mktemp -d)
  git clone --depth 1 https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
  (cd "$tmp/yay-bin" && makepkg -si "${yes[@]}")
  rm -rf "$tmp"
fi

step "Installing the package lists"
yay -S --needed "${yes[@]}" --answerdiff None --answerclean None --removemake "${pkgs[@]}"

step "Check"
missing=()
# A group (e.g. texlive) counts as installed when all its members are.
installed() {
  pacman -Qq "$1" >/dev/null 2>&1 && return
  local members
  members=$(pacman -Sgq "$1" 2>/dev/null) && [[ -n $members ]] && pacman -Qq $members >/dev/null 2>&1
}
for p in "${pkgs[@]}"; do installed "$p" || missing+=("$p"); done
if (( ${#missing[@]} )); then
  echo "Not installed: ${missing[*]}" >&2
  exit 1
fi
echo "All ${#pkgs[@]} packages installed."
