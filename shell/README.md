# Fabric OS shell

The desktop shell (Quickshell, QML): one top bar per monitor, the menu, the
notifications and the on-screen display. Installed to
`/usr/share/fabric/shell` by the fabric-os package, found as the config
`fabric` through `/etc/xdg/quickshell/fabric`, started by Hyprland as the
supervised user service `fabric-shell.service` through
`/usr/lib/fabric/fabric-shell-session` (see [session safety](../docs/session-safety.md)).
A copy in `~/.config/quickshell/fabric` is a user's own fork and wins. While
developing, run it straight from the repo with `qs -p shell`.

| Path | What |
|---|---|
| `shell.qml` | Entry: one `Bar` per screen, loads the menu |
| `Bar.qml`, `BarLayout.qml`, `BarItem.qml` | The bar: its layout is `share/config/bar.json` (shipped) with `~/.config/fabric/bar.json` laid over it key by key; each entry is a built-in widget, a command button or a plugin's widget (see *Bar layout*) |
| `Plugins.qml` | The installed plugins (`bin/fabric-plugin list --json`), followed live through `~/.config/fabric/plugins.json` |
| `Theme.qml` | Colours from the Base16 palette `~/.config/fabric/palette.yaml` (live reload), sizes, font; the legend's look from `legend.json` |
| `greeter.qml` | The login screen after a logout (a second entry, not part of the running shell): `libexec/fabric-greeter` runs it with `qs -p` inside a Hyprland of its own (`share/greetd/hyprland.lua`) as greetd's user `greeter`; the boot splash's logo and field, the password to greetd (`Quickshell.Services.Greetd`), the user below the field (Up/Down), Reboot and Shut down |
| `Time.qml` | The shell's one clock (`Time.date`, to the minute) for the bar and the lock screen; `ipc call clock resync` starts it afresh, which `fabric-clock-resync.timer` does after a wake, an NTP step or a new time zone |
| `NetworkState.qml` | NetworkManager's state (devices, Wi-Fi, saved connections, addresses), read once for all bars and plugins; `NetworkEvents.qml` reports its changes |
| `Screens.qml` | The focused screen (`Screens.focused`, `Screens.focusedName`): where the menu, cards and the on-screen display show |
| `Features.qml` | The plugin settings chosen in a plugin's menu under Menu › Setup › Plugins, from `~/.config/fabric/features.json` (live; written by `bin/fabric-feature`); which settings exist, the plugins say (`plugin.json` "settings") |
| `components/` | `BarButton` (icon or text slot, recoloured icons), `Run` (detached commands, Hyprland dispatch), `FunctionBar` (see below), `LegendBox` (the legend, see *Legend*) |
| `menu/` | The menu: `Menu.qml` (card, search, keys, IPC) ; its rows are `share/config/menu.json` with `~/.config/fabric/menu.json` merges on top |
| `notify/` | The notification server: cards at the top right, history, do-not-disturb |
| `wallpaper/` | The desktop background per screen and the wallpaper picker |
| `osd/` | On-screen display for volume, microphone and brightness; media-key IPC |
| `lock/` | Lock screen and idle: Wayland session lock with the wallpaper, time and a password field (PAM, `lock/pam/fabric-lock`); locks after 300 s idle, switches the screens off (DPMS) after 3600 s; apps that inhibit idle and Stay awake hold both off; META+SHIFT+L locks, Menu › Toggles switches the idle lock off and on; [confirmed sleep and the limits of external requests](../docs/session-safety.md) |
| `polkit/` | The polkit agent: password card on the focused monitor when an app asks for admin rights (pkexec, Nautilus admin mounts, printer dialogs); Enter, Escape, retry after a wrong password; a fingerprint or FIDO2 message from PAM shows under the field |
| `widgets/` | The built-in bar widgets: `MenuButton`, `Workspaces`, `Clock`, `Tray`, `KeyboardLayout`, `Media`, `Bluetooth`, `Displays`, `Audio`, `Network`, `Power`, `Indicators`, `ScriptButton` (command buttons). Obsidian, Weather, Agents and WireGuard are plugins (`plugins/` in the repository) |
| `icons/` | The shell's icons; a command button's `"icon": "<name>"` is looked up here |

