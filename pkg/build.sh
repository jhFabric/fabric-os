#!/usr/bin/env bash
# Fabric OS :: build fabric-os and the plugin packages from this checkout.
#
#   pkg/build.sh OUT [ID…]     fabric-os, fabric-greeter, fabric-keyring and the named plugins (all without IDs)
#                              into OUT; the working tree as it is
#
# Used by the repository workflow, install.sh and vm/deploy.sh. makepkg runs
# without its dependency check (-d): the depends are the target system's.
# makepkg writes each computed version back into its PKGBUILD; that is undone.
set -euo pipefail
cd "$(dirname "$0")/.."
out=${1:?usage: pkg/build.sh OUT [ID…]}; shift
mkdir -p "$out"; out=$(cd "$out" && pwd)
ids=("$@")
if ((${#ids[@]} == 0)); then
  for d in plugins/*/plugin.json; do ids+=("$(basename "$(dirname "$d")")"); done
fi
work=$(mktemp -d)
# Each PKGBUILD's pkgver line is put back as it was (git checkout would also
# drop uncommitted edits of the PKGBUILDs).
recipes=(pkg/fabric-os/PKGBUILD pkg/fabric-greeter/PKGBUILD pkg/fabric-plugin/PKGBUILD)
pkgvers=()
for f in "${recipes[@]}"; do pkgvers+=("$(grep -m1 '^pkgver=' "$f")"); done
restore() {
  rm -rf "$work"
  local i
  for i in "${!recipes[@]}"; do sed -i "s/^pkgver=.*/${pkgvers[i]}/" "${recipes[i]}"; done
}
trap restore EXIT
build() {   # $1: PKGBUILD folder; env as given
  (cd "$1" && BUILDDIR=$work PKGDEST=$out SRCDEST=$work makepkg -d -f >/dev/null)
}
build pkg/fabric-os
build pkg/fabric-greeter
build pkg/fabric-keyring
for id in "${ids[@]}"; do
  [[ -f plugins/$id/plugin.json ]] || { echo "pkg/build.sh: no plugin $id" >&2; exit 1; }
  FABRIC_PLUGIN=$id build pkg/fabric-plugin
done
