#!/usr/bin/env bash
# shellcheck disable=SC2054  # qemu options are comma lists
# Fabric OS :: the test matrix. Every case starts from the same fresh Arch
# system, on a copy of its own that is thrown away afterwards.
#
#   vm/matrix.sh prepare            once: install Arch (archinstall, LUKS and
#                                   btrfs) into the matrix's own image and load
#                                   the packages the cases need. --fresh repeats it
#   vm/matrix.sh                    every case, against packages built from this
#                                   checkout
#   vm/matrix.sh CASE…              only these
#   vm/matrix.sh list               the cases
#
# Options: -j N   cases at the same time (default 3; each takes 4 GiB)
#          -k     keep the disk copies and logs of cases that passed too
#
# FABRIC_MATRIX_FROM    the commit "migrate" starts from (default r363, the
#                       oldest version on a machine in use)
# FABRIC_MATRIX_CYCLES  how often "fresh" suspends (default 3; 50 before 1.0)
#
# Needs KVM, qemu-desktop, edk2-ovmf, socat and the key ~/.ssh/venus-to-fabric-vm
# (vm/archinstall.sh). No window opens. Everything lives in $FABRIC_MATRIX_DIR
# (default ~/.local/share/fabric-os/matrix), apart from the VM of vm/run.sh.
# Each case is a function case_NAME below; what runs inside the VM is a stage of
# vm/matrix-guest.sh.
set -uo pipefail
cd "$(dirname "$0")/.." || exit

DIR=${FABRIC_MATRIX_DIR:-$HOME/.local/share/fabric-os/matrix}
KEY=${FABRIC_VM_KEY:-$HOME/.ssh/venus-to-fabric-vm}
VMUSER=tester PASS=fabric
CODE=/usr/share/edk2/x64/OVMF_CODE.4m.fd VARS=/usr/share/edk2/x64/OVMF_VARS.4m.fd
OPT=(-i "$KEY" -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
     -o LogLevel=ERROR -o ConnectTimeout=3 -o BatchMode=yes -o ServerAliveInterval=5 -o ServerAliveCountMax=6)
jobs=3 keep=0 FROM=${FABRIC_MATRIX_FROM:-a93e306}

die() { echo "matrix: $*" >&2; exit 1; }
say() { printf '%s  %-10s %s\n' "$(date +%H:%M:%S)" "$NAME" "$*"; }

# --- one machine: $W its folder, $PORT its SSH port ---------------------------

start() {   # [extra qemu options]
  qemu-system-x86_64 -name "fabric-matrix-$NAME" -enable-kvm -machine q35 -cpu host -smp 4 -m 4G \
    -global ICH9-LPC.disable_s3=0 \
    -drive if=pflash,format=raw,readonly=on,file="$CODE" -drive if=pflash,format=raw,file="$W/vars.fd" \
    -drive file="$W/disk.qcow2",if=virtio,format=qcow2,discard=unmap,cache=unsafe \
    -nic "user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:$PORT-:22" \
    -device virtio-tablet -device virtio-keyboard -device virtio-vga -display none \
    -monitor "unix:$W/monitor.sock,server,nowait" -qmp "unix:$W/qmp.sock,server,nowait" "$@" >>"$W/qemu.log" 2>&1 &
  QEMU=$!
}
stop() { [[ -z ${QEMU:-} ]] || { kill "$QEMU" 2>/dev/null; wait "$QEMU" 2>/dev/null; QEMU=; }; }
ctl() { FABRIC_VM_DIR=$W vm/ctl.sh "$@"; }
guest() { ssh -p "$PORT" "${OPT[@]}" "$VMUSER@localhost" "$@"; }
up() { guest true 2>/dev/null; }

