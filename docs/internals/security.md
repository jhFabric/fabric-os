# Security model

Fabric OS runs as the logged-in user. This page lists where root rights are
used, what is open to the network and which outside code is fetched.

## Root rights

- **Interactive sudo.** Commands that change the system (`pacman`, formatting a
  stick, snapshots, PAM changes) call `sudo` in a terminal, usually inside a
  `fabric-dialog` window, so the user types the password each time. Host name,
  time zone, formats and DNS are changed by the system's own services, which
  ask through the desktop's prompt (polkit).
- **Two password-free sudo rules** from the package, in `/etc/sudoers.d/` for
  the `wheel` group:
  - `20-fabric-snapshots` allows exactly one command line: `snapper … list
    --columns number,date,description` (reading the snapshot list for the
    menu).
  - `21-fabric-plymouth-theme` allows `/usr/lib/fabric/fabric-plymouth-theme`,
    a root-owned helper that accepts exactly five `rrggbb` colours, reads only
    root-owned sources, runs Python isolated (`-I`) and writes only the Fabric
    Plymouth theme folder before `mkinitcpio -P`.
- **Accounts** (*Menu › Setup › User*, `fabric-user`, since r359): admins are
  the members of `wheel`; the root half `/usr/lib/fabric/fabric-users` runs
  through interactive sudo. It writes `/etc/sudoers.d/10-fabric-wheel` only
  when the system has no rule for `wheel`. The last admin with a password
  cannot be removed. Passwordless sudo is an opt-in of an admin for their own
  account (`/etc/sudoers.d/90-fabric-nopasswd-<uid>`); while it is on, every
  program of that user can become root unnoticed.
- **Setup steps** (`sudo fabric-setup`, `./install.sh`) run explicitly by the
  user.
- **Package hooks and one boot service** run as root without a prompt:
  `80-fabric-initcpio.hook` runs `fabric-initcpio-sync --refresh` after an
  update of Fabric's initcpio hooks, which rewrites the hooks already placed in
  `/etc/initcpio` and then runs `mkinitcpio -P`; `80-fabric-plugins.hook`
  writes a time stamp to `/var/lib/fabric`; `fabric-hardware.service` runs
  `fabric-hardware --write` at boot.

`fabric-format` offers only removable or hot-pluggable disks, never one that
holds `/`, `/boot`, `/efi`, `/home` or swap, and requires the device name to be
typed before it erases anything.

## Firewall and SSH

`fabric-setup` turns on ufw with incoming traffic denied and outgoing allowed.
While the OpenSSH server is enabled, port 22/tcp is open **only to the local
network**: `fabric-ssh-firewall on` (called by `fabric-setup` and by *Menu ›
Setup › Security › SSHD*) allows it from the subnet of the interface holding
the default route, or from `FABRIC_SSH_FROM`, after removing any older SSH
rule; without a network it leaves SSH closed. `fabric-ssh-firewall off` removes
the rule when sshd is switched off. Fabric OS does not harden sshd itself.

## Name resolution and LAN multicast

`fabric-setup` keeps one mDNS stack: Avahi (CUPS finds printers through it)
with `nss-mdns` for `.local` names (`mdns_minimal [NOTFOUND=return]` before
`resolve` in `/etc/nsswitch.conf`); systemd-resolved does unicast DNS only
(`/etc/systemd/resolved.conf.d/fabric.conf`: `MulticastDNS=no`, `LLMNR=no`).
With both stacks Avahi warned about the other one and announced the host as
`<host>-2`. LLMNR is off because on a shared network anyone can answer its name
queries. mDNS (5353) and SSDP (1900) are accepted in every network by ufw's own
`before.rules`. Every other LAN multicast (router IGMP queries, Syncthing and
LLMNR discovery) is dropped by the default policy without a log line:
`fabric-setup` adds one rule to `after.rules` and `after6.rules`, as ufw
already does for broadcast.

## Lock screen

The lock screen is a Wayland session lock in the shell (`shell/lock/`). It
authenticates through PAM with the configuration
`/usr/share/fabric/shell/lock/pam/fabric-lock` (`pam_unix`), or
`fabric-lock-fingerprint` when `fabric-security` enabled the fingerprint. Both
files are root-owned; there is no IPC call that unlocks. The directory also
holds a deny-all `other`, the fallback libpam reads for every service. The
fingerprint and FIDO2 options add `sufficient` lines to sudo and polkit; the
password always keeps working.

