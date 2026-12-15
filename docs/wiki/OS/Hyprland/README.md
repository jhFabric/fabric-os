# Hyprland

Hyprland is a Wayland compositor: it draws every window, places them,
reads the keyboard and mouse and drives the screens. It *tiles*: a new
window takes a share of the screen instead of floating on top, so nothing
hides behind anything else. The version Fabric OS uses is configured in
Lua; older versions used their own format (hyprlang, `hyprland.conf`), and
much advice online still shows that one.

- [Configuration](Configuration.md): the files Fabric loads, in which order, and where yours go
- [Keys](Keys.md): Fabric's default keys and how to change them
- [Windows and workspaces](Windows-and-workspaces.md): tiling, floating, groups, special workspaces
- [Displays](Displays.md): scales, display modes, several screens

`hyprctl` talks to the running Hyprland: `hyprctl reload` applies config
changes, `hyprctl clients` lists the windows, `hyprctl monitors` the
screens, `hyprctl configerrors` the errors in the config.

Reference: <https://wiki.hypr.land/>.
