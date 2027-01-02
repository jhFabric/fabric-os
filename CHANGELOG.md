# Changelog

Fabric OS follows semantic versioning; before 1.0 the minor number carries
what a major one would. What an update may and may not change is the update
contract in `docs/adr/0003-configuration-layers-and-the-update-contract.md`.

## Unreleased

### Added
- Tapping META alone opens the apps. Until now the key was described but not bound.
- `docs/internals/` describes how the shell, menu, keys, clipboard, screens, themes,
  boot, security and the profile repository work.
- `fabric-doctor` checks the plugins (broken ones, missing requirements, services
  that run although their plugin is off) and whether the profile repository is
  fully linked.
- A new user gets a keyring without a password on an encrypted disk only. An icon
  theme the user chose before stays.
- A new user's first login no longer rebuilds the boot image twice at the same time.
- Two channels: new states go to `[fabric-testing]` first (`sudo fabric-setup apply
  testing`), a tag releases them to `[fabric]`. The last three builds stay there.
  The package `fabric-keyring` brings the signing keys (ADR 0022).
- Documentation: installing from the packages, plugins, every settings and state
  file, and generated lists of all commands and IPC calls (`docs/README.md`).
- `fabric-config check` finds personal settings that no longer fit: a key bound
  twice, a changed key whose binding is gone, names that do not exist, outdated
  copies. New findings show once as a notification after the login.
- `bar.json` can name changes (`add`, `remove`) instead of a whole group, so new
  widgets still arrive with an update.
- `fabric-setup` works in modules: `status` lists them, `apply` and `revert`
  switch one on or off, `revert --all` undoes everything (ADR 0019,
  `docs/host-modules.md`). A machine set up before is recorded as it is.
- VS Code and Neovim with their new desktop entries are offered as default
  editor, and VS Code opens system files (`fabric-edit --root`).
- Every command answers `--help` and does nothing else.
- `fabric-user-init --remove` takes back what Fabric did in the home folder;
  `docs/host-modules.md` describes how to remove Fabric OS.
- The boot splash also shows on machines installed with archinstall
  (`sudo fabric-setup`).
- `[fabric]` carries the icon theme and, while Arch's Quickshell lags behind
  Qt, a matching Quickshell: machines no longer build it after a Qt update.
  Fabric OS needs nothing from the AUR; `yay` is optional. What only the old
  way needed (cmake, ninja, …) shows as orphaned in `fabric-doctor`.
- The login screen offers other installed Wayland desktops at the bottom left
  (click, or Ctrl+Left and Ctrl+Right); Fabric is preselected. Without another
  desktop nothing changes.
- Fabric is a session of its own: every display manager offers *Fabric*, and a
  plain Hyprland session stays plain (ADR 0017). Your own Hyprland settings
  now belong in `~/.config/fabric/hypr/user.lua`; `~/.config/hypr/user.lua`
  is read while that file does not exist. An existing login switches over with
  the next `sudo fabric-setup`; until then it works as before.
- *Setup › User* manages accounts: add and delete users, give and take back
  admin rights (`fabric-user`, `docs/users.md`). The last admin cannot be removed.
- Bluetooth devices that pair with a code: the shell asks in a message in the
  middle of the screen (`fabric-bluetooth-agent`).
- *Update › Fabric OS* (`fabric-update fabric`) updates Fabric OS and its
  plugins only; Arch's packages stay as they are.
- META+CTRL+arrows focus the monitor in that direction.
- Launcher commands *Notifications* (alias *Benachrichtigungen*), which shows
  the notification history, and *Voxtype Speech to Phrase* (alias
  *Diktierfunktion*), which starts and stops a longer dictation.
- Automated tests now cover a personal plugin fork and disabled key bindings
  alongside another user who follows the packaged defaults. Further cases
  distinguish missing first-use `features.json` and `bar.json` files from
  stored empty objects, with valid, missing and damaged snapshots.
- `docs/backup-safety.md` describes the private `tmp*` staging directories a
  hard kill can leave next to a replaced file (including in `/etc/pam.d`), how
  to recognize them, and that they are removed by hand only when no Fabric
  write is running; setup never deletes them automatically.

- `fabric.sh` gained `fab_exec` and `fab_in_terminal` (a program or a terminal
  window in place of the script) and `fab_gpu` (the GPU programs compute on).
- `make check` compares every `plugin.json` with
  `pkg/fabric-plugin/plugin.schema.json`, so a mistyped key fails; it needs
  python-jsonschema.

- For plugins: `Command` (`qs.components`), a program whose output is read
  when it ends, and the `Theme` roles `danger`, `active`, `border`,
  `selection`, `dim`, `link`, `scrim`, `scrimSoft`, `textXs` and `textMd`.

### Changed
- `fabric-update` tries a failed download again, twice at most.
- *Suspend* is called *Sleep* in the menu and the launcher, and sits directly in On/Off.
- A hanging fingerprint reader no longer holds up the shutdown for 90 seconds:
  `fprintd` gets 5 seconds to stop.
- `fabric-setup` sets pacman's colours and the Pac-Man progress bar again, in the module
  `repo`; switching it off takes them back.
- A plugin can bring accounts for *Menu › Setup › Accounts* (`accounts` in
  `plugin.json`). The AI labs belong to Agents now and go with it when it is off.
  The streaming services are described in the plugin's `plugin.json`.
- Time zone, formats, host name and DNS are changed by the system's own services.
  The desktop's prompt asks for the password instead of sudo in the terminal.
  NetworkManager keeps custom DNS servers itself; the file from before goes with
  the next change of them. `/etc/hosts` is no longer edited.
- `fabric-mime` is part of `fabric-default` (`types`, `pick`, `open`).
- `fabric-update` also starts new background services and renews running ones, so
  an update needs no new login.
- Launcher commands, the firewall in the menu and the crash notices are part of
  `fabric-os` and no longer plugins (ADR 0021). The update replaces the
  packages. Crash notices are new on systems without that plugin;
  `systemctl --user mask --now fabric-crash` switches them off.
- The plugin list names what a plugin still needs: *not set up*, *log out to
  finish*, *needs …*.
- The keyboard layout comes from the system (`localectl`); without one it is
  `us`. German without a variant stays `deadacute`. A layout set in the menu wins.
- Menu rows, commands and key bindings that Fabric renames keep the choices made
  under their old name (`share/config/renames.json`).
- A plugin copy made for another plugin API gives way to the packaged plugin.
- A plugin is switched on or off without a password, for this user alone.
  Installing and removing one is for all users and still asks.
- What a plugin adds to the desktop comes from its `plugin.json`: the bar's
  icons for a recording and reminders (`indicators`), Pad as editor and
  Knowledge viewer and Satty behind *Edit* (`roles`), user services that stop
  with it (`units`). A copy of Reminders, Screen recording, Pad or Screenshot
  editor made before needs these keys from the packaged one.
- An unknown key in a `plugin.json` is named in the journal.
- The logind files (power key, lid) and two sudo rules moved from the package
  into `fabric-setup`'s modules. The update keeps what they do.
- A theme or style picked in btop, Qt, KDE, Kate, KWrite, GTK or Neovim stays:
  neither an update nor a new colour theme puts Fabric's back. Picking *Fabric*
  in the app (Neovim: removing the own link) follows the colour theme again.
- `sudo fabric-setup` repeats only the modules that are on, and a service
  switched off by hand stays off. On a new machine DNS through systemd-resolved
  is offered, not set (`fabric-setup apply network`); automatic login needs an
  encrypted disk and a single user. pacman's colours and `logid` are no longer
  set; existing settings stay.
- The login screen is the package `fabric-greeter`. `fabric-os` depends on it,
  so every update brings it along.
- *Setup › User* holds the accounts, the password and Git only. What protects an
  account is in *Setup › Security*: SSH (server and agent), FIDO2, Fingerprint,
  Passwordless (sudo and Docker). The old menu paths still work.
- NetworkManager's state is read once for the bars of all screens and the
  WireGuard tunnels (`shell/NetworkState.qml`); a change during a read is
  read again.
- META+SHIFT+D is push-to-talk like META+D; the longer dictation it started
  and stopped is the launcher command *Voxtype Speech to Phrase*.
- META+SHIFT+Q closes every window; META+SHIFT+DELETE no longer does.
- The shell needs less memory: screens of one size share one decoded wallpaper, the
  closed wallpaper picker keeps no pictures, album covers load at the size shown, and
  the allocator keeps fewer and smaller reserves. The dictation plugin sets the same
  for Voxtype's display.
- The desktop background keeps one picture per screen in memory instead of
  two; the picture before the last change is released after the fade.
- The bar's indicators ask for their states once for all screens instead of
  once per bar.
- The shell keeps NVIDIA's driver from moving its textures into RAM ten
  minutes after the start (`__GL_CPMM=0`, for the shell only; a value set in
  the session wins).
