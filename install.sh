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
#   --plugins LIST                 Fabric's plugins: ids ("weather,agents"), "all"
#                                  or "none" set the list, plugins left out are
#                                  removed; "+id" adds, "-id" removes. Default:
#                                  core on a first install, else the ones
#                                  installed (a removed one stays removed)
#   --yes                          no questions from pacman
#
# Steps: the build tools and dependencies (nothing from the AUR), the
# packages fabric-os, fabric-greeter, fabric-keyring and fabric-plugin-<id> (pkg/build.sh, built from this
# checkout), then `sudo fabric-setup` and `fabric-user-init`. Nothing here
# touches files a user wrote; what a fab_step replaces is kept as <file>.pre-fabric.
set -euo pipefail
. "${FABRIC_SH:-$(dirname "$(realpath "$0")")/share/sh}/fabric.sh"


REPO=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
update=0 yes=() autologin=auto plugins=""
args=("$@")
for ((i = 0; i < ${#args[@]}; i++)); do
  a=${args[i]}
  case $a in
    --plugins) plugins=${args[i + 1]:-}; ((++i)); [[ -n $plugins ]] || fab_die "--plugins needs a list" ;;
    --plugins=*) plugins=${a#--plugins=} ;;
    --update) update=1 ;;
    --autologin) autologin=yes ;;
    --no-autologin) autologin=no ;;
    --yes) yes=(--noconfirm) ;;
    -h|--help) fab_usage 0 ;;
    *) fab_die "unknown option $a" ;;
  esac
done
[[ -f /etc/arch-release ]] || fab_die "Fabric OS runs on Arch Linux only"
(( EUID != 0 )) || fab_die "run as your normal user; sudo is used where needed"
command -v sudo >/dev/null || fab_die "sudo is missing (pacman -S sudo, and put your user in wheel)"

fab_step "Installer prerequisite (jq)"
if ! command -v jq >/dev/null 2>&1; then
  sudo pacman -S --needed --asdeps "${yes[@]}" jq ||
    fab_die "cannot provide jq with pacman -S --needed --asdeps jq"
fi
command -v jq >/dev/null 2>&1 || fab_die "jq is still unavailable after pacman"

