#!/usr/bin/env bash
# Fabric OS test VM :: drive the running VM through its QEMU monitor socket.
#
#   vm/ctl.sh type <text>        type text (letters, digits, space, - . / _ : & | > = quotes);
#                                on the de layout ":" arrives as "Ö" and y/z
#                                swap: send ":" as `key shift-dot`
#   vm/ctl.sh key <qemu-key>...  send keys, e.g. ret, esc, meta_l-ret, ctrl-alt-f2
#   vm/ctl.sh shot <file.png>    screenshot of the VM display (not with --gl:
#                                QEMU has no surface then; use grim in the guest)
#   vm/ctl.sh cmd <monitor cmd>  any raw monitor command
#
# See also vm/deploy.sh (working tree into the VM) and vm/grab.sh (screenshot).
set -euo pipefail

DIR=${FABRIC_VM_DIR:-$HOME/.local/share/fabric-os/vm}
SOCK=$DIR/monitor.sock
[[ -S $SOCK ]] || { echo "no monitor socket: is the VM running (vm/run.sh)?" >&2; exit 1; }

# The monitor needs a moment to read a line before the socket closes.
mon() { { printf '%s\n' "$@"; sleep 0.15; } | socat - "UNIX-CONNECT:$SOCK" >/dev/null; }

# Characters as QEMU key names. Keys are sent as on a US layout; the guest
# maps them through its own layout (de swaps y/z and moves - / _ :).
keyname() {
  case $1 in
    [a-z0-9]) echo "$1" ;;
    [A-Z]) echo "shift-${1,,}" ;;
    ' ') echo spc ;;
    -) echo minus ;;
    .) echo dot ;;
    /) echo slash ;;
    _) echo shift-minus ;;
    :) echo shift-semicolon ;;
    '&') echo shift-7 ;;
    '|') echo shift-backslash ;;
    '>') echo shift-dot ;;
    =) echo equal ;;
    "'") echo apostrophe ;;
    '"') echo shift-apostrophe ;;
    *) echo "unsupported character: $1" >&2; return 1 ;;
  esac
}

case ${1:-} in
  type)
    shift; text="$*"
    for (( i = 0; i < ${#text}; i++ )); do mon "sendkey $(keyname "${text:i:1}")"; done ;;
  key)
    shift; for k in "$@"; do mon "sendkey $k"; done ;;
  shot)
    out=${2:?file.png}; out=$(realpath -m "$out")
    mon "screendump $out -f png"
    for _ in 1 2 3 4 5 6 7 8 9 10; do [[ -s $out ]] && break; sleep 0.2; done
    [[ -s $out ]] && echo "$out" ;;
  cmd)
    shift; mon "$*" ;;
  *) sed -n '2,8s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
esac