- Programs started from the shell go through `uwsm-app`, which answers faster
  than `uwsm app`; fabric-shell.service starts its helper
  (`wayland-wm-app-daemon.service`).
- The `claude` plugin is now `agents` (package fabric-plugin-agents replaces
  fabric-plugin-claude): the panel shows the active provider between two
  arrows instead of a list of all providers. Left/Right cycle the
  providers, and Tab moves on to the next widget's panel like in every
  other panel.
  Mistral Vibe joins Claude Code and Codex as a third provider (`fabric-vibe`,
  workspace `~/Agents/Mistral`, no usage bars). Every provider now opens in
  its workspace under `~/Agents/` (`~/Agents/Claude`, `~/Agents/Codex`), so
  personal launcher overrides for the old `~/Claude` and `~/Codex` paths are
  no longer needed. A bar layout that lists the widget id `claude` shows the
  renamed widget.
- Bluetooth panel: a × on a paired device removes its pairing; a right click
  no longer forgets the device.

### Removed
- *Hibernate* from the menu and the launcher: graphics drivers did not come back from it,
  and the open session was lost. `fabric-sleep hibernate` stays for the terminal.
- The questions of the first session and `fabric-welcome`. Fabric's prompt and bash
  defaults belong to the system; system sounds are off, without a setting.
- Switching num lock on by itself, at the disk password, the login screen and in the
  desktop, with its menu row. The update clears it from the boot image.

### Fixed
- Text that Fabric or Voxtype types while META is still down (dictation, emoji) ran as shortcuts:
  it switched workspaces and opened programs. It arrives as text now.
- Dictation: the recording went on when META was let go before D, and when Hyprland reloaded
  its configuration meanwhile, as an update does.
- Sleep with a hanging shell: suspend from a command and `loginctl lock-session` replace
  the shell as the lock key does, and a sleep started elsewhere is locked seconds after the wake.
- Another power manager (TLP, tuned, auto-cpufreq) keeps running: `fabric-setup` masks
  `power-profiles-daemon` beside it, and the battery panel and the menu show no profiles then.
- The lock key and closing the lid also lock when the shell hangs: the screen is
  covered, the hung shell replaced. Before, the desktop stayed open.
- The lock key on a locked screen no longer types an L into the password.
- Stopping or restarting the crash notices ends their old watcher. It went on
  and kept the new one from starting, also after an update.
- With GDM signing in by itself, Fabric starts at once. Before, GDM showed its
  login screen again after ten seconds and Hyprland failed.
- Beside another login screen (SDDM), `fabric-setup` left a machine hanging on
  the boot splash. The last frame now stays only for Fabric's own login screen.
- Without the boot splash set up, no note about recolouring it at every login.
- An update of Fabric OS no longer makes Hyprland read its config while the
  file is being replaced (a red error line for a moment).
- The bar's switches (night light, stay awake, lid awake, stopping a
  recording) show the new state as soon as their command has ended. They could
  keep the old icon for up to 5 s, which looked like a lost click.
- Stay awake can no longer run twice. `fabric-toggle … on` does nothing while
  the state is on, also for two calls at once, and returns once it is on;
  `stay-awake off` ends every stay-awake inhibitor Fabric started for the user,
  including one an earlier second click left behind, and `status` counts it.
  Inhibitors of other programs are left alone. Night light starts one
  hyprsunset only.
- The recording indicator shows: it looked for a process name longer than the
  15 characters the process list keeps.
- On NVIDIA, the shell and the greeter now disable explicit sync for
  themselves only (`//@ pragma DefaultEnv __NV_DISABLE_EXPLICIT_SYNC=1` in
  `shell/shell.qml` and `shell/greeter.qml`): a driver bug (seen on 615.78.08
  and 620.85.02) can wedge a Qt Quick shell after a resume from suspend, so
  bar, menu and lock freeze after unlock. Programs started from the shell
  keep explicit sync, a value set in the session wins, and other GPUs are
  unaffected. `docs/session-safety.md` describes the bug, the workaround and
  the rescue for a hung shell; `tests/nvidia-resume.py` guards the pragma.
- Virtual machines 0.10.2 opens Create as a regular window, keeps the form
  across workspace switches, wraps errors and prefers Mesa graphics for
  virgl. It keeps virgl acceleration while displaying the installer on mixed
  NVIDIA and Mesa hosts. Open upgrades previous local SPICE GL guests at cold
  start.
- New public system directories are mode 755 even under a restrictive sudo
  umask. Existing directory modes, user-home umask behavior, private temporary
  directories, backups and the mode 600 FIDO2 mapping remain unchanged.
- `install.sh` provides `jq` before reading any plugin manifest, with or without
  `yay` and on updates. Provisioning failures and invalid manifests stop before
  package build or installation; the default selection remains 22 core plugins
  and four optional plugins.
- Shell and compositor calls have deadlines. `fab_ipc` now returns errors
  to callers. `fabric-doctor --session` checks service and IPC health without
  printing private journal or configuration contents. Multiline IPC error
  replies are rejected, and session diagnostics report numeric IPC statuses
  instead of error text.
- The shell runs under the graphical user session and defers unsafe restarts.
  Bar widgets share one NetworkManager monitor. A legacy unmanaged shell
  transitions at the next login.
- Fabric suspend and hibernate requests and `lock cover` (the lid) require
  confirmed lock coverage and ask for the lock state until the compositor
  confirms it. A second sleep request ends with status 75. The supervised
  watcher repeats its lock request while the shell restarts, handles external
  requests within logind's delay limit and accepts new requests only after
  the wake is handled. External sleep can still proceed once that limit
  expires; with a hung or absent shell the desktop stays open after wake
  until the shell recovers, and a later shell locks only with a recovery
  marker. Without a hibernation target, `fabric-sleep hibernate` reports only
  `"command failed"` and the lock screen then accepts no input for up to 24
  seconds.
- The desktop locks again after a crash of the shell: Quickshell's own crash
  handler restarted it unnoticed by systemd and without the lock.
- A lock requested while the shell restarts is no longer lost: the key, the
  menu and the lid keep the request until a running shell takes it, also when
  no shell answers at that moment.
- The session is locked when the shell crashes so often that systemd stops
  starting it. Before, the desktop stayed open if no shell lived long enough to
  lock. The lock key works in that state, too. `docs/session-safety.md`
  describes the way back.
- The desktop no longer shows for a moment when a restarted shell takes over the
  lock of a crashed one, nor for a second when the session is locked without a
  shell. Hyprland's own black page covers it instead (`lockdead_screen_delay`
  is now 0). It also shows for an instant at every ordinary lock.
- Core dumps of the shell and the login screen are off, because they could hold
  the password. The journal still names every crash. Existing dumps stay;
  `docs/session-safety.md` says how to find and remove them.
- A restart counts as finished only on a valid health reply of the new shell.
  A restart request that arrives while another one completes is kept.
- A hung notification server or an unresponsive external monitor no longer
  blocks `fab_notify`, track notes and the brightness keys for good.
- Damaged personal configuration keeps the last validated choices where
  available. A missing first-use file selects defaults; a stored empty object
  in `features.json` or `bar.json` remains damage and never counts as first
  use. Settings writers and `fab_json_set` refuse damaged originals. Invalid
  plugin contributions and Lua errors have narrower failure boundaries.
- A renamed plugin keeps its history: one that was switched off or removed
  under its old id stays off or removed, your own copy under the old id is
  used instead of the packaged plugin, and bar entries keep working.
- An empty, damaged or incomplete plugin index no longer switches a disabled
  plugin on, installs anything or turns "switch off" in the plugin menu into
  "uninstall". Plugins stay off and choices stay as they are until the index
  is repaired.
- `install.sh` continues an installed plugin under its new id instead of
  stopping at the old one.
- Package removals survive another user's update. Earlier installations keep
  their installed set when personal delivery histories disagree or are absent.
- Setup preserves original backups across repeated changes. Boot edits check
  ownership and PAM setup refuses ambiguous rules.
- Bluetooth panel: a removed device can be paired again after Scan. The
  adapter is now made pairable before scanning and pairing.
- Fastfetch shows its full system summary alongside the themed logo again,
  including when launched from the System Manager menu.
- `fabric-setup` syncs the `[fabric]` database right after adding the
  repository, so `pacman -S` works immediately after setup instead of failing
  with "could not find database". Only `[fabric]` is fetched, through a
  temporary configuration and dbpath: `core` and `extra` stay byte-identical
  (no partial-upgrade risk), no package is installed or updated, a
  user-adjusted `[fabric]` section keeps its `Server` and `SigLevel`, and a
  network or signature failure leaves no incomplete database behind but names
  problem and remedy in one line while setup continues. The download follows
  the `[options]` of `/etc/pacman.conf`, including `DownloadUser`, so it runs
  in pacman's sandbox instead of as root, and an unknown key ends in that line
  instead of an unseen question. `--no-repo` still changes nothing.
