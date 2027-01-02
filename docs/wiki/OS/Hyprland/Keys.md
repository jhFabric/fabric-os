# Keys

META is the Windows or Super key. **META+K** lists every key Hyprland has
loaded, with its description, so the list below is only the start.

| Key | What it does |
|---|---|
| META, tapped alone | Apps |
| META+SPACE | Menu (type to search apps, commands and menu entries) |
| META+ESCAPE / power key | System menu: lock, suspend, log out, reboot, shut down |
| META+RETURN | Terminal |
| META+SHIFT+RETURN | Browser |
| META+SHIFT+N | Default editor |
| META+Q | Close what is on top: a picker, the menu, a bar panel, the notifications, an empty scratchpad; then the window |
| META+SHIFT+Q | Close every window |
| META+1 … 0 | Workspace 1 … 10 on this screen; with SHIFT the window moves there |
| META+TAB | A new, empty workspace; with SHIFT the window comes along |
| META+arrows | Focus the window in that direction |
| META+CTRL+arrows | Focus the monitor in that direction |
| META+T / F / O | Float or tile / full screen / pop out (floating, pinned on top) |
| META+J / G | Split direction / group windows into tabs |
| META+S | Scratchpad (a hidden workspace on top) |
| META+C / V / X / A | Copy, paste, cut, select all, in terminals too |
| META+SHIFT+V | Clipboard history |
| PRINT / META+SHIFT+S | Screenshot: drag a region or click a window (copied and saved); Tab switches the mode: text, QR code, barcode (ocr plugin) |
| META+P | Displays: extend, mirror, one screen |
| META+Z / META+SHIFT+Z | Zoom around the pointer / reset |
| META+SHIFT+L | Lock |
| META+I | Next keyboard layout |

Plugins add their own keys (META+E files, META+SHIFT+W editor, META+R
calculator, META+SHIFT+D dictation …); each plugin's page names them.

## Changing a key

In `~/.config/fabric/hypr/user.lua`:

```lua
hl.unbind("SUPER + E")
hl.bind("SUPER + E", hl.dsp.exec_cmd("uwsm app -- thunar"), { description = "Files" })
```

Fabric's own rule for its defaults: only META+key and META+SHIFT+key, so
CTRL, ALT and AltGr stay with the apps. The exceptions are ALT+TAB (the last
two workspaces) and META+CTRL+arrows.

Reference: <https://wiki.hypr.land/configuring/basics/binds/>.
