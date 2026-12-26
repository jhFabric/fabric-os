# Displays

Without a rule, Hyprland drives every screen at its preferred resolution and
puts them side by side. In Fabric OS:

- **Scale and refresh rate:** the bar's Displays panel sets them per screen;
  `fabric-scale` saves them in `~/.config/fabric/hypr/scales.lua`, so they
  survive reloads and apply to that monitor whichever port it is on.
- **Display mode (META+P):** extend (side by side), mirror, or only one
  screen (`fabric-display-mode`). A laptop names its modes Laptop and
  External; a projector plugged in always lights up.
- **Names:** screens are called *Display 1*, *Display 2* … from left to
  right on a desktop, *Laptop* and *External* on a laptop
  (`fabric-display-mode names`); the panel and the notifications use
  these names, the connector (`DP-1`) stays in the detail line.
- **Own rules:** monitor rules in `~/.config/fabric/hypr/user.lua` win; the saved
  scale is still applied to them.

```lua
hl.monitor({ output = "DP-1", mode = "2560x1440@144", position = "0x0", scale = 1 })
hl.monitor({ output = "DP-2", mode = "preferred", position = "2560x0", scale = 1 })
```

`hyprctl monitors` lists the connected screens with their names and modes.
The hardware page (Menu › Knowledge › Hardware) names the model on each port.

Reference: <https://wiki.hypr.land/configuring/core/monitors/>.
