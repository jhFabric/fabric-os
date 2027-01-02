#!/usr/bin/env bash
# Fabric OS :: what vm/matrix.sh runs inside a test machine: one stage a call.
# Never run this on a real system: it installs, removes and reboots at will.
set -u
[[ $(</etc/hostname) == fabric-vm* ]] || { echo "only for the test machine"; exit 1; }
M=/var/tmp/matrix

add_repo() {
  cd /var/tmp || return
  local f
  for f in repo.asc repo.fingerprint; do curl -fsSLO "https://raw.githubusercontent.com/jhFabric/fabric-os/main/share/keys/$f" || return; done
  sudo pacman-key --add repo.asc && sudo pacman-key --lsign-key "$(cat repo.fingerprint)" || return
  printf '\n[fabric]\nSigLevel = Required DatabaseRequired\nServer = https://github.com/jhFabric/fabric-os/releases/download/repo\n' |
    sudo tee -a /etc/pacman.conf >/dev/null
}

load() {   # CACHE DEPENDS…: into the package cache only, so the cases need little network
  sudo cp /etc/pacman.conf /var/tmp/pacman.conf
  sudo sed -i -e '/^\[options\]/a DisableDownloadTimeout' -e "/^\[\(core\|extra\)\]/a CacheServer = $1" /etc/pacman.conf
  shift
  sudo pacman -Syu --noconfirm && fetch "$@" || return
  sudo cp /var/tmp/pacman.conf /etc/pacman.conf && add_repo && sudo pacman -Sy || return
  # shellcheck disable=SC2046  # one argument per package
  sudo pacman -Sw --noconfirm $(pacman -Slq fabric | grep -v -- -debug)
}
fetch() {
  sudo pacman -Sw --noconfirm hyprland uwsm foot greetd "$@" || return
  sudo pacman -Sw --noconfirm plasma-desktop sddm konsole || return
  sudo pacman -Sw --noconfirm gnome-shell gdm gnome-session gnome-console
}

