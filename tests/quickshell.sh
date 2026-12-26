#!/usr/bin/env bash
# fabric-quickshell-version and fabric-quickshell-rebuild on stand-ins.
set -u
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; mkdir "$T/bin"; export T
fail() { echo "FAIL $1"; cat "$T/log" 2>/dev/null; exit 1; }
cat >"$T/bin/pacman" <<'S'
#!/bin/bash
case "$*" in
  "-Q qt6-base") echo "qt6-base $(cat "$T/qt")-2" ;;
  "-Q quickshell") echo "quickshell $(cat "$T/installed")" ;;
  "-Si extra/quickshell") echo "Version         : $(cat "$T/arch")" ;;
  "-Si fabric/quickshell") [[ -e $T/offered ]] && echo "Version         : $(cat "$T/offered")" ;;
  "-S --noconfirm fabric/quickshell") echo fabric >>"$T/log"; cp "$T/offered" "$T/installed"; cp "$T/qt" "$T/built" ;;
  "-U --noconfirm "*) echo local >>"$T/log"; cp "$T/qt" "$T/built" ;;
esac
S
printf '#!/bin/sh\ncat "$T/built"\n' >"$T/bin/strings"
printf '#!/bin/sh\nexec "$@"\n' >"$T/bin/sudo"
printf '#!/bin/sh\necho "restart" >>"$T/log"\n' >"$T/bin/fabric-shell-restart"
printf '#!/bin/sh\n:\n' >"$T/bin/notify-send"
printf '#!/bin/sh\necho "rel $FABRIC_QUICKSHELL_REL" >>"$T/log"; touch quickshell-0.pkg.tar.zst\n' >"$T/bin/makepkg"
chmod +x "$T"/bin/*
export PATH="$T/bin:$PATH" FABRIC_LIB=$PWD/libexec XDG_CACHE_HOME=$T/cache FABRIC_QUICKSHELL_RECIPE=$PWD/share/quickshell/PKGBUILD
ver=$(sed -n 's/^pkgver=//p' "$FABRIC_QUICKSHELL_RECIPE")
sed "s|^RECIPE=.*|RECIPE=$FABRIC_QUICKSHELL_RECIPE|" bin/fabric-quickshell-rebuild >"$T/rebuild"
run() { : >"$T/log"; bash "$T/rebuild" "$@" >/dev/null 2>&1; }

echo 6.12.1 >"$T/qt"; echo "$ver-1" >"$T/arch"; echo "$ver-1" >"$T/installed"; echo 6.12.0 >"$T/built"
[[ $(libexec/fabric-quickshell-version) == "$ver-1.61201" ]] || fail "version"
echo "$ver-2" >"$T/arch"; [[ $(libexec/fabric-quickshell-version) == "$ver-2.61201" ]] || fail "Arch's release"
echo "9.9.9-3" >"$T/arch"; [[ $(libexec/fabric-quickshell-version) == "$ver-1.61201" ]] || fail "another version in Arch"
[[ $(vercmp 1-1.61201 1-1.1) == 1 && $(vercmp 1-1.61201 1-1.61102) == 1 && $(vercmp 1-2 1-1.61201) == 1 ]] || fail "order"
echo "$ver-1" >"$T/arch"

run --check && fail "--check reports a match"
run || fail "local build"
[[ $(paste -sd, "$T/log") == "rel 1.61201,local,restart" ]] || fail "none in [fabric]: built here"
run; [[ ! -s $T/log ]] || fail "a match changes something"
echo 6.12.0 >"$T/built"; echo "$ver-1.61201" >"$T/offered"
run --no-restart; [[ $(paste -sd, "$T/log") == fabric ]] || fail "from [fabric]"
echo "$ver-1.1" >"$T/installed"; run; [[ $(paste -sd, "$T/log") == "fabric,restart" ]] || fail "a local build gives way"
run; [[ ! -s $T/log ]] || fail "installed twice"
echo 6.12.0 >"$T/built"; echo "$ver-1.61202" >"$T/offered"
run --no-restart; [[ $(paste -sd, "$T/log") == "rel 1.61201,local" ]] || fail "a build for another Qt was taken"
echo "Quickshell for Qt: ok"
