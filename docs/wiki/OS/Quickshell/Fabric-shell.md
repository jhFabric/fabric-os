# The Fabric shell

The shell lives in `/usr/share/fabric/shell/` and runs as
`qs -n -c fabric` in the session user service `fabric-shell.service`. It draws:

- **the bar**, one per screen, with the widgets `bar.json` names;
- **the menu** (META+SPACE) with its search over apps, commands and menu rows;
- **notifications**, with history and do-not-disturb;
- **the on-screen display** for volume and brightness;
- **the lock screen** and the idle timer;
- **the password card** when an app asks for admin rights (polkit);
- **the wallpaper**.

`fabric-shell-restart` requests a cooperative restart only when unlocked.
Use `fabric-doctor --session` for bounded checks. Avoid sleep on an unknown
lock state. External requests can exceed the logind delay budget. A copy in `~/.config/quickshell/fabric/`
is your own fork of the whole shell and wins over the shipped one.

## The bar

`~/.config/fabric/bar.json` decides what the bar shows. It has the shape of
the shipped `/usr/share/fabric/config/bar.json`; each key it names (`left`,
`center`, `right`) replaces the shipped one, and the bar follows at once.

```json
{
  "center": ["clock", "weather"],
  "right": ["tray", "todo", "media", "audio", "network", "power",
            {"type": "button", "icon": "~/Pictures/icons/terminal.svg", "tooltip": "Terminal", "left": "foot"}]
}
```

To change only a few things, name the changes instead of the whole group. New
widgets of an update then still arrive:

```json
{
  "right": {
    "add": ["todo", {"id": "wireguard", "after": "media"}],
    "remove": ["keyboard"]
  }
}
```

An added entry goes to the end, or next to the one in `after` or `before`. One
that is there already gets the settings you add.

An entry is a built-in widget (`menu`, `workspaces`, `clock`, `tray`,
`keyboard`, `media`, `bluetooth`, `displays`, `audio`, `network`, `power`),
a plugin's widget (its id, as `fabric-plugin list` shows), or a command
button. A widget of a plugin that is not installed or switched off is left
out.

## The menu

The rows come from `/usr/share/fabric/config/menu.json`, from the
plugins, and from `~/.config/fabric/menu.json`, which is merged on top:
your own rows, or a shipped row hidden. Launcher commands (typed into the
launcher) come from the plugins (Fabric's own from the `commands` plugin)
and from `~/.config/fabric/commands.json`.

## Talking to it

`fabric-ipc <target> <function>` drives the running shell from a
key or a script; targets include `menu`, `bar`, `lock`, `notifications`,
`osd`, `media` and `wallpaper`. `fabric-ipc --show` lists them all.

```bash
fabric-ipc menu open setup.plugins   # a menu page; "." separates the levels
fabric-ipc bar toggleVisible
```

Reference: <https://quickshell.org/docs/>.
