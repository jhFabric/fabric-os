#!/usr/bin/env bash
# Fabric OS :: stage 3 — put the Fabric OS defaults in place.
#
# Runs as the normal user after stage 2. Never overwrites a file that differs
# from the default without keeping a copy (<file>.pre-fabric).
#
#   install/install-defaults.sh
#
# Today: greetd autologin into Hyprland (via uwsm), the Hyprland config, the
# Base16 palette, the shell (bar and menu), the Fabric OS commands, a
# keyring that needs no password after the autologin, idle held off while
# media plays, and the Plymouth boot splash with the LUKS prompt.
set -euo pipefail

die() { echo "install-defaults: $*" >&2; exit 1; }
step() { printf '\n==> %s\n' "$*"; }
[[ $EUID != 0 ]] || die "run as the normal user; sudo is used where needed"

REPO=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
D=$REPO/defaults

# place <src> <dest> [sudo]: copy, keeping a differing existing file.
place() {
  local src=$1 dest=$2 run=()
  [[ ${3:-} == sudo ]] && run=(sudo)
  # A link belongs to whoever placed it (jh-desktop-kit's link.sh): cp would
  # write through it into that repository (venus's ~/.bash_profile,
  # 2026-12-07). Such a file is left alone.
  if "${run[@]}" test -L "$dest"; then
    echo "  $dest: kept, a link to $("${run[@]}" readlink "$dest")"
    return 0
  fi
  if "${run[@]}" test -f "$dest" && ! "${run[@]}" cmp -s "$src" "$dest"; then
    "${run[@]}" cp -a "$dest" "$dest.pre-fabric"
  fi
  # Written in place, not replaced: Hyprland reloads its config the moment
  # the file changes and reports an error if it is briefly missing.
  "${run[@]}" mkdir -p "$(dirname "$dest")"
  "${run[@]}" cp "$src" "$dest"
  "${run[@]}" chmod 644 "$dest"
  echo "  $dest"
}

step "greetd: autologin $USER into Hyprland"
tmp=$(mktemp)
sed "s/@USER@/$USER/" "$D/greetd/config.toml" > "$tmp"
place "$tmp" /etc/greetd/config.toml sudo
rm -f "$tmp"
sudo systemctl enable greetd.service
sudo systemctl set-default graphical.target

step "System services (as on helios and venus)"
# Printing (socket-activated), mDNS for printers and .local names, DNS through
# systemd-resolved, power profiles, weekly TRIM, Bluetooth, time sync; on venus
# also USB printers over IPP (ipp-usb) and the MX Master buttons (logid). A unit
# whose package is missing is skipped. Starts now; the DNS switch is complete
# after the next boot, when NetworkManager hands its servers to resolved.
for u in cups.socket avahi-daemon.service systemd-resolved.service power-profiles-daemon.service \
         fstrim.timer bluetooth.service systemd-timesyncd.service ipp-usb.service logid.service; do
  if systemctl cat "$u" >/dev/null 2>&1; then sudo systemctl enable --now -q "$u" && echo "  $u"; fi
done
# logid misses a Bluetooth mouse that connects while it runs: a udev rule
# restarts it shortly after a Logitech device appears.
if systemctl cat logid.service >/dev/null 2>&1 &&
   ! cmp -s "$D/udev/90-fabric-logid.rules" /etc/udev/rules.d/90-fabric-logid.rules; then
  sudo install -Dm644 "$D/udev/90-fabric-logid.rules" /etc/udev/rules.d/90-fabric-logid.rules
  sudo udevadm control --reload
  echo "  udev rule: logid restart for Logitech devices"
fi
[[ $(readlink /etc/resolv.conf) == *stub-resolv.conf ]] ||
  sudo ln -sf ../run/systemd/resolve/stub-resolv.conf /etc/resolv.conf