# --- checking -------------------------------------------------------------------
ok() { echo "ok - $*"; }
bad() { echo "FAIL - $*"; }
check() { local what=$1; shift; if "$@" >/dev/null 2>&1; then ok "$what"; else bad "$what"; fi; }
wait_for() {   # SECONDS COMMAND…
  local n=$1; shift
  while ((n-- > 0)); do "$@" >/dev/null 2>&1 && return 0; sleep 1; done
  return 1
}
# Everything under /etc and the boot entries, one checksum a line.
etc() {
  sudo find /etc /boot/loader \( -type f -o -type l \) ! -path '/etc/pacman.d/gnupg/*' ! -name '*.cache' \
    ! -name resolv.conf ! -name random-seed ! -name '*.pre-fabric' -print0 | sort -z |
    sudo xargs -0 -I{} sh -c 'if [ -L "{}" ]; then echo "$(readlink "{}")  {}"; else sha256sum "{}"; fi'
}
changed() { diff "$M/$1" "$M/$2" | sed -n 's/^[<>] .*  //p' | sort -u; }
# The same without what no one set: files of packages, what their install
# scripts and hooks write, units that Arch's own packages switch on for users,
# and the .pre-fabric copies, which stay on purpose (docs/host-modules.md).
foreign() {   # BEFORE AFTER
  local f
  while read -r f; do
    [[ -n $f ]] || continue
    pacman -Qo "$f" >/dev/null 2>&1 && continue
    case $f in
      *.pre-fabric.*|/etc/passwd*|/etc/group*|/etc/shadow*|/etc/gshadow*|/etc/.updated|/etc/shells) ;;
      /etc/ca-certificates/*|/etc/ssl/*|/etc/fonts/*|/etc/xml/*) ;;
      /etc/systemd/user/*) [[ $(readlink "$f") == /usr/lib/systemd/user/* && $f != *fabric* ]] || echo "$f" ;;
      *) echo "$f" ;;
    esac
  done < <(changed "$1" "$2")
}
session() {   # the environment of the running desktop
  export XDG_RUNTIME_DIR=/run/user/$UID DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/$UID/bus LANG=C.UTF-8
  WAYLAND_DISPLAY=$(cd "$XDG_RUNTIME_DIR" && find . -maxdepth 1 -name "wayland-[0-9]" -printf "%f\n" | sort | head -1)
  HYPRLAND_INSTANCE_SIGNATURE=$(ls -t "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -1)
  export WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE
}
lock_is() { [[ $(fabric-ipc lock state 2>/dev/null) == "$1" ]]; }
layer() { hyprctl layers | grep -q "namespace: $1"; }
fabric_packages() { pacman -Qq | grep '^fabric-'; }

# --- packages and setup ---------------------------------------------------------
install() {   # [core|published|old]: only the system; what [fabric] serves; an older build
  local list=("$M"/pkgs/*.zst)
  etc >"$M/etc.before"; pacman -Qq >"$M/packages.before"
  case ${1:-} in
    old) list=("$M"/old/*.zst) ;;
    core) list=("$M"/pkgs/fabric-{os,greeter,keyring}-[0-9r]*.zst) ;;
  esac
  # As docs/install.md says.
  # shellcheck disable=SC2046  # one argument per package
  if [[ ${1:-} == published ]]; then
    sudo pacman -Syu --noconfirm fabric-os &&
      sudo pacman -S --needed --noconfirm $(jq -r 'to_entries[] | select(.value.tier == "core") | "fabric-plugin-" + .key' /usr/share/fabric/plugin-index.json)
  else sudo pacman -U --noconfirm "${list[@]}"; fi || { bad "the packages install"; return 1; }
  ok "the packages install"
  etc >"$M/etc.packages"
  local foreign; mapfile -t foreign < <(foreign etc.before etc.packages)
  if ((${#foreign[@]})); then bad "the packages changed: ${foreign[*]}"; else ok "the packages change no setting"; fi
  local tools; tools=$(comm -13 "$M/packages.before" <(pacman -Qq) | grep -xE 'gcc|make|cmake|ninja|clang|rust|go|base-devel|yay|paru' | paste -sd' ')
  [[ -z $tools ]] && ok "no compiler, no AUR helper" || bad "came along: $tools"
}
# shellcheck disable=SC2120  # the caller is the dispatcher at the end
setup() {   # [--autologin USER]
  fabric-setup status
  sudo fabric-setup "$@" || { bad "fabric-setup"; return 1; }
  ok "fabric-setup"
  fabric-setup status
  etc >"$M/etc.setup"; sudo fabric-setup || bad "the second run"
  etc >"$M/etc.second"
  if cmp -s "$M/etc.setup" "$M/etc.second"; then ok "a second run changes nothing"
  else bad "a second run changed: $(changed etc.setup etc.second | paste -sd' ')"; fi
}

# --- the desktop ------------------------------------------------------------------
desktop() {
  wait_for 40 systemctl --user is-active -q fabric-session.target || { bad "the Fabric session starts"; systemctl --failed --no-legend; return; }
  session
  wait_for 20 lock_is unlocked && ok "the shell answers" || bad "the shell does not answer"
  check "bar" wait_for 10 layer fabric-bar
  local at; at=$(systemctl --user show -p ActiveEnterTimestampMonotonic --value fabric-session.target)
  at=$(((at - $(systemctl show -p ActiveEnterTimestampMonotonic --value systemd-user-sessions)) / 1000000))
  ((at < 9)) && ok "there $at s after the first login was possible" || bad "slow: $at s after the first login was possible"
  check "session name" grep -qz '^XDG_CURRENT_DESKTOP=Fabric:Hyprland' "/proc/$(systemctl --user show -p MainPID --value fabric-shell)/environ"
  local e; e=$(hyprctl configerrors | tr -d '\n '); [[ -z $e || $e == noerrors ]] && ok "no Hyprland errors" || bad "Hyprland: $e"
  e=$(systemctl --failed --no-legend --plain; systemctl --user --failed --no-legend --plain)
  [[ -z $e ]] && ok "no failed service" || bad "failed: $(awk '{print $1}' <<<"$e" | paste -sd' ')"
  for e in fabric-crash fabric-lock-on-sleep; do check "$e runs" systemctl --user is-active -q "$e"; done
  qs -c fabric ipc call menu open "" >/dev/null 2>&1; check "menu" wait_for 5 layer fabric-menu
  qs -c fabric ipc call menu close >/dev/null 2>&1
  e=$(journalctl --user -b -u fabric-shell -o cat | grep -E 'ReferenceError|TypeError|is not a type|Failed to load' | sort -u | head -5)
  [[ -z $e ]] && ok "no script errors in the shell" || bad "shell: $e"
}
defaults() {   # what the first login set up, without a question
  session
  [[ $(grep -cxE 'Color|ILoveCandy' /etc/pacman.conf) == 2 ]] && ok "pacman's colours and progress bar" || bad "pacman's look"
  # A fingerprint service that ignores the stop signal, as after a bad wake.
  local t
  printf '%s\n' '[Service]' "ExecStart=/usr/bin/bash -c 'trap \"\" TERM; while :; do sleep 1; done'" |
    sudo tee /run/systemd/system/fprintd.service >/dev/null
  sudo systemctl daemon-reload; sudo systemctl start fprintd; sleep 1
  t=$SECONDS; sudo systemctl stop fprintd; t=$((SECONDS - t))
  ((t >= 4 && t <= 8)) && ok "a hanging fprintd is gone after $t s" || bad "a hanging fprintd took $t s to stop"
  sudo rm /run/systemd/system/fprintd.service; sudo systemctl daemon-reload; sudo systemctl reset-failed fprintd 2>/dev/null
  check "the keyring" wait_for 20 test -s ~/.local/share/keyrings/default
  [[ $(gsettings get org.gnome.desktop.interface icon-theme) == *Yaru* ]] && ok "icon theme" || bad "icon theme"
  [[ $(gsettings get org.gnome.desktop.sound event-sounds) == false ]] && ok "no system sounds" || bad "system sounds"
  bash -ic 'alias ll' 2>/dev/null | grep -q eza && ok "the terminal" || bad "the terminal"
  layer fabric-menu && bad "a menu opened by itself" || ok "no question"
}
shell_pid() { systemctl --user show -p MainPID --value fabric-shell; }
crash() {
  session
  local old; old=$(shell_pid); kill -9 "$old"
  new_shell() { local p; p=$(shell_pid); [[ $p != 0 && $p != "$old" ]] && lock_is secure; }
  # Nobody knows what a crash left open: it comes back locked (ADR 0016).
  check "a killed shell is back within 10 s, locked" wait_for 10 new_shell
}
hang() {   # a shell that no longer answers, then the lock key's command
  session
  local old start; old=$(shell_pid)
  sleep 31   # a shell that has just started is left alone
  kill -STOP "$old"; start=$SECONDS
  fabric-ipc lock lock && ok "a hung shell: the lock request succeeds" || bad "the lock request with a hung shell"
  [[ $(hyprctl locked) == true ]] && ok "covered after $((SECONDS - start)) s" || bad "a hung shell leaves the desktop open"
  new_shell() { local p; p=$(shell_pid); [[ $p != 0 && $p != "$old" ]] && lock_is secure; }
  check "a new shell takes the lock over" wait_for 10 new_shell
}
suspend() {
  session
  lock_is unlocked || { bad "not unlocked before suspend"; return; }
  journalctl --user --sync 2>/dev/null; date +%s >"$M/slept"
  # The answer comes after the wake; the connection must not wait for it.
  # In the user's own services, as from the menu: an SSH login may not suspend.
  systemd-run --user --collect -q -p "StandardError=truncate:$M/sleep.out" fabric-sleep suspend
}
hung_suspend() {   # the same with a shell that no longer answers
  sleep 31; session; kill -STOP "$(shell_pid)"
  date +%s >"$M/slept"
  systemd-run --user --collect -q -p "StandardError=truncate:$M/sleep.out" fabric-sleep suspend
}
hung_outside() {   # the same past Fabric: nothing can lock in time
  sleep 31; session; lock_is unlocked || { bad "not unlocked before the outside suspend"; return; }
  kill -STOP "$(shell_pid)"; date +%s >"$M/slept"; : >"$M/sleep.out"
  sudo systemd-run --collect -q systemctl suspend -i
}
locked_soon() { session; check "locked within 20 s after $*" wait_for 20 lock_is secure; }
resumed() {
  session
  journalctl -k --since "@$(cat "$M/slept")" -o cat | grep -q 'PM: suspend entry' && ok "suspend $1 happened" || bad "suspend $1: $(cat "$M/sleep.out")"
  check "locked after wake $1" wait_for 8 lock_is secure
}
unlocked() { session; check "the password unlocks after $*" wait_for 10 lock_is unlocked; }

# Settings that a system service changes after the desktop's password prompt.
setting() {   # COMMAND…: returns when the prompt is there; the case types the password
  session
  systemd-run --user -q --collect --unit=matrix-setting -E WAYLAND_DISPLAY -E PATH "$@" || { bad "start: $*"; return; }
  check "$2 $3 asks in the desktop" wait_for 10 layer fabric-polkit
}
setting_done() {   # COMMAND and what it prints then
  wait_for 40 eval '! systemctl --user is-active -q matrix-setting'
  local want=$1 got; shift
  got=$("$@" 2>&1); [[ $got == "$want" ]] && ok "$*: $want" || bad "$*: $got instead of $want"
}
# The Agents panel reads its providers from the plugin's plugin.json.
agents() {
  session; mkdir -p ~/.config/fabric; echo '{"right": {"add": ["agents"]}}' >~/.config/fabric/bar.json; sleep 3
  fabric-ipc bar toggle agents; sleep 2
  fabric-account list ai | grep -q "claude$" && ok "the AI labs come from the plugin" || bad "no AI labs"
  local e; e=$(journalctl --user -b -u fabric-shell -o cat | grep -E 'Agents.qml|TypeError|ReferenceError' | sort -u | head -3)
  [[ -z $e ]] && ok "the Agents panel" || bad "Agents: $e"
}
agents_off() { session; fabric-ipc bar toggle agents; rm ~/.config/fabric/bar.json; sleep 1; }

SETTINGS=(/etc/hostname /etc/locale.conf /etc/locale.gen /etc/localtime)
settings_before() { rm -rf "$M/settings"; mkdir "$M/settings"; sudo cp -a "${SETTINGS[@]}" "$M/settings/"; }
settings_back() {
  local f; for f in "${SETTINGS[@]}"; do sudo cp -aT --remove-destination "$M/settings/${f##*/}" "$f"; done
  sudo systemctl restart systemd-hostnamed systemd-timedated systemd-localed
  sudo hostnamectl hostname --transient ""; setting_done fabric-vm hostnamectl hostname
}
old_dns() {   # custom servers from before r399
  printf '%s\n' '# Fabric OS: Menu › Setup › Control Center › Network › DNS' '[global-dns-domain-*]' servers=9.9.9.9 |
    sudo tee /etc/NetworkManager/conf.d/20-fabric-dns.conf >/dev/null
  sudo systemctl reload NetworkManager; setting_done "Custom: 9.9.9.9" fabric-network dns
}
old_dns_gone() {
  check "the old DNS file is gone" test ! -e /etc/NetworkManager/conf.d/20-fabric-dns.conf
  sudo systemctl restart NetworkManager; sleep 3
  setting_done "Custom: 1.1.1.1 9.9.9.9" fabric-network dns
  # Without systemd-resolved, NetworkManager writes resolv.conf itself.
  local used; used=$(resolvectl dns 2>/dev/null; cat /etc/resolv.conf)
  grep -q '1\.1\.1\.1' <<<"$used" && ok "the resolver uses them" || bad "resolver: $(paste -sd' ' <<<"$used")"
}

