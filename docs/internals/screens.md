# Screens, workspaces and screenshots

## Workspaces

Every physical monitor owns a block of ten workspaces: block B holds the
Hyprland ids 10B+1 … 10B+10, and the monitor's bar shows them as 1-10.
`hyprland.lua` keys a monitor by its make, model and serial and remembers its
block in `~/.local/state/fabric/monitor-blocks`, so the block survives replugs,
other connectors and reboots; the connected outputs and their blocks are
written to `$XDG_RUNTIME_DIR/fabric-workspace-blocks`, which the bar reads
live. META+1…0 and META+TAB act inside the focused monitor's block. When a
monitor is unplugged, Hyprland moves its workspaces to another monitor, whose
bar lists them after its own in blue (base0D; reachable by click and the wheel)
until their monitor returns.

Switching to a workspace goes through `fabric.focus_workspace(id)` in Fabric's
`hyprland.lua` (keys) or `hyprctl eval` of the same function (the bar's
`Run.lua`): it focuses the workspace and then toggles off a special workspace
still shown on that monitor (read from
`hl.get_active_monitor().active_special_workspace.name`), so the scratchpad or
the notebook does not stay on top.

## Layout, scale and refresh rate

The display layout (META+P, `fabric-display-mode`) is extend, mirror, or only
one of the connected screens. Mirror and only-one are written to
`~/.config/fabric/hypr/display-mode.lua`; only-one drops itself when its screen
is unplugged, so the others light up again. Only-the-laptop-screen is not
saved, so a projector plugged in later always shows up. `fabric-display-mode
names` gives every output a label, used by the panel, the mode choices and
notifications: *Laptop* and *External* (*External N* when there are several) on
a laptop, *Display 1*, *Display 2* … on a desktop, numbered by position left to
right, then top to bottom.

Scale and refresh rate chosen in the bar's Displays panel are saved per output
by `fabric-scale` in `~/.config/fabric/hypr/scales.lua`, together with the
monitor's description. A wrapper around `hl.monitor` in Fabric's `hyprland.lua`
applies them to every monitor rule that names the screen, by connector (`DP-1`)
or by `desc:` (the whole description or its start), and keeps the rule's
position. Only a saved screen that no rule names gets a rule of its own after
`user.lua`, copied from the catch-all rule. "Forget" in the panel drops both
values.

## Screenshots

`fabric-screenshot region` (PRINT, META+SHIFT+S) is the one picker for
everything taken from a screen region. The modes are the screenshot, then every
`capture` entry of the enabled plugins (`plugin.json`: `id`, `name`, `icon`,
`command`; the command gets the region as `X,Y WxH`), sorted by plugin id; the
ocr plugin adds Text, QR code and Barcode (`fabric-ocr text|qr|barcode`,
Tesseract and ZBar). While `slurp` runs, the script puts Hyprland into the
submap `fabric-capture` (defined in Fabric's `hyprland.lua`), which binds only
Tab and Shift+Tab (`fabric-screenshot mode next|prev`) and Escape (`mode
cancel`: kills slurp, leaves the submap and hides the bar, so the submap cannot
trap the keys even if the script died); every other key and the mouse still
reach slurp. State lives in `$XDG_RUNTIME_DIR/fabric-capture/` (modes, index,
slurp's pid). The key hint is `shell/osd/Capture.qml` at the bottom left of the
focused screen drawn by the legend component (see the legend), a click-through
overlay layer created after slurp's surface so it is drawn above slurp's shade;
the script feeds it through `qs ipc call capture modes "<icon TAB name lines>"
<index>`. `fabric-screenshot region MODE` starts in a mode (the launcher
commands Read QR code, Read barcode, Text recognition). Without a plugin that
adds a mode, PRINT takes screenshots as before and no submap is entered.
