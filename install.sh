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
#   --plugins LIST                 Fabric's plugins: ids ("weather,claude"), "all"
#                                  or "none" set the list, plugins left out are
#                                  removed; "+id" adds, "-id" removes. Default:
#                                  all on a first install, else the ones
#                                  installed (a removed one stays removed)
#   --yes                          no questions from pacman and yay
#
# Steps: the AUR helper yay (bootstrapped from the AUR when missing), the
# packages fabric-os and fabric-plugin-<id> (pkg/fabric-os, built from this
# checkout), then `sudo fabric-setup` and `fabric-user-init`. Nothing here
# touches files a user wrote; what a step replaces is kept as <file>.pre-fabric.
set -euo pipefail

die() { echo "install.sh: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }

REPO=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
update=0 yes=() autologin=auto plugins=""
args=("$@")
for ((i = 0; i < ${#args[@]}; i++)); do
  a=${args[i]}
  case $a in
    --plugins) plugins=${args[i + 1]:-}; ((++i)); [[ -n $plugins ]] || die "--plugins needs a list" ;;
    --plugins=*) plugins=${a#--plugins=} ;;
    --update) update=1 ;;
    --autologin) autologin=yes ;;
    --no-autologin) autologin=no ;;
    --yes) yes=(--noconfirm) ;;
    -h|--help) sed -n '3,24p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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
# Installs before v0.1 copied Fabric OS into /usr/local, which pacman does
# not know and which comes first in PATH, so those copies would hide the
# package's.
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

step "Fabric OS packages"
srcinfo=$(cd "$REPO/pkg/fabric-os" && makepkg --printsrcinfo)
mapfile -t available < <(awk '/^pkgname = fabric-plugin-/ { print substr($3, 15) }' <<<"$srcinfo")

# Which plugins. A first install gets the core plugins ("tier": "core", ADR
# 0010); add-ons are named and come with --plugins +<id>. An update keeps the ones
# installed, so a plugin its user removed stays removed; a plugin this
# system has not seen before is added only when it was cut out of the core
# ("fromCore" in its plugin.json: the system had it as part of fabric-os),
# other new ones are only named. --plugins sets the list (ids, "all",
# "none") or changes it (+id adds, -id removes).
state=${XDG_STATE_HOME:-$HOME/.local/state}/fabric
known_file=$state/plugins-known
[[ -f $known_file || ! -f $state/plugins-chosen ]] || known_file=$state/plugins-chosen   # before 0.2
installed_plugins() { pacman -Qq 2>/dev/null | sed -n 's/^fabric-plugin-//p'; }
has() { local x=$1; shift; [[ " $* " == *" $x "* ]]; }
from_core() { [[ $(jq -r '.fromCore // false' "$REPO/plugins/$1/plugin.json" 2>/dev/null) == true ]]; }

want=() new=()
tier() { jq -r '.tier // "addon"' "$REPO/plugins/$1/plugin.json" 2>/dev/null; }
if ! pacman -Q fabric-os >/dev/null 2>&1 || [[ ! -f $known_file ]]; then
  for p in "${available[@]}"; do
    if [[ $(tier "$p") == core ]]; then want+=("$p"); else new+=("$p"); fi
  done
else
  mapfile -t known <"$known_file"
  # plugins-chosen (before 0.2) lists the plugins chosen, not those seen: a
  # system that has it saw the first four, including any its user removed.
  [[ $known_file != */plugins-chosen ]] || known+=(obsidian weather claude wireguard)
  mapfile -t want < <(installed_plugins)
  for p in "${available[@]}"; do
    has "$p" "${known[@]}" && continue
    if from_core "$p"; then has "$p" "${want[@]}" || want+=("$p"); else new+=("$p"); fi
  done
fi
explicit=0
case $plugins in
  "") ;;
  all) want=("${available[@]}"); explicit=1 ;;
  none) want=(); explicit=1 ;;
  *) explicit=1
     IFS=',' read -ra items <<<"$plugins"
     [[ ${items[0]} == [+-]* ]] || want=()
     for it in "${items[@]}"; do
       case $it in
         -*) keep=(); for p in "${want[@]}"; do [[ $p == "${it#-}" ]] || keep+=("$p"); done; want=("${keep[@]}") ;;
         *) has "${it#+}" "${want[@]}" || want+=("${it#+}") ;;
       esac
     done ;;