step "Firewall (ufw): incoming denied, outgoing allowed"
# SSH stays reachable while sshd is enabled (Setup › Security › SSHD adds and
# removes that rule later). Rules of the old system come back with
# `fabric-carryover import`.
if command -v ufw >/dev/null; then
  sudo ufw default deny incoming >/dev/null
  sudo ufw default allow outgoing >/dev/null
  if systemctl is-enabled -q sshd.service 2>/dev/null; then sudo ufw allow ssh >/dev/null; fi
  sudo ufw --force enable >/dev/null
  sudo systemctl enable -q ufw.service
  sudo ufw status | sed 's/^/  /'
fi

step "Power key: system menu, not power-off; lid on mains power: no suspend"
place "$D/logind/10-fabric-power-key.conf" /etc/systemd/logind.conf.d/10-fabric-power-key.conf sudo
place "$D/logind/20-fabric-lid-on-power.conf" /etc/systemd/logind.conf.d/20-fabric-lid-on-power.conf sudo
# logind reads its configuration again on SIGHUP; no restart, no logout.
sudo systemctl kill -s HUP systemd-logind

step "Snapshots: the menu lists them without a password"
# visudo checks the rule first: a broken file in sudoers.d would lock out sudo.
sudo visudo -cqf "$D/sudoers/20-fabric-snapshots" &&
  sudo install -m440 "$D/sudoers/20-fabric-snapshots" /etc/sudoers.d/20-fabric-snapshots

step "Colour themes: the boot splash follows without a password"
# fabric-theme recolours Plymouth through exactly one root-owned helper
# (bin/fabric-plymouth-theme), allowed by this rule; it reads its sources
# from /usr/local/share/fabric/plymouth, root-owned too.
sudo visudo -cqf "$D/sudoers/21-fabric-plymouth-theme" &&
  sudo install -m440 "$D/sudoers/21-fabric-plymouth-theme" /etc/sudoers.d/21-fabric-plymouth-theme
for f in make-images.py fabric.script logo.png; do
  sudo install -Dm644 "$D/plymouth/$f" "/usr/local/share/fabric/plymouth/$f"
done
# The shipped themes (each a dark.yaml and a light.yaml), replaced as a
# whole; the user's own live in ~/.config/fabric/themes.
sudo rm -rf /usr/local/share/fabric/themes
sudo mkdir -p /usr/local/share/fabric/themes
sudo cp -r "$D"/theme/themes/. /usr/local/share/fabric/themes/
sudo chmod -R u=rwX,go=rX /usr/local/share/fabric/themes
ls "$D"/theme/themes | sed 's|^|  /usr/local/share/fabric/themes/|'

step "Fabric OS commands (/usr/local/bin)"
sudo install -Dm755 -t /usr/local/bin "$REPO"/bin/fabric-*
ls "$REPO"/bin | sed 's|^|  /usr/local/bin/|'

step "Quickshell's build recipe (/usr/local/share/fabric)"
# fabric-quickshell-rebuild builds Quickshell from it when it does not match
# the installed Qt (packages/quickshell/PKGBUILD explains why).
sudo install -Dm644 -t /usr/local/share/fabric/quickshell "$REPO"/packages/quickshell/PKGBUILD
echo "  /usr/local/share/fabric/quickshell/PKGBUILD"

