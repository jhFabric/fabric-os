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
# A failed download is tried again twice, anything else is not.
printf '#!/bin/sh\necho "$1" >>"$T/slept"\n' >"$T/bin/sleep"
cat >"$T/bin/sudo" <<'S'
#!/bin/bash
echo x >>"$T/tries"; n=$(wc -l <"$T/tries"); printf 'Proceed? ' >&2; echo progress
[[ $n -lt $(<"$T/works") ]] || { echo r3 >"$T/version"; exit 0; }
echo "error: failed to commit transaction ($(<"$T/why"))" >&2; exit 1
S
chmod +x "$T/bin/sleep"; export LC_ALL=C.UTF-8
tries() {   # WHY WORKS_AT EXIT TRIES
  rm -f "$T/tries" "$T/slept"; echo "$1" >"$T/why"; echo "$2" >"$T/works"
  local rc=0; bin/fabric-update fabric >"$T/out" 2>"$T/err" || rc=1
  [[ $rc == "$3" && $(wc -l <"$T/tries") == "$4" ]] || fail "$1, works at try $2: exit $rc after $(wc -l <"$T/tries") tries"
  grep -q 'Proceed?' "$T/err" && grep -q progress "$T/out" || fail "pacman's output"
}
tries "failed to retrieve some files" 2 0 2
tries "failed to retrieve some files" 3 0 3; [[ $(paste -sd' ' "$T/slept") == "5 20" ]] || fail "pauses"
tries "failed to retrieve some files" 9 1 3
tries "download library error" 2 0 2
tries "conflicting files" 2 1 1
sed -i '/fabric/d' "$FABRIC_PACMAN_CONF"; rm "$T/log"
bin/fabric-update fabric >/dev/null 2>&1 && fail "without [fabric]"
[[ ! -e $T/log ]] || fail "snapshot without [fabric]"
echo "fabric-only update and retries: ok"