esac
for p in "${want[@]}"; do
  has "$p" "${available[@]}" || die "no plugin '$p' (there are: ${available[*]})"
done
# A plugin brings the plugins it requires (webapps needs browser).
for p in "${want[@]}"; do
  for r in $(jq -r '.requires // [] | .[]' "$REPO/plugins/$p/plugin.json"); do
    has "$r" "${want[@]}" || { want+=("$r"); echo "  $p requires $r: added"; }
  done
done
echo "  plugins: ${want[*]:-none}"
if ((${#new[@]})); then echo "  new, not installed: ${new[*]} (add with --plugins +<id>)"; fi

# Dependencies of fabric-os and the chosen plugins, from the repositories and
# the AUR; then makepkg builds without its own dependency check.
deps() {   # the srcinfo's global depends plus those of the named packages
  awk -v want=" fabric-os $(printf 'fabric-plugin-%s ' "${want[@]}")" '
    /^pkgname = / { sec = $3; inpkg = 1; next }
    /^\tdepends = / { if (!inpkg || index(want, " " sec " ")) print $3 }' <<<"$srcinfo" |
    grep -v '^fabric-os\([<>=]\|$\)' | sort -u
}
# pacman -T names what is not satisfied yet, counting what other packages
# provide (yay-bin provides yay) and version limits; yay fetches only those.
mapfile -t all_deps < <(deps)
mapfile -t need < <(pacman -T "${all_deps[@]}" | sed 's/[<>=].*//' || true)
if ((${#need[@]})); then
  yay -S --needed --asdeps "${yes[@]}" --answerdiff None --answerclean None "${need[@]}"
fi

# makepkg's work folders and the built packages go to a temporary folder, so
# the checkout stays clean. The packages hold the working tree as it is.
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
(cd "$REPO/pkg/fabric-os" &&
  BUILDDIR=$build PKGDEST=$build SRCDEST=$build makepkg -f --nodeps >/dev/null)
# makepkg writes the computed version back into the PKGBUILD: undo that.
git -C "$REPO" checkout -q -- pkg/fabric-os/PKGBUILD 2>/dev/null || true
files=("$build"/fabric-os-[0-9]*.pkg.tar.*)
for p in "${want[@]}"; do files+=("$build"/fabric-plugin-"$p"-[0-9]*.pkg.tar.*); done
sudo pacman -U "${yes[@]}" "${files[@]}"
if (( explicit )); then
  drop=()
  for p in $(installed_plugins); do [[ " ${want[*]} " == *" $p "* ]] || drop+=("fabric-plugin-$p"); done
  ((${#drop[@]})) && sudo pacman -R "${yes[@]}" "${drop[@]}"
fi
# Every plugin this system has now seen, chosen or not.
mkdir -p "$state" && printf '%s\n' "${available[@]}" >"$state/plugins-known" && rm -f "$state/plugins-chosen"

if (( ! update )); then
  if [[ $autologin == auto ]]; then
    src=$(findmnt -no SOURCE / | sed 's/\[.*//')
    [[ $(lsblk -no TYPE "$src" 2>/dev/null | head -1) == crypt ]] && autologin=yes || autologin=no
  fi
  args=()
  [[ $autologin == yes ]] && args=(--autologin "$USER") || args=(--no-autologin)
  step "System setup (sudo fabric-setup ${args[*]})"
  sudo fabric-setup "${args[@]}"
fi

step "This user (fabric-user-init)"
fabric-user-init

# Arch's quickshell sometimes lags behind a Qt update; a fresh install meets
# that at once (fabric-update handles it from then on).
if ! fabric-quickshell-rebuild --check >/dev/null 2>&1; then
  step "Quickshell rebuild for the installed Qt"
  fabric-quickshell-rebuild --no-restart || echo "  rebuild failed: run fabric-quickshell-rebuild later" >&2
fi

# A shell already running in this session is restarted from the new files.
# (Not while the screen is locked: fabric-shell-restart then waits for the
# unlock.)
if pgrep -f '^(/usr/bin/)?qs -c fabric$' >/dev/null; then
  fabric-shell-restart --if-running && echo "  shell restarted"
  hyprctl reload >/dev/null 2>&1 && echo "  Hyprland reloaded"
fi

echo
if (( update )); then echo "Fabric OS updated."
else echo "Fabric OS is installed. Reboot to start it."
fi