step "Documentation (/usr/local/share/doc/fabric-os)"
# What Menu › Wiki opens.
sudo install -Dm644 -t /usr/local/share/doc/fabric-os "$REPO"/docs/*.md
ls "$REPO"/docs | sed 's|^|  /usr/local/share/doc/fabric-os/|'

step "Launchers and icons (/usr/local/share)"
# Fabric OS's own app launchers (Claude Code), for every user of the machine.
sudo install -Dm644 -t /usr/local/share/applications "$D"/applications/*.desktop
sudo install -Dm644 -t /usr/local/share/icons/hicolor/scalable/apps "$D"/icons/*.svg
sudo gtk-update-icon-cache -q -t /usr/local/share/icons/hicolor 2>/dev/null || true
ls "$D"/applications | sed 's|^|  /usr/local/share/applications/|'

step "Palette and shell"
# The colour theme (Menu › Setup › Cosmetics): fabric-theme writes the
# palette the shell reads and every app's colours from the chosen theme,
# JHPlateau dark until one is chosen. Hooks (jh-desktop-kit) run too.
fabric-theme apply --no-reload && echo "  colour theme: $(fabric-theme current)"
# Weather places: only the first time, the list is the user's from then on.
[[ -e $HOME/.config/fabric/weather.json ]] || place "$D/fabric/weather.json" "$HOME/.config/fabric/weather.json"
# The shell is replaced as a whole: it is code, not user configuration.
rm -rf "$HOME/.config/quickshell/fabric"
mkdir -p "$HOME/.config/quickshell"
cp -r "$REPO/shell" "$HOME/.config/quickshell/fabric"
echo "  $HOME/.config/quickshell/fabric"
# A running shell loses its file watchers when the folder is replaced and
# keeps showing the old menu (venus, 2026-12-09): restart it.
if pgrep -f "qs -c fabric$" >/dev/null && [[ -n ${WAYLAND_DISPLAY:-} ]]; then
  qs kill -c fabric >/dev/null 2>&1
  setsid uwsm app -- qs -c fabric >/dev/null 2>&1 &
  echo "  shell restarted"
fi

step "Icon theme"
# Yaru in the teal variant, as Omarchy's jhplateau theme had it on helios
# (Jonas, 2026-12-08). Without the package GTK falls back to heavy
# placeholder icons, so the setting waits for it.
if [[ -d /usr/share/icons/Yaru-prussiangreen ]]; then
  gsettings set org.gnome.desktop.interface icon-theme Yaru-prussiangreen && echo "  Yaru-prussiangreen"
else
  echo "  yaru-icon-theme missing (stage 2's core packages): icon theme left as it is"
fi

step "No system sounds"
# Jonas wants no system sounds (2026-12-09). Hyprland's bell is muted in
# hyprland.lua (misc.bell_sound); this turns off GTK's event and input sounds.
gsettings set org.gnome.desktop.sound event-sounds false
gsettings set org.gnome.desktop.sound input-feedback-sounds false
gsettings set org.gnome.desktop.wm.preferences audible-bell false
echo "  event sounds, input feedback sounds, audible bell: off"

step "Shell (bash)"
# Fabric OS's own ~/.bashrc and ~/.bash_profile: starship, zoxide, eza, fzf
# (Jonas, 2026-12-07). An imported Omarchy bashrc only loads Omarchy's files,
# which are gone; it is kept as ~/.bashrc.pre-fabric. Own additions belong in
# ~/.config/bash/user.bash.
place "$D/bash/bashrc" "$HOME/.bashrc"
place "$D/bash/bash_profile" "$HOME/.bash_profile"

step "Omarchy leftovers in terminal and Chromium configs"
# A home brought over from Omarchy (fabric-carryover import) includes theme
# files from ~/.local/state/omarchy and calls omarchy-* commands, which do not
# exist here. Those lines are commented out; the file is kept as *.pre-fabric.
# Chromium's flags loaded extensions from /usr/share/omarchy: every web app
# then opened with "Failed to load extension" (venus, 2026-12-08).
for f in "$HOME/.config/foot/foot.ini" "$HOME/.config/alacritty/alacritty.toml" \
         "$HOME/.config/kitty/kitty.conf" "$HOME/.config/tmux/tmux.conf" \
         "$HOME/.config/ghostty/config" "$HOME/.config/chromium-flags.conf"; do
  [[ -f $f ]] && grep -Eq '^[[:space:]]*[^#[:space:]].*(/omarchy/|omarchy-)' "$f" || continue
  cp -a "$f" "$f.pre-fabric"
  sed -Ei 's/^([[:space:]]*[^#[:space:]].*(\/omarchy\/|omarchy-).*)$/# Omarchy, off in Fabric OS: \1/' "$f"
  echo "  ${f/#$HOME/\~}"
done

step "Omarchy handlers in link and screen-share settings"
# Omarchy's ~/.config/hyprland-mimeapps.list sends http(s) to
# omarchy-browser.desktop, which does not exist here: links from apps then
# open nowhere or in a fallback. Those lines go, and a list left with no
# entry goes too, so mimeapps.list (Firefox) decides. Its xdph.conf names
# hyprland-preview-share-picker, an Omarchy package; without it the portal's
# own picker is used.
ml=$HOME/.config/hyprland-mimeapps.list
if [[ -f $ml ]] && grep -q '=omarchy-' "$ml"; then
  cp -a "$ml" "$ml.pre-fabric"
  sed -i '/=omarchy-[^;]*\.desktop$/d' "$ml"
  grep -q '^[^#[]' "$ml" || rm -f "$ml"
  echo "  ~/.config/hyprland-mimeapps.list"
fi
xd=$HOME/.config/hypr/xdph.conf
if [[ -f $xd ]] && grep -q 'custom_picker_binary = hyprland-preview-share-picker' "$xd" &&
   ! command -v hyprland-preview-share-picker >/dev/null; then
  sed -i '/custom_picker_binary = hyprland-preview-share-picker/d' "$xd"
  echo "  ~/.config/hypr/xdph.conf"
fi

step "Dead links and browser hosts into Omarchy"
# Omarchy links its agent skills into ~/.claude, ~/.codex, ~/.pi and others,
# and registers browser native-messaging hosts (copy URL, yt-dlp) in every
# Chromium-family profile. All point into /usr/share/omarchy; here they
# are dead, and an agent lists a skill it cannot read.
while IFS= read -r -d '' l; do
  [[ -e $l ]] && continue
  rm -f -- "$l" && echo "  ${l/#$HOME/\~}"
done < <(find "$HOME" -xdev -maxdepth 5 -type l -lname '/usr/share/omarchy/*' -print0 2>/dev/null)
for f in "$HOME"/.config/{,*/}*/NativeMessagingHosts/com.omarchy.*.json \
         "$HOME"/.mozilla/native-messaging-hosts/com.omarchy.*.json; do
  [[ -f $f ]] || continue
  [[ -e $(jq -r '.path // empty' "$f" 2>/dev/null) ]] && continue
  rm -f -- "$f" && echo "  ${f/#$HOME/\~}"
