#!/usr/bin/env bash
# Fabric OS test VM :: install plain Arch with archinstall, unattended — the
# official base (docs/adr/0004), in the layout the README recommends:
# GPT, 1 GiB ESP at /boot, LUKS2 root with btrfs (@ @home @log @pkg,
# zstd), systemd-boot, NetworkManager, zram, a user in wheel, sshd.
#
#   vm/run.sh --iso &      # boot the installer ISO first
#   vm/archinstall.sh      # wait for the ISO, then install onto /dev/vda
#
# Test values only (this is a throw-away VM): user $FABRIC_VM_USER (default
# your user name), password and LUKS passphrase "fabric". The installed
# system lets that user in with ~/.ssh/venus-to-fabric-vm (`ssh fabric-vm`)
# and gives it passwordless sudo through /etc/sudoers.d/90-vm-test, so
# scripts can run sudo without a terminal (a test VM convenience, not part
# of Fabric OS).
#
# How the key reaches the ISO: vm/ctl.sh types one curl command into the
# ISO's console, which fetches the public key from a one-shot HTTP server on
# the host (10.0.2.2 inside QEMU's user network).
set -euo pipefail
cd "$(dirname "$0")/.."

DIR=${FABRIC_VM_DIR:-$HOME/.local/share/fabric-os/vm}
VMUSER=${FABRIC_VM_USER:-$USER}
KEY=${FABRIC_VM_KEY:-$HOME/.ssh/venus-to-fabric-vm}
PASS=fabric
SSH=(ssh -p "${FABRIC_VM_PORT:-2222}" -i "$KEY" -o IdentitiesOnly=yes -o StrictHostKeyChecking=no
     -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5 -o BatchMode=yes root@localhost)
[[ -f $KEY.pub ]] || { echo "no $KEY.pub: ssh-keygen -t ed25519 -f $KEY" >&2; exit 1; }
[[ -S $DIR/monitor.sock ]] || { echo "the VM is not running: vm/run.sh --iso" >&2; exit 1; }

echo "==> Waiting for the ISO's console (up to 3 min)"
srv=$(mktemp -d)
trap 'kill "$http" 2>/dev/null || true; rm -rf "$srv"' EXIT
cp "$KEY.pub" "$srv/k"
python3 -m http.server 8765 --bind 127.0.0.1 --directory "$srv" >/dev/null 2>&1 &
http=$!
for i in $(seq 36); do
  sleep 5
  vm/ctl.sh key ret
  vm/ctl.sh type "mkdir -p /root/.ssh && curl -fso /root/.ssh/authorized_keys http://10.0.2.2:8765/k"
  vm/ctl.sh key ret
  sleep 2
  "${SSH[@]}" true 2>/dev/null && break
  (( i < 36 )) || { echo "no SSH into the ISO" >&2; exit 1; }
done
echo "  ssh into the ISO works"

echo "==> archinstall configuration for /dev/vda"
cfg=$(mktemp -d)
"${SSH[@]}" "lsblk -bdno SIZE /dev/vda" >"$cfg/size"
python3 - "$(cat "$cfg/size")" "$VMUSER" "$(cat "$KEY.pub")" "$cfg" <<'PY'
import json, sys
size_b, user, pubkey, out = int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]
MiB = 1024 * 1024
total = size_b // MiB
sect = {"value": 512, "unit": "B"}
mib = lambda v: {"value": v, "unit": "MiB", "sector_size": sect}
esp = {"obj_id": "esp", "status": "create", "type": "primary", "start": mib(1), "size": mib(1024),
       "fs_type": "fat32", "mountpoint": "/boot", "mount_options": [], "flags": ["boot", "esp"],
       "dev_path": None, "btrfs": []}
root = {"obj_id": "root", "status": "create", "type": "primary", "start": mib(1025),
        "size": mib(total - 1025 - 1), "fs_type": "btrfs", "mountpoint": None,
        "mount_options": ["compress=zstd"], "flags": [], "dev_path": None,
        "btrfs": [{"name": "@", "mountpoint": "/"}, {"name": "@home", "mountpoint": "/home"},
                  {"name": "@log", "mountpoint": "/var/log"}, {"name": "@pkg", "mountpoint": "/var/cache/pacman/pkg"}]}
config = {
    "disk_config": {"config_type": "manual_partitioning",
                    "device_modifications": [{"device": "/dev/vda", "wipe": True, "partitions": [esp, root]}],
                    "disk_encryption": {"encryption_type": "luks", "partitions": ["root"], "lvm_volumes": []}},
    "bootloader_config": {"bootloader": "Systemd-boot", "uki": False, "removable": True},
    "hostname": "fabric-vm",
    "kernels": ["linux"],
    "locale_config": {"kb_layout": "de-latin1", "sys_lang": "en_US.UTF-8", "sys_enc": "UTF-8"},
    "timezone": "Europe/Berlin",
    "ntp": True,
    "network_config": {"type": "nm"},
    "swap": {"enabled": True},
    "packages": ["openssh", "git", "sudo"],
    "services": ["sshd"],
    "custom_commands": [
        f"install -d -m700 -o {user} -g {user} /home/{user}/.ssh",
        f"echo '{pubkey}' > /home/{user}/.ssh/authorized_keys",
        f"chown {user}:{user} /home/{user}/.ssh/authorized_keys",
        f"echo '{user} ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/90-vm-test",
        "chmod 440 /etc/sudoers.d/90-vm-test",
    ],
}
creds = {"encryption_password": "fabric", "root_enc_password": None,
         "users": [{"username": user, "!password": "fabric", "sudo": True}]}
del creds["root_enc_password"]
json.dump(config, open(f"{out}/config.json", "w"), indent=2)
json.dump(creds, open(f"{out}/creds.json", "w"), indent=2)
PY
scp -q -P "${FABRIC_VM_PORT:-2222}" -i "$KEY" -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  -o LogLevel=ERROR "$cfg/config.json" "$cfg/creds.json" root@localhost:/root/
rm -rf "$cfg"

# Packages the host has already, served by the caller (vm/matrix.sh).
if [[ -n ${FABRIC_VM_CACHE:-} ]]; then
  "${SSH[@]}" "sed -i -e '/^\[options\]/a DisableDownloadTimeout' -e '/^\[\(core\|extra\)\]/a CacheServer = $FABRIC_VM_CACHE' /etc/pacman.conf"
fi

echo "==> archinstall (silent)"
"${SSH[@]}" "archinstall --config /root/config.json --creds /root/creds.json --silent --skip-version-check" ||
  { echo "archinstall failed; log: ${SSH[*]} cat /var/log/archinstall/install.log" >&2; exit 1; }
echo "==> Done. Power off the ISO (ssh … poweroff), then boot the disk: vm/run.sh"
echo "    The LUKS passphrase is \"$PASS\"; then: ssh fabric-vm"