## Bar layout

`bar.json` names what each group shows; `~/.config/fabric/bar.json` is laid
over it key by key (`left`, `center`, `right`, `indicators`) and follows live.
A list replaces the shipped group; `{"add": [ … ], "remove": [ "id", … ]}`
changes it, so widgets that come with an update still arrive.
An entry is:

- a built-in widget id: `menu`, `workspaces`, `obsidian`, `clock`, `weather`,
  `tray`, `keyboard`, `media`, `agents`, `wireguard`, `bluetooth`,
  `displays`, `audio`, `network`, `power`;
- an object with an `id` and settings, e.g.
  `{"id": "clock", "calendarCommand": "~/bin/my-cal"}` or
  `{"id": "obsidian", "overlay": "~/bin/notebook"}`;
- a command button: `{"type": "button", "icon": "todo.svg" or a path,
  "tooltip": "…", "left": "<command>", "right": "<command>"}`;
- a plugin's widget, `"<plugin>.<widget>"` (`fabric-plugin list`); a former
  id of a renamed plugin works too.

`indicators` holds the indicator group's settings, e.g.
`{"lidAwake": "<command on|off|status>"}`. A leading `~/` in a setting is the
home folder. Keys a widget does not have are reported in the shell's log.

The clock's calendar is a provider command (`calendarCommand`):
`days YYYY-MM-DD N` prints `{"days": {"YYYY-MM-DD": [events]}}`, `calendars`
the calendar names (default first), `new DAY HH:MM HH:MM CALENDAR TITLE
GUESTS` creates an event, `sync` and `open`. Without one the calendar shows
the month only.

## Menu

Sections (regrouped 2026-12-15):

| Section | Rows |
|---|---|
| **Apps** | Launcher, Install, Remove (Package, AUR, Flatpak) |
| **Setup** | Control Center (with Toggle), Defaults, Appearance, Plugins (Fabric-Core, Fabric-Extra, User plugins; a plugin that is on opens its own settings and Details), Security, Config, Accounts, User |
| **Toolbox** | System Manager (Fastfetch, Btop, Disk tree, Snapshots, System check), Commands, Virtual machines (on every system; *Install* while the plugin is missing), Docker (projects, containers, images, hosts over SSH; *Install* while missing), Local AI (Dictation, Ollama models — *Install* while missing), then the plugins' tools: Translator, Format / Flash |
| **Knowledge** | the system's docs (`docs/`, installed to `/usr/share/doc/fabric-os`) |
| **Update** | All, Fabric OS — planned, Arch, AUR, Flatpak, Firmware |
| **On/Off** | Session (Lock, Logout), Sleep (Suspend, Hibernate), Reboot (Into Windows, Into BIOS, Into a device, Reboot), Shutdown |

`fabric-ipc menu toggle <path>` opens it (`root`, a dotted path such
as `apps.install.webapp` or `update.pacman`; `apps` alone is the launcher).
Paths from before the regrouping (`system`, `tools.…`, `wiki`,
`setup.cosmetics`, …) still open their new place (`renamed` in `Menu.qml`). Keys do
not start that process: the shell registers Hyprland global shortcuts
`fabric:menu-<path>` for `root`, `apps`, `onoff`, `clipboard`, `displays`,
`emoji` and `keybindings`, bound with `fabric.menu_key("<path>")` in Lua
(`hl.dsp.global`); that shows the card about 30 ms sooner (25–35 ms after
the key instead of about 55, measured on venus). A key bound on release
(tapping META) works too.
Hyprland binds META+SPACE to the top menu, META+ESCAPE and the power key to
On/Off (logind ignores the key, `share/logind/`, placed by `fabric-setup`).