done

step "Omarchy's compose include in ~/.XCompose"
# Omarchy's ~/.XCompose includes /usr/share/omarchy/default/xcompose; the
# missing file fails the whole table, so dead keys and Compose stop working
# in every app (venus, 2026-12-08). The include becomes the locale's own
# table ("%L"); the user's sequences stay. Kept as ~/.XCompose.pre-fabric.
xc=$HOME/.XCompose
if [[ -f $xc ]] && grep -q '^include "/usr/share/omarchy/' "$xc"; then
  cp -a "$xc" "$xc.pre-fabric"
  sed -i -e 's|^include "/usr/share/omarchy/.*"$|include "%L"|' -e '/omarchy-restart-xcompose/d' "$xc"
  echo "  ~/.XCompose"
fi

step "Dead unit links from a restored home"
# A home brought over from Omarchy enables Omarchy's user services
# (omarchy-sleep-lock, owed, ...) through links in ~/.config/systemd/user/
# *.wants that point at packages Fabric OS does not install. They do
# nothing but fail; only links whose target is gone are removed.
while IFS= read -r -d '' link; do
  rm -f "$link" && echo "  ${link/#$HOME/\~}"
done < <(find "$HOME/.config/systemd/user" -path '*.wants/*' -xtype l -print0 2>/dev/null)

