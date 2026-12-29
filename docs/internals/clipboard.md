# Clipboard

Fabric OS uses one set of keys for copy and paste in every application. META+C,
META+V, META+X and META+A translate into the shortcut that the focused window
expects. The code lives in the `fabric-os` repository: the bindings in
`share/hypr/hyprland.lua` (installed as `/usr/share/fabric/hypr/hyprland.lua`,
section "Universal clipboard"), the history and the SSH upload in
`bin/fabric-clipboard` (`/usr/bin`).

## Universal bindings

| Keys | Ordinary window | Terminal |
|---|---|---|
| META+C | Ctrl+C | Ctrl+Shift+C |
| META+V | Ctrl+V | Ctrl+Shift+V, except for an image (below) |
| META+X | Ctrl+X | Ctrl+X |
| META+A | Ctrl+A | Ctrl+A |

The bindings send synthetic key events with their own modifiers, with key-down
and key-up sent separately, so the physically held META never reaches the
window.

## How a terminal is recognised

A window counts as a terminal when its class is `foot`, `footclient`, `kitty`,
`Alacritty` or `com.mitchellh.ghostty`, **or** when its process
(`/proc/<pid>/comm`) is `foot`, `kitty`, `alacritty` or `ghostty`. The process
check matters because foot also runs under its own app-ids, such as
`fabric.claude` (the Claude Code launcher), `fabric.dialog` and many terminal
programs: a plain Ctrl+C there would interrupt the program instead of copying.

## Images in a terminal

foot's Ctrl+Shift+V pastes only text. When the clipboard holds an image and no
`text/plain` type, META+V therefore sends **Ctrl+V** in a terminal, and the
program inside reads the image itself; Claude Code does this through
`wl-paste`.

The Lua binding cannot run `wl-paste` itself, because wl-paste needs the
compositor, which is waiting for the binding to return. A second watcher,
started with the session, keeps the current MIME types in
`$XDG_RUNTIME_DIR/fabric-clipboard-types`, and the binding reads that file.

## Images into an SSH session

A program on a remote host cannot read the local clipboard. When the focused
terminal has an `ssh` process below it (found through
`/proc/<pid>/task/<pid>/children`) and the clipboard holds only an image,
META+V runs `fabric-clipboard ssh-paste <ssh-pid> <window-pid>`, which:

1. Reuses the session's port, user, key, jump host, config file and `-o`
   options, and drops port forwards, which would collide with the open session.
2. Uploads the image over a new connection (`BatchMode`, so key login is
   required) to `/tmp/clip-<time>-<pid>.<ext>` on the remote host, with mode
   600.
3. Puts the remote path on the clipboard and pastes it with a synthetic
   Ctrl+Shift+V through `hyprctl dispatch`, if the same window still has the
   focus; otherwise it only reports the path in a notification.
4. Puts the image back on the clipboard after one second.

Limits: an ssh inside a local tmux is not below the terminal window and is not
found; with a nested ssh on the remote side, the image goes to the first host;
uploaded files stay in the remote `/tmp` until that host clears it.

## History

`wl-paste --watch cliphist store`, started with the Hyprland session, records
every copied text and image in `~/.cache/cliphist/` (a folder only the user can
read); the history survives a reboot. An entry a password manager marks as
sensitive (`CLIPBOARD_STATE=sensitive`, set by wl-clipboard from the
`x-kde-passwordManagerHint` type) is not stored. META+SHIFT+V opens the history
in the Fabric menu. Choosing an entry runs `fabric-clipboard paste <id>`, which
puts it back on the clipboard and pastes it under the same rules as META+V,
including the image and SSH cases.