# Validate every manifest before any later jq call (tier, renamedFrom,
# requires and depends), including calls in command and process substitutions.
manifests=("$REPO"/plugins/*/plugin.json)
[[ -f ${manifests[0]} ]] || fab_die "no plugin manifests found under $REPO/plugins"
mapfile -t available < <(for f in "${manifests[@]}"; do basename "$(dirname "$f")"; done)
has() { local x=$1; shift; [[ " $* " == *" $x "* ]]; }
for manifest in "${manifests[@]}"; do
  [[ -r $manifest ]] || fab_die "cannot read plugin manifest: $manifest"
  if ! jq -e '
    type == "object" and
    (.id | strings | test("^[a-z0-9][a-z0-9-]{0,39}$")) and
    (.api != null) and (.api != false) and
    (.version | strings | test("^[0-9]+\\.[0-9]+\\.[0-9]+$")) and
    (.package.description | type == "string") and
    ((.tier // "addon") | IN("core", "addon")) and
    (.installOnUpdate == null or (.installOnUpdate | type == "boolean")) and
    (.installOnUpdate != true or .tier == "core") and
    ((.fromCore // false) | type == "boolean") and
    ((.requires // []) | arrays | all(.[]; strings | test("^[a-z0-9][a-z0-9-]{0,39}$"))) and
    ((.renamedFrom // []) | arrays | all(.[]; strings | test("^[a-z0-9][a-z0-9-]{0,39}$"))) and
    ((.package.depends // []) | arrays | all(.[]; strings | length > 0)) and
    ((.package.replaces // []) | arrays | all(.[]; strings | length > 0))
  ' "$manifest" >/dev/null; then
    fab_die "invalid plugin manifest: $manifest"
  fi
  id=$(jq -r '.id' "$manifest") || fab_die "cannot read plugin id: $manifest"
  [[ $id == "$(basename "$(dirname "$manifest")")" ]] ||
    fab_die "plugin id does not match its directory: $manifest"
  requires=$(jq -r '.requires // [] | .[]' "$manifest") ||
    fab_die "cannot read plugin requirements: $manifest"
  while IFS= read -r required; do
    [[ -n $required ]] || continue
    has "$required" "${available[@]}" || fab_die "$manifest requires unknown plugin $required"
  done <<<"$requires"
done
if ! jq -es '
  map(.id) as $ids | [.[].renamedFrom // [] | .[]] as $old |
  ($old | length) == ($old | unique | length) and
  (($ids - $old) == $ids) and
  all(.[]; (.package.replaces // []) as $r |
    all(.renamedFrom // [] | .[]; . as $o |
      ($r | index("fabric-plugin-" + $o)) != null))
' "${manifests[@]}" >/dev/null; then
  fab_die "invalid plugin rename metadata under $REPO/plugins"
fi

fab_step "Build tools (base-devel, git)"
sudo pacman -S --needed "${yes[@]}" base-devel git

fab_step "Files from an install before v0.1 (/usr/local)"
# Installs before v0.1 copied Fabric OS into /usr/local, which pacman does
# not know and which comes first in PATH, so those copies would hide the
# package's.
# Only files no package owns are removed.
legacy=(/usr/local/share/fabric /usr/local/share/doc/fabric-os
        /usr/local/share/applications/fabric-claude.desktop
        /usr/local/share/icons/hicolor/scalable/apps/fabric-claude.svg)
for f in /usr/local/bin/fabric-*; do [[ -e $f ]] && legacy+=("$f"); done
found=0
for f in "${legacy[@]}"; do
  sudo test -e "$f" || continue
  pacman -Qqo "$f" >/dev/null 2>&1 && continue
  sudo rm -rf -- "$f" && echo "  removed $f" && found=1
done
(( found )) || echo "  none"

fab_step "Fabric OS packages"
srcinfo=$(cd "$REPO/pkg/fabric-os" && makepkg --printsrcinfo)

# Detect first installation from the package database. A second account
# without any user state is still upgrading the same machine.
packages=$(pacman -Qq) || fab_die "cannot read installed packages"
want=() new=()
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
if ! grep -Fxq fabric-os <<<"$packages" && (( ! update )) && [[ ! -e /var/lib/fabric/plugin-delivery.json ]]; then
  for p in "${available[@]}"; do
    if [[ $(jq -r '.tier // "addon"' "$REPO/plugins/$p/plugin.json") == core ]]; then
      want+=("$p")
    else
      new+=("$p")
    fi
  done
else
  mapfile -t want < <(sed -n 's/^fabric-plugin-//p' <<<"$packages")
  # An installed plugin this checkout has renamed goes on under its new id.
  for i in "${!want[@]}"; do
    new_id=$(jq -r --arg id "${want[i]}" 'select((.renamedFrom // []) | index($id)) | .id' "$REPO"/plugins/*/plugin.json)
    want[i]=${new_id:-${want[i]}}
    # Part of fabric-os by now (its "replaces").
    [[ -f $REPO/plugins/${want[i]}/plugin.json ]] || unset "want[i]"
  done
  want=("${want[@]}")
  if [[ -z $plugins ]]; then
    # The uninstalled checkout's catalogue is read only by this account.
    make -s -C "$REPO" plugin-index OUT="$build/index.json"
    if pending=$(FABRIC_PLUGIN_INDEX="$build/index.json" FABRIC_DELIVERY="$REPO/libexec/fabric-delivery" \
                 FABRIC_SH="$REPO/share/sh" "$REPO/bin/fabric-plugin" adopt --check); then
      read -ra additions <<<"$pending"
      want+=("${additions[@]}")
    else
      [[ $? == 1 ]] || fab_die "cannot check plugin choices"
    fi
  fi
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
  has "$p" "${available[@]}" || fab_die "no plugin '$p' (there are: ${available[*]})"
done
# A plugin brings the plugins it requires (webapps needs browser).
for p in "${want[@]}"; do
  for r in $(jq -r '.requires // [] | .[]' "$REPO/plugins/$p/plugin.json"); do
    if ! has "$r" "${want[@]}"; then
      (( explicit )) || fab_die "$p requires absent plugin $r; review the system selection"
      want+=("$r")
      echo "  $p requires $r: added"
    fi
  done