bare() {
  session
  local left; left=$(fabric_packages | grep '^fabric-plugin-' | paste -sd' ')
  [[ -z $left ]] && ok "no plugin installed" || bad "plugins: $left"
  check "launcher" sh -c 'qs -c fabric ipc call menu open apps && sleep 1 && hyprctl layers | grep -q fabric-menu'
  qs -c fabric ipc call menu close >/dev/null 2>&1
  notify-send matrix test; check "notification" wait_for 5 layer fabric-notifications
  fabric-ipc lock lock; check "lock" wait_for 8 lock_is secure
}

# Somebody else's installation on the same boot partition.
OTHER=/boot/loader/entries/other.conf
other_entry() {
  printf 'title Other\nlinux /other/vmlinuz\ninitrd /other/initramfs.img\noptions root=UUID=11111111-2222-3333-4444-555555555555 rw\n' | sudo tee $OTHER >/dev/null
  sudo sha256sum $OTHER | tee "$M/other" >/dev/null; ok "another boot entry"
}
entry_kept() { sudo sha256sum -c --quiet "$M/other" && ok "the other boot entry is untouched" || bad "the other boot entry: $(sudo cat $OTHER)"; }
checkout() {   # install.sh from a clone, as a developer does
  sudo pacman -Syu --noconfirm git >/dev/null; git clone -q "$M/repo.bundle" ~/fabric-os || { bad "the clone"; return; }
  (cd ~/fabric-os && ./install.sh --yes --autologin) && ok "install.sh" || { bad "install.sh"; return; }
  local want; want=.r$(git -C ~/fabric-os rev-list --count HEAD).g
  [[ $(pacman -Q fabric-os) == *"$want"* ]] && ok "the package is this checkout" || bad "$(pacman -Q fabric-os) is not $want"
  [[ -z $(git -C ~/fabric-os status --short) ]] && ok "the checkout stays clean" || bad "changed: $(git -C ~/fabric-os status --short | paste -sd' ')"
}

