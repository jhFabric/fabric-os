#!/usr/bin/env bash
# fabric-user and fabric-users on stand-ins: ann and bob are admins, bob has
# no password, cat is a plain user. Nothing here touches a real account.
set -u
FABRIC_SH=$PWD/share/sh; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/bin" "$T/sudoers.d"
export FABRIC_SH T FABRIC_SUDOERS_D=$T/sudoers.d FABRIC_GREETD=$T/greetd FABRIC_USERS_HELPER=$PWD/libexec/fabric-users
stub() { { echo '#!/bin/bash'; cat; } >"$T/bin/$1"; chmod +x "$T/bin/$1"; }
stub getent <<'S'
grep -E "${2:+^$2:}" "$T/passwd"
S
stub id <<'S'
case $1 in -un) echo "$ME" ;; -nG) cat "$T/groups.${2:-$ME}" 2>/dev/null ;; *) grep -q "^$1:" "$T/passwd" ;; esac
S
stub passwd <<'S'
if [[ $1 == -S ]]; then [[ $2 == bob ]] && echo "bob L" || echo "$2 P"; else exit "$(cat "$T/passwd.rc" 2>/dev/null || echo 0)"; fi
S
stub gpasswd <<'S'
echo "gpasswd $*" >>"$T/log"; sed -i "s/\b$3\b//" "$T/groups.$2"
S
for c in useradd userdel usermod chown chmod; do stub $c <<<'echo "${0##*/} $*" >>"$T/log"'; done
stub pgrep <<'S'
[[ $2 == dan ]]
S
stub visudo <<'S'
exit 0
S
stub sudo <<'S'
case $1 in
  -l) grep -q wheel "$T/groups.$3" && echo "    (ALL : ALL) ALL"; [[ -e $T/own.$3 ]] && echo "    (ALL) ALL" ;;
  -k) ;; -n) ls "$FABRIC_SUDOERS_D"/90-* >/dev/null 2>&1 ;; *) SUDO_USER=$ME exec "$@" ;;
esac
S
export PATH="$T/bin:$PATH" ME=ann
reset() {
  rm -f "$T"/log "$T"/own.* "$T"/sudoers.d/* "$T/passwd.rc"; : >"$T/log"
  printf '%s\n' ann:x:1000:1000::/home/ann:/bin/bash bob:x:1001:1001::/home/bob:/bin/bash cat:x:1002:1002::/home/cat:/bin/bash dan:x:1003:1003::/home/dan:/bin/bash >"$T/passwd"
  echo wheel docker >"$T/groups.ann"; echo wheel >"$T/groups.bob"; echo x >"$T/groups.cat"; echo wheel >"$T/groups.dan"
  printf '[default_session]\nuser = "greeter"\n' >"$T/greetd"
}
bad=0
ok() { if eval "$2"; then :; else echo "FAIL $1"; bad=1; fi; }
# shellcheck disable=SC2034  # read inside ok's eval
U=bin/fabric-user
only_ann() { echo x >"$T/groups.dan"; }     # bob is in wheel but has no password
reset
ok "list" '[[ $($U list | head -3) == $'"'ann\tadmin · you\tann\nbob\tadmin\tbob\ncat\t\tcat'"' ]]'
ok "is" '$U is admin && ! $U is plain && $U is plain cat && ! $U is admin cat'
only_ann
ok "last admin keeps the rights" '! echo y | $U admin off ann >/dev/null 2>&1 && [[ ! -s $T/log ]]'
ok "no question answered, nothing done" '! echo n | $U admin off bob >/dev/null 2>&1 && [[ ! -s $T/log ]]'
reset; touch "$T/sudoers.d/90-fabric-nopasswd-1000"
ok "rights back: wheel, docker and the password rule" 'echo y | $U admin off ann >/dev/null && grep -q "ann docker" "$T/log" && grep -q "ann wheel" "$T/log" && [[ ! -e $T/sudoers.d/90-fabric-nopasswd-1000 ]]'
reset; touch "$T/own.bob"
ok "a rule of its own is reported" '! echo y | $U admin off bob >"$T/out" 2>&1 && grep -q "still use sudo" "$T/out"'
reset
ok "admin on without a wheel rule adds it" 'echo y | $U admin on cat >/dev/null && grep -q "usermod -aG wheel cat" "$T/log" && grep -q "^%wheel ALL" "$T/sudoers.d/10-fabric-wheel"'
ok "not yourself" '! printf "y\nn\n" | $U remove ann >/dev/null 2>&1 && ! grep -q userdel "$T/log"'
ok "not while logged in" '! printf "y\nn\n" | $U remove dan >/dev/null 2>&1 && ! grep -q userdel "$T/log"'
ok "home stays by default" 'printf "y\n\n" | $U remove cat >/dev/null && grep -qx "userdel cat" "$T/log"'
ok "home goes when wanted" 'printf "y\ny\n" | $U remove bob >/dev/null && grep -qx "userdel -r bob" "$T/log"'
reset; printf '[initial_session]\nuser = "cat"\n' >>"$T/greetd"
ok "not the autologin user" '! printf "y\nn\n" | $U remove cat >/dev/null 2>&1 && ! grep -q userdel "$T/log"'
reset
ok "system accounts are out of reach" '! ME=ann sudo "$FABRIC_USERS_HELPER" remove root keep 2>/dev/null && [[ ! -s $T/log ]]'
ok "add" 'printf "eve\nEve E\ny\n" | $U add >/dev/null; grep -q "useradd -m -s /bin/bash -c Eve E eve" "$T/log" && grep -q "usermod -aG wheel eve" "$T/log"'
reset
ok "add: bad and taken names" '! echo "Eve" | $U add >/dev/null 2>&1 && ! echo "-x" | $U add >/dev/null 2>&1 && ! echo cat | $U add >/dev/null 2>&1 && [[ ! -s $T/log ]]'
echo 1 >"$T/passwd.rc"
ok "add: no password, no account" '! printf "eve\n\nn\n" | $U add >/dev/null 2>&1 && grep -q "userdel -r eve" "$T/log"'
reset
ok "nopasswd on" 'echo y | $U nopasswd >/dev/null && [[ $(cat "$T/sudoers.d/90-fabric-nopasswd-1000") == "#1000 ALL=(ALL:ALL) NOPASSWD: ALL" ]] && $U is nopasswd'
ok "nopasswd off" '$U nopasswd >/dev/null && ! $U is nopasswd'
ok "nopasswd only for admins" '! echo y | ME=cat $U nopasswd on >/dev/null 2>&1 && ! ls "$T"/sudoers.d/90-* 2>/dev/null'
((bad)) || echo "users: ok"
exit $bad