**META+Q closes from the top down.** `fabric.dismiss()` (Lua) looks at
Hyprland's layers: a `fabric-*` layer that holds the keyboard means the
shell shows something over the windows, and Hyprland sends the global
shortcut `fabric:dismiss` instead of closing a window. `shell.qml` then
closes the topmost, one per press, as Escape would: the password prompt,
the pipette, a plugin overlay, the menu (whole, not one level back), the
wallpaper picker, the notifications, the open bar panel. Something new that
covers the windows and takes the keyboard joins that list.

**Menu and launcher are two tools.** Typing in the menu searches the menu's
own rows only. The launcher (Apps › Launcher, tapping META) has two tabs,
each its own search pool with its own ranking (`menu/Ranking.qml`,
`~/.local/state/fabric/launcher-runner.json` and `launcher-files.json`):
**Runner** — the apps, the launcher commands and the calculator, whose
result of a simple formula is the first row (`menu/Calc.js`, Enter copies)
— and **Files**. Recently used files start with a small score. Tab
switches them; the legend at the bottom left names the keys. Escape closes it — it never goes back
into the menu; Left and Backspace on an empty line do nothing there.
Interactive actions run
through `fabric-dialog` (`bin/`), a floating terminal that stays open until a
key is pressed.

*On/Off › Reboot › Into Windows* (only when the firmware has a "Windows Boot
Manager" entry) sets that entry as the one-time next boot and reboots
(`fabric-windows`); Windows' own EFI partition and entry are never touched,
and the boot after Windows is Fabric OS again. The board's boot menu at
power-on reaches Windows when Linux does not start.

*Toolbox › System Manager › Snapshots* (only with Snapper's `root` config) covers `/` only:
`/home`, `/var/log` and the package cache are separate subvolumes and stay as
they are. *Create* is a prompt for a description; `fabric-update` takes one
("before update") before every upgrade. Snapper keeps the last 5. *Roll back*
lists them (the generic `list` provider; one sudo rule,
`share/sudoers/20-fabric-snapshots`, lets exactly that read-only list run
without a password) and, after a confirmation, runs `snapper --ambit classic
rollback`: a writable copy of the snapshot becomes btrfs's default subvolume,
which `/` is mounted from (no `subvol=` in fstab or on the kernel command
line). Kernels on the EFI partition are not in any snapshot, so the rollback
also copies the snapshot's own kernels there and rebuilds their initramfs
inside it (`arch-chroot`). The state before the rollback stays as a snapshot.
Snapshots are not in the boot menu; the LTS kernel entry is the fallback when
a new kernel does not boot (`fabric-snapshot`).

Launcher commands (the plugins' `"commands"` — Fabric's own in the
`commands` plugin — merged with `~/.config/fabric/commands.json`) are searchable rows in the launcher (not in
the menu's search), and `= <math>` shows one result row there
(see the main README). `fabric-ipc menu search <path> <text>` opens a
menu with a search typed in. A `list` menu can carry `stay` (back to the
list after its action) and `edit` (Enter opens a prompt filled with the row's
fourth field); *Toolbox › Commands* is built from both. `del` gives its rows
a second action on Del (the row's sixth field names it, an empty one: none
on that row; the fifth names what Enter does), and `open` (`{"items": […]}`)
turns each row into a menu of its own whose rows run their action with the
row's value (*Toolbox › Virtual machines › Machines*). The keys of the row
under the cursor show in the **legend**, bottom left of the screen.

**Legend** is the name of that box everywhere: the menu, the launcher, the
capture modes, panels and pickers (`osd/Legend.qml` for panels). Each entry
is one key and one word — `Esc Close`, `Esc Back`, `⏎ Open`, `Del Off`,
`F Favourite` — and cycling through options is always `Tab Cycle`. Hints
about keys go only there, never into a row or a panel. Menu rows carry no
subtitle; a row's `description` only helps the search find it.

The legend is **one component**, never drawn anew:

- `legend.json` (next to `shell.qml`) is its look and the only place to
  change it: font and size, padding, the margin from the corner, the gap
  between entries, the border width (0: none) and the palette slots of
  background, text and border. `Theme.qml` reads it as `Theme.legend*`.
- `components/LegendBox.qml` draws it. A caller gives only `keys` (a list
  of entries, or one string) and, where it has them, items placed before the
  keys (the capture modes): `LegendBox { keys: ["Tab Cycle", "Esc Close"] }`.
  The menu and the capture modes use it inside their own windows.
- `position` says where it sits: `"free"` (the default) floats in the
  bottom left corner, over the content, for widgets — the menu, panels,
  pickers, the capture modes, the bar's popups, the translator's card; the caller
  places it `Theme.legendMargin` from the corner. `"window"` docks it as a
  bar along the bottom edge of a screen-filling app, the content above it
  and never covered (Pad). Only the bottom edge so far.
- `osd/Legend.qml` is a `LegendBox` at the bottom left of the focused
  screen for panels and pickers: `Legend.show(owner, keys)` while open,
  `Legend.hide(owner)` when closed.
- GTK apps (plugins written in Python, such as Pad) use
  `fabric_legend.Legend` from `share/python/` (installed to
  `/usr/share/fabric/python`), a `Gtk.Box` that reads the same
  `legend.json`: `Legend(position="free" | "window")`, `set_keys([...])`,
  `fit(width)`, and `Legend.css(palette)` for the app's style sheet. A
  `window` legend goes below the content in a vertical box, a `free` one
  into an overlay corner.

- `options` and `current`: options a key cycles through (the capture modes:
  Screenshot, Text, QR, Bar reader) stand before the keys, the current one
  highlighted. The highlight is by default a light grey like the key cursor
  in a panel (the vault picker's preselected row); `highlight` and
  `highlightText` (Python: `set_highlight`) give one legend other colours.

A plugin sets its keys, options, position and highlight; it does not
otherwise restyle the legend.

## Setup

*Menu › Setup* (Control Center and the rest) holds the system settings;
dictation is the dictation plugin's (Menu › Toolbox › Local AI › Dictation); passwordless
sudo and login, Secure Boot, language and edition; input methods (fcitx5)
are not part of Fabric OS. Rows:

| Row | What it does | Command |
|---|---|---|
| Audio, Wi-Fi, Bluetooth, Displays | open the bar's panel (Wi-Fi and Bluetooth only with the hardware) | `qs … ipc call bar toggle <panel>` |
| Power Profile | Power saver / Balanced / Performance, the current one ticked | `powerprofilesctl` |
| Defaults › Browser, Editor | Firefox / Chromium; Pad / KWrite / VS Code / Neovim — only installed ones, the current one ticked; writes `mimeapps.list` (web links and HTML; plain text and Markdown). Firefox and Pad are the defaults out of the box (`/usr/share/applications/hyprland-mimeapps.list`), until a choice here overrides them | `fabric-default` |
| Security | Firewall (the `firewall` plugin: show, add and remove rules, switch on and off — all with the password), FIDO2 — enrol, then sudo and polkit accept it (`sufficient`, the password stays); SSH Agent, SSHD (with its ufw rule: port 22 from the local network only), Sudoless Docker (only with a docker group) — toggles, ticked while on; the row under the cursor says what it does | `fabric-firewall`, `fabric-security` |
| Plugins | Fabric-Core, Fabric-Extra (add-ons), User plugins: on first, then off and not installed. Enter switches on (installs, with what it requires) or shows details; Del switches off (with what requires it), then uninstalls — yours go to the trash; each with warnings and the password. User plugins: Create (a skeleton and `PROMPT.md` for a coding agent, opened in the editor), Fork, Open the folder. Settings: what plugins offer to set | `fabric-plugin rows`, `act`, `fabric-feature` |
| Accounts | third-party accounts by group — Streaming services (the streaming plugin: log in, default service), AI labs (Claude Code, Codex, Gemini CLI, Mistral Vibe), Files and sync (Nextcloud, Syncthing), Mail (Thunderbird), Code hosting (GitHub); a row shows active or not; Enter on an inactive one installs its software (repositories or AUR) and starts its login, on an active one offers open, log in again, or deactivate (removes the software, keeps settings). Fabric keeps no credentials; a user's own accounts (CalDAV, storage) come from their menu.json | `fabric-account`, `fabric-streaming` |
| User | Password (`passwd`), Fingerprint (only with a reader: enrol, then sudo, polkit and the lock screen accept it), README (user management, planned), Git: asks for name and e-mail, writes the user's `~/.gitconfig` | `fabric-security`, `fabric-git` |
| Config | open in the default editor: Hyprland (`hyprland.lua`, `user.lua`, the files the menu writes), Shell (menu, bar, commands, palette, weather places), Terminal (foot, `.bashrc`, `user.bash`, starship), `~/.XCompose` — a missing file is created with a starting text; System files: `/etc` files (fstab, hosts, pacman.conf, makepkg.conf, mkinitcpio.conf, environment, locale.gen, vconsole.conf, greetd, sshd_config), opened through `sudoedit` after the password | `fabric-edit`, `fabric-edit --root` |
| Keyboard | Layout: a prompt (`de deadacute`, `de,us`) checked against xkb's list, written to `~/.config/fabric/hypr/keyboard.lua`; Keybindings opens `user.lua` | `fabric-keyboard` |
| Region | Timezone and Formats: prompts that match a part of the name (`berlin`, `de_DE`); Formats sets the five format variables and keeps `LANG`, and generates a missing locale | `fabric-region` |
| Appearance | Light / Dark; Color Theme (choose — Plateau, the Atelier schemes, Catppuccin, Nord, each light and dark —, new, remove own); Icons (own themes first, new own theme, install the most used themes from Arch/AUR); Wallpaper; Fonts (Google Fonts, Arch and AUR, installed — Enter removes); Cursor | `fabric-theme`, `fabric-icons`, `fabric-font`, `fabric-cursor` |
| Defaults › Filetypes | the app per file ending, chosen in a terminal (apps that open the type first) | `fabric-mime` |
| User | README (user management is planned) and Git | `fabric-edit`, `fabric-git` |
| Network | Wi-Fi panel; DNS: DHCP or Custom servers (NetworkManager's global DNS, `/etc/NetworkManager/conf.d/20-fabric-dns.conf`); Hostname (also follows in `/etc/hosts`); Wi-Fi QR while on Wi-Fi | `fabric-network` |

Anything that needs root runs in `fabric-dialog` and asks for sudo there. The
menu's `checked` field (a shell condition, run on every open like `when`) puts
a tick on a row while it holds. Fabric's `hyprland.lua` loads the files the
menu writes under `~/.config/fabric/hypr/` after its defaults and before
`user.lua`. Not tested (no hardware in the VM): fingerprint, FIDO2, Wi-Fi QR,
Neovim as the default editor.

## Bar panels

Every panel opens from its button and by IPC on the focused monitor:
`fabric-ipc bar toggle <name>` with `calendar`, `weather`,
`agents`, `bluetooth`, `wireguard`, `network`, `audio`, `displays`, `power`.
One panel is open at a time; a click outside or Escape closes it. While a
panel is open its bar holds the keyboard (that is how Escape reaches it), and
passes the arrows and Enter on: Up/Down move a key cursor (a lighter ground)
through the panel's rows, buttons, switches and sliders in reading order,
starting on the chosen row; Left/Right move a slider by 5 % or step along a
row of buttons; Enter or Space acts like a click. A control joins by having
`navigable`, `keyFocus` and `activate()` (`components/Popup.qml`).

**Favourites in pickers** (a rule for every plugin): a panel that offers a
choice without a search field sets `favourites: "<picker>"` on its Popup
and `favKey` on its rows. `f` on the row under the key cursor makes it the
picker's favourite (again: none), shown with a star; the next time the
panel opens, the key cursor starts on it, so Enter is enough. One
favourite per picker, in `~/.local/state/fabric/favourites.json`
(`Favourites.qml`). The Obsidian vault picker and the WireGuard tunnels
use it (there the favourite is also the right click's main tunnel). Lists
with a search field — the menu, the launcher — are not pickers: `f` is
typed there. And
the panel's outside-click grab is armed a moment after it maps: armed at once,
Hyprland leaves the not yet existing panel off the grab and it gets no
pointer input at all.

| Widget | Data | Clicks |
|---|---|---|
| Indicators | `gpu-screen-recorder`, `fabric-toggle status`, bar.json's `lidAwake` command | click: switch off; hovering left of them shows the switched-off ones dimmed, a click switches on. `IndicatorStates.qml` asks every 5 s, once for all screens |
| Clock | the calendar provider (`calendarCommand` in `bar.json`); "+ New event" for the picked day via the provider's `new` (title, hh:mm–hh:mm, calendar chip cycling the provider's calendars, default first); without a provider only the month | left: calendar, right: long format |
| Weather (plugin) | Open-Meteo; places in `~/.config/fabric/weather.json` (none until one is added), found by name or postcode with `fabric-geocode` (OpenStreetMap Nominatim) | left: forecast and Places (switch, × removes, the field adds a town or postcode; remembered), right: refresh |
| Tray | StatusNotifier items; bar.json's `hidden` ids never show | chevron folds; left: activate, right: menu |
| Keyboard layout | `hyprctl devices`; only with 2+ layouts | click: next layout |
| Agents (`agents` plugin) | `fabric-claude`, `fabric-codex`, `fabric-vibe` | Left-click opens the panel: the active provider between arrows that cycle (Left/Right do the same, Tab moves on), browse, continue or start a session. Right-click browses sessions. Tab changes panels. Middle-click refreshes usage. |
| Bluetooth | BlueZ | left: devices, right: adapter on/off |
| WireGuard (plugin) | NetworkManager profiles of type wireguard | left: tunnels, right: main tunnel on/off |
| Network | NetworkManager | left: connection and Wi-Fi |
| Audio | PipeWire | left: devices, wheel: volume, middle: mute |
| Displays | `hyprctl`, `bin/fabric-brightness` (backlight or DDC/CI via `ddcutil`), `bin/fabric-scale`, `bin/fabric-display-mode` | left: displays, brightness of the picked one, scale and refresh rate (saved across reloads), laptop display modes with an external screen |
| Power | UPower, power-profiles-daemon; only with a battery | left: battery, profile, CPU/memory |

## Notifications and OSD

The shell is the desktop's notification server. Cards stack at the top right
of the focused monitor and leave after their timeout (5 s unless the sender
sets one; critical ones stay); a click runs the default action, a right or
middle click or × dismisses. Every notification stays in the history until dismissed.

Pending updates (`checkupdates`, `yay -Qua`) are no bar widget but one
notification (`notify/UpdateNotice.qml`): checked 30 s after the session
starts and after every wake from sleep, it lists the packages, and a click
runs `fabric-update` in a dialog. A later check replaces it, or closes it once
nothing is pending; a current system gets none.
Do-not-disturb keeps cards away (critical ones still show) and survives a
restart (`~/.local/state/fabric/dnd`).

| Keys | IPC |
|---|---|
| META+COMMA | `notifications act`: run or dismiss the newest |
| META+SHIFT+COMMA | `notifications dismissAll` |
| — | `notifications dismissOne`, `history`, `toggleDnd` (bar) |
| volume, mic-mute keys (SHIFT: 1 %) | `bin/fabric-volume` → `osd level` |
| brightness keys (SHIFT: 1 %) | `bin/fabric-brightness` (focused monitor: backlight or DDC) → `osd level` |
| media keys | `media playPause|next|previous`: the player that last started playing (`Players.qml`) |
| META+SHIFT+C | `pipette open <dir>` through `bin/fabric-pipette` |

## Wallpaper

The pictures to choose from are the images in `~/Pictures/Wallpaper`
(subfolders too; JPEG, PNG, WebP, AVIF, BMP). *Menu › Wallpaper* opens the picker (`wallpaper/Picker.qml`):
a carousel over the dimmed desktop with the chosen picture large and its
neighbours as slanted slices. ← → / Tab / the wheel move, typing filters by
name, Enter or a click uses it, Esc clears the filter, then closes. The
folder is read again on every open, so new pictures show at once.

`wallpaper/Background.qml` draws the current picture on every screen below all
windows, cropped to fill, and cross-fades on a change (one picture per screen
stays in memory, the old one is released after the fade); without one it is the
palette's background colour. The choice is `~/.config/fabric/wallpaper` (one
line, a path). `fabric-wallpaper list | set <path or name> | next | prev |
show | clear` does the same from a terminal; IPC target `wallpaper`: `pick`,
`next`, `previous`. Hyprland's own logo and default wallpaper are switched off.

## Reminders

The launcher command *Reminder* takes the rest of the line (`Reminder 15
Tea`), and a click on the bar's alarm icon opens the reminder prompt
(`toolbox.reminder.set`, a hidden menu row: the menu itself lists no
Reminder). The prompt: type when, then
what — `15 Tea`, `45m`, `2h Stand up`, `1h30 Call`, `14:30 Meeting` (tomorrow
if that time has passed) — and a live line shows when it will fire; Enter sets
it. `fabric-reminder notify` lists the pending ones, `fabric-reminder clear` clears them;
the bar shows an alarm icon while any are pending. A
reminder arrives as an urgent notification. `bin/fabric-reminder` does the
work (transient systemd user timers, so a reminder survives a shell restart,
not a logout).

Prompt menus are a general menu type (`provider: "prompt"`, see the `_doc` in
`share/config/menu.json`): what is typed is the input, a `preview` command prints the
line to show, Enter runs `action`.

## Keybindings

META+K and Setup › Keybindings list the described Hyprland bindings.
Search by name or chord. Enter or a click opens an active row for editing.
Press Enter to record another chord. Tab moves directly to the target if
the keys should stay the same. Keep a supplied action by leaving its field
empty. A shortcut specific to the screenshot picker keeps its action.
Enter in the target field saves the change.

Delete disables the selected binding and moves
it to the grey rows at the end. Enter restores it. Ctrl+Delete removes
either kind of row permanently for this user.

Ctrl+N opens a message even during a search. Press Enter or click Keybind,
then press the chord. Enter a Bash line including any arguments in *Pfad*.
With Commands enabled, Tab or a click switches to *Commands*, where a
name or alias filters the choices. Choose with the arrows and press Enter
to save. During capture other bindings pause until the chord is released.
Escape always cancels capture, including with modifiers. The editor reserves
Escape and its physical keycode. An occupied key stays with its current binding.

The Commands plugin declares `keybindCommands`. After a successful add
or edit in Toolbox › Commands, *Create Keybind?* offers the same recorder
with the saved command already selected. The binding uses
`fabric-command run ID`, so editing the command keeps the shortcut current.

`fabric-keybindings` reads `hyprctl binds -j` and stores changes atomically
in `~/.config/fabric/hypr/keybindings.lua`. Its first line is the editor's
JSON state. Hyprland loads the Lua table below it, skips matching original
bindings and adds custom ones after the profile loads. A disabled original
keeps its row, a deleted original keeps only an exclusion. The source files
stay intact. The recorder uses the temporary `fabric-keybind` submap.

## Plugin overlays

A plugin may bring a card or panel of its own: `"overlays": {"<name>":
"<file>.qml"}` in `plugin.json`. `Plugins.qml` lists the overlays of every
plugin that is on, and `shell.qml` makes each once (`Variants` of
`LazyLoader`); switching the plugin off or removing it takes it away. An
overlay is usually a `Scope` with an `IpcHandler` and a hidden
`PanelWindow` that the plugin's command opens (`fabric-ipc
<target> toggle`; an IPC function cannot be called `show`, which the qs
command line takes as its own subcommand). The translator is the first.
An overlay that has the keyboard gives its root a `dismiss()` that closes
it when it is open and returns `true` (false when it was not): META+Q
closes it before any window (see *Menu*).

Plugin QML uses the shell's own parts and never a copy of them: `Theme`
(colours, font, sizes such as `textSize` and `panelBorderWidth`),
`components/` (the function bar below, buttons, rows), and the legend
(`osd/Legend.qml`, `components/LegendBox.qml`).

## Message

A message is a short text and the choices that answer it, always centred
over its parent as an overlay, with a violet frame; the choices stand side
by side (Left/Right) or one above the other (Up/Down), Enter takes one, Esc
cancels. `components/MessageBox.qml` is the one message of the shell,
`share/python/fabric_message.py` the same for GTK apps (Pad asks Save or
Discard with it); `message.json` is the look of both. The caller shows the
message's keys (`keys`, `Message.KEYS`) in its legend while it is open.

## Function bar

Fabric's own overlay apps (the translator first) switch between their modes
with a function bar: tabs glued to the top edge of the app's card, the active
tab open into the card. Tab and Shift+Tab move between the view tabs; action
tabs (swap, refresh …) sit in the same row but fire only on a click or their
own shortcut, so cycling never triggers one. `components/FunctionBar.qml` is
the one function bar, with the usage in its header; plugins import it
(`import qs.components`) and carry no copy.

## Colour themes

`bin/fabric-theme`: a theme is `dark.yaml` + `light.yaml` (Base16) in
`/usr/share/fabric/themes/<name>/` (shipped, from
`share/themes/`) or `~/.config/fabric/themes/<name>/` (own). The
choice is `~/.config/fabric/theme.conf`. Applying writes the variant to
`palette.yaml` (this shell reads it live) and generates into
`~/.local/state/fabric/theme/` and the apps' own files: Hyprland borders
(`~/.config/fabric/hypr/theme.lua`), foot (`[colors-dark]` and
`[colors-light]`, so foot follows the light/dark preference live), btop,
Neovim (base16-nvim through LazyVim), GTK 3/4 (`gtk.css` imports), qt6ct and
qt5ct (Fusion with the palette; `QT_QPA_PLATFORMTHEME=qt6ct` in
`hyprland.lua`), KDE's `kdeglobals`, and the editor theme "Fabric" for KWrite
and Kate (`~/.local/share/org.kde.syntax-highlighting/themes/fabric.theme`,
chosen in `kwriterc` and `katerc`; same slots as the Plateau VS Code theme).

Fastfetch reads logo and display colours from `fastfetch/config.jsonc`.
The generator keeps the installed version's standard module list from
`fastfetch --config none --gen-config -` so the menu shows the full summary.
eza reads `eza/theme.yml` and bat uses `bat/config` and
`bat/themes/Fabric.tmTheme` under the XDG config directory. The generator
records a checksum for each file under `$XDG_STATE_HOME/fabric/theme/defaults`.
It leaves existing personal files, symlinks and later edits alone. Removing
a generated file lets the next apply recreate it. bat rebuilds its cache
when its theme changes. Bash and menu dialogs point fzf at the current
`fabric/theme/fzf` in the XDG state directory unless the user has set
`FZF_DEFAULT_OPTS_FILE`. New invocations read the new colours.

Then `~/.config/fabric/hooks/theme.d/*`
run with `FABRIC_THEME`, `FABRIC_THEME_MODE` and `FABRIC_PALETTE` set
(Fabric-Userspace-Jonas themes Firefox, Thunderbird, VS Code, Claude Code and an
Obsidian snippet there). Last, the boot splash: always the dark variant,
through `libexec/fabric-plymouth-theme`, the one root helper
`share/sudoers/21-fabric-plymouth-theme` allows without a password; it
takes five checked colours and rebuilds the boot images in the background.

### Panel keyboard conventions

Panels with a local selector can set `Popup.cycleOption` to a function
taking +1 or -1 for Tab and Shift+Tab (Ctrl+Tab keeps panel navigation),
or `Popup.cycleArrow` to put the selector on Left/Right instead, leaving
Tab for panel navigation. Use `Popup.legendKeys` for bottom-left shortcut
hints and `Row2.active` for the selected option. Panels without a selector
keep Tab navigation between widgets.