# --- two users --------------------------------------------------------------------
second_user() { sudo useradd -m -G wheel second && echo 'second:fabric' | sudo chpasswd && ok "second user"; }
greeter() {
  check "the login screen runs" wait_for 30 pgrep -u greeter -f quickshell\|qs
  grep -q '^\[initial_session\]' /etc/greetd/config.toml && bad "somebody is signed in by themselves" || ok "nobody is signed in by themselves"
  fabric-setup status | grep '^autologin' | grep -q 'off' && ok "autologin is off" || bad "autologin"
}
choices() {
  local id=reminders
  fabric-user-init; sudo -iu second fabric-user-init
  as_second() { sudo -iu second "$@"; }
  fabric-plugin disable "$id" && ok "switch off without a password" || bad "disable"
  fabric-plugin on "$id" && bad "still on for the first user" || ok "off for the first user"
  as_second fabric-plugin on "$id" && ok "still on for the second user" || bad "off for the second user, too"
  sudo pacman -Rn --noconfirm "fabric-plugin-$id" || bad "remove for the machine"
  as_second fabric-plugin adopt --check | grep -q "$id" && bad "the second user's update brings $id back" || ok "a removal holds for both"
}

# --- upgrade ----------------------------------------------------------------------
profile() {
  mkdir -p ~/profile ~/.config/fabric
  printf '{"right":{"remove":["keyboard"]}}\n' >~/profile/bar.json
  printf '# mine\nalias mine=true\n' >>~/.bashrc
  ln -sf ~/profile/bar.json ~/.config/fabric/bar.json
  mkdir -p ~/.config/btop; echo 'color_theme = "Default"' >~/.config/btop/btop.conf
  fabric-user-init; fabric-plugin disable reminders
  sha256sum ~/profile/bar.json ~/.config/btop/btop.conf >"$M/mine"; cp ~/.bashrc "$M/bashrc"; ok "profile"
}
own_key() {   # the user's Hyprland file, as a link into their profile
  mkdir -p ~/.config/hypr
  echo 'hl.bind("SUPER + F9", hl.dsp.exec_cmd("true"), { description = "Mine" })' >~/profile/user.lua
  ln -s ~/profile/user.lua ~/.config/hypr/user.lua; sha256sum ~/profile/user.lua >>"$M/mine"
}
old_desktop() {
  check "the old shell runs" wait_for 60 systemctl --user is-active -q fabric-shell
  session
  check "the old shell answers" wait_for 20 lock_is unlocked
  hyprctl binds | grep -q 'description: Mine' && ok "their key works before" || bad "their key before"
}
migrated() {
  session
  hyprctl binds | grep -q 'description: Mine' && ok "their key works" || bad "their key is gone"
  local s; s=$(fabric-setup status); echo "$s"
  grep -q 'not recorded' <<<"$s" && bad "modules not recorded" || ok "every module is recorded"
  for m in repo greeter autologin firewall services; do check "$m stays on" grep -Eq "^$m +on" <<<"$s"; done
  etc >"$M/etc.a"; sudo fabric-setup >/dev/null || bad "fabric-setup after the upgrade"; etc >"$M/etc.b"
  cmp -s "$M/etc.a" "$M/etc.b" && ok "fabric-setup changes nothing more" || echo "fabric-setup renews: $(changed etc.a etc.b | paste -sd' ')"
  # shellcheck disable=SC2046  # one argument per package
  check "every Fabric package is intact" pacman -Qkq $(fabric_packages)
  fabric-doctor --session && ok "fabric-doctor" || bad "fabric-doctor"
}
channel() {   # the released repository back, then testing on and off
  sudo sed -i "/^\\[fabric\\]/,/^\$/ { s|^Server.*|Server = https://github.com/jhFabric/fabric-os/releases/download/repo|; s|^SigLevel.*|SigLevel = Required DatabaseRequired| }" /etc/pacman.conf
  sudo rm -f /var/lib/pacman/sync/fabric.*   # the unsigned one of the upgrade
  cp /etc/pacman.conf "$M/pacman.conf"
  sudo fabric-setup apply testing && ok "testing on" || bad "testing on"
  [[ $(pacman-conf --repo-list | grep fabric | paste -sd' ') == "fabric-testing fabric" ]] && ok "testing comes first" || bad "the order of the repositories"
  local s; s=$(sudo pacman -Sy 2>&1 && pacman -Sl fabric-testing 2>&1 && pacman -Sl fabric 2>&1) || bad "the repositories: $s"
  grep -q '^fabric-testing fabric-os ' <<<"$s" && grep -q '^fabric fabric-os ' <<<"$s" && ! grep -q '^error' <<<"$s" &&
    ok "both serve fabric-os, signed" || bad "the repositories: $(grep -v plugin <<<"$s")"
  sudo fabric-setup revert testing; cmp /etc/pacman.conf "$M/pacman.conf" && ok "testing off, pacman.conf as before" || bad "testing left something"
}
upgrade() {
  session
  # As a machine gets it: the installed version's own command, from a [fabric]
  # that holds the new packages. New dependencies must come along.
  local repo=/var/tmp/fabric-repo old; old=$(pacman -Q fabric-os)
  command install -d -m755 $repo; command install -m644 "$M"/pkgs/*.zst $repo
  (cd $repo && repo-add -q fabric.db.tar.gz ./*.zst) || { bad "the repository"; return 1; }
  sudo sed -i "/^\\[fabric\\]/,/^\$/ { s|^Server.*|Server = file://$repo|; s|^SigLevel.*|SigLevel = Never| }" /etc/pacman.conf
  local p; mkdir -p "$M/published"
  for p in $(fabric_packages); do cp "/var/cache/pacman/pkg/$(pacman -Q "$p" | tr ' ' -)-any.pkg.tar.zst" "$M/published/" 2>/dev/null; done
  # pkg/publish.sh keeps one file per version; here they are built anew.
  sudo find /var/cache/pacman/pkg -name 'fabric-*' -delete
  yes '' 2>/dev/null | fabric-update fabric; local rc=${PIPESTATUS[1]}
  [[ $rc == 0 && $(pacman -Q fabric-os) != "$old" ]] && ok "fabric-update brings the upgrade" || { bad "the upgrade"; return 1; }
  local missing=() f n
  for f in $repo/fabric-*.pkg.tar.zst; do n=$(bsdtar -xOf "$f" .PKGINFO | sed -n 's/^pkgname = //p')
    ! pacman -Qq "$n" >/dev/null 2>&1 || [[ $f == *"/$(pacman -Q "$n" | tr ' ' -)-any.pkg.tar.zst" ]] || missing+=("$n"); done
  ((${#missing[@]} == 0)) && ok "every installed package is new" || bad "still old: ${missing[*]}"
  pacman -Qq fabric-keyring >/dev/null && ok "the signing keys came along" || bad "fabric-keyring"
  fabric-plugin adopt; fabric-user-init && ok "user setup" || bad "user setup"
  systemctl --user daemon-reload; systemctl --user start fabric-session.target
  # As fabric-update does; twice, the second time from this version to itself.
  for _ in 1 2; do systemctl --user try-restart fabric-lock-on-sleep.service fabric-crash.service; sleep 3; done
  [[ $(pgrep -u tester -xc journalctl) == 1 ]] && ok "one crash watcher" || bad "crash watchers: $(pgrep -u tester -xc journalctl)"
  hyprctl reload >/dev/null; fabric-shell-restart --if-running && ok "the shell restarts" || bad "shell restart"
}
downgrade() {   # back to what was there before the upgrade, as release.md says
  [[ $(ls "$M/published" | wc -l) == "$(fabric_packages | wc -l)" ]] || echo "kept: $(ls "$M/published" | paste -sd' ')"
  sudo pacman -U --noconfirm "$M"/published/*.zst && ok "the version before goes back in" || bad "the downgrade"
  # shellcheck disable=SC2046  # one argument per package
  check "every Fabric package is intact" pacman -Qkq $(fabric_packages)
}
kept() {
  sha256sum -c --quiet "$M/mine" && ok "the user's files are untouched" || bad "the user's files changed"
  # Fabric's line may have come in below what the user wrote, once.
  cmp -n "$(stat -c %s "$M/bashrc")" "$M/bashrc" ~/.bashrc && [[ $(grep -cF '/usr/share/fabric/bash/bashrc  # Fabric OS' ~/.bashrc) == 1 ]] &&
    ok "the user's .bashrc stays, with Fabric's line" || bad "the user's .bashrc"
  [[ -L ~/.config/fabric/bar.json ]] && ok "the link into the profile stays" || bad "the link is gone"
  fabric-plugin on reminders && bad "a switched-off plugin is on again" || ok "a switched-off plugin stays off"
  check "fabric-config check" fabric-config check
}

# --- beside another desktop ---------------------------------------------------------
other() {   # kde|gnome, signed in at boot; with an app chosen for every kind of file
  mkdir -p ~/.local/share/applications
  printf '[Desktop Entry]\nType=Application\nName=Theirs\nExec=/usr/bin/cat %%f\nMimeType=text/plain;inode/directory;text/html;image/png;\n' >~/.local/share/applications/theirs.desktop
  case $1 in
    kde) sudo pacman -S --noconfirm --needed plasma-desktop sddm konsole xdg-utils && sudo systemctl enable sddm
         sudo mkdir -p /etc/sddm.conf.d; printf '[Autologin]\nUser=tester\nSession=plasma\n' | sudo tee /etc/sddm.conf.d/test.conf ;;
    gnome) sudo pacman -S --noconfirm --needed gnome-shell gdm gnome-session gnome-console xdg-utils && sudo systemctl enable gdm
         printf '[daemon]\nAutomaticLoginEnable=True\nAutomaticLogin=tester\n' | sudo tee /etc/gdm/custom.conf ;;
  esac >/dev/null
  mkdir -p ~/.config
  printf '[Default Applications]\ntext/plain=theirs.desktop\ninode/directory=theirs.desktop\ntext/html=theirs.desktop\nimage/png=theirs.desktop\n' >~/.config/mimeapps.list
}
desk() { case $1 in kde) echo plasmashell ;; gnome) echo gnome-shell ;; esac; }
beside() {   # kde|gnome before|after
  check "$1 runs ($2)" wait_for 50 pgrep -u tester -x "$(desk "$1")"
  sleep 5; session
  { dconf dump / 2>/dev/null
    for t in text/plain inode/directory text/html image/png; do echo "$t $(XDG_CURRENT_DESKTOP=${1^^} xdg-mime query default $t)"; done
    tr '\0' '\n' <"/proc/$(pgrep -u tester -x "$(desk "$1")" | head -1)/environ" | grep -E '^(XDG_CURRENT_DESKTOP|QT_|GTK_|FABRIC)' | sort
  } >"$M/desk.$2"
  [[ $2 == after ]] || return 0
  if diff "$M/desk.before" "$M/desk.after"; then ok "$1 is as before"; else bad "$1 changed: $(diff "$M/desk.before" "$M/desk.after" | grep '^[<>]' | head -5 | paste -sd'|')"; fi
  local u; u=$(systemctl --user list-units 'fabric*' 'wayland-pipewire*' --no-legend --plain | awk '{print $1}' | paste -sd' ')
  [[ -z $u ]] && ok "no Fabric service in $1" || bad "in $1 run: $u"
}
guest_of() {
  local dm=sddm; [[ $1 != gnome ]] || dm=gdm
  [[ $(readlink /etc/systemd/system/display-manager.service) == *"/$dm.service" ]] && ok "$dm stays the login screen" || bad "the login screen changed"
  fabric-setup status | grep '^greeter' | grep -q 'off: ' && ok "the greeter module says why it is off" || bad "greeter module"
}
pick() {
  case $1 in
    kde) sudo sed -i 's/^Session=.*/Session=fabric/' /etc/sddm.conf.d/test.conf ;;
    gnome) sudo mkdir -p /var/lib/AccountsService/users
      printf '[User]\nSession=fabric\nSystemAccount=false\n' | sudo tee /var/lib/AccountsService/users/tester >/dev/null ;;
  esac
}
own_hyprland() {
  sudo pacman -S --noconfirm --needed hyprland uwsm foot greetd >/dev/null || { bad "Hyprland"; return 1; }
  mkdir -p ~/.config/hypr; echo 'hl.config({ general = { gaps_out = 33 } })' >~/.config/hypr/hyprland.lua
  sha256sum ~/.config/hypr/hyprland.lua >"$M/own"
  printf '[terminal]\nvt = 1\n[default_session]\ncommand = "agreety --cmd /bin/sh"\nuser = "greeter"\n[initial_session]\ncommand = "uwsm start -- hyprland.desktop"\nuser = "tester"\n' |
    sudo tee /etc/greetd/config.toml >/dev/null
  sudo systemctl enable greetd; install; setup; fabric-user-init
  fabric-setup status | grep '^greeter' | grep -q 'off: ' && ok "their greetd stays" || bad "their greetd was taken"
}
still_own() {
  check "their Hyprland runs" wait_for 40 pgrep -u tester -x Hyprland
  sleep 4; session
  sha256sum -c --quiet "$M/own" && ok "their hyprland.lua is untouched" || bad "their hyprland.lua changed"
  hyprctl getoption general:gaps_out | grep -q 33 && ok "their settings apply" || bad "their settings do not apply: $(hyprctl getoption general:gaps_out | head -1)"
  layer fabric-bar && bad "Fabric's bar is there" || ok "no Fabric bar"
  local u; u=$(systemctl --user list-units 'fabric*' --no-legend --plain | awk '{print $1}' | paste -sd' ')
  [[ -z $u ]] && ok "no Fabric service" || bad "running: $u"
  check "Fabric is a session of its own" test -f /usr/share/wayland-sessions/fabric.desktop
}