Audio playback holds the lock off through `wayland-pipewire-idle-inhibit`, a
user service that holds a Wayland idle inhibitor while PipeWire plays audio.
Firefox sends its own inhibit requests to the D-Bus ScreenSaver and portal
paths, which have no backend on Hyprland, so without the service a video locks
the screen mid-playback; silent video is not covered. Check during playback
with `hyprctl layers | grep wayland-pipewire-idle-inhibit`.

The fingerprint runs beside the password field, one `pam_fprintd` try at a
time, restarted after each result; three runs in a row that end within 1.5 s
(no reader, fprintd gone) switch it off for that lock. A USB reader drops off
the bus during sleep and re-enumerates on resume, which used to trip that rule;
`fabric-lock-on-sleep` sends `lock woke` through the shared IPC helper after
the wake, and the lock drops the stale run and starts the finger afresh 3 s
later. Real reader and key acceptance is still open.

## Outside code and network use

- Fabric OS itself comes from its own repository `[fabric]` ([ADR 0009](../adr/0009-updates-from-the-fabric-repository.md)), signed
  with a key used for nothing else. pacman requires valid signatures on
  packages and database; a database signed by another key is refused. The
  private key is a secret of the GitHub environment `publish`; whoever holds
  it, or can push to `main` and tag, can ship code that runs as root on every Fabric OS
  machine.
- One release happens without a push: every six hours
  `.github/workflows/quickshell.yml` compares Arch's Quickshell with its Qt and
  publishes or withdraws that single package. The build job has no access to
  the signing key; the publishing script refuses any other package.
- Since r363 Fabric OS needs nothing from the AUR: `fabric-os`, its plugins,
  `yaru-icon-theme` and, when Arch lags, `quickshell` come from `[fabric]`, the
  rest from the Arch repositories. Optional from the AUR: `yay` (built on
  request by `fabric-yay`), `wayland-pipewire-idle-inhibit`, `claude-code`
  (agents plugin) and `voxtype-bin` (the dictation plugin's Set up).
- AUR builds started from Fabric OS (`fabric-update`, *Menu › Apps › Install ›
  AUR*, `fabric-font`, `fabric-icons`, `fabric-cursor`) run through
  `fabric-yay`, which answers yay's clean, diff, edit and proceed questions and
  asks for sudo once (`--sudoloop`). Instead of a person reading the PKGBUILDs,
  `fabric-aur-check` is yay's PKGBUILD editor: yay hands it the build files of
  every AUR package of the run, dependencies included, before building, and
  aborts on its non-zero exit. It never runs the PKGBUILD; it reads the text,
  the `.SRCINFO` and the AUR RPC. It blocks on a maintainer change since the
  last build, a package younger than 14 days with fewer than 10 votes, a
  download piped into a shell, `base64` decoding, `/dev/tcp`, network tools in
  an install script, and sources on a bare IP or a paste or file host; it warns
  on orphaned packages, `http://` sources, `SKIP` checksums outside VCS sources
  and signatures, `eval`, setuid bits and services enabled at install. A
  blocked version is built only after `fabric-aur-check --trust <pkgbase>`,
  which records that exact AUR commit; maintainers and trusted commits are kept
  in `~/.local/state/fabric/aur-trust`. It is a heuristic against the known AUR
  malware patterns, not a review: a well-hidden payload in an upstream tarball
  passes it. A plain `yay` in a terminal keeps yay's own menus.
- Quickshell in `[fabric]` is built from the GitHub mirror, pinned to the
  commit of tag v0.3.2; a machine builds the same recipe itself only while
  `[fabric]` has no build for its Qt.
- Network services: Open-Meteo and OpenStreetMap geocoding (weather plugin),
  Anthropic's usage endpoint with Claude Code's own OAuth token, read from
  `~/.claude/.credentials.json`, sent only to `api.anthropic.com` and never
  stored; at most one request per five minutes, none without a token and none
  during a wait Anthropic named with Retry-After, Google Fonts' GitHub
  repository (`fabric-font`, file names from its metadata are checked before
  use), and the translator's downloads over https (the Argos model index,
  models, WikDict; CTranslate2 from PyPI at setup).
- Media covers: any app on the session bus can name a cover address in its
  MPRIS metadata, and `fabric-media-note` fetches web addresses for the track
  note. The fetch is bounded: http and https only, redirects to https only, 3 s
  and 10 MB, into `$XDG_RUNTIME_DIR`, and the previous cover is deleted first.
