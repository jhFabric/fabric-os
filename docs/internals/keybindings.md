# Key bindings

META+K and Setup › Keybindings open the same editor. Enter or a click on an
active shortcut opens it for editing. Enter starts a new recording. Tab moves
directly to the target. An empty field for a supplied action keeps the original
Hyprland dispatcher or Lua callback. The screenshot picker's own shortcuts keep
their actions. Delete moves a binding to the grey rows at the end. Enter
restores one of those rows. Ctrl+Delete removes a binding from the user's list.
Ctrl+N opens the editor for a new shortcut even while filtering. Typing N
searches the list.

Hyprland isolates recording in the temporary `fabric-keybind` submap through
key release. Fabric also pauses enabled universal shortcuts and restores them
when leaving the submap. Escape cancels recording even with modifiers. The
editor reserves Escape and its physical keycode. Outside recording, the
existing META+Escape shortcut still opens On/Off.

The target can be a Bash line with arguments. With the Commands plugin enabled,
Tab or a click switches to a search by command name or alias. Toolbox ›
Commands offers *Create Keybind?* after saving a new or edited command. The
shortcut calls `fabric-command run` with the saved ID, so edits apply to
existing shortcuts.

`fabric-keybindings` reads the live list from Hyprland. The editor stores
machine state in `~/.config/fabric/hypr/keybindings.lua`. A JSON comment holds
the list of changes and the Lua table applies them on reload. Disabling or
deleting a supplied binding excludes that specific binding without rewriting
defaults, plugins or the profile. Re-enabling it restores the original
callback. The helper checks the live list after reload and rolls back a change
that Hyprland did not apply.

## Scripting Hyprland: `hyprctl dispatch` takes Lua

With the Lua config (Hyprland 0.56 and later), `hyprctl dispatch` evaluates its
argument as Lua inside `hl.dispatch(...)`. The old string form (`hyprctl
dispatch togglespecialworkspace notebook`, `hyprctl dispatch focusmonitor
DP-1`, `hyprctl dispatch exec [float] foot`) is a Lua syntax error; the working
form names a dispatcher value, for example `hyprctl dispatch
'hl.dsp.workspace.toggle_special("notebook")'` or `hyprctl dispatch
'hl.dsp.focus({ window = "address:0x…" })'`. `hl.dsp.window.move({ workspace =
"9", window = "address:0x…", follow = false })` moves the named window, not the
active one (verified on 0.56.2). The corresponding close form is `hyprctl
dispatch 'hl.dsp.window.close({ window = "address:0x…" })'`. On 0.57.2 the
verified command form with a rules table is `hyprctl dispatch
'hl.dsp.exec_cmd("/path/script", {workspace="empty", fullscreen=true})'`; the
legacy `exec [workspace empty] ...` form fails.

On 0.56 `hyprctl` exited 0 even when the dispatch failed and only printed the
Lua error; on 0.57.2 a failed dispatch exits non-zero. Either way, verify the
effect in `hyprctl clients` and never send stderr to `/dev/null`, which hides
the error.

`hyprctl eval '<lua>'` runs a chunk in the live config and prints only `ok`. To
read a value, end the chunk with `error(...)`: the message carries it, for
example `hyprctl eval 'error(#hl.get_layers())'`. A function defined this way
stays until the next `hyprctl reload`, which makes a binding's Lua testable
before it is installed.

## META+Q: overlays before windows

META+Q closes from the top down, one thing per press, and closes the focused
window only when nothing lies over it. `fabric.dismiss()` in
`share/hypr/hyprland.lua` decides, in this order:

1. A layer of `slurp` (namespace `selection`) or `hyprpicker` is ended with
   `kill <pid>`; their callers treat that as Escape. Inside the screenshot
   picker's submap `fabric-capture`, META+Q is bound like Escape, because
   ordinary bindings do not fire in a submap.
2. A mapped `fabric-*` layer whose `keyboard_interactivity` is not 0 means the
   shell shows something over the windows. This path covers overlays that take
   the keyboard (the bar only while a panel is open). Hyprland then sends the
   global shortcut `fabric:dismiss`, and `shell/shell.qml` closes the topmost
   overlay as Escape would, in this order: the polkit prompt, the pipette, a
   plugin overlay, the whole menu, the wallpaper picker, the notification
   history, the bar panel. A plugin overlay takes part through a `dismiss()` on
   its root that returns true when it closed something.
3. A special workspace shown on the active monitor while the focused window is
   not on it (an empty scratchpad) is toggled away.

Hyprland 0.57 calls a binding's Lua function a second time when the key is
released, but only if the press moved the keyboard focus, as closing a layer
that held it does. Without a guard that second call found nothing on top and
closed the window under the overlay. A binding that changes no focus is called
once. `input.keyboard.key` (keycode, time, state) is delivered before the
binds, so a real press always follows a press event and the echo follows a
release event. `fabric.dismiss()` takes a call after a release as handled and
does nothing. `hl.is_key_down()` cannot tell the two apart, because it still
reports the key as down during the echo. A META+Q sent by `wtype` goes to the
focused layer and never reaches the binds.

Toasts, the OSD and the capture hint take no keyboard and are never closed by
META+Q. A profile that binds its own META+Q calls `fabric.dismiss()` first.