disk_reads() { { echo 'info blockstats'; sleep 0.4; } | timeout 3 socat - "UNIX-CONNECT:$W/monitor.sock" 2>/dev/null | awk '/^Read:/ { printf "%s ", $2 }'; }
# Boot and answer the disk prompt: it is there when the disk has gone quiet
# and nobody answers yet.
boot() {
  local end=$((SECONDS + 150)) before='' now quiet=0
  [[ -n ${QEMU:-} ]] && kill -0 "$QEMU" 2>/dev/null || start
  sleep 4
  while ((SECONDS < end)); do
    kill -0 "$QEMU" 2>/dev/null || { say "the machine went off"; return 1; }
    now=$(disk_reads)
    if [[ -n $now && $now == "$before" ]]; then quiet=$((quiet + 1)); else quiet=0; fi
    before=$now
    if ((quiet >= 2)); then
      up && return 0
      ctl type "$PASS"; ctl key ret; quiet=-4
    fi
    sleep 0.6
  done
  up && return 0
  ctl shot "$W/no-boot.png" >/dev/null; say "does not come up ($W/no-boot.png)"; return 1
}
reboot() {
  guest sudo systemctl poweroff 2>/dev/null
  for _ in $(seq 40); do kill -0 "$QEMU" 2>/dev/null || break; sleep 1; done
  stop; boot
}
halt() { guest sudo systemctl poweroff 2>/dev/null; for _ in $(seq 40); do kill -0 "$QEMU" 2>/dev/null || break; sleep 1; done; stop; }

# A stage of matrix-guest.sh; its lines "ok - …" and "FAIL - …" are the result.
stage() {
  say "$*"
  guest "bash /var/tmp/matrix/matrix-guest.sh $*" >>"$W/log" 2>&1
  local rc=$?
  (( rc == 0 )) || echo "FAIL - $* ended with status $rc" >>"$W/log"
}
note() { echo "$*" >>"$W/log"; }

# --- the image ------------------------------------------------------------------

install_arch() {   # a second try of prepare goes on after this
  rm -rf "$W"; mkdir -p "$W"
  FABRIC_VM_DIR=$DIR/iso vm/create.sh || die "no ISO"
  qemu-img create -q -f qcow2 "$W/disk.qcow2" 40G; cp "$VARS" "$W/vars.fd"
  say "Arch from the ISO"
  start -drive "file=$DIR/iso/archlinux-x86_64.iso,media=cdrom,if=none,id=iso,readonly=on" -device ide-cd,drive=iso,bootindex=0
  sleep 20
  FABRIC_VM_CACHE=$url FABRIC_VM_DIR=$W FABRIC_VM_PORT=$PORT FABRIC_VM_USER=$VMUSER vm/archinstall.sh >"$W/archinstall.log" 2>&1 ||
    die "archinstall failed ($W/archinstall.log)"
  sync; ssh -p "$PORT" "${OPT[@]}" root@localhost poweroff 2>/dev/null; sleep 8; stop
  touch "$W/installed"
}
prepare() {
  NAME=prepare W=$DIR/prepare PORT=2290
  for f in "$CODE" "$VARS" "$KEY.pub"; do [[ -f $f ]] || die "missing: $f"; done
  if [[ ${1:-} == --fresh ]]; then rm -rf "$DIR/arch.qcow2" "$DIR/arch.vars" "$W"; fi
  [[ ! -f $DIR/arch.qcow2 ]] || { echo "$DIR/arch.qcow2 is there (prepare --fresh repeats it)"; return; }
  # The host's package cache saves most of the download.
  python3 -m http.server 2291 --bind 127.0.0.1 --directory /var/cache/pacman/pkg >/dev/null 2>&1 &
  local cache=$! url=http://10.0.2.2:2291
  # shellcheck disable=SC2064  # the number is known now
  trap "kill $cache 2>/dev/null; stop" EXIT
  if [[ ! -f $W/installed ]]; then install_arch; fi
  boot || die "the new system does not start"
  say "loading packages"
  guest mkdir -p /var/tmp/matrix; scp -q -P "$PORT" "${OPT[@]}" vm/matrix-guest.sh "$VMUSER@localhost:/var/tmp/matrix/"
  guest "bash /var/tmp/matrix/matrix-guest.sh load $url $(cat plugins/*/plugin.json | jq -r '.package.depends // [] | .[]' | sort -u | paste -sd' ')" \
    >"$W/load.log" 2>&1 || die "loading failed ($W/load.log)"
  halt
  mv "$W/disk.qcow2" "$DIR/arch.qcow2"; mv "$W/vars.fd" "$DIR/arch.vars"
  say "ready: $(du -h "$DIR/arch.qcow2" | cut -f1)"
}