- `install.sh` passes `--removemake` to `yay`, so make dependencies such as
  meson and sassc are removed after the build instead of staying orphaned,
  as `bin/fabric-yay` already does.
- `fabric-plugin remove` refuses to remove a package while the plugin index
  is missing, empty, truncated or contradicted by the installed manifests,
  with the same check and diagnosis `fork` and `act` use, before any question
  and before sudo; an index like `{}` can no longer hide the packages that
  require this one. Your own plugins and copies stay removable, and a
  reliable index changes nothing.
- The shell journal now carries the diagnosis of `fabric-plugin list --json`
  as a warning that names the file or plugin id, bounded in length and
  without ANSI escapes; a failed run without any output is reported too.
  Healthy runs stay silent, and registry handling and re-reading are
  unchanged.
- The `README.md` and `PROMPT.md` that `fabric-plugin new` and `create`
  write no longer promise menu rows and commands at the next menu open:
  a new own plugin and later changes to it show after
  `fabric-shell-restart`. `docs/delivery-safety.md` now explains how a
  checkout update confirms a renamed package replacement without `--yes`
  (default No) and that a hard-killed pacman run can leave
  `/var/lib/pacman/db.lck` behind, to be removed only when no package
  manager is running.
- The Arch CI containers run `make check` as an unprivileged user through
  `runuser` and declare the test dependencies, including `fakeroot`,
  `python-gobject` and `fastfetch`. The monitor test distinguishes unreaped
  zombies from running children, and the ANSI test judges the product
  diagnosis rather than unrelated engine warnings.

## 0.2.0 — 2026-12-18

### Added
- Fastfetch, fzf, eza and bat follow the selected colour scheme in both modes.
  Log in again after updating to generate the colours and start a new shell.
  Existing personal configuration files and edits take precedence.

### Changed
- Presenter Cursor starts with the laser. Tab switches to the small lens, then the large lens and back to the laser.
- Update › All now downloads every packaged plugin, including optional ones. Setup › Plugins controls which are installed and active.

### Added
- Menu › Update › All installs Presenter Cursor automatically. This core plugin brings a live magnifier and laser pointer on META+SHIFT+P.

### Changed (2026-12-17, Keybindings)
- Ctrl+N creates a shortcut even while filtering the list. Typing N searches.
- Enter or click an active shortcut to change its keys or target.
  Enter on a grey row still restores it.
- Recording pauses shortcuts through key release. Escape always cancels
  recording and cannot be assigned in the editor.

### Added (2026-12-17, Keybindings)
- META+K and Setup › Keybindings now let you disable, restore, remove
  and create shortcuts for Bash commands with arguments.
- With Commands enabled, choose a command by name or alias or record
  a shortcut immediately after adding or editing a command.

### Changed (2026-12-17, Agents)
- Reduced the OpenAI mark by 10% in the bar and panel without moving controls.
- Tab switches providers in the open panel. A shortcut legend and the
  standard selection colours show how to navigate. Codex uses the OpenAI
  logo and shows the percentage used and time to reset for each limit.

### Added (2026-12-17, Agents)
- The Claude bar widget now switches between Claude Code and Codex.
  It remembers the selection and opens new windows in `~/Claude` or `~/Codex`.

### Fixed (2026-12-17, file chooser under the dialog)
- The file chooser that Flash (and the Docker plugin) open with zenity was
  tiled under the floating dialog window. A window rule now floats file
  choosers in the middle, above the dialog: zenity asks the desktop portal,
  so the chooser is a window of `xdg-desktop-portal-gtk` (a first rule for
  `zenity` itself had no effect), as are other apps' Open and Save dialogs,
  which float now too. A running session takes it after the update with
  `hyprctl reload`.

### Fixed (2026-12-17, Format / Flash: a stick open in Nautilus)
- `fabric-format` and `fabric-flash` (drives 0.2.5): while a Nautilus
  window shows the stick, even the file manager's own unmount (gio) is
  refused. They now say so for Nautilus ("open another folder in its
  window"; not its eject button, which switches a USB stick off, where
  0.2.4 suggested it) and try again every 2 s on their own, going on as
  soon as the stick is free, instead of waiting for Enter.
- `fab_unmount_device -q DEV` tries without printing what uses DEV.

### Fixed (2026-12-17, Format / Flash: "target is busy")
- `fabric-format` and `fabric-flash` (drives 0.2.4): a stick the desktop
  had mounted and Nautilus kept open could not be unmounted ("umount:
  target is busy") and the command stopped. They now unmount the way the
  file manager's eject does first (`gio mount -u`, which makes Nautilus let
  go), then with `sudo umount`; when something still uses the stick they
  name it (program and PID) and try again on Enter. Mount points with
  spaces are handled. Before drives 0.2.1 a failed unmount was ignored and
  the stick written while mounted.

### Added (2026-12-17, fabric.sh: unmounting)
- `fab_mountpoints DEV` and `fab_unmount_device DEV` in
  `/usr/share/fabric/sh/fabric.sh`.

### Fixed (2026-12-17, Format / Flash: the closing listing)
- `fabric-format` and `fabric-flash` (drives 0.2.3): the listing at the
  end showed the new partition without its file system and name, because
  udev had not read it yet. They now wait for udev first.

### Fixed (2026-12-17, Format / Flash: a frozen stick)
- `fabric-format` and `fabric-flash` (drives 0.2.2): when a USB stick stops
  answering (its controller freezes; the kernel resets it every half
  minute and gives up on each write only after minutes) dd waited for
  hours without a word. Both now say after 60 s that the stick does not
  respond and to unplug it; the step then stops with an error. Seen on a
  32 GB stick that froze at 30.25 GB of zeroing.

### Added (2026-12-17, fabric.sh: device watcher)
- `fab_watch_device DEV [SECONDS]` and `fab_watch_device_stop` in
  `/usr/share/fabric/sh/fabric.sh`: a background watcher of the device's
  counters (`/sys/block/NAME/stat`) that warns when requests wait and none
  completes for SECONDS (60).

### Fixed (2026-12-17, Format / Flash looked hung after a long write)
- `fabric-format` with "zero it" and `fabric-flash` (drives 0.2.1): after
  a write longer than sudo's 5 minutes (40 minutes for 32 GB at 13 MB/s)
  the next step (`wipefs`, `cmp`) asked for the password again, unseen in
  a window left alone, and the command looked hung. sudo is now kept alive
  until the command ends. `fabric-format` also says what zeroing is for
  (the old files cannot be recovered) and how long it takes before asking,
  shows the size the progress counts up to, and names the step that failed
  instead of only "Failed (exit 1)".

### Added (2026-12-17, fabric.sh)
- `fab_sudo_keepalive [MSG]` in `/usr/share/fabric/sh/fabric.sh`: asks for
  sudo once and refreshes it in the background until the script ends (it
  sets the EXIT trap; `fab_sudo_keepalive_stop` ends it early).
### Added (2026-12-17, virtual machines 0.10.0)
- A machine's menu has *Shared clipboard* while it runs: `fabric-vm guest`
  in a dialog window.

