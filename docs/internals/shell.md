# Shared parts of the shell

What the shell offers to its own parts and to plugins. Restarts and the lock
are in [session safety](../session-safety.md).

## Legend, overlays and messages

**The legend** is the key-hint box at the bottom left: in the menu, the
launcher, the capture modes, panels, pickers and Fabric's own GTK apps (Pad).
Every key hint lives only there, one key and one word each (`Esc Close`, `Esc
Back`, `⏎ Copy`, `F Favourite`); cycling through options is always `Tab Cycle`.
Menu rows carry no subtitles; the calculator row shows only its result.

The legend is one reusable component: `shell/legend.json` is its look and the
only place to change it (font size, padding, margin, gap, border width, palette
slots), `shell/components/LegendBox.qml` draws it in the shell (through
`Theme.legend*`; the menu, the capture modes and `shell/osd/Legend.qml` for
panels use it), and `share/python/fabric_legend.py` (installed to
`/usr/share/fabric/python`) is the same legend as a `Gtk.Box` class for GTK
apps, reading the same file. An app sets its keys and places the legend but
does not restyle it. Both classes take a `position`: `free`, the default,
floats in the bottom left corner over the content and is for widgets (menu,
panels, pickers, capture modes, translator); `window` docks the legend as a bar
along the bottom edge of a screen-filling app, below its content, so it never
covers it (Pad). Only the bottom edge exists so far. The legend also takes
options that a key cycles through, with the current one highlighted: the
capture modes are such options. The highlight is an attribute; by default it is
a light grey like a panel's key cursor (the vault picker's preselected row,
`Theme.hover`), not the orange accent. The translator shows its keys there on
every tab.

**Plugin overlays and shared parts.** Every plugin uses Fabric's standardised
parts, never copies of them: `Theme` (colours, font, sizes such as `textSize`
and `panelBorderWidth`), the components (`FunctionBar` and the rest of
`qs.components`) and the legend. A plugin may bring a card of its own through
`"overlays"` in `plugin.json`: the shell makes each overlay once while the
plugin is on (`Plugins.overlays`, `Variants` of `LazyLoader` in `shell.qml`),
and the plugin's command opens it over IPC. An `IpcHandler` function cannot be
named `show`, because `qs ipc call <target> show` is read as qs's own
subcommand `show`. Internal QML helpers may still use that name: the OSD
exposes `level` through IPC and calls its internal `show`
(`shell/osd/Osd.qml`). A separate QML trap is a property named `data` on an
`Item` subclass: it collides with `Item.data` (the children list) and was
observed to read as undefined; the weather widget uses `wx` instead
(`plugins/weather/Weather.qml`).

**The message** is the legend's sibling for questions: a short text and the
choices that answer it, always centred over the app or the screen as an
overlay, with a 1 px violet frame (the legend's former frame). The choices
stand side by side (Left/Right) or one above the other (Up/Down); Enter takes
one, Esc cancels, and the chosen one has the legend's grey highlight.
`shell/message.json` is its look, `shell/components/MessageBox.qml` the
shell's, and `share/python/fabric_message.py` (`Message`) the GTK apps'. While
a message is open, the caller's legend shows its keys. Pad uses it: META+Q on a
window with changes, or whose file does not exist yet, asks *Save* or *Discard*
(Save first); an empty new page closes without asking.

## Panels and the keyboard

While a panel is open the bar holds the keyboard and passes the arrows, Enter
and Escape to the panel (`Popup.key`); the panel gets the keyboard itself only
after a click into it. A panel with an entry field sets `textTarget` to it, so
typing reaches the field either way: letters, Backspace, the cursor keys and
Enter go into the field, and Escape goes to the field's own handler first. See
the Todo panel for an example.

Tab and Shift+Tab in an open panel open the panel of the next widget to the
right or left on the same bar, around at the ends (`Popups.step`). Every panel
registers in `Popups.all`; the order is the position of each panel's bar
button, and hidden widgets are skipped. `Popup.key` takes Tab before anything
else, so it works whether the bar or the panel holds the keyboard; a field that
uses Tab itself (the calendar's form) gets it first.

## Media

The media widget (`shell/widgets/Media.qml`, core) controls every MPRIS player
through `shell/Players.qml`. The player that started playing last is the one
the panel, the media keys and the wheel on the bar button act on. The panel
shows cover, title, artist, a seek slider and previous / play-pause / next; a
click on cover or title brings the source up (a streaming service's overlay,
else the player's window). Other players are listed under "Also playing" only
while they play too, so paused browser tabs, each of which Firefox registers as
a player, stay out. The streaming service is a small button with its logo
beside the controls (logos from Simple Icons, CC0, shipped in the streaming
plugin), or a row while nothing plays; the panel runs it 150 ms after closing,
so the panel's focus grab is gone before the overlay takes the focus. The panel
has no volume slider: a player's MPRIS volume is only the app's own in-app
volume, and the system volume belongs to the audio widget. The bar button shows
the icon theme's `fabric-media` when the theme has one, else a Nerd Font music
note, at the same strength whether something plays or not.

A track-change notification follows every change of title, whether the track
ended by itself or was skipped by key, panel or the app: the shell watches the
track (title and artist, not which player, because an Electron app and its
Chromium twin change title a moment apart), waits 700 ms for the metadata to
settle, and runs `fabric-media-note`, which sends one note with the cover
(fetched into `$XDG_RUNTIME_DIR` when it is a web address) and prints its id.
No note is sent while the player's window can be seen: the player's D-Bus name
gives its process, and when that process or one of its parents owns a window on
a workspace shown on a monitor (the special workspace included), the change
stays quiet, so a video hovered or played in the browser in front of the user
does not notify. A player without a window always notifies. The previous note
is dismissed once the new one is sent, because a note replaced in place
(`notify-send -r`) does not show again once it has timed out. `{"id": "media",
"notify": false}` in `bar.json` turns the notes off. tidal-hifi sends a song
note of its own by default; the streaming plugin sets `"notifications": false`
in `~/.config/tidal-hifi/config.json` before it starts the app, so a TIDAL song
change shows one note.

## Polling

The shell is event-driven where the system offers events (Hyprland IPC, `nmcli
monitor`, D-Bus for notifications, logind and UPower). What has no events is
polled: the bar's indicator states every 5 s in one pass over the process list,
the network state every 30 s as a fallback to `nmcli monitor` (one reader for
all bars and WireGuard, `shell/NetworkState.qml`, since r357), agent usage
every 5 min and the weather every 15 min. Measured on a laptop at idle: the
shell itself uses about 0.3 % of a core and its pollers about 1.3 %, together
1.6 % (6.5 % before the indicator probe was reduced to one process-list pass
every 5 s).
