#!/usr/bin/env bash
#
# libtest — a test of fabric.sh.
#
#   libtest one     does one
#
# More text.
#
set -uo pipefail
# The test of share/sh/fabric.sh (make check). Its header above is the
# fixture of fab_usage.
FABRIC_SH=${FABRIC_SH:-$(dirname "$0")/../share/sh}
# shellcheck source=share/sh/fabric.sh
. "$FABRIC_SH/fabric.sh"
fail=0; ok() { if eval "$2"; then (( ${VERBOSE:-0} )) && echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }
T=$(mktemp -d)
# shellcheck disable=SC2034  # read inside ok's eval
expected=$(printf '%s
' 'libtest — a test of fabric.sh.' '' '  libtest one     does one' '' 'More text.')
ok "usage text" '[[ "$(fab_usage)" == "$expected" ]]'
ok "usage exit code" '( fab_usage 2 ) 2>/dev/null; [[ $? == 2 ]]'
ok "usage 0 exits" '[[ -z "$( fab_usage 0 >/dev/null; echo not )" ]]'
ok "die exits 1 with prefix" '[[ "$( ( fab_die boom ) 2>&1 )" == "fabric-sh.sh: boom" ]]'
ok "write atomic" 'echo hi | fab_write "$T/a/b.txt" && [[ $(cat "$T/a/b.txt") == hi ]] && [[ -z $(ls "$T/a" | grep -v b.txt) ]]'
ok "json_set missing" 'fab_json_set "$T/j.json" ". + {a: \$v}" --arg v 1 && [[ $(jq -r .a "$T/j.json") == 1 ]]'
ok "json_set merge" 'fab_json_set "$T/j.json" ". + {b: 2}" && [[ $(jq -c . "$T/j.json") == "{\"a\":\"1\",\"b\":2}" ]]'
ok "json_set broken" 'echo "{oops" > "$T/k.json"; fab_json_set "$T/k.json" ". + {c: 3}" && [[ $(jq -c . "$T/k.json") == "{\"c\":3}" ]]'
ok "json_set array -> {}" 'echo "[1]" > "$T/l.json"; fab_json_set "$T/l.json" ". + {d: 4}" && [[ $(jq -c . "$T/l.json") == "{\"d\":4}" ]]'
ok "installed bash" 'fab_installed bash'
ok "not installed" '! fab_installed no-such-package-xyz'
ok "pkg_install nothing missing" 'fab_pkg_install bash'
ok "xdg defaults" '[[ $FABRIC_CONFIG == ${XDG_CONFIG_HOME:-$HOME/.config}/fabric ]]'
ok "confirm yes" 'echo y | fab_confirm "q?" 2>/dev/null'
ok "confirm default no" '! (echo | fab_confirm "q?" 2>/dev/null)'
ok "double source" '. "$FABRIC_SH/fabric.sh"'
# sudo stand-in: logs its arguments, always succeeds.
mkdir -p "$T/bin"; printf '#!/bin/sh\necho "$*" >>"%s/sudo.log"\n' "$T" >"$T/bin/sudo"; chmod +x "$T/bin/sudo"
ok "sudo keepalive refreshes" '( PATH=$T/bin:$PATH; FABRIC_SUDO_REFRESH=0.1; fab_sudo_keepalive; sleep 0.65 ); [[ $(grep -cx -- "-n -v" "$T/sudo.log") -ge 3 ]]'
ok "sudo keepalive ends with its shell" 'n=$(wc -l <"$T/sudo.log"); sleep 0.5; [[ $(wc -l <"$T/sudo.log") == "$n" ]]'
ok "sudo keepalive dies without sudo" '( PATH=$T/nobin; fab_sudo_keepalive nope ) 2>/dev/null; [[ $? == 1 ]]'
# Device watcher on a fake /sys: fields 3/7 sectors read/written, 9 in flight.
mkdir -p "$T/sys/block/fake"; st() { echo "1 0 $1 0 1 0 $2 0 $3 0 0" >"$T/sys/block/fake/stat"; }
ok "watch: frozen device warns" 'st 5 100 1; ( FABRIC_SYSFS=$T/sys; fab_watch_device /dev/fake 1; sleep 4.5 ) 2>"$T/w1"; grep -q "fake has answered nothing" "$T/w1"'
ok "watch: busy device is quiet" '( FABRIC_SYSFS=$T/sys; fab_watch_device /dev/fake 1; for i in 1 2 3 4 5 6 7 8 9; do st 5 $((100 + i)) 1; sleep 0.5; done ) 2>"$T/w2"; [[ ! -s $T/w2 ]]'
ok "watch: reads count as progress" '( FABRIC_SYSFS=$T/sys; fab_watch_device /dev/fake 1; for i in 1 2 3 4 5 6 7 8 9; do st $((5 + i)) 100 1; sleep 0.5; done ) 2>"$T/w3"; [[ ! -s $T/w3 ]]'
ok "watch: idle device is quiet" 'st 5 100 0; ( FABRIC_SYSFS=$T/sys; fab_watch_device /dev/fake 1; sleep 4.5 ) 2>"$T/w4"; [[ ! -s $T/w4 ]]'
ok "watch: ends when the device is gone" 'st 5 100 0; ( FABRIC_SYSFS=$T/sys; fab_watch_device /dev/fake 1; echo $FABRIC_WATCHER >"$T/wp"; rm "$T/sys/block/fake/stat"; sleep 2.5; ! kill -0 "$(cat "$T/wp")" 2>/dev/null )'
ok "watch: no such device, no watcher" '( FABRIC_SYSFS=$T/sys; fab_watch_device /dev/none; [[ -z ${FABRIC_WATCHER:-} ]] )'
# Unmounting on stand-ins: $T/u/mounted holds the mount points; gio and
# umount remove one unless $T/u/busy exists (then fuser names Nautilus).
U=$T/u; mkdir -p "$U/bin"
cat >"$U/bin/lsblk" <<EOF
#!/bin/sh
jq -Rn '{blockdevices: [{path: "/dev/x", mountpoints: [null], children: [inputs | {path: "/dev/x1", mountpoints: [.]}]}]}' "$U/mounted"
EOF
cat >"$U/bin/gio" <<EOF
#!/bin/sh
[ -e "$U/busy" ] && exit 2; grep -vxF "\$3" "$U/mounted" >"$U/m"; mv "$U/m" "$U/mounted"
EOF
cat >"$U/bin/mountpoint" <<EOF
#!/bin/sh
grep -qxF "\$2" "$U/mounted"
EOF
cat >"$U/bin/sudo" <<EOF
#!/bin/sh
echo "\$*" >>"$U/sudo.log"; [ -e "$U/busy" ] && exit 32; grep -vxF "\$2" "$U/mounted" >"$U/m"; mv "$U/m" "$U/mounted"
EOF
printf '#!/bin/sh\nprintf "%%21s USER PID ACCESS COMMAND\\n%%s:\\n%%21s root kernel mount %%s\\n%%21s jonas 4242 f.... nautilus\\n" "" "$2" "" "$2" "" >&2\n' >"$U/bin/fuser"
chmod +x "$U"/bin/*
ok "mountpoints with a space" 'printf "%s\n" "/run/media/j/My Stick" "[SWAP]" >"$U/mounted"; [[ $(PATH=$U/bin:$PATH fab_mountpoints /dev/x) == "/run/media/j/My Stick" ]]'
ok "unmount via gio" 'printf "%s\n" "/run/media/j/My Stick" >"$U/mounted"; rm -f "$U/busy" "$U/sudo.log"; PATH=$U/bin:$PATH fab_unmount_device /dev/x && [[ ! -s $U/mounted && ! -e $U/sudo.log ]]'
ok "busy: names the holder" 'printf "%s\n" "/run/media/j/My Stick" >"$U/mounted"; touch "$U/busy"; ! PATH=$U/bin:$PATH fab_unmount_device /dev/x 2>"$U/err" && grep -q "in use: /run/media/j/My Stick" "$U/err" && grep -q "nautilus (pid 4242)" "$U/err" && ! grep -q kernel "$U/err" && grep -q "umount /run/media/j/My Stick" "$U/sudo.log"'
ok "busy: Nautilus gets a hint, no eject" 'grep -q "open another folder" "$U/err" && grep -q "do not eject" "$U/err"'
ok "busy, quiet: says nothing" 'printf "%s\n" "/run/media/j/My Stick" >"$U/mounted"; touch "$U/busy"; ! PATH=$U/bin:$PATH fab_unmount_device -q /dev/x 2>"$U/err" && [[ ! -s $U/err ]]'
ok "nothing mounted" 'rm -f "$U/busy"; : >"$U/mounted"; PATH=$U/bin:$PATH fab_unmount_device /dev/x'
rm -rf "$T"; exit $fail