# --- somebody's own services ----------------------------------------------------------
THEIRS=(tlp firewalld chronyd)
their_services() {
  sudo systemctl disable --now systemd-timesyncd
  sudo pacman -Syu --noconfirm --needed tlp firewalld chrony >/dev/null && sudo systemctl enable --now "${THEIRS[@]}" && ok "their services" || bad "their services"
}
sd_encrypt() {   # the disk is unlocked by systemd in the boot image
  local id; id=$(sudo blkid -t TYPE=crypto_LUKS -o value -s UUID | head -1)
  sudo sed -i 's/^HOOKS=.*/HOOKS=(base systemd autodetect microcode modconf kms keyboard sd-vconsole block sd-encrypt filesystems fsck)/' /etc/mkinitcpio.conf
  sudo sh -c "sed -i 's/cryptdevice=[^ ]*/rd.luks.name=$id=root/' /boot/loader/entries/*.conf"
  [[ -n $id ]] && sudo grep -rq "rd.luks.name=$id" /boot/loader/entries && sudo mkinitcpio -P >/dev/null 2>&1 && ok "sd-encrypt" || bad "sd-encrypt"
  boot_files >"$M/boot"
}
boot_files() { sudo sh -c 'sha256sum /etc/mkinitcpio.conf /boot/loader/entries/*.conf; ls /etc/mkinitcpio.conf.d'; }
boot_kept() {
  [[ $(boot_files) == "$(<"$M/boot")" ]] && ok "boot image and entries stay" || bad "the boot files changed"
  fabric-setup status | grep '^splash' | grep -q 'off: .*sd-encrypt' && ok "the splash says why it is off" || bad "$(fabric-setup status | grep '^splash')"
}
still_theirs() {
  local u s
  for u in "${THEIRS[@]}"; do
    systemctl is-enabled -q "$u" && systemctl is-active -q "$u" && ok "$u stays on" || bad "$u: $(systemctl is-enabled "$u"), $(systemctl is-active "$u")"
  done
  for u in ufw power-profiles-daemon systemd-timesyncd; do
    systemctl is-enabled -q "$u" || systemctl is-active -q "$u" && bad "$u runs beside theirs" || ok "$u stays off"
  done
  sudo journalctl -b --no-pager | grep -iE "power-?profiles|Stopp.*TLP|tlp\.service" | head -12
  s=$(fabric-setup status); echo "$s"
  grep '^firewall' <<<"$s" | grep -q 'off: firewalld' && grep '^power' <<<"$s" | grep -q 'off: tlp' && ok "the modules say why they are off" || bad "the modules give no reason"
}

