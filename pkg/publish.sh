#!/usr/bin/env bash
# Fabric OS :: fill the two pacman repositories, each a GitHub release
# (docs/release.md). Run by repo.yml with the signing key in GNUPGHOME.
#
#   pkg/publish.sh testing FOLDER BUILD FINGERPRINT
#       the packages in FOLDER become [fabric-testing]
#   pkg/publish.sh stable BUILD FINGERPRINT
#       the packages of that testing build become [fabric], as they are
#
# BUILD is the commit count of the build. build-BUILD.txt in a release names its
# packages; the packages of the last KEEP builds stay for a way back. A package
# published before under the same name is taken again, with its signature, so
# one version is always one file.
# FABRIC_RELEASE names another command than `gh release` (tests).
set -euo pipefail
KEEP=3
release=${FABRIC_RELEASE:-gh release}
channel=$1; shift
case $channel in
  testing) name=testing db=fabric-testing folder=$(realpath "$1") build=$2 fpr=$3 ;;
  stable) name=repo db=fabric build=$1 fpr=$2 ;;
  *) echo "unknown channel: $channel" >&2; exit 2 ;;
esac
[[ $build =~ ^[0-9]+$ ]] || { echo "::error::not a build number: $build"; exit 1; }
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cd "$work"

assets() { $release view "$1" --json assets -q '.assets[].name' 2>/dev/null || true; }
builds() { sed -n 's/^build-\([0-9]*\)\.txt$/\1/p' | sort -n; }
assets repo >"$work/in-repo"; assets testing >"$work/in-testing"
mkdir new; cd new

if [[ $channel == testing ]]; then
  for p in "$folder"/*.pkg.tar.zst; do
    f=${p##*/}
    from=
    for r in repo testing; do
      if grep -qxF "$f" "../in-$r" && grep -qxF "$f.sig" "../in-$r"; then from=$r; break; fi
    done
    if [[ -n $from ]]; then
      $release download "$from" -p "$f" -p "$f.sig"; echo "unchanged: $f"
    else
      cp "$p" .; gpg --batch --yes --detach-sign --no-armor -u "$fpr" "$f"; echo "new: $f"
    fi
  done
else
  grep -qxF "build-$build.txt" ../in-testing ||
    { echo "::error::build $build is not in [fabric-testing] (any more)"; exit 1; }
  last=$(builds <../in-repo | tail -1)
  [[ -z $last ]] || ((build >= last)) || { echo "::error::[fabric] has the newer build $last"; exit 1; }
  $release download testing -p "build-$build.txt"
  while read -r f; do $release download testing -p "$f" -p "$f.sig"; done <"build-$build.txt"
  mv "build-$build.txt" ..
  # Quickshell comes and goes on its own (quickshell.yml).
  while read -r f; do $release download repo -p "$f"; done < <(grep '^quickshell-' ../in-repo || true)
fi
packages=(*.pkg.tar.zst)
[[ -e ${packages[0]} ]] || { echo "::error::no packages"; exit 1; }
for f in "${packages[@]}"; do gpg --batch --verify "$f.sig" "$f" 2>/dev/null || { echo "::error::bad signature: $f"; exit 1; }; done
printf '%s\n' "${packages[@]}" | { grep -v '^quickshell-' || true; } >"build-$build.txt"
if [[ $channel == stable ]]; then
  [[ $(<"build-$build.txt") == "$(<"../build-$build.txt")" ]] || { echo "::error::not the tested packages"; exit 1; }
fi

repo-add --sign --key "$fpr" "$db.db.tar.gz" "${packages[@]}"
# Release assets cannot be symlinks: real copies under pacman's names.
index=()
for f in "$db.db" "$db.files"; do
  cp --remove-destination "$f.tar.gz" "$f"; cp --remove-destination "$f.tar.gz.sig" "$f.sig"
  index+=("$f" "$f.sig")
done

$release view "$name" >/dev/null 2>&1 ||
  $release create "$name" --prerelease --title "Fabric OS repository ($channel)" \
    --notes "A pacman repository, not a release to download by hand: fabric-setup adds it to pacman."
# Packages first, the database next, old packages last: a machine never sees a
# database whose packages are not there.
for f in "${packages[@]}"; do
  grep -qxF "$f" "../in-$name" || $release upload "$name" --clobber "$f" "$f.sig"
done
$release upload "$name" --clobber "build-$build.txt" "${index[@]}"

{ builds <"../in-$name"; echo "$build"; } | sort -nu | tail -n "$KEEP" >../keep
for n in $(<../keep); do
  [[ -e build-$n.txt ]] || $release download "$name" -p "build-$n.txt"
  echo "build-$n.txt"; sed 'p; s/$/.sig/' "build-$n.txt"
done >../stay
printf '%s\n' "${index[@]}" >>../stay
{ assets "$name" | grep -vxFf ../stay || true; } | while read -r a; do
  [[ $channel == stable && $a == quickshell-* ]] || $release delete-asset "$name" "$a" --yes
done
