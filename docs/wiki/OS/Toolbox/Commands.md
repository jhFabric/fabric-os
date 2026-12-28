# Commands

Fabric's own launcher commands. Tapping META opens the launcher; typing a
part of a command's name or of one of its aliases finds it in the Runner
tab, among the apps.

| Command | Aliases | Runs |
|---|---|---|
| Screenshot |  | `fabric-screenshot region` |
| Pipette | color-picker, farbwähler | `fabric-pipette` |
| Lock | Sperren, Bildschirm sperren | `fabric-ipc lock lock` |
| Suspend | Standby, Bereitschaft, Energie sparen, Sleep | `fabric-sleep suspend` |
| Hibernate | Ruhezustand | `fabric-sleep hibernate` |
| Logout | Abmelden, Log out, Sign out | `uwsm stop` |
| Reboot | Neustart, Neu starten, Restart | `systemctl reboot` |
| Shutdown | Herunterfahren, Ausschalten, Power off | `systemctl poweroff` |
| Reboot to BIOS | BIOS, UEFI, Firmware-Einstellungen | `systemctl reboot --firmware-setup` |
| Reboot to Windows | Windows, Windows starten | `fabric-dialog fabric-windows reboot` |
| SSH | SSH-Verbindung | `fabric-ssh` |
| Night Light | Nachtlicht, Nachtmodus, Blaulichtfilter | `fabric-toggle nightlight` |
| Stay Awake | Wach bleiben, Koffein, caffeine, Nicht schlafen | `fabric-toggle stay-awake` |
| Notifications | Benachrichtigungen | `fabric-ipc notifications history` |
| Do Not Disturb | Nicht stören, DND, Benachrichtigungen aus | `fabric-ipc notifications toggleDnd` |
| Light / Dark | Dark mode, Light mode, Dunkelmodus, Hellmodus, Hell, Dunkel | `fabric-theme mode toggle` |
| Wallpaper | Hintergrundbild, Hintergrund | `fabric-ipc wallpaper pick` |

## How commands work

A command is a name the launcher shows, aliases that only find it, and any
bash command (run detached through `bash -lc`, like the menu's rows). Each
has an `id`, a `name`, `aliases` (a list), the `command`, an optional
`icon` (a Nerd Font glyph), an optional `when` (a shell condition, as in
menu.json: hidden while it fails) and an optional `argument` (a hint: the
command takes the rest of the search line, `ssh user@host`) with an
optional `suggest` (a command printing candidates as
label<TAB>detail<TAB>value, offered while typing).

**Every plugin** can bring commands the same way, in its `plugin.json`
(`"commands": [ … ]`): they are in the launcher while the plugin is on and
gone when it is off or removed. The ones above belong to no plugin and are
in `/usr/share/fabric/config/commands.json`.

**Your own commands** live in `~/.config/fabric/commands.json` (the same
shape) and are merged on top: a command with an existing id changes it, a
new id adds one, and `"hidden": true` removes a shipped one. Menu › Toolbox
› Commands adds, edits and deletes them with one line,
`Name, alias, alias = command` (`fabric-command`).

After saving a new or edited command, choose **Yes** in *Create Keybind?*
to assign a shortcut. Press Enter or click Keybind, then press the keys.
**No** finishes with the command saved. In Setup › Keybindings (META+K),
Ctrl+N also lets you find existing commands by name or alias and bind them.
