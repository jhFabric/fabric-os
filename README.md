# Fabric OS

A desktop on **Arch Linux, Hyprland and Quickshell** that changes only when
its user decides it should. An update may bring a new core plugin once; what was
removed stays removed (ADR 0012).

## Principles

- **One system palette.** Applications shipped by default should follow
  the active Base16 scheme and mode automatically. The core provides any
  required colour integration. See [ADR 0014](docs/adr/0014-default-application-colours.md).
- **Updates preserve personal choices.** See the [update contract](docs/adr/0003-configuration-layers-and-the-update-contract.md)
  and [machine delivery rules](docs/delivery-safety.md) for default plugins,
  explicit package removals and migration from earlier releases.
- **Defaults are read, not copied.** Fabric OS's defaults live in
  `/usr/share/fabric`; the user's files hold only what the user changed.
- **Plain Arch.** pacman packages on an ordinary Arch install, from Arch's
  repositories and the signed Fabric repository. Nothing needs the AUR (ADR 0009).
- **Proven before it ships.** `make check` passes; install, setup, login,
  lock, firewall and boot changes are tested in the VM (`vm/`) first.
- **One place for every change.** Core, plugin, dependency, `fabric-setup`,
  the user's layer or the user's dotfiles — decided by
  `docs/adr/0007-where-a-change-goes.md`.

## Session operations

See [session safety](docs/session-safety.md) for user services, the IPC
contract and controlled diagnosis of a hang. Use `fabric-doctor --session`
for a status check without journal excerpts.

## Data recovery

See [personal configuration](docs/config-safety.md) for validation and recovery,
[plugin delivery](docs/delivery-safety.md) for upgrades across accounts and
[file backups](docs/backup-safety.md) for setup, boot and PAM recovery.

## Install

1. Install Arch Linux, e.g. with `archinstall`. Recommended for every Fabric
   feature: LUKS2, btrfs with `@` as the default subvolume (snapshots and
   rollback), systemd-boot, a swapfile the size of RAM (hibernation). Fabric
   OS runs on any layout; features that need one show only where it exists.
   `contrib/install-base/install-base.sh` builds exactly that layout from the
   live ISO: `--wipe-disk` takes the whole disk, `--keep-partitions` reuses
   two existing partitions (ESP and root) beside Windows and leaves the rest.
2. Without a checkout, from the signed packages: [docs/install.md](docs/install.md),
   also for an Arch that has another desktop. From a checkout, as your user (in
   `wheel`):

```bash
git clone https://github.com/jhFabric/fabric-os && cd fabric-os
./install.sh                 # package, sudo fabric-setup, fabric-user-init
reboot
```

Updates: `fabric-setup` adds Fabric OS's own signed pacman repository
`[fabric]`. A push to `main` first goes to `[fabric-testing]`, a tag releases it
(ADR 0022, [releases](docs/release.md)). From then
on *Menu › Update* (`fabric-update`) updates Fabric OS and its plugins with
the rest of the system, and applies them to the running session. A checkout
is needed only to try an unpushed change: `./install.sh --update` (package
and user only; never the system setup). Other users of the machine get their
defaults at their first login (`fabric-user-init`, run by Hyprland).

## Layout

One folder per install destination (`Makefile`, ADR 0001):

