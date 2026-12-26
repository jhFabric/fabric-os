# Configuration

The Fabric session starts Hyprland with Fabric's own config, which loads in
this order (`~/.config/hypr/hyprland.lua` belongs to a plain Hyprland session
and is not read):

1. `/usr/share/fabric/hypr/hyprland.lua`: Fabric's defaults. A package update
   changes this file and nothing else.
2. `~/.config/fabric/hypr/{keyboard,numlock,theme,cursor}.lua`: what Menu ›
   Setup chose (layout, num lock, colours, cursor).
3. `~/.config/fabric/hypr/plugins.lua`: the keys and rules of the installed,
   enabled plugins (written by `fabric-plugin`).
4. `~/.config/fabric/hypr/user.lua`: **your own settings.** Fabric never
   writes this file; it loads last, so it can change anything above. While it
   does not exist, `~/.config/hypr/user.lua` is read instead.
5. `~/.config/fabric/hypr/display-mode.lua`: a mirror or one-screen mode
   chosen with META+P.

`hyprctl reload` applies a change. `hyprctl configerrors` shows what it
could not read; `fabric-doctor` shows the same.

## The Lua API in brief

| Call | What it does |
|---|---|
| `hl.config({ general = { gaps_in = 4 } })` | Set options (the sections and names of the Hyprland wiki) |
| `hl.bind("SUPER + E", hl.dsp.exec_cmd("nautilus"), { description = "Files" })` | A key; the description shows in META+K |
| `hl.unbind("SUPER + E")` | Remove a key, before binding it anew |
| `hl.window_rule({ name = "…", match = { class = "^foo$" }, float = true })` | A rule for matching windows |
| `hl.monitor({ output = "DP-1", mode = "2560x1440@144", scale = 1 })` | A screen |
| `hl.on("monitor.added", function(m) … end)` | React to an event |
| `hl.env("NAME", "value")` | An environment variable for the session |

Fabric's file is commented section by section and is the best example of
each call: `/usr/share/fabric/hypr/hyprland.lua`. In it, the global `fabric`
holds `mainMod` (SUPER), `terminal` and `menu` for your own binds.

Reference: <https://wiki.hypr.land/configuring/>.
