#!/usr/bin/env bash
# Fabric OS :: the packages of [fabric] that are not Fabric's own: the icon
# theme (pkg/yaru-icon-theme) and Quickshell for the current Qt
# (share/quickshell). Run as root in the workflows' Arch container.
#
#   pkg/extras.sh OUT PUBLISHED yaru|quickshell…
#
# PUBLISHED lists the file names of the release. A package that is there under
# the same name is downloaded with its signature, not built again. Quickshell
# is left out while Arch's own build matches Qt: machines then use Arch's.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$1 published=$2; shift 2
export FABRIC_QUICKSHELL_RECIPE=$PWD/share/quickshell/PKGBUILD

package() {   # FILE RECIPE_FOLDER MAKEDEPENDS…
  local file=$1 recipe=$2 work; shift 2
  if grep -qxF "$file" "$published" && grep -qxF "$file.sig" "$published"; then
    (cd "$out" && gh release download repo -p "$file" -p "$file.sig")
    echo "unchanged: $file"; return
  fi
  pacman -S --noconfirm --needed "$@"   # -d below: the depends are the target's
  work=$(mktemp -d); cp "$recipe/PKGBUILD" "$work/"; chown -R builder "$work"
  (cd "$work" && sudo -u builder env FABRIC_QUICKSHELL_REL="${FABRIC_QUICKSHELL_REL:-}" makepkg -d)
  [[ -f $work/$file ]] || { echo "::error::$recipe did not build $file"; exit 1; }
  mv "$work/$file" "$out/"
  echo "new: $file"
}

for what in "$@"; do
  case $what in
    yaru)
      # shellcheck disable=SC2154
      v=$(. pkg/yaru-icon-theme/PKGBUILD; echo "$pkgver-$pkgrel")
      package "yaru-icon-theme-$v-any.pkg.tar.zst" pkg/yaru-icon-theme meson sassc ;;
    quickshell)
      if [[ $(libexec/fabric-quickshell-version --built) == "$(libexec/fabric-quickshell-version --qt)" ]]; then
        echo "Arch's Quickshell matches Qt: none in [fabric]"; continue
      fi
      v=$(libexec/fabric-quickshell-version)
      arch=$(pacman -Q quickshell | cut -d' ' -f2)
      (( $(vercmp "$v" "$arch") > 0 )) ||
        { echo "::error::Arch has quickshell $arch: take its recipe into share/quickshell"; exit 1; }
      # shellcheck disable=SC2154
      mapfile -t make < <(. share/quickshell/PKGBUILD; printf '%s\n' "${makedepends[@]}")
      export FABRIC_QUICKSHELL_REL=${v##*-}
      package "quickshell-$v-x86_64.pkg.tar.zst" share/quickshell "${make[@]}" qt6-wayland qt6-svg ;;
    *) echo "unknown: $what" >&2; exit 2 ;;
  esac
done
