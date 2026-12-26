#!/usr/bin/env bash
# fabric-os and fabric-greeter: every file in exactly one of them, and the
# login screen complete in its own.
set -eu
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
make -s DESTDIR="$T/os" PREFIX=/usr install >/dev/null
make -s DESTDIR="$T/greeter" PREFIX=/usr install-greeter >/dev/null
files() { (cd "$T/$1" && find . -type f -o -type l | sort); }
both=$(comm -12 <(files os) <(files greeter))
[[ -z $both ]] || { echo "in both packages: $both"; exit 1; }
diff <(files greeter) <(printf './usr/%s\n' lib/fabric/fabric-greeter lib/fabric/fabric-greeter-sessions \
  share/fabric/greetd/{config.toml,hyprland.lua,plymouth-quit-retain.conf} share/fabric/shell/greeter.qml \
  share/licenses/fabric-greeter/LICENSE | sort)
for f in libexec/*; do [[ -x $T/os/usr/lib/fabric/${f##*/} || -x $T/greeter/usr/lib/fabric/${f##*/} ]] || { echo "in no package: $f"; exit 1; }; done
grep -q 'fabric-greeter' pkg/fabric-os/PKGBUILD || { echo "fabric-os must depend on fabric-greeter (ADR 0018)"; exit 1; }
echo "packages: ok"
