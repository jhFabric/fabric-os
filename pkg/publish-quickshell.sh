#!/usr/bin/env bash
# Fabric OS :: put Quickshell into the published [fabric] repository, or take
# it out, and leave every other package as it is. Run by
# .github/workflows/quickshell.yml with the signing key in GNUPGHOME.
#
#   pkg/publish-quickshell.sh add FOLDER FINGERPRINT   the one package in FOLDER
#   pkg/publish-quickshell.sh remove FOLDER FINGERPRINT
#
# FABRIC_RELEASE names another command than `gh release` (tests).
set -euo pipefail
action=$1 new=$2 fpr=$3
release=${FABRIC_RELEASE:-gh release}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
file=""
if [[ $action == add ]]; then
  files=("$new"/*)
  # Exactly one package, and it is Quickshell: nothing else gets signed here.
  [[ ${#files[@]} == 1 && ${files[0]##*/} == quickshell-[0-9]*-x86_64.pkg.tar.zst ]] ||
    { echo "::error::expected one Quickshell package in $new"; exit 1; }
  [[ $(bsdtar -xOf "${files[0]}" .PKGINFO | sed -n 's/^pkgname = //p') == quickshell ]] ||
    { echo "::error::${files[0]##*/} is not Quickshell"; exit 1; }
  file=${files[0]##*/}
  cp "${files[0]}" "$work/"
fi
cd "$work"

for f in fabric.db fabric.db.sig fabric.files fabric.files.sig; do $release download repo -p "$f"; done
for f in db files; do
  gpg --batch --verify "fabric.$f.sig" "fabric.$f"
  mv "fabric.$f" "fabric.$f.tar.gz"; mv "fabric.$f.sig" "fabric.$f.tar.gz.sig"
done
before=$(bsdtar -tf fabric.db.tar.gz | grep -v '^quickshell-' | sort)

if [[ $action == add ]]; then
  gpg --batch --yes --detach-sign --no-armor -u "$fpr" "$file"
  repo-add --verify --sign --key "$fpr" fabric.db.tar.gz "$file"
else
  repo-remove --verify --sign --key "$fpr" fabric.db.tar.gz quickshell
fi
[[ $(bsdtar -tf fabric.db.tar.gz | grep -v '^quickshell-' | sort) == "$before" ]] ||
  { echo "::error::another package changed"; exit 1; }

for f in db files; do
  cp --remove-destination "fabric.$f.tar.gz" "fabric.$f"
  cp --remove-destination "fabric.$f.tar.gz.sig" "fabric.$f.sig"
done
# The package first, the database next, old packages last.
[[ -z $file ]] || $release upload repo --clobber "$file" "$file.sig"
$release upload repo --clobber fabric.db fabric.db.sig fabric.files fabric.files.sig
$release view repo --json assets -q '.assets[].name' | { grep '^quickshell-' || true; } | while read -r a; do
  [[ $a == "$file" || $a == "$file.sig" ]] || $release delete-asset repo "$a" --yes
done