step "Keyring"
# As on helios: a keyring without a password of its own, so apps (Chromium,
# web apps, VS Code) can store secrets after the autologin without asking.
# The disk encryption (LUKS) protects it. An existing keyring is never touched.
K=$HOME/.local/share/keyrings
if [[ -e $K/default ]]; then
  echo "  kept: $K/$(cat "$K/default").keyring"
else
  mkdir -p "$K" && chmod 700 "$K"
  printf '[keyring]\ndisplay-name=Default keyring\nctime=%s\nmtime=0\nlock-on-idle=false\nlock-after=false\n' \
    "$(date +%s)" > "$K/Default_keyring.keyring"
  chmod 600 "$K/Default_keyring.keyring"
  echo Default_keyring > "$K/default"
  echo "  $K/Default_keyring.keyring (no password)"
fi

step "No idle while media plays (as on helios)"
# wayland-pipewire-idle-inhibit (AUR, helios's user packages) holds idle off
# while audio plays, so the lock screen (shell/lock) waits; browsers inhibit
# for video themselves. Enabled for the session when installed.
if systemctl --user cat wayland-pipewire-idle-inhibit.service >/dev/null 2>&1; then
  systemctl --user enable -q wayland-pipewire-idle-inhibit.service && echo "  wayland-pipewire-idle-inhibit"
else
  echo "  wayland-pipewire-idle-inhibit not installed: skipped"
fi

step "Launchers from a restored home"
# Web apps made on Omarchy (Chromium) are made again as Firefox web apps
# (firefoxpwa); Omarchy-only launchers move out of the apps menu (nothing is
# deleted). Does nothing on a fresh home or on a second run.
fabric-webapp-adopt

step "Boot splash: Plymouth with the LUKS prompt"
# Fabric OS's own theme (defaults/plymouth): the teal Arch logo on near-black;
# the encrypt hook asks for the passphrase through Plymouth. Plymouth comes
# with stage 2, so stage 1's initramfs has no splash yet: this step adds the
# plymouth hook (drop-in), "quiet splash" on the boot entries, and rebuilds
# the boot images only when something changed.
if command -v plymouth >/dev/null; then
  rebuild=0
  theme=/usr/share/plymouth/themes/fabric
  # lock.png: dropped 2026-12-08, removed from earlier installs.
  [[ -e $theme/lock.png ]] && sudo rm -f "$theme/lock.png" && rebuild=1
  for f in fabric.plymouth fabric.script logo.png entry.png bullet.png; do
    if ! sudo cmp -s "$D/plymouth/$f" "$theme/$f"; then
      sudo install -Dm644 "$D/plymouth/$f" "$theme/$f" && echo "  $theme/$f" && rebuild=1
    fi
  done
  if [[ $(plymouth-set-default-theme) != fabric ]]; then
    sudo plymouth-set-default-theme fabric && echo "  default theme: fabric" && rebuild=1
  fi
  dropin=/etc/mkinitcpio.conf.d/zz-fabric-plymouth.conf
  if ! sudo cmp -s "$D/mkinitcpio/zz-fabric-plymouth.conf" "$dropin"; then
    sudo install -Dm644 "$D/mkinitcpio/zz-fabric-plymouth.conf" "$dropin" && echo "  $dropin" && rebuild=1
  fi
  while IFS= read -r entry; do
    for word in quiet splash; do
      if ! sudo grep -qE "^options .*(^| )$word( |$)" "$entry"; then
        sudo sed -i "/^options / s/\$/ $word/" "$entry" && echo "  $entry: $word"
      fi
    done
  done < <(sudo find /boot/loader/entries -name 'fabric*.conf')
  if (( rebuild )); then
    echo "  rebuilding the boot images"
    sudo mkinitcpio -P >/dev/null
  fi
fi

step "Hyprland config"
place "$D/hypr/hyprland.lua" "$HOME/.config/hypr/hyprland.lua"

echo
echo "Done. Takes effect at the next boot (or: sudo systemctl restart greetd)."
