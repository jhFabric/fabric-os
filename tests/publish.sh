#!/usr/bin/env bash
# pkg/publish.sh with real gpg and repo-add and a stand-in for `gh release`,
# then a change of the signing key through fabric-keyring with the real
# pacman-key. Throwaway keys and folders; run under fakeroot.
set -eu
T=$(mktemp -d); trap 'gpgconf --homedir "$T/gpg" --kill all; gpgconf --homedir "$T/pac" --kill all; rm -rf "$T"' EXIT
fail() { echo "FAIL $*"; exit 1; }
R=$T/releases; mkdir "$R" "$T/bin"; export R
cat >"$T/bin/release" <<'S'
#!/usr/bin/env bash
set -eu
cmd=$1 name=$2; shift 2
case $cmd in
  view) [[ -d $R/$name ]] || exit 1; ls "$R/$name" ;;
  create) mkdir "$R/$name" ;;
  upload) for a; do [[ $a == --* ]] || cp "$a" "$R/$name/"; done ;;
  download) while (($#)); do [[ $1 == -p ]] && { cp "$R/$name/$2" .; shift; }; shift; done ;;
  delete-asset) rm "$R/$name/$1" ;;
esac
S
chmod +x "$T/bin/release"; export FABRIC_RELEASE=$T/bin/release
export GNUPGHOME=$T/gpg; install -dm700 "$GNUPGHOME"
key() { gpg --batch --quiet --passphrase '' --quick-gen-key "$1 <$1@example.org>" ed25519 sign never 2>/dev/null; gpg --with-colons -k "$1@example.org" | awk -F: '$1 == "fpr" { print $10; exit }'; }
old=$(key old); new=$(key new)

pkg() {   # FOLDER NAME VERSION [CONTENT]
  local d; d=$(mktemp -d -p "$T")
  printf 'pkgname = %s\npkgbase = %s\npkgver = %s-1\npkgdesc = t\narch = any\nbuilddate = 1\nsize = 0\n' "$2" "$2" "$3" >"$d/.PKGINFO"
  echo "${4:-}" >"$d/content"
  mkdir -p "$1"; (cd "$d" && bsdtar --zstd -cf "$1/$2-$3-1-any.pkg.tar.zst" .PKGINFO content)
}
has() { [[ -e $R/$1 ]] || fail "missing: $1 ($2)"; }
in_db() { bsdtar -tf "$R/$1" | grep '/$' | sort | paste -sd' '; }
# The publishing job's container has no diffutils.
mkdir "$T/slim"; for c in cmp diff; do printf '#!/bin/sh\necho "$0: not in the container" >&2; exit 127\n' >"$T/slim/$c"; done; chmod +x "$T/slim"/*
publish() { PATH=$T/slim:$PATH bash pkg/publish.sh "$@" >"$T/out" 2>&1; }

for n in 1 2 3 4 5; do
  pkg "$T/b$n" fabric-os 0.r$n; pkg "$T/b$n" fabric-plugin-a 1.0 "built $n"
  publish testing "$T/b$n" $n "$old" || { cat "$T/out"; fail "testing $n"; }
  if [[ $n == 1 ]]; then publish stable 1 "$old" || { cat "$T/out"; fail "stable 1"; }; fi
done
[[ $(in_db testing/fabric-testing.db) == "fabric-os-0.r5-1/ fabric-plugin-a-1.0-1/" ]] || fail "testing database"
[[ $(in_db repo/fabric.db) == "fabric-os-0.r1-1/ fabric-plugin-a-1.0-1/" ]] || fail "testing reached stable"
cmp "$R/testing/fabric-plugin-a-1.0-1-any.pkg.tar.zst" "$T/b1/fabric-plugin-a-1.0-1-any.pkg.tar.zst" || fail "one version, two files"
[[ $(cd "$R/testing" && ls fabric-os-*.zst | paste -sd' ') == "fabric-os-0.r3-1-any.pkg.tar.zst fabric-os-0.r4-1-any.pkg.tar.zst fabric-os-0.r5-1-any.pkg.tar.zst" ]] || fail "three builds stay"
gpg --verify "$R/testing/fabric-testing.db.sig" "$R/testing/fabric-testing.db" 2>/dev/null || fail "database signature"

# Release build 4, not the newest; Quickshell in [fabric] stays.
pkg "$T/qs" quickshell 9; cp "$T/qs"/* "$R/repo/"; gpg --batch --detach-sign -u "$old" "$R/repo/quickshell-9-1-any.pkg.tar.zst"
publish stable 4 "$old" || { cat "$T/out"; fail "stable 4"; }
[[ $(in_db repo/fabric.db) == "fabric-os-0.r4-1/ fabric-plugin-a-1.0-1/ quickshell-9-1/" ]] || fail "stable database: $(in_db repo/fabric.db)"
cmp "$R/repo/fabric-os-0.r4-1-any.pkg.tar.zst" "$R/testing/fabric-os-0.r4-1-any.pkg.tar.zst" || fail "not the tested package"
has repo/fabric-os-0.r1-1-any.pkg.tar.zst "the way back"
publish stable 3 "$old" && fail "an older build replaced a newer"
publish stable 1 "$old" && fail "a build testing no longer has"
before=$(cd "$R/repo" && sha256sum ./*)
echo x >>"$R/testing/fabric-os-0.r5-1-any.pkg.tar.zst"
publish stable 5 "$old" && fail "a damaged package was released"
[[ $(cd "$R/repo" && sha256sum ./*) == "$before" ]] || fail "a refused release changed something"

# The key changes: fabric-keyring first brings both, then takes the old one back.
command -v pacman-key >/dev/null || fail "pacman-key missing"
P=$T/pac; install -dm755 "$P"; K=$T/keyrings; mkdir "$K"
keyring() { gpg --export "$@" >"$K/fabric.gpg"; }
pk() { pacman-key --gpgdir "$P" "$@" >"$T/out" 2>&1; }
# pacman itself decides: it also refuses keys that are switched off.
mkdir -p "$T/db" "$T/cache"; printf '[options]\nArchitecture = auto\nLocalFileSigLevel = Required\n' >"$T/pacman.conf"
accepts() {
  LC_ALL=C pacman -Up --config "$T/pacman.conf" --dbpath "$T/db" --cachedir "$T/cache" --gpgdir "$P" --logfile "$T/log" \
    "$1" >"$T/out" 2>&1 </dev/null
}
pk --init || { cat "$T/out"; fail "pacman-key --init"; }
for k in old new; do pkg "$T/$k" "$k" 1; gpg --batch --detach-sign -u "${!k}" "$T/$k/$k-1-1-any.pkg.tar.zst"; done
keyring "$old"; echo "$old:4:" >"$K/fabric-trusted"; : >"$K/fabric-revoked"
pk --populate-from "$K" --populate fabric || { cat "$T/out"; fail "populate"; }
accepts "$T/old/old-1-1-any.pkg.tar.zst" || fail "the key is not trusted"
accepts "$T/new/new-1-1-any.pkg.tar.zst" && fail "an unknown key is trusted"
keyring "$old" "$new"; printf '%s:4:\n' "$old" "$new" >"$K/fabric-trusted"
pk --populate-from "$K" --populate fabric; accepts "$T/new/new-1-1-any.pkg.tar.zst" || fail "the new key is not trusted"
accepts "$T/old/old-1-1-any.pkg.tar.zst" || fail "the old key went too early"
echo "$new:4:" >"$K/fabric-trusted"; echo "$old" >"$K/fabric-revoked"
pk --populate-from "$K" --populate fabric; accepts "$T/new/new-1-1-any.pkg.tar.zst" || fail "the new key was lost"
accepts "$T/old/old-1-1-any.pkg.tar.zst" && fail "the revoked key still counts"
grep -q "disabled\|unknown trust\|invalid" "$T/out" || { cat "$T/out"; fail "refused for another reason"; }

# What the repository holds now fits together.
fpr=$(<share/keys/repo.fingerprint)
grep -qx "$fpr" share/keys/trusted || fail "the signing key is not in share/keys/trusted"
! grep -qx "$fpr" share/keys/revoked || fail "the signing key is revoked"
held=$(gpg --show-keys --with-colons share/keys/repo.asc | awk -F: '$1 == "fpr" { print $10 }')
while read -r k; do grep -qx "$k" <<<"$held" || fail "share/keys/repo.asc lacks $k"; done <share/keys/trusted
echo "repositories and keyring: ok"