| Path | Installed to | What it holds |
|---|---|---|
| `bin/` | `/usr/bin` | The `fabric-*` commands: every menu action, `fabric-setup` (switches a system over, root), `fabric-user-init` (a user's defaults) |
| `libexec/` | `/usr/lib/fabric` | Helpers that are not commands (`fabric-greeter`, greetd's login screen after a logout; `fabric-plymouth-theme`, the one root helper sudo allows without a password) |
| `shell/` | `/usr/share/fabric/shell` | The Quickshell shell: bar, menu, notifications, OSD, lock, polkit (see `shell/README.md`); `/etc/xdg/quickshell/fabric` links to it |
| `share/` | `/usr/share/fabric` | Defaults read at run time: `hypr/hyprland.lua`, `bash/bashrc`, colour themes, the boot splash sources, greetd and mkinitcpio templates for `fabric-setup`, Quickshell's build recipe; launchers and icons go to `/usr/share` |
| `system/` | `/usr/lib/systemd/` | `fabric-hardware.service` (the hardware page at boot); `fabric-clock-resync.timer` (the shell's clock after a wake or a clock jump) |
| `docs/` | `/usr/share/doc/fabric-os` | The system's documentation and the architecture decisions (`docs/adr/`); `docs/wiki/` is Menu › Knowledge (OS and Philosophy; the plugin pages are generated from `plugins/` by `docs/wiki/gen-plugin-pages.py`) |
| `plugins/` | `/usr/share/fabric/plugins/<id>` (QML, `plugin.json`); its `bin/` to `/usr/bin` | Fabric's plugins, one package each (`fabric-plugin-<id>`); core plugins and add-ons (ADR 0010) |
| `pkg/` | — | `build.sh` builds the packages from this checkout: `fabric-os/PKGBUILD` the system, `fabric-greeter/PKGBUILD` the login screen, `fabric-plugin/PKGBUILD` each plugin from its `plugin.json` (own version per plugin); `extras.sh` the icon theme and Quickshell for `[fabric]` |
| `contrib/` | — | Not part of Fabric OS: the optional base installer, the carry-over stick, a logiops udev rule |
| `vm/` | — | The plain-Arch test VM |

## Planning

Architecture decisions: `docs/adr/`. Changes per version: `CHANGELOG.md`.
Before changing anything: `docs/adr/0007-where-a-change-goes.md` (where it
goes, and the check, VM, changelog and documentation steps).

## Test VM

```bash
vm/create.sh   # once: download and verify the Arch ISO, create the disk
vm/run.sh      # boot the VM (add --iso to boot the installer ISO)
vm/ctl.sh type 121212; vm/ctl.sh key ret   # type into the VM from outside
vm/usb.sh plug; vm/usb.sh unplug             # a disk image as a USB stick
```

`FABRIC_VM_DIR` selects another VM (e.g. a second one for a fresh install
test), `FABRIC_VM_USB` another stick image, so one stick can move between VMs.
`vm/deploy.sh` copies the working tree's shell, commands and Hyprland config
into the running VM; on a fresh install without passwordless sudo give it the
VM user's password in `FABRIC_VM_PASSWORD`.

`vm/matrix.sh` tests whole machines without a window: `prepare` installs a fresh
Arch once, then each case works on a copy of it. The cases are a fresh machine
with lock, suspend, removal and a second installation, beside KDE, GNOME, somebody's
own Hyprland and their own services, without plugins and with each one switched off,
two users, the upgrade from `[fabric]` and back, the move from an old version, and
`install.sh` from a clone. All eleven take about 25 minutes; `vm/matrix.sh list` names them, `vm/matrix.sh kde` runs one.
Run it before a release that touches packages, setup, login, lock or sleep.

## Keybindings

The rule: every system shortcut is META (the Windows key,
`SUPER` in Hyprland) + key or META + SHIFT + key. No CTRL, no ALT, no AltGr,
so an app's own shortcuts never collide with the desktop's. The exceptions
are ALT+TAB, back and forth between the last two workspaces, and
META+CTRL+arrow to focus the next monitor. Keys without a modifier are only
the dedicated ones (volume, brightness, media, PRINT, the lid); SHIFT refines
them (1 % steps, the window screenshot). Everything else is meant for
launcher commands, not keys.
`share/hypr/hyprland.lua` holds the set; META+K lists it. Notes:

- Workspaces are per monitor: META+1…0 go to this monitor's ten (Hyprland's
  monitor N owns the ids 10N+1…10N+10, the bar shows them as 1-10);
  META+SHIFT moves the window there. META+TAB opens a new, empty workspace
  (META+SHIFT+TAB takes the window along), ALT+TAB returns to the last one.
  META+SHIFT+arrows moves a window, past a monitor's edge onto the next
  monitor. META+CTRL+arrows focus the monitor that way.
  META+SHIFT+Q closes every window.
- META+R opens the calculator.
- Number, resize (the two keys left of BACKSPACE), Quake console (the key left
  of 1) and scale keys (META+code 61, `-` on a German layout) go by key code,
  so they sit on the same keys on any layout.
- Capture: PRINT / META+SHIFT+S a region, SHIFT+PRINT the window, META+PRINT
  the screen (`fabric-screenshot`); META+SHIFT+B starts and stops a screen
  recording (`fabric-screenrecord`, a red dot in the bar while it runs);
  META+SHIFT+C the pipette (`fabric-pipette`, `shell/pipette/`). Tab in the
  region picker switches to text, QR code or barcode (ocr plugin).
- Dictation (dictation plugin, Voxtype): hold META+SHIFT+D or META+D to talk;
  the launcher's *Voxtype Speech to Phrase* records longer; Menu › Toolbox › Local AI › Dictation sets it up.
- Bar widgets: a left click opens the widget's panel, a right click runs
  its one special function: Bluetooth on/off, Wi-Fi on/off, mute, the next
  power profile, the display layout (as META+P), the WireGuard tunnel,
  Claude's agents, the notebook overlay, every todo, the streaming
  overlay. Calendar and weather keep their own (time format, refresh).
- In an open bar panel the arrows and Enter work its controls, Tab opens
  the next widget's panel to the right and Shift+Tab the one to the left,
  Escape closes it.
- META+Q closes from the top down: first a picker, the menu, a bar panel,
  the notifications, a plugin's card or an empty scratchpad, one per
  press, and only then the window (`fabric.dismiss()` in
  `share/hypr/hyprland.lua`; a profile's own META+Q calls it first).
- META+SHIFT+M shows or hides the streaming service (see *Media and
  streaming*); the media keys control the player that started last.
- META+SHIFT+L locks. With Menu › Setup › Security › Fingerprint on, a known
  finger unlocks the lock screen as well as sudo and polkit; the password
  always works.
- Fabric-Userspace-Jonas's `bindings.lua` loads after Fabric's file and swaps
  in its own META+Q/E and the personal apps.

## Migration tools (contrib/)

Not part of Fabric OS and not in the package; run them from the checkout.

- `contrib/carryover/fabric-carryover` moves a machine's personal state over
  a reinstall on an encrypted USB stick (no account, no network service, no
  key): `format /dev/sdX` once, `size`, `export` before the reinstall,
  `import [host]` after `./install.sh`. It copies the home folder without
  `~/.cache`, the Trash and what `~/.config/fabric/carryover-exclude` lists
  (rsync patterns; a leading `/` is the home folder), and from `/etc` the SSH
  and dropbear host keys, NetworkManager connections, WireGuard, CUPS
  printers, Samba credentials, the ufw rules, eduroam certificates, the
  logiops config, the Bluetooth pairings and the network mounts. Syncthing
  comes back with its keys but never its database; import recreates its
  folders, so a folder left out is downloaded again instead of being taken
  for deleted. Each export also keeps all of `/etc` (`etc.tar.zst`) and the
  package lists, for reference.
- `contrib/install-base/install-base.sh`: the opinionated base layout (see
  *Install*).
- `contrib/logiops/90-fabric-logid.rules`: restarts logid when a Logitech
  device appears (logiops 0.3.5 misses Bluetooth mice that connect later).

## Launcher commands

Everything without a key is reached by typing: tapping META opens the
launcher (separate from the menu since 2026-12-15: the menu's own search finds
menu rows only, Escape closes the launcher), and its search also finds *commands*, i.e. any bash command under one shown name
plus aliases that only find it ("bildschirm" shows *Screen recording*). The
search ignores case and matches parts of words. The launcher has two tabs,
each a search pool of its own; Tab switches them, and the legend at the
bottom left (the menu's violet frame) names the keys. **Runner** holds the
apps, the launcher commands and the calculator; **Files** finds folders and
files in the home folder by name (`bin/fabric-files`: `fd`, without hidden
folders, caches and mounted shares) and lists the recently used ones on an
empty line.

The launcher learns, in each tab on its own: what is picked (Enter or a click; Escape does not
count) ranks higher from then on, also on an empty line, and higher still
for the same typed text (`ff` → Firefox). Time does not count, only
launcher uses: a row ranked first that is passed over five times in a row
loses 15 % on each further pass, down to 1, and one pick of it ends that;
scores stop at 50, so a new favourite can overtake an old one. Apps,
commands and files that are gone leave the ranking. Among rows with the
same score, a match at the start of the name or an alias ranks first, then
the name decides — apps and commands alike. The rankings live in
`~/.local/state/fabric/launcher-runner.json` and `launcher-files.json`
(`shell/menu/Ranking.qml`); deleting a file starts that tab over. Recently used files start with a score below one
pick, the newest highest, so they come before files found by name alone.

Fabric's own commands come with its plugins: the `commands` plugin holds
those of no other plugin (Lock, Reboot, SSH, Light / Dark …), and every
plugin brings its own while it is on (`plugin.json` `"commands"`). The
user's live in `~/.config/fabric/commands.json`, win on the same id and
show as *Your command* in the launcher. *Menu › Toolbox ›
Commands* adds, edits and deletes them with one line,
`Name, alias, alias = command` (`bin/fabric-command`); deleting a shipped one
hides it. A simple formula typed in the Runner (`2+3*4`, `(1,5+2)^2`,
`19% of 240`, `100 - 10%`, `sqrt(2)`) shows its one result as the first
row, above the apps and commands that match, and Enter copies it
(`shell/menu/Calc.js`, in the shell itself, so the result is there with the
keystroke): + − × ÷ ^, brackets, %, a decimal comma or point, pi and e, and
sqrt, cbrt, abs, round, floor, ceil, ln, log, log2, exp. Units, equations
and anything with more than one result are not its job: the calculator
plugin's Qalculate! (META+R) does those.

Shipped commands beyond the capture tools: the system actions (Lock,
Suspend, Hibernate, Logout, Reboot, Shutdown, Reboot to BIOS/Windows) with
German aliases (*Neustart*, *Herunterfahren*, *Sperren* …); and `ssh`, which takes the rest of the line (`ssh user@10.0.0.2`,
`ssh mothership`) and offers the hosts of `~/.ssh/config` while typing
(`bin/fabric-ssh`, a terminal that stays open on a failed connection).
A command can carry `when` (shown only while a shell condition holds) and
`argument`/`suggest` (takes the rest of the line, with candidates).

## Features and plugins

**Core, plugins, userspace** (ADR 0010). The *core* (`fabric-os`) runs on
its own; applications are *plugins*, one package each, built with
`fabric-os` from this repository. A *core plugin* is installed by default
and may be removed: `browser` (Firefox), `files` (Nautilus), `editor`
(Pad, Fabric's own editor), `screenshot-edit` (Satty), `calculator` (Qalculate!),
`screenrecord`, `ocr`, `printing` (CUPS), `dictation` (Voxtype),
`webapps`, `todo`, `reminders`, `weather`, `agents`, `obsidian`,
`streaming`, `translator` (the offline translator), `vm` (virtual machines
on libvirt), [`presenter-cursor`](plugins/presenter-cursor/README.md) (META+SHIFT+P). An *add-on* is not installed by default: `wireguard`,
`drives` (format USB sticks, flash images), `ollama` (local language
models), `docker` (compose projects and containers, also on a host over SSH). The outside programs a plugin wraps are its *third
party*; the user's own and forked plugins are *userspace*.

A plugin is a folder with a `plugin.json` (id, version, plugin `api`,
`tier`, `requires`, bar `widgets`, launcher `commands`, `menu` rows,
`setupMenu` (its settings, opened from its row in Setup › Plugins),
`settings`, `media` services, a `hypr` file with key bindings,
`thirdParty`, `systemUnits`) in `/usr/share/fabric/plugins/` or, for the
user's own, `~/.local/share/fabric/plugins/` (same id wins).
`./install.sh` installs the core plugins the first time and afterwards keeps
the ones installed; a plugin cut out of the core later (`"fromCore"`) is
added once, since the system had it before — by `install.sh`, and by
`fabric-update` through `fabric-plugin adopt`. Menu › Update › All also installs a core
plugin marked `installOnUpdate` once, even if it was previously listed as
an add-on on a machine with reliable removal history. Migration treats
ambiguous absences as deliberate. Later removals persist across accounts
(ADR 0012). `--plugins weather,agents`
(or `all`, `none`) sets the list, `--plugins +wireguard,-weather` changes
it; a plugin brings the plugins it `requires`.

*Menu › Update › All* updates every packaged plugin. Installed plugins
receive upgrades even when switched off. Pacman caches the other signed
plugin archives without installing their dependencies. Setup uses the cache
when installing a plugin. An update leaves disabled plugins off and user
copies alone. A cache cleared between updates can be refilled on demand.

*Menu › Setup › Plugins* has three lists — **Fabric-Core**, **Fabric-Extra**
(the add-ons) and **User plugins** — with the ones that are on first and the
ones that are off or not installed at the end. Enter switches a plugin on
(installing it, and the plugins it requires, if needed); on a plugin that is
on it opens the plugin's own menu — its settings (`setupMenu` in
`plugin.json`, e.g. Obsidian's clicks, Files' search inside files) and
*Details* — or shows the details when it has no settings;
Del switches it off, together with the plugins that require it, and on a
plugin that is off already uninstalls it (yours: moves it to the trash). Each
change names what goes along, warns on a core plugin and asks for the
password; the legend at the bottom left names the keys. User plugins also
creates a plugin — a skeleton plus `PROMPT.md`, a prompt for a coding agent
that opens in your editor — and forks a packaged one into your own folder,
where your copy wins and survives updates (`fabric-plugin rows`, `act`). A
plugin's bar widget is named in `bar.json` by its id (`"weather"`); its menu
rows, commands and key bindings are merged in while it is on (key bindings
through `~/.config/fabric/hypr/plugins.lua`, before `user.lua`).

A plugin brings either functions, which sit in the Toolbox (Virtual
machines, Translator, Format / Flash, Dictation), or settings, which sit
in its own menu under Setup › Plugins; nothing about a plugin is written
into the core's menu. Choices a plugin declares (`"settings"` in
`plugin.json`) go to `~/.config/fabric/features.json` through
`bin/fabric-feature` (`get`/`is`/`set`), and the shell follows the file
live (`shell/Features.qml`); a missing entry has its default.

- **Obsidian** (settings) — the notebook button's vault picker: every vault
  Obsidian knows, newest first; choosing one opens it or goes to its window
  (`fabric-obsidian`). Setup › Plugins › Fabric-Core › Obsidian chooses
  what the left click does — *Vault picker* (default) or *Notebook
  overlay* — and the right click does the other.
- **Translator** (functions) — an offline card (WikDict, OPUS-MT via
  CTranslate2) of Fabric's shell, an overlay of the `translator` plugin
  (`plugins/translator/`), on META+SHIFT+T and the launcher command
  *Translator*; *Translator: set up* prepares it per user (a Python
  environment and German ⇄ English). No menu rows.

## Your own config

The session *Fabric* (`/usr/share/wayland-sessions/fabric.desktop`, offered by
every display manager) starts Hyprland with Fabric OS's
`/usr/share/fabric/hypr/hyprland.lua`; package updates change only that file,
and `~/.config/hypr/hyprland.lua` stays yours for a plain Hyprland session.
Fabric OS loads `~/.config/fabric/hypr/user.lua` (or, while that does not
exist, `~/.config/hypr/user.lua`) at the end of its Hyprland config, with `~/.config` on the Lua path (`require("hypr.x")` finds
`~/.config/hypr/x.lua`). Fabric OS never writes that file; what *Menu › Setup*
changes goes to `~/.config/fabric/hypr/`, loaded before it. Hyprland reloads by
itself only when its own config changes: after editing `user.lua`, run
`hyprctl reload`. `bin/fabric-launch-or-focus` and `bin/fabric-terminal-cwd`
are there for such bindings.

Bash works the same way: your `~/.bashrc` stays yours and has one line that
loads `/usr/share/fabric/bash/bashrc`; own settings go below it or into
`~/.config/bash/user.bash`. Menu rows and launcher commands merge
`~/.config/fabric/menu.json` and `commands.json` over the shipped ones by `id`.

## Agents

The [Agents panel](plugins/agents/README.md) remembers the selected CLI. Switching leaves running sessions open. Every provider opens in its own workspace under `~/Agents/`: Claude Code in `~/Agents/Claude` via `fabric-claude`, Codex in `~/Agents/Codex` via `fabric-codex` (optional package `openai-codex`), Mistral Vibe in `~/Agents/Mistral` via `fabric-vibe` (uv tool `mistral-vibe`). The panel shows the active provider between two arrows; Left/Right cycle through them and Tab moves on to the next widget's panel.

### Claude Code

The apps menu
(*Claude Code*, with *Continue last session* and *Choose a past session*) and
the Agents panel (*+* for a new session, the terminal button to continue) open Claude Code in a terminal
window of its own (`fabric-claude`, class `fabric.claude`), with
`--permission-mode auto`. New windows open in `~/Agents/Claude`,
Claude Code's working folder (created when missing), since Claude Code does
not remember trust for `$HOME`. `fabric-claude --inline`
runs it in the current terminal; `--prompt "<text>"` starts with a prompt.
The launcher and its icon are installed to `/usr/share`; Claude Code
itself is the `claude-code` package (AUR), not a dependency of Fabric OS.

## Web apps

`fabric-webapp-install` makes a web app with PWAsForFirefox
(`firefoxpwa`): the site in a Firefox window of its own, with its own window
class and launcher, from the site's manifest when it has one. All web apps
share one firefoxpwa profile, prepared on the first run: its title bar is
hidden (`userChrome.css`; SUPER+W closes the window) and comes back only
while a permission prompt is open, so the prompt can be answered. Links
that leave a
site open in the default browser, which Hyprland focuses on its workspace
(`focus_on_activate`). The menu's *Install › Web App* runs it, *Remove › Web
App* runs `fabric-webapp-remove`. `fabric-webapp-launch URL` opens a URL in
the web app for its site, or in the default browser when there is none.
Chromium is an optional second browser (`optdepends`). `fabric-webapp-zoom` opens
`zoommtg://` and `zoomus://` meeting links in Zoom's web client.

## Media and streaming

The media widget (`shell/widgets/Media.qml`, `shell/Players.qml`) controls
every MPRIS player; the one that started playing last is the one the panel
and the media keys act on. Its panel holds cover, title, a seek slider and
previous / play-pause / next; a click on cover or title brings the source
up. Other players are listed only while they play too, so paused browser
tabs stay out, and an Electron app's Chromium twin (`chromium.instance<pid>`,
e.g. tidal-hifi's) is left out. The bar button takes the icon theme's
`fabric-media` when the theme has one, else a music note.

Every track change sends one note with the cover, whether the track ended
or was skipped, unless the player's window is in view (on a workspace a
monitor shows); a player without a window always notifies.
`{"id": "media", "notify": false}` in `bar.json` turns the notes off.

`fabric-plugin-streaming` plays TIDAL or Spotify without a
window on a workspace: `fabric-streaming toggle` starts the service on first
use (its app when installed, tidal-hifi or Spotify, else a web app made with
the webapps plugin), parks it in the special workspace `streaming` and shows
or hides it as an overlay to log in or pick music. Fabric keeps no
credentials. The media panel offers it as a small button with the service's
logo (Simple Icons, CC0); META+SHIFT+M does the same; Menu ›
Setup › Accounts › Streaming service picks the service. A plugin offers services
through `"media"` in its `plugin.json`: `{command, setting, services: [{id,
name, identity, icon}]}`. For web apps the service's login and consent
domains join `firefoxpwa.allowedDomains`, and tidal-hifi's own song note is
switched off, so a song change shows one note.

## System check

`fabric-doctor` (*Menu › Toolbox › System Manager › System check*) lists what is wrong on the
machine: failed system and user units, error-level journal lines since boot
grouped by source with their most frequent messages, Hyprland config errors,
and integrity — `.pacnew`/`.pacsave` files in `/etc`, orphaned packages, and
with `--deep` every package file that differs from pacman's record outside
`/etc`. It filters nothing out as known noise: a line that should not count is
fixed where it comes from. Exit status 0 means clean.

## Quickshell and Qt updates

Quickshell uses Qt's private API and must be built against the exact Qt
version that is installed; Arch does not always rebuild its `quickshell`
after a Qt update. `.github/workflows/quickshell.yml` looks every six hours
and then publishes a matching build in `[fabric]`. `fabric-update` ends with
`fabric-quickshell-rebuild`: when Quickshell and `qt6-base` differ, it installs
that build and restarts the bar. Only while there is none yet, it builds one
here from `/usr/share/fabric/quickshell/PKGBUILD` (Arch's recipe, from
`share/quickshell/`). The release number is Arch's plus the Qt version
(`1.61201`), so Arch's own rebuild (`-2`) replaces it. A failed build changes
nothing and leaves a notification. `--check` only reports, `--force` builds
here anyway. When Arch ships a new Quickshell release, take its PKGBUILD again
and keep the lines marked "Fabric OS"; until then the workflow fails if Arch
lags.