### Added (2026-12-17, virtual machines 0.9.0)
- `fabric-vm guest NAME`: the shared clipboard in a running Arch-based
  Linux guest (spice-vdagent on X11, and `fabric-clip-bridge` between the
  guest's Wayland and X11 clipboards). Tried with an Omarchy guest: text
  goes both ways.

### Fixed (2026-12-17, virtual machines 0.8.0)
- A machine's menu showed Shut down and Force off when it was off. They
  show only while it runs now (`fabric-vm running NAME`). For that, the
  menu gives a list row's own menu the row's value in `when` too, as it
  does in `action`, and checks those conditions when that menu opens.

### Fixed (2026-12-17, virtual machines 0.7.0)
- An Omarchy (or Fabric OS) machine was nearly unusable: the window
  switched between its lock screen, grey ("Waiting for display") and
  black, and typing seemed lost. The guest drew Hyprland in software on
  QXL. Machines now get 3D graphics (virtio-gpu with virgl, SPICE with
  OpenGL, opened with `virt-viewer --attach`) when the host has a render
  node; Windows ISOs keep their graphics. An older machine is switched
  over the next time it is opened from off, and keeps its old graphics if
  that fails.

### Changed (2026-12-17, Menu › Update)
- One AUR package that fails (a checksum that does not match, a build that
  breaks) no longer ends the whole update: the Arch repositories run first
  and still stop it when they fail, then the AUR, Flatpak, Quickshell and
  Fabric OS's own steps follow either way. The end names what was not
  updated ("Not updated: AUR tidal-hifi-bin. Everything else is.") and the
  update counts as failed, so the window stays open to read it.

### Fixed (2026-12-17, virtual machines 0.6.0)
- Closing a machine's window did not bring down a Fabric OS or Omarchy
  guest: both ignore the power button (`HandlePowerKey=ignore`), and Shut
  down only ended in a notice to force it off. Machines now have the QEMU
  guest agent's channel (Create adds it, Open adds it to older ones), and a
  guest that runs `qemu-guest-agent` shuts down through it. One that
  ignores both agent and ACPI for 30 seconds after its window closed is
  saved to disk instead (`virsh managedsave`); *Machines* shows it as
  *saved*, and Open resumes it.
- Open did nothing while the closed window's shutdown was still waiting
  (the unit still ran, so Open looked for a window that was gone). Open now
  looks for the window itself, calls a pending shutdown off and opens it.
- A window opened on a guest whose screen had gone dark stayed grey
  ("Waiting for display"): the window now presses Shift once it is
  connected.

### Added (2026-12-16, virtual machines 0.5.0)
- Create is a dialog of the shell, *New virtual machine*: ISO (the ISOs
  under your home below the field, Up/Down chooses), name, memory, CPUs,
  disk, USB devices with a switch each, a shared folder; Enter creates and
  the card closes when the machine's window opens, an error shows in red
  under the fields. `fabric-vm new` opens it (Menu › Toolbox › Virtual
  machines › Create, the launcher's *Virtual machine: create*); without the
  card, the questions come in a terminal as before. `fabric-vm create` takes
  the values as options too (`--iso`, `--name`, `--memory`, `--cpus`,
  `--disk`, `--usb`, `--share`), and `fabric-vm form` gives the dialog's
  start values as JSON.

### Changed (2026-12-16, virtual machines 0.4.0)
- Closing a machine's window shuts the machine down (ACPI, pressed again
  every 15 seconds; after two minutes a notice points to Force off). The
  window runs in a user unit of its own, `fabric-vm-<name>.service`; Open on
  a machine whose window is open brings that window up instead of a second
  one, and virt-viewer's "Do you want to close the session?" is off.
- Create opens the window on the installer and, when the installer
  reboots (the install run of the machine ends there), starts the machine
  once more from its disk in the same window.
- No "Log out to finish" after Set up: libvirt asks polkit, which reads the
  groups from `/etc/group`, so the rows appear right away. The logout led to
  greetd's text greeter on tty1 and looked like a crash.
- Create needs no sudo: the ISO goes into libvirt's pool `default` through
  libvirt (`virsh vol-upload`), and Create defines that pool when it is
  missing.

### Added (2026-12-16, login screen)
- A login screen after a logout: the boot splash's teal logo and field on
  its near-black, one dot per character, the user below the field (Up and
  Down choose another when there are several), Reboot and Shut down at the
  bottom right. Before, greetd's text greeter asked on tty1, which looked
  like a fall to the console. The boot's autologin is unchanged. It runs in
  a Hyprland of its own as greetd's user `greeter`
  (`/usr/lib/fabric/fabric-greeter`, `shell/greeter.qml`); if it cannot
  start, the text greeter asks as before; why it failed is in
  `journalctl -t fabric-greeter`. A system that already runs Fabric OS
  gets it with `sudo fabric-setup` after the update (it writes
  `/etc/greetd/config.toml`) and a reboot: greetd reads its configuration
  only when it starts.

### Fixed (2026-12-16, META+Q closed the window too)
- META+Q on an open menu, bar panel (the vault picker) or plugin card (the
  translator) closed it and then the window under it as well: Hyprland calls
  a key binding's Lua function a second time on release when the press moved
  the keyboard focus. `fabric.dismiss()` now takes a call that follows a
  key's release as handled, so one press closes one thing; a profile's own
  META+Q that calls it first is covered too.

### Added (2026-12-16, crash notices)
- The core plugin `crash` (0.1.0): a notification when one of your
  programs crashes (a core dump) or the kernel ends it for lack of
  memory; a click opens the crash's details (`coredumpctl info`) in a
  terminal window. Only your own programs, each at most once a minute.
  It replaces Omarchy's crash watcher. A system that already runs Fabric
  OS adds it with `fabric-plugin install crash` (Menu › Setup › Plugins);
  a new install has it.

### Fixed (2026-12-16, clock after a wake)
- The bar's clock and the lock screen show the right time at once after a
  wake from sleep, an NTP step or a new time zone; before, they kept the
  old time for up to a minute. The shell has one clock (`shell/Time.qml`),
  and the user timer `fabric-clock-resync.timer`, enabled by
  `fabric-user-init`, starts it afresh on every clock jump.

### Changed (2026-12-16, META+Q from the top down)
- META+Q closes what lies on top before any window, one press each: a
  region or colour picker (slurp, hyprpicker; in the screenshot picker as
  Escape), then what the shell shows with the keyboard (a password prompt,
  the pipette, a plugin's card such as the translator, the menu, the
  wallpaper picker, the notifications, a bar panel), then a special
  workspace shown with nothing focused on it (an empty scratchpad). Only
  when none is left does it close the focused window. Before, it closed the
  window under an open menu or panel. `fabric.dismiss()` in Lua does this
  for a profile's own META+Q; the shell's part is the global shortcut
  `fabric:dismiss`, and a plugin overlay takes part with a `dismiss()`
  (the translator plugin, 0.5.0, has one).

### Changed (2026-12-16, Obsidian key)
- The obsidian plugin (0.3.0) binds META+SHIFT+O to the vault picker in its
  own `hypr.lua`; the key was documented but bound only in a userspace.

### Changed (2026-12-16, one setup contract for plugins)
- `plugin.json` `"setup"` (`ready`, `run`, optional `pending`, `menu`,
  `name`, `description`): the menu makes the rows *Set up* and *Log out to
  finish* and the launcher command *<name>: set up* from it; rows marked
  `"needsSetup": true` show only once the plugin is ready. Dictation,
  Ollama, Docker, Virtual machines and the translator use it instead of
  their own rows and conditions (same rows as before). New: the launcher
  commands *Docker: set up*, *Ollama: set up* and *Virtual machines: set
  up*. `make check` validates the key.

### Removed (2026-12-16, streaming)
- Streaming (0.3.0) offers TIDAL and Spotify only: YouTube Music and Apple
  Music were placeholders that worked only with the webapps plugin. A
  default set to one of them falls back to TIDAL. Commercial services in
  plugins wait on the ideas list (Jonas, 2026-12-16).

### Added (2026-12-16, the message)
- **Message**: a short text and the choices that answer it, always centred
  over the app or the screen, with a 1 px violet frame; the choices side by
  side (Left/Right) or one above the other (Up/Down), Enter takes one, Esc
  cancels. `shell/message.json` is its look, `components/MessageBox.qml` the
  shell's, `share/python/fabric_message.py` (`Message`) the GTK apps'.
- Pad (0.8.0): closing a window (META+Q) with changes, or with a file that
  does not exist yet, asks *Save* or *Discard*; it no longer saves silently.

### Changed (2026-12-16, shared shell functions)
- **`/usr/share/fabric/sh/fabric.sh`** (ADR 0011): the methods Fabric's bash
  commands and the plugins' scripts repeated, in one file they source:
  `fab_die`, `fab_fail`, `fab_notify`, `fab_usage`, `fab_confirm`,
  `fab_write`, `fab_json_set`, `fab_pkg_install`, `fab_ipc` and more; the
  copies in 41 scripts are gone. Tested by `make check`.
- Help (`--help`, an unknown command) is the script's whole header comment;
  eight scripts printed code or cut text through fixed line ranges. An
  unknown command exits 2 everywhere (docker, ollama: 1).
- Writes of `features.json`, `plugins.json` and the plugins' Hyprland file
  are atomic without leaving `.tmp` files; a broken `features.json` is
  replaced instead of blocking `fabric-feature set`.
- `fabric-account` installs AUR packages through `fabric-yay` (and so the
  AUR check) instead of calling yay directly.
- The lock check in `fabric-lock-on-sleep` no longer breaks under a
  non-UTF-8 locale.

### Changed (2026-12-16, translator: command and hotkey)
- The translator has no menu rows any more (Toolbox › Translator is gone):
  META+SHIFT+T (the plugin's `hypr.lua`) and the launcher commands
  *Translator* and *Translator: set up*. Menu rows come only on Jonas's
  instruction.

### Changed (2026-12-16, translator is a plugin of the shell)
- **Translator merged into fabric-os** (`plugins/translator/`, the history
  of `jhFabric/fabric-translator` kept): its card is part of Fabric's shell
  and uses the shell's `Theme`, function bar and legend; its own copies
  (Theme, FunctionBar, shell.qml, install.sh, desktop entry) are gone.
  Menu › Toolbox › Translator: *Set up* (`fabric-translator setup`: the
  Python environment, which CTranslate2 needs since it is not in Arch's
  repositories, and German ⇄ English), *Open*, *Remove*.
- **Plugin overlays**: `"overlays"` in `plugin.json` names QML cards the
  shell makes once while the plugin is on (`Plugins.overlays`, `shell.qml`).
- `fabric-feature` keeps only the plugins' settings; `install`, `remove`
  and `installed` (only the translator used them) are gone.
- `fabric-user-init` moves an earlier standalone translator install aside
  once (code, `~/.local/bin` link, desktop entry); languages, the Python
  environment and the config stay.
- `Theme.panelBorderWidth` (2) and `Theme.textSize` (15) replace the
  numbers the shell's cards and the menu's search had written out.
- `fabric-translator show` works: the card's IPC function is `open`, since
  `qs ipc call … show` is read as the qs subcommand `show`.

### Changed (2026-12-16, legend options and highlight)
- **Legend options**: `LegendBox` and `fabric_legend.Legend` take options
  a key cycles through, with the current one highlighted; the highlight is
  an attribute, by default a light grey like a panel's key cursor. The
  capture modes are the legend's options now, in its small type and grey
  instead of orange chips.

### Changed (2026-12-16, legend position, Pad window)
- **Legend position**: `LegendBox` and `fabric_legend.Legend` take
  `position`: `free` (default) floats in the bottom left corner for widgets
  (menu, panels, pickers, capture modes); `window` docks it as a bar along
  the bottom edge of a screen-filling app, below its content.
- **Pad** docks its legend as a bar along the bottom edge and opens
  floating in the middle of the screen, 900 px wide and 85 % of the screen
  high (window rule in the editor plugin's `hypr.lua`), instead of tiling
  with wide empty sides.

### Changed (2026-12-16, legend)
- **The legend is one component**: `shell/legend.json` holds its look,
  `components/LegendBox.qml` draws it for the shell (the menu, the capture
  modes and `osd/Legend.qml` use it; no frame of their own any more), and
  `share/python/fabric_legend.py` (`/usr/share/fabric/python`) is the same
  legend for GTK apps. `Theme.hintBorder`/`hintBorderWidth` are replaced by
  `Theme.legend*`. `Legend.show(owner, keys)` takes a list or a string.
- **Smaller and without a frame**: the legend's text is 9 px instead of
  12 px, border width 0.
- **Pad's legend** reads New, Open, Save, Save As, Find, Replace, Lines,
  Read/Edit.

### Changed (2026-12-16, editor)
- **Pad replaces KWrite** as the editor plugin's editor and the default
  for plain text and Markdown: `fabric-pad`, Fabric's own editor (GTK 4,
  GtkSourceView, markdown-it-py). A file opens as text to edit (Markdown
  with its syntax marked); a legend at the bottom left names the keys:
  Ctrl+E the rendered page and back, Ctrl+S save, Ctrl+Shift+S save a copy,
  Ctrl+F find, Ctrl+H replace, Ctrl+L line numbers, Ctrl+N new, Ctrl+O
  open; Ctrl+P prints and Ctrl+Plus/Minus zoom without a legend entry.
  A changed file is saved when the window closes. `fabric-pad --view`
  shows an info file read only, a Markdown file rendered (headings, lists
  and tasks, tables, quotes and callouts, code with syntax colours), with
  no switching and no legend; Menu › Knowledge opens its pages so. No title
  bar, menu or status bar; colours from the palette, live on a theme
  change. META+SHIFT+W opens an empty page. KWrite stays choosable in
  Setup › Defaults › Editor where `kate` is installed; the plugin no longer
  brings it.

### Added (2026-12-16)
- **Favourites in pickers**: in a panel that offers a choice without a
  search field, `f` marks the row under the key cursor as the favourite;
  the panel starts on it next time (`shell/Favourites.qml`,
  `~/.local/state/fabric/favourites.json`). The Obsidian vault picker and
  the WireGuard tunnels use it.
- **Launcher**: recently used files start with a score below one pick.
- **Legend**: the key hints at the bottom left are the legend everywhere, one
  key and one word each (`Esc Close`, `Tab Cycle`, `⏎ Copy`); pickers show
  `F Favourite` there instead of a line in the panel; the calculator row shows
  only its result; menu rows lose their subtitles.
- **Ollama models add-on** (`ollama`): Toolbox › Local AI › Ollama models —
  Set up for this machine's GPU, a choice of models rated by download size
  against GPU memory or RAM, any model by name, chat, remove.
- **Docker add-on** (`docker`): Toolbox › Docker — compose projects,
  containers, images and cleanup, on this machine or a host over SSH
  (Docker contexts).

### Changed (2026-12-16)
- **Launcher: two tabs, Runner and Files**, each its own search pool with
  its own ranking (`launcher-runner.json`, `launcher-files.json`; the old
  `launcher.json` is split into them once). Runner holds the apps, the
  commands and the calculator. The key hint sits at the bottom left in the
  menu's violet frame (Esc close, Tab → the other tab, Enter → what the row
  does) instead of inline.
- **Calculator in the shell**: a simple formula typed in the Runner
  (`2+3*4`, `19% of 240`, `100 - 10%`, `sqrt(2)`) shows its one result as
  the first row, no `=` needed; Enter copies it (`shell/menu/Calc.js`).
  `bin/fabric-calc` and the core's `libqalculate` dependency are gone;
  units and equations are Qalculate!'s (calculator plugin, META+R).
- **Setup › Plugins › Settings is gone.** A plugin that is on opens its own
  menu from its row in the plugin lists: its settings (`setupMenu` in
  `plugin.json`: Obsidian's clicks, Files' search inside files) and
  *Details*. Old paths (`setup.plugins.settings.files` …) open the new
  places; Nautilus's *Search Settings* opens `setup.plugins.core.files`.
- **Translator is a core plugin** (`translator`, installed by
  `fabric-plugin adopt` with this update): Toolbox › Translator (Open,
  Install or update, Remove) and the launcher commands *Translator* and
  *Translator: install or update*, no longer hard-coded in the core menu.
- **Virtual machines is a core plugin** and Toolbox › Virtual machines is
  there on every system: *Install* while the plugin is missing or off.
- Toolbox no longer lists **Reminder**: the launcher command and the bar's
  indicator set reminders (the prompt stays as the hidden row
  `toolbox.reminder.set`).
- Apps › **Forget the ranking** is gone.

### Added
- **Virtual machines add-on** (`vm`, not installed by default:
  `fabric-plugin install vm`): libvirt and QEMU, in libvirt's system instance.
  Menu › Tools › Virtual machines: *Set up* (once: `libvirtd.socket`, the
  `libvirt` group, the NAT network `default` at every boot, and ufw rules
  for `virbr0`, since ufw drops forwarded traffic; then *Log out to
  finish*), *Machines* (Enter starts one and opens its window), *Create*
  (an ISO, name, memory, CPUs, disk, USB devices and a shared folder over
  virtiofs; UEFI, the OS detected from the ISO, a TPM for Windows),
  *Shut down* (asks the guest; again within two minutes forces it off),
  *Delete* (with its disks). `fabric-vm`. One submenu per machine comes
  with the menu work in Fabric OS Next.
- **Dictation plugin** (core tier): Voxtype as a Fabric plugin. META+D held
  talks, META+SHIFT+D records longer (before the setup a press says where to
  set it up). Menu › Tools › Dictation: *Set up* installs `voxtype-bin`
  (AUR, through `fabric-yay`), switches it to the GPU when there is one,
  picks a model and enables `voxtype.service`; *Model* lists the models
  rated for this machine (seconds for 10 s of speech, estimated from
  measurements on an RTX 4070 SUPER, a Radeon 840M and two processors; the
  best ★★ model for the dictation language is recommended); *Language*,
  *GPU acceleration*, *Models and hardware*, *Check*. `fabric-dictation`.
- *Menu › Wiki* has fixed entries: **Hardware** (`fabric-hardware`: the
  machine's parts as one page, without serial numbers or MAC addresses;
  `fabric-hardware.service`, enabled by `fabric-setup`, rewrites
  `/var/lib/fabric/hardware.md` at every boot, with the RAM modules; without
  it the menu writes a fresh copy to `~/.cache`), **OS** (Fabric OS, Arch,
  Hyprland, Quickshell, Bash: how each works here, in Fabric's own words
  with links to the sources; the plugin pages *Core*, *Add-ons* and *Third
  party*, generated at build time from `plugin.json`, the PKGBUILD and each
  plugin's new `README.md`) and **Philosophy**. `fabric-wiki` lists and
  opens the pages; the wiki is installed to `/usr/share/doc/fabric-os/wiki`.
  Existing systems: `sudo systemctl enable --now fabric-hardware.service`
  for the boot-time page with RAM modules (an update enables nothing).
- Core, core plugins, add-ons, third party and userspace (ADR 0010).
  Applications left the core into core plugins, installed by default and
  removable: `browser` (Firefox), `files` (Nautilus, MTP, SMB,
  thumbnails), `editor` (KWrite/Kate), `screenshot-edit` (Satty),
  `calculator` (Qalculate!), `screenrecord`, `ocr` and `printing` (CUPS).
  `webapps` requires `browser`. `wireguard` is an add-on, not installed on
  a new system. Existing systems keep everything: `fabric-update` runs
  `fabric-plugin adopt`, which installs the plugins cut out of the core
  (`/usr/share/fabric/plugin-index.json`), and `install.sh` does the same.
  The first update still runs the old `fabric-update`, so
  `fabric-user-init` adopts them too; at login, with no terminal for sudo,
  it asks for an update by notification.
- Plugins bring key bindings and window rules (`"hypr"` in
  `plugin.json`): META+E (files), META+SHIFT+W (editor), META+R
  (calculator), META+SHIFT+B (screenrecord) and META+SHIFT+M (streaming)
  moved out of the core's `hyprland.lua`. `fabric-plugin` writes
  `~/.config/fabric/hypr/plugins.lua`, loaded before `user.lua`.
- *Menu › Setup › Plugins* and `fabric-plugin toggle|install|remove|fork|new`:
  a core plugin warns before it is removed and takes the plugins that
  require it along; a fork is a copy in `~/.local/share/fabric/plugins`
  that wins over the package; `new` writes a working skeleton.
- Firefox and KWrite are the default browser and text editor out of the
  box: web links and HTML open in Firefox, plain text and Markdown in
  KWrite, until *Menu › Setup › Defaults* chooses others
  (`/usr/share/applications/hyprland-mimeapps.list`, read after the user's
  own `mimeapps.list`). Before, a new user had no editor, Markdown went to
  whichever app claimed it first, and the browser was set only if Firefox
  asked for it.
- KWrite and Kate follow the colour theme: `fabric-theme` writes the editor
  theme "Fabric" from the palette, with the same slots as the Plateau theme
  for VS Code, and chooses it in `kwriterc` and `katerc` (in place of
  Breeze's automatic light/dark). The apps show it at their next start; an
  existing machine gets it with the next theme change or `fabric-theme apply`.
- Fabric OS is updated from its own pacman repository (ADR 0009). Every
  push to `main` builds `fabric-os` and the plugins, signs them and the
  database, and publishes them as the GitHub release `repo`
  (`.github/workflows/repo.yml`). `fabric-setup` adds the key and `[fabric]`
  to `/etc/pacman.conf` (`--no-repo` leaves it out), so *Menu › Updates* and
  the update notice cover Fabric OS; `fabric-update` runs `fabric-user-init`,
  `hyprctl reload` and a shell restart when `fabric-os` changed. Existing
  machines: run `sudo fabric-setup` once.
- ADR 0007: where a change goes (core, plugin, dependency, `fabric-setup`,
  the user's layer, the user's dotfiles) and the steps every change takes
  (`make check`, the VM for install/setup/login/lock/firewall/boot,
  changelog, documentation in the same commit).
- AUR installs and updates ask only for the sudo password. `fabric-yay`
  runs yay with every menu answered (no clean builds, no diffs, proceed,
  make dependencies removed, sources cleaned) and `--sudoloop`, so the
  password is asked once at the start; `fabric-update`, Menu › Apps ›
  Install › AUR, `fabric-font`, `fabric-icons` and `fabric-cursor` use it.
  In place of reading PKGBUILDs, `fabric-aur-check` is yay's PKGBUILD
  "editor": it gets the build files of every AUR package about to be built,
  dependencies included, and aborts the run before anything is built when a
  maintainer changed since the last build, a package is younger than 14
  days with fewer than 10 votes, a script pipes a download into a shell,
  decodes base64 or opens `/dev/tcp`, an install script contacts the
  network, or a source sits on a bare IP or a paste or file host. Orphaned
  packages, `http://` sources, missing checksums, `eval`, setuid bits and
  services enabled at install are shown as warnings. It never runs the
  PKGBUILD. `fabric-aur-check --trust PKG` builds one blocked version
  anyway; maintainers and trusted versions are kept in
  `~/.local/state/fabric/aur-trust`. pacman still asks when a package has
  to be removed for a conflicting one. A plain `yay` in a terminal is
  unchanged.
- `fabric-doctor` (Menu › Tools › System check): failed system and user
  units, error-level journal lines since boot grouped by source, Hyprland
  config errors, and integrity (`.pacnew`/`.pacsave` in `/etc`, orphaned
  packages; `--deep` verifies every package file, counts files only root
  can read as unchecked, and names the deviations Arch's install steps make
  on purpose instead of reporting them). Exit status 0 only when everything
  is clean. Journal lines that cannot be fixed at their source can be
  accepted in `~/.config/fabric/doctor-accepted` (host, source, regex,
  reason); they are counted and named with their reason, never hidden. With
  sudo it checks the invoking user's units, Hyprland session and list.
- Displays panel: the refresh rates a monitor offers at its current
  resolution; a click saves the mode (`fabric-scale rate <output> <hz>`) next
  to the saved scale, kept across reloads, and "Forget" drops both.
  `fabric-scale list` now gives `{"DP-1": {"scale": …, "mode": …}}`.

- **Num lock** (Menu › Setup › Control › Keyboard › Num lock, `fabric-numlock`):
  auto turns it on for a desktop chassis and off for a laptop, at login and
  already at the disk password (the `fabric-numlock` initcpio hook);
  on or off overrides both.
- **Display names:** *Display 1*, *Display 2* … from left to right, or
  *Laptop* and *External*, in the Displays panel, the display-mode choices
  and notifications (`fabric-display-mode names`).
- **Screenshot by click:** the region picker (PRINT) also takes a click: on
  a window it shoots that window, on empty space the whole screen.
- The webapps plugin suggests web apps (`suggestions.tsv`, starting with
  **draw.io**): Menu › Apps › Install › Web App lists those not installed,
  plus *Other site…* for any address.
- `fabric-pointer-off` (user service, enabled by `fabric-user-init`): no
  mouse pointer over the shutdown splash.

- **Capture modes** (PRINT, META+SHIFT+S): while a region is picked, Tab
  and Shift+Tab switch what happens with it, shown in a key hint at the
  bottom left of the screen (thin violet frame, `Theme.hintBorder`;
  `shell/osd/Capture.qml`). The screenshot is the first mode; plugins add
  theirs with `"capture"` in `plugin.json`. The ocr
  plugin ("Text and codes") brings *Text*, *QR code* and *Barcode* (ZBar):
  the result goes to the clipboard, a web address gets *Open*. Launcher
  commands *Read QR code* and *Read barcode*.

### Removed
- The Omarchy migration (`contrib/omarchy`: `fabric-migrate-omarchy`,
  `fabric-webapp-adopt`) and the compatibility bits for an Omarchy home
  (`omarchy-launch-webapp` launchers in `fabric-webapp-remove`, Omarchy's btop
  theme link in `fabric-theme`, the call in `fabric-carryover import`). Every
  Fabric OS machine is migrated; an Omarchy home is no longer a supported
  starting point.

### Fixed
- A plugin package installed or removed with pacman (`sudo pacman -S
  fabric-plugin-vm`) now reaches the bar, menu and launcher at once: a
  pacman hook writes `/var/lib/fabric/plugins.stamp`, which the shell
  watches. Before, only `fabric-plugin` or a shell restart did.
- Lock screen: after a wake from sleep the fingerprint failed ("Failed to
  match fingerprint") and only the password was left. A USB reader drops
  off the bus while asleep and comes back as a new device; the run waiting
  from before failed, the next ones failed at once and switched the finger
  off for that lock. `fabric-lock-on-sleep` now tells the lock (`lock
  woke`), which stops that run and starts the finger afresh after 3 s.
- `fabric-format`, "zero everything": dd ran past the end of the device,
  failed with "No space left on device" and so stopped before the
  partition and file system were made; its progress also showed the page
  cache's speed (1.6 GB/s, then a long stall). It now writes exactly the
  device's size, past the cache (`oflag=direct`), and says that a stick
  writes at its own speed.
- Num lock at the disk password: Plymouth (26.134 and older) reads the
  keyboards itself and ignored the console's num lock, so the light was on
  but the number pad typed nothing. The `fabric-numlock` hook now presses Num
  Lock once for Plymouth when it has a keyboard open; an image built with a
  Plymouth that takes the console's state over itself skips that.
  Existing systems: `sudo mkinitcpio -P` (or `sudo fabric-setup`).
- The menu's installs, removals and updates opened no window after an
  update: the shell, restarted by `fabric-update` inside a `fabric-dialog`,
  inherited the dialog's marker, so every later `fabric-dialog` ran its
  command without a terminal. `fabric-dialog` now drops the marker before
  the command runs, and `fabric-shell-restart` starts the shell without the
  caller's `FABRIC_DIALOG_INNER`, `TERM` and `COLORTERM`.
- Without the plugin's program the core does without: the screenshot note
  has no Edit button without Satty, `fabric-browser` says that no browser
  is installed, `fabric-edit` falls back to a terminal editor when the
  default editor was removed (its desktop file is checked), and a
  recording's "Show in folder" opens the default file manager when
  Nautilus is missing.
- Claude plugin: the usage check no longer hammers Anthropic. A 429 is
  answered with the wait Anthropic names (Retry-After, saved in
  `~/.cache/fabric/claude-usage.backoff`); until then nothing is sent and
  the last good limits stay on screen, marked with their time. Without a
  sign-in token nothing is sent at all and the panel says Claude Code is
  signed out: an empty token is answered with 429 too, which showed as
  "rate limiting" on a machine where Claude Code had lost its sign-in.
- An update that teaches `fabric-theme` a new app now reaches existing
  users: `fabric-user-init` (at login, after `fabric-update` and
  `./install.sh --update`) applies the user's chosen theme once more when
  `fabric-theme` changed (fingerprint in
  `~/.local/state/fabric/theme-generator`). Before, KWrite and Kate kept
  Breeze until the next theme change.
- `fabric-doctor`'s journal access check no longer depends on a pipe race
  (shellcheck SC2337).
- `fabric-ssh-firewall on` leaves an SSH rule that is already exactly right
  in place instead of deleting and re-adding it on every `fabric-setup`.
- One mDNS stack: `fabric-setup` turns mDNS and LLMNR off in
  systemd-resolved (`/etc/systemd/resolved.conf.d/fabric.conf`) and puts
  `mdns_minimal` into `/etc/nsswitch.conf`, so Avahi alone answers and
  resolves `.local`. Both stacks answered before: Avahi warned about the
  other one and the machine showed up as `<host>-2`. LLMNR is off because
  anyone on a shared network can answer its queries. Existing machines: run
  `sudo fabric-setup` once (it keeps the autologin).
- ufw drops LAN multicast (IGMP queries, Syncthing and SSDP discovery,
  LLMNR) without a log line each, as it already did for broadcast
  (`fabric-setup` adds one line to `after.rules` and `after6.rules`).
- The lock screen's PAM directory has a deny-all `other`, so libpam no longer
  logs "no default config other" (err) every time the shell starts.
- `fabric-brightness get` waits for any other DDC call, so the shell's start
  no longer runs `ddcutil detect` and `getvcp` side by side ("flock() for
  /dev/i2c-N failed" in the journal).

### Changed
- The obsidian plugin depends on `obsidian`: its widget, picker and
  overlay showed without the app. The core still does not need it.
- The ocr plugin no longer installs `qrencode` (nothing called it).
- An update brings only what changed. Every plugin is a package of its own
  with its own version (`version` in `plugin.json` plus the commits in its
  folder: `0.2.0.r8.gadfd259`); its package description and dependencies
  moved into `plugin.json` (`"package"`), built by `pkg/fabric-plugin/PKGBUILD`.
  `pkg/build.sh` builds for the repository, `install.sh` and `vm/deploy.sh`;
  the repository keeps a plugin's published package while its version
  stays. All plugins move to 0.2.0 once, above the shared 0.1.0.r213.
- The boot hooks (`fabric-numlock`) live in `/usr/share/fabric/initcpio`;
  `fabric-setup` places them in `/etc/initcpio` and the pacman hook
  `80-fabric-initcpio` refreshes a placed one, rebuilding the boot images
  only when a hook changed (before, every fabric-os update rebuilt them).
  Existing systems: nothing to do; the first update carries the hook over.

- Switching workspace (META+1…0, META+TAB, the bar) also hides a special
  workspace shown on that monitor (scratchpad, notebook …).
- Satty (screenshot-edit) opens as a floating, pinned window over the
  desktop instead of tiling it.
- Boot without text: Plymouth keeps its last frame until Hyprland draws
  (drop-in for `plymouth-quit.service`), greetd sends uwsm's output to the
  journal and tty1's cursor is hidden. Existing systems: `sudo fabric-setup`
  (places the drop-in and the num lock hook, rebuilds the initramfs; the
  autologin stays).
- `make check` fails when `shellcheck` or `qmllint` is missing instead of
  skipping the check.
- `fabric-theme` reports a theme hook that fails (its name, exit status and
  last error line on stderr) instead of discarding its output.
- Neovim's text uses Fabric OS's text colour (base06, as foot, the shell and
  GTK do); base16-nvim drew it in base05, a dimmer grey in most themes.
- `bluez-tools` is no longer a dependency: nothing in Fabric OS used it (it
  came with Omarchy's package list, for `bt-agent`). The Bluetooth panel
  pairs through BlueZ directly; a pairing agent for PIN devices is open.
- `fabric-shell-restart` starts the shell from the home folder. Run from
  `./install.sh` in the checkout, the shell kept that folder, so everything
  the bar and the menu started opened there — Claude Code among them, which
  opens in `~/Claude` only when started from home.
- A scale saved in the Displays panel (`fabric-scale`) now also applies to
  monitor rules that name the screen by `desc:` (the whole description or its
  start), keeping their mode and position. Before, such a screen got a second
  rule with `preferred`/`auto` that overrode the `desc:` rule. `scales.lua`
  stores the description with each scale; older entries without it still
  match by connector, saving the scale once more adds it.
- `fabric-setup` run again keeps the current autologin: without
  `--autologin USER` it reads the user from `/etc/greetd/config.toml`'s
  `[initial_session]`; the new `--no-autologin` turns it off.
  `./install.sh --no-autologin` passes it on. Before, every run without
  `--autologin` dropped the autologin of an installed system.
- SSH is reachable from the local network only. `fabric-setup` and
  *Security › SSHD* used to run `ufw allow ssh`, which opened port 22 to
  every source; both now call the new `fabric-ssh-firewall`, which allows
  port 22/tcp only from the subnet of the interface holding the default
  route (or `FABRIC_SSH_FROM`), removes any older SSH rule first, and leaves
  SSH closed when no network is found. On an existing machine,
  `sudo fabric-ssh-firewall on` migrates the rule.
- The track note's logic moved out of a QML string into
  `fabric-media-note`; the cover fetch is bounded (http(s) only, redirects
  to https only, 3 s, 10 MB).
- The todo widget syncs once per round (4 s after the last todo, or when
  the panel closes) instead of once per todo; `fabric-todo sync` never
  runs two vdirsyncers at once.
- The media widget matches a player to its streaming service by plain
  text, not a regular expression built from plugin.json.
- One click rule for the bar: left opens a widget's panel, right runs its
  special function. New right clicks: media (the streaming service's
  overlay; play / pause moved to the middle button), audio (mute),
  displays (the layout, as META+P), network (Wi-Fi on/off), power (the
  next power profile).
- The media panel's streaming button shows the service's logo (TIDAL,
  Spotify, YouTube Music; from Simple Icons, CC0), drawn in the text colour.
- A leaner media panel: other players are listed only while they play too
  (paused browser tabs stay out), the streaming service is a small button
  beside the controls, a click on cover or title brings the source up,
  and the player-volume slider and the "Open <player>" row are gone.
- The lock screen draws its password dots itself, spaced apart instead of
  edge to edge.
- The media button keeps the bar's full strength while nothing plays
  (no more dimming), and shows the icon theme's "fabric-media" when the
  theme has one, so an own icon theme can give it a picture of its own.
- Track-change notes only for a player that cannot be seen: no note while
  the player's window (found by its process) is on a workspace shown on a
  monitor, so a video hovered or played in the browser in front of you
  stays quiet. TIDAL in its hidden overlay, or a player in the background
  on another workspace, still notes every change.
- What is chosen in a panel (the connected network, the current audio
  output, a connected device, an active tunnel) shows violet text on the
  grey of a pressed bar button (`Theme.selected`, palette base0E), not
  orange text.
- App windows have a blue frame (palette base0C); the shell's own cards
  (bar panels, menu, notifications, volume OSD, password dialog) keep the
  teal one, now as their own role, `Theme.panelBorder`.
- Launcher commands are named in English throughout: *Screen recording*,
  *Text recognition*, *Format a drive*, *SSH*; the German names stay as
  aliases, so typing them still finds the commands.
- Obsidian, Weather, Claude and WireGuard are plugins, each its own package
  (`fabric-plugin-obsidian`, `-weather`, `-claude`, `-wireguard`) built from
  `plugins/` with `fabric-os`. `bar.json` entries like `"weather"` keep
  working; a plugin that is not installed is left out of the bar (ADR 0005).
- Reminders and web apps are plugins too (`fabric-plugin-reminders`,
  `-webapps`); `firefoxpwa` is a dependency of the web apps plugin only.
  Media and display modes stay in the core.
- `./install.sh` installs all plugins the first time, then keeps the ones
  installed; a plugin cut out of the core is added to an existing system
  once. `--plugins LIST|all|none` sets the list, `+id`/`-id` change it.
- `fabric-feature install` keeps app sources in
  `~/.local/share/fabric/sources/` (an existing clone in `…/plugins/` is
  still used).
- The default colour theme `jhplateau` is now `plateau` (Atelier Plateau);
  a `theme.conf` that names `jhplateau` keeps working.

### Added
- `fabric-setup` turns on pacman's colour output and the Pac-Man progress
  bar (`Color`, `ILoveCandy` in `/etc/pacman.conf`, the old file kept as
  `.pre-fabric`).
- Tab in an open bar panel opens the next widget's panel to the right,
  Shift+Tab the one to the left (around at the ends).
- fabric-plugin-todo: a todo button for todoman (CalDAV) lists. Left click
  picks a list, like the Obsidian vault picker, and adds todos to it, one
  per Enter, then syncs with vdirsyncer; right click opens every todo (a
  pad named in bar.json, else a terminal list). bar.json's "lists" picks,
  orders and names the lists.
- fabric-plugin-streaming: TIDAL, Spotify or YouTube Music play without a
  window on a workspace. The service (its app, else a web app) starts on
  the first click in the media panel or META+SHIFT+M, lives in a hidden
  special workspace and comes in as an overlay to log in or pick music;
  the choice is in Menu › Tools › Features › Streaming service.
- The media widget is one button with a panel: cover, title, artist and
  album, a seek slider with times, previous / play-pause / next, the
  player's volume, the running players to choose from (the media keys
  follow the choice) and "Open <player>". Right click plays or pauses, the
  wheel skips tracks.
- A new track is announced in a notification with its cover, whatever
  changed it (the song ending, a media key, the panel, the app); off with
  {"id": "media", "notify": false} in bar.json.
- Bar panels work with the keyboard: Up/Down move a key cursor through rows,
  buttons, switches and sliders, Left/Right move a slider, Enter or Space
  acts like a click. Rows show three grounds: the cursor or pointer one
  grey lighter than the panel, the chosen row one more, the chosen row
  under the cursor lightest. The Obsidian panel uses the same cursor.
- META+P chooses the display layout: extend, mirror, or only one of the
  connected screens; `fabric-display-mode` handles any number of screens
  (`only NAME`, `choices`), not only a laptop with one external screen.
- Workspaces belong to the physical monitor (make, model, serial), not to
  Hyprland's monitor id: a monitor keeps its block of ten across replugs
  and reboots. Workspaces of an unplugged monitor show in the remaining
  bar, in the accent colour, until their monitor returns.
- Plugins bring launcher commands (`plugin.json` "commands") and menu rows
  (`plugin.json` "menu", merged by id like `~/.config/fabric/menu.json`);
  both follow the plugin list live. `fabric-plugin on ID` for conditions.
- Menu rows added by a plugin or the user can say where they go: "after"
  or "before" a sibling's id.
- Plugins declare their settings (`plugin.json` "settings": default and
  values); `fabric-feature` takes them from there instead of a list in the
  core. The Obsidian click setting moves into its plugin.
- The translator is fetched over https (its repository is public), so it
  installs without a GitHub SSH key.

### Fixed
- Menu actions that live in `~/.local/bin` (Translator › Open) were not
  found: the menu runs them through `bash -lc`, and Arch's `~/.bashrc`
  returns for non-interactive shells before Fabric's line.
  `/etc/profile.d/fabric-local-bin.sh` puts `~/.local/bin` on PATH for every
  login shell.
- Menu › Setup › Defaults found neither VS Code nor Neovim: `fabric-default`
  looked for `code.desktop` and `nvim.desktop`, now
  `com.microsoft.VSCode.desktop` and `org.neovim.nvim.desktop` first.
- TIDAL no longer shows two notes per song: tidal-hifi's own song-change
  notification is switched off when the streaming plugin starts it
  (Fabric's media widget sends the note).
- One track note per TIDAL track instead of two: the note's key is the
  track alone, so the app and its Chromium twin changing title a moment
  apart no longer count as two changes.
- The media panel starts a streaming service 150 ms after it has closed,
  so its focus grab is gone before the overlay takes the focus (a
  suspected cause of a session where no window took clicks or keys until
  the overlay was opened and closed again).
- The media panel listed an Electron player twice (tidal-hifi: its own
  MPRIS service and Chromium's media session, chromium.instance<pid>). A
  browser-session player showing the same track as another is now left
  out; the app's own service stays.
- The boot splash recolours on systems without Pillow: fabric-os depends on
  python-pillow, which the image generator needs; a failure names its real
  cause instead of always blaming the sudo rule.
- The tray's chevron shows again: its two glyphs had been lost in an edit;
  they are \u escapes now, like every other glyph in the shell.
- The menu's search finds the plugins' launcher commands again (Reminder,
  Obsidian), and the reminder indicator opens Menu › Tools › Reminder.
- The shell is restarted in one place, `fabric-shell-restart`: never while
  the screen is locked (the lock screen is part of the shell; the restart
  then happens at the unlock), with SIGTERM instead of `qs kill` (whose
  teardown can crash Quickshell 0.3.2), and waiting for the new shell, so
  an update that also rebuilds Quickshell no longer leaves two shells.
- `./install.sh` finds missing dependencies with `pacman -T`, so a provider
  such as `yay-bin` counts.

## 0.1.0 — 2026-12-09

The architecture release: Fabric OS becomes a package for any Arch system.

### Changed
- Fabric OS is the pacman package `fabric-os` (`pkg/fabric-os/PKGBUILD`),
  installed to `/usr/bin`, `/usr/lib/fabric` and `/usr/share/fabric` instead
  of being copied into `/usr/local` and the home folder (ADR 0001, 0002).
- `./install.sh` on an installed Arch replaces the stages 2 and 3; it removes
  what an earlier install put into `/usr/local`.
- `sudo fabric-setup` switches a system over (greetd, services, firewall,
  boot splash); autologin only with `--autologin USER`, which `./install.sh`
  chooses when the root file system is encrypted.
- `fabric-user-init` gives each user the per-user defaults, only adding what
  is missing; Hyprland runs it at login, so new users get them too.
- `~/.config/hypr/hyprland.lua` is a stub that loads
  `/usr/share/fabric/hypr/hyprland.lua`; a full copy from an earlier install
  becomes the stub (kept as `hyprland.lua.pre-fabric`).
- `~/.bashrc` keeps the user's own file and gains one line that loads
  `/usr/share/fabric/bash/bashrc`.
- The shell runs from `/usr/share/fabric/shell` (`qs -c fabric` through
  `/etc/xdg/quickshell/fabric`); the copy in `~/.config/quickshell/fabric`
  from an earlier install is moved to `~/.local/state/fabric/pre-v0.1/`.
- logind drop-ins moved to `/usr/lib/systemd/logind.conf.d`; the boot
  splash helper to `/usr/lib/fabric/fabric-plymouth-theme`.
- The bar is configuration: `/usr/share/fabric/shell/bar.json`, with
  `~/.config/fabric/bar.json` replacing any of its keys, followed live.
  The shell calls no personal script any more: the clock's calendar
  provider (`calendarCommand`), the Obsidian overlay (`overlay`) and the
  lid-awake indicator (`indicators.lidAwake`) are settings (ADR 0005).
- Menu › System › Snapshots offers Roll back only where it takes effect:
  not on systems that mount `/` with `subvol=` (archinstall's layout).

### Moved out of Fabric OS
- The own base installer (`install-base.sh`) is optional:
  `contrib/install-base/`. The official base is archinstall (ADR 0004).
- `fabric-carryover`, `fabric-webapp-adopt` and the Omarchy clean-up are
  one-time migration tools in `contrib/` (`contrib/omarchy/fabric-migrate-omarchy`).
- Per-machine and personal package lists belong to the user's dotfiles; the
  system's own dependencies are the package's `depends`.

### Added
- MIT license (ADR 0006); architecture decisions in `docs/adr/`.
- Bar entries: built-in widgets with settings, command buttons
  (`{"type": "button"}`) and plugin widgets (`"<plugin>.<widget>"`).
- `fabric-plugin` (list, info, enable, disable, path): plugins from
  `/usr/share/fabric/plugins` and `~/.local/share/fabric/plugins`
  (`plugin.json`, plugin API 1).
- `fabric-snapshot can-rollback`.
- `vm/archinstall.sh`: an unattended archinstall into the test VM.

### Fixed
- `fabric-setup` adds `quiet splash` to boot entries written with tabs
  (archinstall).
- `./install.sh` rebuilds Quickshell when Arch's build lags a Qt update;
  `fabric-quickshell-rebuild` restarts the bar from outside the session too.
