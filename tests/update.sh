#!/usr/bin/env bash
# fabric-update fabric on stand-ins: pacman sees [options] and [fabric] only.
set -u
FABRIC_SH=$PWD/share/sh; export FABRIC_SH
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; mkdir "$T/bin"; export T
unset HYPRLAND_INSTANCE_SIGNATURE
cat >"$T/bin/sudo" <<'S'
#!/bin/bash
echo "$*" >"$T/args"; cp "${@: -1}" "$T/seen"; [[ ! -e $T/fail ]] || exit 1; echo r2 >"$T/version"
S
printf '#!/bin/sh\necho "fabric-os $(cat "$T/version")"\n' >"$T/bin/pacman"
for c in fabric-snapshot fabric-plugin fabric-user-init fabric-shell-restart systemctl; do printf '#!/bin/sh\necho "%s $*" >>"$T/log"\n' $c >"$T/bin/$c"; done
chmod +x "$T"/bin/*; export PATH="$T/bin:$PATH" FABRIC_PACMAN_CONF=$T/pacman.conf
printf '%s\n' '[options]' 'IgnorePkg = x' '[core]' 'Include = /etc/pacman.d/mirrorlist' '#[testing]' '[fabric-testing]' 'Server = https://example.org/t' '[fabric]' 'Server = https://example.org' '[extra]' 'Include = y' >"$FABRIC_PACMAN_CONF"
fail() { echo "FAIL $1"; exit 1; }
echo r1 >"$T/version"
bin/fabric-update fabric >/dev/null || fail "update"
diff "$T/seen" <(printf '%s\n' '[options]' 'IgnorePkg = x' '[fabric-testing]' 'Server = https://example.org/t' '[fabric]' 'Server = https://example.org') || fail "repositories"
grep -q '^pacman -Syu --config ' "$T/args" || fail "arguments"
diff "$T/log" <(printf '%s\n' 'fabric-snapshot pre-update' 'fabric-plugin adopt' 'fabric-user-init ' 'systemctl --user is-active -q fabric-session.target' \
  'systemctl --user daemon-reload' 'systemctl --user start fabric-session.target' \
  'systemctl --user try-restart fabric-lock-on-sleep.service fabric-crash.service' 'fabric-shell-restart --if-running') || fail "steps"
rm "$T/log"; touch "$T/fail"
bin/fabric-update fabric >/dev/null 2>"$T/err" && fail "a failed update exits 0"
grep -q 'Update › All' "$T/err" || fail "hint"
grep -q adopt "$T/log" && fail "went on after a failure"
sed -i '/fabric/d' "$FABRIC_PACMAN_CONF"; rm "$T/log"
bin/fabric-update fabric >/dev/null 2>&1 && fail "without [fabric]"
[[ ! -e $T/log ]] || fail "snapshot without [fabric]"
echo "fabric-only update: ok"
