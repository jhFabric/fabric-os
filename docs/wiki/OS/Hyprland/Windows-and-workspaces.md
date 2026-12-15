# Windows and workspaces

## Tiling

A new window splits the space of the focused one (the *dwindle* layout).
META+J turns the split between side by side and above each other; dragging
with META and the left mouse button moves a window, with the right button it
resizes. Fabric OS keeps every workspace tiled: META+T floats one window,
META+O pops it out (floating, pinned on top of every workspace), and apps
cannot maximise themselves.

**Groups** (META+G) stack windows in one tile with tabs, like a browser's.

## Workspaces

Each screen has its own ten workspaces: META+1 … 0 always means the
workspaces of the screen the pointer is on. Workspaces exist only while a
window is on them; META+TAB opens the first empty one.

## Special workspaces

A special workspace is hidden and slides in over the current one when it is
called: META+S is the scratchpad, META+^ a drop-down terminal (the "Quake
console"). Plugins use them too, such as the streaming service that plays
in the background. The same key hides it again, and so does switching to a
workspace (META+1…0, META+TAB or the bar), which then shows without
the special workspace on top.

Reference: <https://wiki.hypr.land/configuring/layouts/dwindle-layout/>,
<https://wiki.hypr.land/configuring/basics/window-rules/>,
<https://wiki.hypr.land/configuring/basics/workspace-rules/>.