power_back() {   # TLP goes, the profiles come
  sudo systemctl disable --now tlp; sudo fabric-setup apply power && ok "the power module applies" || bad "apply power"
  systemctl is-enabled -q power-profiles-daemon && systemctl is-active -q power-profiles-daemon && ok "power profiles without TLP" || bad "no power profiles without TLP"
  # Names looked up another way: the module refuses, by name too.
  local out link; printf '[main]\ndns=none\n' | sudo tee /etc/NetworkManager/conf.d/theirs.conf >/dev/null; link=$(ls -l /etc/resolv.conf)
  out=$(sudo fabric-setup apply network 2>&1) && bad "the network module took over" || ok "the network module refuses"
  grep -q 'dns=none' <<<"$out" && [[ $(ls -l /etc/resolv.conf) == "$link" ]] && ok "and says why" || bad "network: $out"
}

# --- plugins and screens --------------------------------------------------------------
shell_errors() { journalctl --user -b -u fabric-shell -o cat | grep -E 'ReferenceError|TypeError|is not a type|Failed to load' | sort -u; }
key_list() { hyprctl binds -j | jq -r '.[] | "\(.modmask) \(.key) \(.keycode) \(.description)"' | sort; }
each_plugin() {   # off and on again, one at a time, then all at once
  session
  local ids id e before; mapfile -t ids < <(fabric-plugin list --json | jq -r 'if type == "array" then .[].id else keys[] end')
  ((${#ids[@]} > 10)) || { bad "the plugin list: ${ids[*]}"; return; }
  key_list >"$M/keys.before"; before=$(shell_pid)
  for id in "${ids[@]}"; do
    fabric-plugin disable "$id" >/dev/null || { bad "$id off"; continue; }
    sleep 1.5; e=$(hyprctl configerrors | tr -d '\n '; fabric-config check 2>&1 | grep -v 'Your configuration fits'; shell_errors)
    e=${e#noerrors}; e=$(sed '/^$/d' <<<"$e" | head -3)
    [[ -z $e ]] && ! fabric-plugin on "$id" && ok "without $id" || bad "without $id: $e"
    fabric-plugin enable "$id" >/dev/null || bad "$id on"
  done
  sleep 2; key_list >"$M/keys.after"
  cmp -s "$M/keys.before" "$M/keys.after" && ok "every key is back" || bad "keys: $(diff "$M/keys.before" "$M/keys.after" | grep '^[<>]' | head -4 | paste -sd'|')"
  for id in "${ids[@]}"; do fabric-plugin disable "$id" >/dev/null; done; sleep 2
  layer fabric-bar && lock_is unlocked && [[ $(shell_pid) == "$before" && -z $(shell_errors) ]] && ok "all off: the same shell still works" || bad "all off: $(shell_errors | head -3)"
  for id in "${ids[@]}"; do fabric-plugin enable "$id" >/dev/null; done; sleep 2
}
dictation_stub() {   # a Voxtype that only notes what it is told
  printf '#!/bin/sh\necho "$*" >>%s/voxtype\n' "$M" | sudo tee /usr/bin/voxtype >/dev/null; sudo chmod 755 /usr/bin/voxtype; : >"$M/voxtype"
}
dictated() {   # WHAT: one start and one stop since the last call
  sleep 1; local got; got=$(paste -sd, "$M/voxtype"); : >"$M/voxtype"
  [[ $got == "record start,record stop" ]] && ok "dictation stops when the key is let go: $*" || bad "dictation, $*: '$got'"
}
reload() { session; hyprctl reload >/dev/null; }
typing() {   # ready | arrived: text typed while META is down stays text
  session
  if [[ $1 == ready ]]; then
    hyprctl activeworkspace -j | jq .id >"$M/workspace"; rm -f "$M/typed"
    setsid foot --app-id=matrix.typed sh -c "stty -icanon; exec cat >$M/typed" >/dev/null 2>&1 & sleep 2; return
  fi
  wtype -- "Grüße, hallo welt 123"; sleep 1
  local got; got="$(cat "$M/typed") on $(hyprctl activeworkspace -j | jq .id)"; layer fabric-menu && got+=" with the menu"
  pkill -f matrix.typed
  [[ $got == "Grüße, hallo welt 123 on $(<"$M/workspace")" ]] && ok "text typed while META is down arrives and runs no shortcut" || bad "typed while META is down: '$got'"
}
apps() {   # open|closed after WHAT
  session; sleep 1; local is=closed; if layer fabric-menu; then is=open; fi
  [[ $is == "$1" ]] && ok "the apps are $1 after ${*:2}" || bad "the apps are $is after ${*:2}"
}
ms() { echo $(($(date +%s%N) / 1000000)); }
times() {   # from the request until the compositor has the surface
  session
  local n at list=() first
  for n in $(seq 11); do
    at=$(ms); fabric-ipc menu open "" >/dev/null; until layer fabric-menu || (($(ms) - at > 5000)); do :; done; list+=($(($(ms) - at)))
    fabric-ipc menu close >/dev/null; sleep 0.7
  done
  n=$(printf '%s\n' "${list[@]}" | sort -n | sed -n 6p); ((n < 1000)) && ok "the menu opens in $n ms (${list[*]})" || bad "the menu takes $n ms (${list[*]})"
  at=$(ms); fabric-shell-restart; until layer fabric-bar && lock_is unlocked || (($(ms) - at > 20000)); do :; done; first=$(($(ms) - at))
  ((first < 8000)) && ok "a restarted shell shows its bar after $first ms" || bad "a restarted shell takes $first ms"
}
other_api() {   # a plugin package for a plugin API this system does not have
  local d=/var/tmp/future out; mkdir -p $d
  printf '%s\n' 'pkgname = fabric-plugin-future' 'pkgbase = fabric-plugin-future' 'pkgver = 1-1' 'pkgdesc = test' \
    'arch = any' 'size = 0' 'depend = fabric-plugin-api=99' >$d/.PKGINFO
  (cd $d && bsdtar -cf future-1-1-any.pkg.tar.zst --zstd .PKGINFO)
  out=$(LC_ALL=C sudo pacman -U --noconfirm $d/future-1-1-any.pkg.tar.zst 2>&1)
  grep -q 'fabric-plugin-api=99' <<<"$out" && ! pacman -Qq fabric-plugin-future >/dev/null 2>&1 && ok "a plugin for another API is refused" || bad "another API: $out"
}
screens() {   # unlocked|secure: a second screen comes and goes ten times
  session
  wait_for 5 lock_is "$1" || { bad "not $1"; return; }
  local pid kids n; pid=$(shell_pid) kids=$(pgrep -cP "$pid")
  for n in $(seq 10); do
    hyprctl output create headless matrix-screen >/dev/null; sleep 1
    [[ $(hyprctl monitors -j | jq length) == 2 ]] || bad "screen $n did not come"
    hyprctl output remove matrix-screen >/dev/null; sleep 0.7
  done
  sleep 2
  [[ $(shell_pid) == "$pid" ]] && lock_is "$1" && ok "ten screens later the shell is the same ($1)" || bad "the shell after ten screens ($1)"
  n=$(hyprctl layers | grep -c 'namespace: fabric-bar'); [[ $n == 1 ]] && ok "one bar" || bad "$n bars"
  n=$(pgrep -cP "$pid"); ((n <= kids)) && ok "no process left over" || bad "processes: $kids before, $n after"
}
lock_now() { session; fabric-ipc lock lock; wait_for 10 lock_is secure && ok "locked" || bad "locked"; }

# --- out again ----------------------------------------------------------------------
remove() {
  fabric-user-init --remove || bad "fabric-user-init --remove"
  sudo fabric-setup revert --all && ok "every module goes back" || bad "revert --all"
  # shellcheck disable=SC2046  # one argument per package
  sudo pacman -Rn --noconfirm $(fabric_packages) && ok "the packages go" || bad "pacman -Rn"
  etc >"$M/etc.after"
}
gone() {
  # Packages that came as dependencies stay, and so do their files.
  local left; mapfile -t left < <(foreign etc.before etc.after)
  if ((${#left[@]})); then bad "left in /etc: ${left[*]}"; else ok "/etc is as before"; fi
  # The image has [fabric] from its preparation; fabric-setup did not add it.
  grep -rIl 'Fabric OS' /etc 2>/dev/null | grep -v pre-fabric | grep . && bad "Fabric files in /etc" || ok "no Fabric file in /etc"
  [[ ! -e /var/lib/fabric/setup ]] && ok "no setup state" || bad "/var/lib/fabric/setup: $(ls /var/lib/fabric/setup | paste -sd' ')"
  check "pacman still updates" sudo pacman -Syu --noconfirm
}
again() {   # installed a second time: the same as the first
  cp "$M/etc.setup" "$M/etc.first"
  install; setup --autologin tester
  local other; mapfile -t other < <(foreign etc.first etc.setup)
  if ((${#other[@]})); then bad "the second installation differs: ${other[*]}"; else ok "installed again it is the same"; fi
}

stage=$1; shift
"$stage" "$@"
exit 0