done
echo "  plugins: ${want[*]:-none}"
if ((${#new[@]})); then echo "  new, not installed: ${new[*]} (add with --plugins +<id>)"; fi

# Dependencies of fabric-os and the chosen plugins, all from the repositories;
# then makepkg builds without its own dependency check. The icon theme is in
# [fabric], which a first install does not know yet: built here then.
deps() {   # fabric-os's depends plus those of the chosen plugins (plugin.json)
  {
    awk '/^\tdepends = / { print $3 }' <<<"$srcinfo"
    (cd "$REPO/pkg/fabric-greeter" && makepkg --printsrcinfo) | awk '/^\tdepends = / { print $3 }'
    for p in "${want[@]}"; do jq -r '.package.depends // [] | .[]' "$REPO/plugins/$p/plugin.json"; done
  } | grep -v '^fabric-\(os\|greeter\|keyring\)\([<>=]\|$\)' | sort -u
}
# pacman -T names what is not satisfied yet, counting what other packages
# provide and version limits.
mapfile -t all_deps < <(deps)
mapfile -t need < <(pacman -T "${all_deps[@]}" | sed 's/[<>=].*//' || true)
if has yaru-icon-theme "${need[@]}" && ! pacman -Si yaru-icon-theme >/dev/null 2>&1; then
  mkdir "$build/yaru"; cp "$REPO/pkg/yaru-icon-theme/PKGBUILD" "$build/yaru/"
  (cd "$build/yaru" && makepkg --syncdeps --rmdeps --install --asdeps "${yes[@]}")
  mapfile -t need < <(printf '%s\n' "${need[@]}" | grep -vx yaru-icon-theme || true)
fi
if ((${#need[@]})); then sudo pacman -S --needed --asdeps "${yes[@]}" "${need[@]}"; fi

# makepkg's work folders and the built packages go to a temporary folder, so
# the checkout stays clean. The packages hold the working tree as it is.
"$REPO/pkg/build.sh" "$build" "${want[@]}"
files=("$build"/fabric-os-[0-9]*.pkg.tar.* "$build"/fabric-greeter-[0-9]*.pkg.tar.* "$build"/fabric-keyring-[0-9]*.pkg.tar.*)
for p in "${want[@]}"; do files+=("$build"/fabric-plugin-"$p"-[0-9]*.pkg.tar.*); done
# --noconfirm answers "no" when a package replaces another; --ask 4 turns that.
sudo pacman -U "${yes[@]}" ${yes[0]:+--ask 4} "${files[@]}"
if (( explicit )); then
  drop=()
  packages=$(pacman -Qq) || fab_die "cannot read installed packages"
  mapfile -t installed < <(sed -n 's/^fabric-plugin-//p' <<<"$packages")
  for p in "${installed[@]}"; do [[ " ${want[*]} " == *" $p "* ]] || drop+=("fabric-plugin-$p"); done
  ((${#drop[@]})) && sudo pacman -R "${yes[@]}" "${drop[@]}"
fi
# Make an explicit selection durable even if a default is not installed.
if (( explicit )); then sudo /usr/lib/fabric/fabric-delivery selected; fi

if (( ! update )); then
  if [[ $autologin == auto ]]; then
    src=$(findmnt -no SOURCE / | sed 's/\[.*//')
    [[ $(lsblk -no TYPE "$src" 2>/dev/null | head -1) == crypt ]] && autologin=yes || autologin=no
  fi
  args=()
  [[ $autologin == yes ]] && args=(--autologin "$USER") || args=(--no-autologin)
  fab_step "System setup (sudo fabric-setup ${args[*]})"
  sudo fabric-setup "${args[@]}"
fi

fab_step "This user (fabric-user-init)"
if systemctl --user is-active -q fabric-session.target; then fabric-user-init
else echo "  runs at your next Fabric login"; fi

# Arch's quickshell sometimes lags behind a Qt update; a fresh install meets
# that at once (fabric-update handles it from then on).
if ! fabric-quickshell-rebuild --check >/dev/null 2>&1; then
  fab_step "Quickshell rebuild for the installed Qt"
  fabric-quickshell-rebuild --no-restart || echo "  rebuild failed: run fabric-quickshell-rebuild later" >&2
fi

# The restart command handles ownership, pending locks and older shells.
fabric-shell-restart --if-running || fab_die "shell restart deferred or failed"
if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
  timeout -k 1 5 hyprctl reload >/dev/null || fab_die "Hyprland reload failed"
fi

echo
if (( update )); then echo "Fabric OS updated."
else echo "Fabric OS is installed. Reboot to start it."
fi