# --- the cases ------------------------------------------------------------------
source vm/matrix-cases.sh
names() { declare -F | sed -n 's/^declare -f case_//p'; }

run_case() {   # NAME PORT
  NAME=$1 PORT=$2 W=$DIR/run/$1 QEMU=
  rm -rf "$W"; mkdir -p "$W"
  qemu-img create -q -f qcow2 -F qcow2 -b "$DIR/arch.qcow2" "$W/disk.qcow2"; cp "$DIR/arch.vars" "$W/vars.fd"
  trap stop EXIT
  local t=$SECONDS
  if boot; then
    guest mkdir -p /var/tmp/matrix/pkgs
    scp -q -P "$PORT" "${OPT[@]}" vm/matrix-guest.sh "$VMUSER@localhost:/var/tmp/matrix/"
    scp -q -P "$PORT" "${OPT[@]}" "$DIR"/pkgs/*.zst "$VMUSER@localhost:/var/tmp/matrix/pkgs/"
    if [[ $1 == migrate ]]; then
      guest mkdir -p /var/tmp/matrix/old
      scp -q -P "$PORT" "${OPT[@]}" "$DIR/old-$FROM"/*.zst "$VMUSER@localhost:/var/tmp/matrix/old/"
    fi
    "case_$1"
  else note "FAIL - the machine does not start"; fi
  if grep -q '^FAIL' "$W/log"; then
    up && ctl shot "$W/failed.png" >/dev/null
    stop; say "FAILED after $((SECONDS - t)) s: $W/log"; grep '^FAIL' "$W/log"; return 1
  fi
  stop
  if ! grep -q '^ok' "$W/log"; then say "FAILED: nothing was checked"; return 1; fi
  say "passed: $(grep -c '^ok' "$W/log") checks in $((SECONDS - t)) s"
  (( keep )) || rm -f "$W/disk.qcow2"
}

cases=() fresh=
while (($#)); do
  case $1 in
    -h|--help) sed -n '3,29s/^# \{0,1\}//p' "$0"; exit ;;
    -j) jobs=${2:?-j N}; shift ;;
    -k) keep=1 ;;
    --fresh) fresh=--fresh ;;
    list) names; exit ;;
    prepare) cases+=(prepare) ;;
    *) declare -F "case_$1" >/dev/null || die "no case $1 (vm/matrix.sh list)"; cases+=("$1") ;;
  esac
  shift
done
if [[ ${cases[*]} == prepare ]]; then prepare $fresh; exit; fi
[[ -f $DIR/arch.qcow2 ]] || die "vm/matrix.sh prepare first"
((${#cases[@]})) || mapfile -t cases < <(names)
echo "Building the packages of $(git rev-parse --short HEAD)"
rm -rf "$DIR/pkgs"; pkg/build.sh "$DIR/pkgs" >"$DIR/build.log" 2>&1 || die "build failed ($DIR/build.log)"
if [[ " ${cases[*]} " == *" migrate "* && ! -e $DIR/old-$FROM/built ]]; then
  echo "Building the packages of $FROM"
  rm -rf "${DIR:?}/old-$FROM" "$DIR/source"; git worktree prune
  git worktree add -q --detach "$DIR/source" "$FROM" && "$DIR/source/pkg/build.sh" "$DIR/old-$FROM" >>"$DIR/build.log" 2>&1 &&
    touch "$DIR/old-$FROM/built" || die "build of $FROM failed ($DIR/build.log)"
  git worktree remove --force "$DIR/source"
fi

port=2300 failed=0
for c in "${cases[@]}"; do
  while (($(jobs -rp | wc -l) >= jobs)); do wait -n || failed=1; done
  port=$((port + 1)); run_case "$c" "$port" &
done
while (($(jobs -p | wc -l))); do wait -n || failed=1; done
echo; (( failed )) && { echo "The matrix found problems."; exit 1; }
echo "The matrix passed: ${cases[*]}"
