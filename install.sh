#!/usr/bin/env bash
#
# Fabric OS installer — on an installed Arch Linux (archinstall or by hand).
#
#   git clone https://github.com/jhFabric/fabric-os && cd fabric-os
#   ./install.sh               install Fabric OS, set up the system and this user
#   ./install.sh --update      rebuild and install the package, refresh this user;
#                              no system setup (after `git pull`)
#
# Options:
#   --autologin / --no-autologin   sign this user in after boot (default: only
#                                  when the root file system is encrypted, so
#                                  the disk password is the login)
#   --yes                          no questions from pacman and yay
#
# Steps: the AUR helper yay (bootstrapped from the AUR when missing), the
# fabric-os package (pkg/fabric-os, built from this checkout), then
# `sudo fabric-setup` and `fabric-user-init`. Nothing here touches files a
# user wrote; what a step replaces is kept as <file>.pre-fabric.
set -euo pipefail

die() { echo "install.sh: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }

REPO=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
update=0 yes=() autologin=auto
for a in "$@"; do
  case $a in
    --update) update=1 ;;
    --autologin) autologin=yes ;;
    --no-autologin) autologin=no ;;
    --yes) yes=(--noconfirm) ;;
    -h|--help) sed -n '3,19p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown option $a" ;;
  esac
done
[[ -f /etc/arch-release ]] || die "Fabric OS runs on Arch Linux only"
(( EUID != 0 )) || die "run as your normal user; sudo is used where needed"
command -v sudo >/dev/null || die "sudo is missing (pacman -S sudo, and put your user in wheel)"

step "AUR helper (yay)"
if command -v yay >/dev/null; then
  echo "  $(yay -V | head -1)"
else
  sudo pacman -S --needed "${yes[@]}" base-devel git
  tmp=$(mktemp -d)
  git clone --depth 1 https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
  (cd "$tmp/yay-bin" && makepkg -si "${yes[@]}")
fi

step "Files from an install before v0.1 (/usr/local)"
# Fabric OS used to copy itself into /usr/local, which pacman does not know
# and which comes first in PATH, so those copies would hide the package's.
# Only files no package owns are removed; the sudoers and logind files go
# first because the package now ships them itself.
legacy=(/usr/local/share/fabric /usr/local/share/doc/fabric-os
        /usr/local/share/applications/fabric-claude.desktop
        /usr/local/share/icons/hicolor/scalable/apps/fabric-claude.svg
        /etc/sudoers.d/20-fabric-snapshots /etc/sudoers.d/21-fabric-plymouth-theme
        /etc/systemd/logind.conf.d/10-fabric-power-key.conf
        /etc/systemd/logind.conf.d/20-fabric-lid-on-power.conf)
for f in /usr/local/bin/fabric-*; do [[ -e $f ]] && legacy+=("$f"); done
found=0
for f in "${legacy[@]}"; do
  sudo test -e "$f" || continue
  pacman -Qqo "$f" >/dev/null 2>&1 && continue
  sudo rm -rf -- "$f" && echo "  removed $f" && found=1
done
(( found )) || echo "  none"

step "The fabric-os package"
# makepkg's work folders and the built package go to a temporary folder, so
# the checkout stays clean. The package holds the working tree as it is.
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
(cd "$REPO/pkg/fabric-os" &&
  BUILDDIR=$build PKGDEST=$build SRCDEST=$build \
  yay -Bi "${yes[@]}" --answerdiff None --answerclean None --removemake .)
# makepkg writes the computed version back into the PKGBUILD: undo that.
git -C "$REPO" checkout -q -- pkg/fabric-os/PKGBUILD 2>/dev/null || true

if (( ! update )); then
  if [[ $autologin == auto ]]; then
    src=$(findmnt -no SOURCE / | sed 's/\[.*//')
    [[ $(lsblk -no TYPE "$src" 2>/dev/null | head -1) == crypt ]] && autologin=yes || autologin=no
  fi
  args=()
  [[ $autologin == yes ]] && args=(--autologin "$USER")
  step "System setup (sudo fabric-setup ${args[*]})"
  sudo fabric-setup "${args[@]}"
fi

step "This user (fabric-user-init)"
fabric-user-init

# Arch's quickshell sometimes lags behind a Qt update; a fresh install meets
# that at once (fabric-update handles it from then on).
if ! fabric-quickshell-rebuild --check >/dev/null 2>&1; then
  step "Quickshell rebuild for the installed Qt"
  fabric-quickshell-rebuild || echo "  rebuild failed: run fabric-quickshell-rebuild later" >&2
fi

# A shell already running in this session is restarted from the new files.
if [[ -n ${WAYLAND_DISPLAY:-} ]] && pgrep -f 'qs -c fabric$' >/dev/null; then
  # SIGTERM, not `qs kill`: an IPC quit tears the shell down object by object,
  # and Quickshell 0.3 can crash in that teardown (a crash dialog for a shell
  # that was about to exit anyway). Wait until it is gone before starting.
  pkill -f '^(/usr/bin/)?qs -c fabric$' || true
  for _ in {1..20}; do pgrep -f '^(/usr/bin/)?qs -c fabric$' >/dev/null || break; sleep 0.1; done
  setsid uwsm app -- qs -c fabric >/dev/null 2>&1 &
  hyprctl reload >/dev/null 2>&1 || true
  echo "  shell restarted, Hyprland reloaded"
fi

echo
if (( update )); then echo "Fabric OS updated."
else echo "Fabric OS is installed. Reboot to start it."
fi
