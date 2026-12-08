-- Fabric OS :: Hyprland defaults (first version, for the VM test).
-- Based on Hyprland's own example config (/usr/share/hypr/hyprland.lua),
-- changed only where Fabric OS differs: foot, Nautilus, German layout with
-- only ´ as a dead key (as on helios), SUPER+Return for the terminal and
-- SUPER+Q to close, as in jh-desktop-kit. The real Fabric OS config replaces
-- this once the shell exists.

-- This is an example Hyprland Lua config file.
-- Refer to the wiki for more information.
-- https://wiki.hypr.land/configuring/

-- Please note not all available settings / options are set here.
-- For a full list, see the wiki

-- You can (and should!!) split this configuration into multiple files
-- Create your files separately and then require them like this:
-- require("myColors")


------------------
---- MONITORS ----
------------------

-- See https://wiki.hypr.land/configuring/core/monitors/

-- Scales chosen in the bar's Displays panel survive reloads: fabric-scale
-- saves them per output in ~/.config/fabric/hypr/scales.lua. Every monitor
-- rule from here on, user.lua's too, passes through hl.monitor below and
-- gets the saved scale for its output; mode and position stay as written.
-- An output only a catch-all rule (output = "") covers gets a rule of its
-- own after user.lua, copied from the catch-all. Rules naming an output by
-- "desc:" are not matched; the panel saves connector names.
local apply_saved_scales = function() end
do
  local saved = {}
  local load = loadfile(os.getenv("HOME") .. "/.config/fabric/hypr/scales.lua")
  if load then
    local ok, t = pcall(load)
    if ok and type(t) == "table" then saved = t end
  end
  local monitor, named, catchall = hl.monitor, {}, nil
  hl.monitor = function(rule)
    if type(rule) == "table" and type(rule.output) == "string" then
      if rule.output == "" then catchall = rule else named[rule.output] = true end
      if saved[rule.output] then rule.scale = saved[rule.output] end
    end
    return monitor(rule)
  end
  apply_saved_scales = function()
    for output, scale in pairs(saved) do
      if not named[output] then
        local rule = { mode = "preferred", position = "auto" }
        for k, v in pairs(catchall or {}) do rule[k] = v end
        rule.output, rule.scale = output, scale
        monitor(rule)
      end
    end
  end
end

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})


---------------------
---- MY PROGRAMS ----
---------------------

-- Set programs that you use
local terminal    = "foot"
local fileManager = "nautilus --new-window"
local menu        = "qs -c fabric ipc call menu toggle"


-------------------
---- AUTOSTART ----
-------------------

-- See https://wiki.hypr.land/configuring/core/autostart/

-- Autostart necessary processes (like notifications daemons, status bars, etc.)
-- Or execute your favorite apps at launch like this:
--
-- hl.on("hyprland.start", function () 
--   hl.exec_cmd(terminal)
--   hl.exec_cmd("nm-applet")
--   hl.exec_cmd("waybar & hyprpaper & firefox")
-- end)

-- Fabric OS shell: the bar (installed to ~/.config/quickshell/fabric by
-- install/install-defaults.sh). uwsm app runs it as its own unit.
hl.on("hyprland.start", function ()
  hl.exec_cmd("uwsm app -- qs -c fabric")
  -- Lock the screen before every sleep and on `loginctl lock-session`.
  hl.exec_cmd("uwsm app -- fabric-lock-on-sleep")
  -- Clipboard history: every copied text and image goes to cliphist.
  hl.exec_cmd("uwsm app -- wl-paste --watch cliphist store")
end)


-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

-- See https://wiki.hypr.land/configuring/core/environment-variables/

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")


-----------------------
----- PERMISSIONS -----
-----------------------

-- See https://wiki.hypr.land/configuring/core/advanced-configuration/permissions/
-- Please note permission changes here require a Hyprland restart and are not applied on-the-fly
-- for security reasons

-- hl.config({
--   ecosystem = {
--     enforce_permissions = true,
--   },
-- })

-- hl.permission("/usr/(bin|local/bin)/grim", "screencopy", "allow")
-- hl.permission("/usr/(lib|libexec|lib64)/xdg-desktop-portal-hyprland", "screencopy", "allow")
-- hl.permission("/usr/(bin|local/bin)/hyprpm", "plugin", "allow")

-- No update-news or donation window after a Hyprland update (as on helios).
hl.config({
  ecosystem = {
    no_update_news  = true,
    no_donation_nag = true,
  },
})

-- Screens switched off after an hour idle (shell/lock/Lock.qml) come back
-- on any key or mouse move. If the shell dies while the session is locked,
-- the screens stay locked and a restarted shell may take the lock over.
hl.config({
  misc = {
    key_press_enables_dpms     = true,
    -- A window that asks to be activated gets the focus, on its workspace
    -- (as on helios): a link from a web app shows the browser it opened in.
    -- The kit's rules keep the notebook and TIDAL from popping out this way.
    focus_on_activate          = true,
    mouse_move_enables_dpms    = true,
    allow_session_lock_restore = true,
  },
})

-- X11 apps (Steam, games) draw at the screen's own pixels instead of being
-- stretched by the monitor scale; they size themselves through GDK_SCALE
-- (the kit's host files). Without it Steam came out about three times as
-- big on venus (scale 1.5 times GDK_SCALE 2). As on helios.
hl.config({
  xwayland = {
    force_zero_scaling = true,
  },
})


-----------------------
---- LOOK AND FEEL ----
-----------------------

-- Refer to https://wiki.hypr.land/configuring/core/config-options/
hl.config({
    general = {
        gaps_in  = 5,
        gaps_out = 10,

        border_size = 2,

        col = {
            active_border   = "rgba(4b8b8bff)",  -- palette base0B, as on helios
            inactive_border = "rgba(595959aa)",
        },

        -- Set to true to enable resizing windows by clicking and dragging on borders and gaps
        resize_on_border = false,

        -- Please see https://wiki.hypr.land/configuring/extra/tearing/ before you turn this on
        allow_tearing = false,

        layout = "dwindle",
    },

    decoration = {
        rounding       = 0,  -- square corners, as on helios
        rounding_power = 2,

        -- Change transparency of focused and unfocused windows
        active_opacity   = 1.0,
        inactive_opacity = 1.0,

        shadow = {
            enabled      = false,
            range        = 4,
            render_power = 3,
            color        = 0xee1a1a1a,
        },

        blur = {
            enabled   = false,
            size      = 3,
            passes    = 1,
            vibrancy  = 0.1696,
        },
    },

    animations = {
        enabled = true,
    },
})

-- Default curves and animations, see https://wiki.hypr.land/configuring/core/animations/
hl.curve("easeOutQuint",   { type = "bezier", points = { {0.23, 1},    {0.32, 1}    } })
hl.curve("easeInOutCubic", { type = "bezier", points = { {0.65, 0.05}, {0.36, 1}    } })
hl.curve("linear",         { type = "bezier", points = { {0, 0},       {1, 1}       } })
hl.curve("almostLinear",   { type = "bezier", points = { {0.5, 0.5},   {0.75, 1}    } })
hl.curve("quick",          { type = "bezier", points = { {0.15, 0},    {0.1, 1}     } })

-- Default springs
hl.curve("easy",           { type = "spring", mass = 1, stiffness = 238.1191, damping = 24.21279333 })

hl.animation({ leaf = "global",        enabled = true,  speed = 10,   bezier = "default" })
hl.animation({ leaf = "border",        enabled = true,  speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows",       enabled = true,  speed = 4.79, spring = "easy" })
hl.animation({ leaf = "windowsIn",     enabled = true,  speed = 4.1,  spring = "easy",         style = "popin 87%" })
hl.animation({ leaf = "windowsOut",    enabled = true,  speed = 1.49, bezier = "linear",       style = "popin 87%" })
hl.animation({ leaf = "fadeIn",        enabled = true,  speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut",       enabled = true,  speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade",          enabled = true,  speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers",        enabled = true,  speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn",      enabled = true,  speed = 4,    bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut",     enabled = true,  speed = 1.5,  bezier = "linear",       style = "fade" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true,  speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true,  speed = 1.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces",    enabled = true,  speed = 1.94, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesIn",  enabled = true,  speed = 1.21, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "workspacesOut", enabled = true,  speed = 1.94, bezier = "almostLinear", style = "fade" })
hl.animation({ leaf = "zoomFactor",    enabled = true,  speed = 7,    bezier = "quick" })

-- Ref https://wiki.hypr.land/configuring/core/rules/workspace-rules/
-- "Smart gaps" / "No gaps when only"
-- uncomment all if you wish to use that.
-- hl.workspace_rule({ workspace = "w[tv1]", gaps_out = 0, gaps_in = 0 })
-- hl.workspace_rule({ workspace = "f[1]",   gaps_out = 0, gaps_in = 0 })
-- hl.window_rule({
--     name  = "no-gaps-wtv1",
--     match = { float = false, workspace = "w[tv1]" },
--     border_size = 0,
--     rounding    = 0,
-- })
-- hl.window_rule({
--     name  = "no-gaps-f1",
--     match = { float = false, workspace = "f[1]" },
--     border_size = 0,
--     rounding    = 0,
-- })

-- See https://wiki.hypr.land/configuring/layouts/dwindle-layout/ for more
hl.config({
    dwindle = {
        preserve_split = true, -- You probably want this
    },
})

-- See https://wiki.hypr.land/configuring/layouts/master-layout/ for more
hl.config({
    master = {
        new_status = "master",
    },
})

-- See https://wiki.hypr.land/configuring/layouts/scrolling-layout/ for more
hl.config({
    scrolling = {
        fullscreen_on_one_column = true,
    },
})

----------------
----  MISC  ----
----------------

hl.config({
    misc = {
        force_default_wallpaper = 0,     -- the Fabric OS shell draws the wallpaper (fabric-wallpaper)
        disable_hyprland_logo   = true,  -- no Hyprland logo or splash text behind the wallpaper
    },
})


----------------
---- LAYERS ----
----------------

hl.config({
    layers = {
        allow_new_top_layers_over_existing_fullscreen = true, -- Set to false to make newly mapped top layers render below existing covering fullscreen window
    },
})


---------------
---- INPUT ----
---------------

hl.config({
    input = {
        kb_layout  = "de",
        kb_variant = "deadacute",
        kb_model   = "",
        kb_options = "",
        kb_rules   = "",

        -- Key repeat: 40 per second after 250 ms (Jonas, 2026-12-08: Hyprland's
        -- 25 after 600 ms made arrow-key cursoring slow).
        repeat_rate  = 40,
        repeat_delay = 250,

        follow_mouse = 1,

        sensitivity = 0, -- -1.0 - 1.0, 0 means no modification.

        touchpad = {
            natural_scroll = false,
        },
    },
})

hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace"
})

-- Example per-device config
-- See https://wiki.hypr.land/configuring/core/devices/ for more
hl.device({
    name        = "epic-mouse-v1",
    sensitivity = -0.5,
})


---------------------
---- KEYBINDINGS ----
---------------------

local mainMod = "SUPER" -- Sets "Windows" key as main modifier

-- Every binding carries a description: the keybinding viewer (SUPER+K)
-- lists them. with() adds one to a shared options table.
local function with(opts, description)
  local t = { description = description }
  for k, v in pairs(opts) do t[k] = v end
  return t
end

-- The bindings in use on helios (the acceptance checklist is the target,
-- Jonas, 2026-12-07). Window keys use Hyprland's own dispatchers; anything
-- else calls a Fabric OS command or the shell's IPC.

-- SUPER+Q and SUPER+W close the window (jh-desktop-kit swaps in its own).
hl.bind(mainMod .. " + Q", hl.dsp.window.close(), { description = "Close window" })
hl.bind(mainMod .. " + W", hl.dsp.window.close(), { description = "Close window" })

-- Apps
hl.bind(mainMod .. " + RETURN", hl.dsp.exec_cmd(terminal), { description = "Terminal" })
hl.bind(mainMod .. " + ALT + RETURN", hl.dsp.exec_cmd(terminal .. [[ -e sh -c 'tmux attach || tmux new -s Work']]), { description = "Tmux" })
hl.bind(mainMod .. " + SHIFT + RETURN", hl.dsp.exec_cmd("fabric-browser"), { description = "Browser" })
hl.bind(mainMod .. " + SHIFT + B", hl.dsp.exec_cmd("fabric-browser"), { description = "Browser" })
hl.bind(mainMod .. " + SHIFT + ALT + B", hl.dsp.exec_cmd("fabric-browser --private"), { description = "Browser (private)" })
-- The editors: the default one (Menu › Setup › Defaults) and KWrite, which
-- replaces Omawrite on its key.
hl.bind(mainMod .. " + SHIFT + N", hl.dsp.exec_cmd([[uwsm app -- "$(xdg-mime query default text/plain)"]]), { description = "Editor" })
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("uwsm app -- kwrite"), { description = "Text editor (KWrite)" })
-- Omacalc's keys open Qalculate! (decision: qalculate-qt replaces omacalc).
local calculator = "fabric-launch-or-focus io.github.Qalculate.qalculate-qt qalculate-qt"
hl.bind(mainMod .. " + SHIFT + Q", hl.dsp.exec_cmd(calculator), { description = "Calculator" })
hl.bind("XF86Calculator", hl.dsp.exec_cmd(calculator), { description = "Calculator" })
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager), { description = "File manager" })

-- Fabric OS menu (as on helios): SUPER+SPACE the menu, SUPER+ALT+SPACE the
-- apps, SUPER+ESCAPE and the power key the system menu, SUPER+CTRL+O the toggles.
hl.bind(mainMod .. " + SPACE", hl.dsp.exec_cmd(menu .. " root"), { description = "Menu" })
hl.bind(mainMod .. " + ALT + SPACE", hl.dsp.exec_cmd(menu .. " apps"), { description = "Apps" })
hl.bind(mainMod .. " + ESCAPE", hl.dsp.exec_cmd(menu .. " system"), { description = "System menu" })
-- The power key opens the same menu (logind ignores the key: defaults/logind),
-- also while the screen is locked, as on helios.
hl.bind("XF86PowerOff", hl.dsp.exec_cmd(menu .. " system"), { locked = true, description = "Power menu" })
hl.bind(mainMod .. " + CTRL + O", hl.dsp.exec_cmd(menu .. " toggle"), { description = "Toggles" })

-- Lock now, and the idle lock off or on (as on helios; shell/lock/Lock.qml).
hl.bind(mainMod .. " + CTRL + L", hl.dsp.exec_cmd("qs -c fabric ipc call lock lock"), { description = "Lock" })
hl.bind(mainMod .. " + CTRL + I", hl.dsp.exec_cmd("qs -c fabric ipc call lock toggleIdle"), { description = "Idle lock off or on" })

-- Bar panels (as on helios); SUPER+SHIFT+SPACE hides and shows the bar.
local panel = "qs -c fabric ipc call bar toggle "
hl.bind(mainMod .. " + CTRL + A", hl.dsp.exec_cmd(panel .. "audio"), { description = "Audio" })
hl.bind(mainMod .. " + CTRL + B", hl.dsp.exec_cmd(panel .. "bluetooth"), { description = "Bluetooth" })
hl.bind(mainMod .. " + CTRL + D", hl.dsp.exec_cmd(panel .. "displays"), { description = "Displays" })
hl.bind(mainMod .. " + CTRL + N", hl.dsp.exec_cmd(panel .. "network"), { description = "Network" })
hl.bind(mainMod .. " + CTRL + P", hl.dsp.exec_cmd(panel .. "power"), { description = "Power" })
hl.bind(mainMod .. " + CTRL + ALT + D", hl.dsp.exec_cmd(panel .. "calendar"), { description = "Calendar" })
hl.bind(mainMod .. " + CTRL + ALT + W", hl.dsp.exec_cmd(panel .. "weather"), { description = "Weather" })
hl.bind(mainMod .. " + SHIFT + SPACE", hl.dsp.exec_cmd("qs -c fabric ipc call bar toggleVisible"), { description = "Hide or show the bar" })

-- Keyboard layouts set in Menu › Setup › Keyboard: next and previous.
hl.bind(mainMod .. " + I", hl.dsp.exec_cmd("hyprctl switchxkblayout all next"), { description = "Next keyboard layout" })
hl.bind(mainMod .. " + SHIFT + I", hl.dsp.exec_cmd("hyprctl switchxkblayout all prev"), { description = "Previous keyboard layout" })

-- Universal clipboard (as on helios): SUPER+C/V/X/A send the app's own
-- shortcut, CTRL+SHIFT+C/V in a terminal. Down and up are sent apart, which
-- keeps Hyprland from leaving the synthetic key held.
local terminals = { foot = true, footclient = true, kitty = true, Alacritty = true, ["com.mitchellh.ghostty"] = true }
local function shortcut(mods, key, termMods)
  return function()
    local w = hl.get_active_window()
    local m = (termMods and w and terminals[w.class]) and termMods or mods
    hl.dispatch(hl.dsp.send_key_state({ mods = m, key = key, state = "down" }))
    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = m, key = key, state = "up" }))
    end, { timeout = 50, type = "oneshot" })
  end
end
hl.bind(mainMod .. " + C", shortcut("CTRL", "C", "CTRL SHIFT"), { description = "Copy" })
hl.bind(mainMod .. " + V", shortcut("CTRL", "V", "CTRL SHIFT"), { description = "Paste" })
hl.bind(mainMod .. " + X", shortcut("CTRL", "X"), { description = "Cut" })
hl.bind(mainMod .. " + A", shortcut("CTRL", "A"), { description = "Select all" })

-- Windows. Tiling only (requirement 2026-11-09): SUPER+T still floats one
-- window, as on helios, but no key changes a workspace's layout.
hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"), { description = "Toggle window split" })
hl.bind(mainMod .. " + T", hl.dsp.window.float({ action = "toggle" }), { description = "Float or tile window" })
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }), { description = "Full screen" })
hl.bind(mainMod .. " + ALT + F", hl.dsp.window.fullscreen({ mode = "maximized" }), { description = "Full width" })
hl.bind(mainMod .. " + CTRL + F", function()
  -- The app believes it is full screen; Hyprland keeps it in its tile.
  local w = hl.get_active_window()
  local on = w and w.fullscreen_client == 2
  hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = on and 0 or 2 }))
end, { description = "Tiled full screen" })
-- Pop out: the window floats 1300x900 in the middle, pinned on top on every
-- workspace; again, and it goes back into its tile.
hl.bind(mainMod .. " + O", function()
  local w = hl.get_active_window()
  if not w then return end
  if w.pinned then
    hl.dispatch(hl.dsp.window.pin())
    if w.floating then hl.dispatch(hl.dsp.window.float({ action = "toggle" })) end
  else
    if not w.floating then hl.dispatch(hl.dsp.window.float({ action = "toggle" })) end
    hl.dispatch(hl.dsp.window.resize({ x = 1300, y = 900 }))
    hl.dispatch(hl.dsp.window.center())
    hl.dispatch(hl.dsp.window.pin())
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top" }))
  end
end, { description = "Pop window out (float and pin)" })

hl.bind(mainMod .. " + left", hl.dsp.focus({ direction = "l" }), { description = "Focus left" })
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "r" }), { description = "Focus right" })
hl.bind(mainMod .. " + up", hl.dsp.focus({ direction = "u" }), { description = "Focus up" })
hl.bind(mainMod .. " + down", hl.dsp.focus({ direction = "d" }), { description = "Focus down" })
hl.bind(mainMod .. " + SHIFT + left", hl.dsp.window.swap({ direction = "l" }), { description = "Swap window left" })
hl.bind(mainMod .. " + SHIFT + right", hl.dsp.window.swap({ direction = "r" }), { description = "Swap window right" })
hl.bind(mainMod .. " + SHIFT + up", hl.dsp.window.swap({ direction = "u" }), { description = "Swap window up" })
hl.bind(mainMod .. " + SHIFT + down", hl.dsp.window.swap({ direction = "d" }), { description = "Swap window down" })

hl.bind("ALT + TAB", hl.dsp.window.cycle_next(), { description = "Next window" })
hl.bind("ALT + TAB", hl.dsp.window.bring_to_top(), { description = "Raise the focused window" })
hl.bind("ALT + SHIFT + TAB", hl.dsp.window.cycle_next({ next = false }), { description = "Previous window" })
hl.bind("ALT + SHIFT + TAB", hl.dsp.window.alter_zorder({ mode = "bottom" }), { description = "Lower the old window" })
hl.bind("CTRL + ALT + TAB", hl.dsp.focus({ monitor = "+1" }), { description = "Next monitor" })
hl.bind("CTRL + ALT + SHIFT + TAB", hl.dsp.focus({ monitor = "-1" }), { description = "Previous monitor" })

-- Resize with the two keys left of BACKSPACE (key codes 20 and 21, - and =
-- on a US layout, ß and ´ on a German one): they move the split line between
-- the window and its neighbour, left/right, with SHIFT up/down; SUPER by
-- 100 px, +ALT 25 px, +CTRL 300 px.
for _, step in ipairs({ { "", 100, "" }, { " + ALT", 25, " a little" }, { " + CTRL", 300, " a lot" } }) do
  local mods, px, how = step[1], step[2], step[3]
  hl.bind(mainMod .. mods .. " + code:20", hl.dsp.window.resize({ x = -px, y = 0, relative = true }), { description = "Split left" .. how })
  hl.bind(mainMod .. mods .. " + code:21", hl.dsp.window.resize({ x = px, y = 0, relative = true }), { description = "Split right" .. how })
  hl.bind(mainMod .. mods .. " + SHIFT + code:20", hl.dsp.window.resize({ x = 0, y = -px, relative = true }), { description = "Split up" .. how })
  hl.bind(mainMod .. mods .. " + SHIFT + code:21", hl.dsp.window.resize({ x = 0, y = px, relative = true }), { description = "Split down" .. how })
end

-- Groups (tabbed windows).
hl.bind(mainMod .. " + G", hl.dsp.group.toggle(), { description = "Group or ungroup" })
hl.bind(mainMod .. " + ALT + G", hl.dsp.window.move({ out_of_group = true }), { description = "Move window out of its group" })
hl.bind(mainMod .. " + ALT + left", hl.dsp.window.move({ into_group = "l" }), { description = "Into the group on the left" })
hl.bind(mainMod .. " + ALT + right", hl.dsp.window.move({ into_group = "r" }), { description = "Into the group on the right" })
hl.bind(mainMod .. " + ALT + up", hl.dsp.window.move({ into_group = "u" }), { description = "Into the group above" })
hl.bind(mainMod .. " + ALT + down", hl.dsp.window.move({ into_group = "d" }), { description = "Into the group below" })
hl.bind(mainMod .. " + ALT + TAB", hl.dsp.group.next(), { description = "Next window in group" })
hl.bind(mainMod .. " + ALT + SHIFT + TAB", hl.dsp.group.prev(), { description = "Previous window in group" })
hl.bind(mainMod .. " + CTRL + left", hl.dsp.group.prev(), { description = "Previous window in group" })
hl.bind(mainMod .. " + CTRL + right", hl.dsp.group.next(), { description = "Next window in group" })
hl.bind(mainMod .. " + ALT + mouse_down", hl.dsp.group.next(), { description = "Next window in group" })
hl.bind(mainMod .. " + ALT + mouse_up", hl.dsp.group.prev(), { description = "Previous window in group" })
for i = 1, 5 do
  hl.bind(mainMod .. " + ALT + code:" .. (i + 9), hl.dsp.group.active({ index = i }), { description = "Group window " .. i })
end

-- Workspaces per monitor (as on helios): every monitor owns ten workspaces,
-- monitor N (Hyprland's id) the ids 10N+1 … 10N+10, and the bar shows them
-- as 1-10 (shell/widgets/Workspaces.qml). Keys 1-0 by key code, so they are
-- the same keys on any layout.
local function slot(n)
  local m = hl.get_active_monitor()
  return ((m and m.id) or 0) * 10 + n
end
-- Hyprland gives a monitor that turns up the next free workspace number;
-- this puts it on the first of its own ten instead, then gives the focus
-- back. (Workspaces of an unplugged monitor stay where Hyprland moves them.)
local function home(m)
  if not m or not m.name or not m.id then return end
  local ws = m.active_workspace
  if ws and ws.id > m.id * 10 and ws.id <= m.id * 10 + 10 then return end
  local back = hl.get_active_monitor()
  hl.dispatch(hl.dsp.focus({ monitor = m.name }))
  hl.dispatch(hl.dsp.focus({ workspace = tostring(m.id * 10 + 1) }))
  if back and back.name ~= m.name then hl.dispatch(hl.dsp.focus({ monitor = back.name })) end
end
hl.on("monitor.added", function(m)
  hl.timer(function() home(hl.get_monitor(m and m.name)) end, { timeout = 200, type = "oneshot" })
end)
for _, m in ipairs(hl.get_monitors() or {}) do home(m) end
for i = 1, 10 do
  local key = "code:" .. (i + 9)
  hl.bind(mainMod .. " + " .. key, function()
    hl.dispatch(hl.dsp.focus({ workspace = tostring(slot(i)) }))
  end, { description = "Workspace " .. i })
  hl.bind(mainMod .. " + SHIFT + " .. key, function()
    hl.dispatch(hl.dsp.window.move({ workspace = tostring(slot(i)) }))
  end, { description = "Move window to workspace " .. i })
  hl.bind(mainMod .. " + SHIFT + ALT + " .. key, function()
    hl.dispatch(hl.dsp.window.move({ workspace = tostring(slot(i)), follow = false }))
  end, { description = "Move window silently to workspace " .. i })
end
hl.bind(mainMod .. " + TAB", hl.dsp.focus({ workspace = "m+1" }), { description = "Next workspace" })
hl.bind(mainMod .. " + SHIFT + TAB", hl.dsp.focus({ workspace = "m-1" }), { description = "Previous workspace" })
hl.bind(mainMod .. " + CTRL + TAB", hl.dsp.focus({ workspace = "previous_per_monitor" }), { description = "Former workspace" })
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "m+1" }), { description = "Next workspace" })
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "m-1" }), { description = "Previous workspace" })

-- Close every window and go to workspace 1 of this monitor.
hl.bind("CTRL + ALT + DELETE", function()
  for _, w in ipairs(hl.get_windows() or {}) do
    hl.dispatch(hl.dsp.window.close({ window = "address:" .. w.address }))
  end
  hl.dispatch(hl.dsp.focus({ workspace = tostring(slot(1)) }))
end, { description = "Close all windows" })

-- To the monitor in a direction: the window (SHIFT+CTRL) or the whole
-- workspace (SHIFT+ALT), which then takes the first free number in that
-- monitor's block so the bar there lists it.
local dirs = { left = "l", right = "r", up = "u", down = "d" }
for name, d in pairs(dirs) do
  hl.bind(mainMod .. " + SHIFT + CTRL + " .. name, function()
    local target = hl.get_monitor(d)
    if target then hl.dispatch(hl.dsp.window.move({ monitor = target.name })) end
  end, { description = "Move window to the " .. name .. " monitor" })
  hl.bind(mainMod .. " + SHIFT + ALT + " .. name, function()
    local target = hl.get_monitor(d)
    local ws = hl.get_active_workspace()
    if not target or not ws then return end
    hl.dispatch(hl.dsp.workspace.move({ monitor = target.name }))
    local taken = {}
    for _, w in ipairs(hl.get_workspaces() or {}) do
      if w.id then taken[w.id] = true end   -- special workspaces have none
    end
    for n = 1, 10 do
      local id = target.id * 10 + n
      if not taken[id] then
        hl.dispatch(hl.dsp.workspace.change_id({ workspace = tostring(ws.id), id = id }))
        break
      end
    end
  end, { description = "Move workspace to the " .. name .. " monitor" })
end

-- Scratchpad and Quake console (special workspaces).
hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special("scratchpad"), { description = "Scratchpad" })
hl.bind(mainMod .. " + ALT + S", hl.dsp.window.move({ workspace = "special:scratchpad", follow = false }), { description = "Move window to the scratchpad" })
hl.bind(mainMod .. " + code:49", hl.dsp.workspace.toggle_special("qconsole"), { description = "Quake console" })
hl.bind(mainMod .. " + SHIFT + code:49", hl.dsp.window.move({ workspace = "special:qconsole", follow = false }), { description = "Move window to the Quake console" })
-- SUPER+SHIFT+S is the screenshot (as on helios), not "move to scratchpad".

-- Look of the focused window or of all windows (as on helios).
local translucent = {}
hl.bind(mainMod .. " + BACKSPACE", function()
  local w = hl.get_active_window()
  if not w then return end
  local id = "address:" .. w.address
  translucent[id] = not translucent[id]
  hl.dispatch(hl.dsp.window.set_prop({ prop = "opacity", value = translucent[id] and "0.9" or "1" }))
end, { description = "Window see-through or solid" })
local gaps = nil
hl.bind(mainMod .. " + SHIFT + BACKSPACE", function()
  if gaps then
    hl.config({ general = { gaps_in = gaps[1], gaps_out = gaps[2] } })
    gaps = nil
  else
    gaps = { hl.get_config("general.gaps_in"), hl.get_config("general.gaps_out") }
    hl.config({ general = { gaps_in = 0, gaps_out = 0 } })
  end
end, { description = "Gaps on or off" })
local square = false
hl.bind(mainMod .. " + CTRL + BACKSPACE", function()
  square = not square
  hl.config({ layout = { single_window_aspect_ratio = square and { 1, 1 } or { 0, 0 } } })
end, { description = "Single window: square or full width" })

-- Screen zoom around the pointer.
hl.bind(mainMod .. " + CTRL + Z", function()
  hl.config({ cursor = { zoom_factor = (hl.get_config("cursor.zoom_factor") or 1) + 1 } })
end, { description = "Zoom in" })
hl.bind(mainMod .. " + CTRL + ALT + Z", function()
  hl.config({ cursor = { zoom_factor = 1 } })
end, { description = "Reset zoom" })

-- Move and resize windows with SUPER + left or right mouse button.
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true, description = "Move window" })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Resize window" })

-- Short notes on request: the time and date, the battery.
hl.bind(mainMod .. " + CTRL + ALT + T", hl.dsp.exec_cmd([[notify-send -a Clock -u low "$(date '+%A %H:%M')" "$(date '+%-d. %B %Y · W%V')"]]), { description = "Show the time" })
hl.bind(mainMod .. " + CTRL + ALT + B", hl.dsp.exec_cmd("fabric-battery notify"), { description = "Show the battery" })

-- Displays: scale of the focused monitor one step up or down (code 61 is the
-- key right of the full stop, - on a German layout); with a laptop and one
-- external screen, external only and mirroring on or off.
hl.bind(mainMod .. " + code:61", hl.dsp.exec_cmd("fabric-scale up"), { description = "Display scale up" })
hl.bind(mainMod .. " + ALT + code:61", hl.dsp.exec_cmd("fabric-scale down"), { description = "Display scale down" })
hl.bind(mainMod .. " + CTRL + Delete", hl.dsp.exec_cmd("fabric-display-mode toggle external"), { description = "Laptop screen off or on" })
hl.bind(mainMod .. " + CTRL + ALT + Delete", hl.dsp.exec_cmd("fabric-display-mode toggle mirror"), { description = "Mirroring on or off" })

-- Laptop multimedia keys for volume and LCD brightness
-- Volume and brightness keys show the Fabric OS on-screen display; ALT takes
-- 1 % steps, SHIFT+brightness jumps to the ends (as on helios).
local locked = { locked = true, repeating = true }
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("fabric-volume up"), with(locked, "Volume up"))
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("fabric-volume down"), with(locked, "Volume down"))
hl.bind("ALT + XF86AudioRaiseVolume", hl.dsp.exec_cmd("fabric-volume up 1"), with(locked, "Volume up 1 %"))
hl.bind("ALT + XF86AudioLowerVolume", hl.dsp.exec_cmd("fabric-volume down 1"), with(locked, "Volume down 1 %"))
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("fabric-volume mute"),      { locked = true, description = "Mute" })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("fabric-volume mic-mute"),  { locked = true, description = "Mute microphone" })
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("fabric-brightness up"), with(locked, "Brightness up"))
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("fabric-brightness down"), with(locked, "Brightness down"))
hl.bind("ALT + XF86MonBrightnessUp", hl.dsp.exec_cmd("fabric-brightness up 1"), with(locked, "Brightness up 1 %"))
hl.bind("ALT + XF86MonBrightnessDown", hl.dsp.exec_cmd("fabric-brightness down 1"), with(locked, "Brightness down 1 %"))
hl.bind("SHIFT + XF86MonBrightnessUp", hl.dsp.exec_cmd("fabric-brightness set 100"), with(locked, "Full brightness"))
hl.bind("SHIFT + XF86MonBrightnessDown", hl.dsp.exec_cmd("fabric-brightness set 1"), with(locked, "Lowest brightness"))

-- Laptop lid: closing locks and switches the built-in panel off, opening
-- switches it on again (fabric-lid). Sleep is logind's part: on battery it
-- suspends, on mains power or with lid awake the machine keeps running.
hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd("fabric-lid close"), { locked = true, description = "Lid closed" })
hl.bind("switch:off:Lid Switch", hl.dsp.exec_cmd("fabric-lid open"), { locked = true, description = "Lid opened" })
-- Keyboard backlight on laptops that have one.
local kbd = "brightnessctl -q -d '*::kbd_backlight' set "
hl.bind("XF86KbdBrightnessUp", hl.dsp.exec_cmd(kbd .. "10%+"), with(locked, "Keyboard light up"))
hl.bind("XF86KbdBrightnessDown", hl.dsp.exec_cmd(kbd .. "10%-"), with(locked, "Keyboard light down"))
hl.bind("CTRL + XF86MonBrightnessUp", hl.dsp.exec_cmd(kbd .. "10%+"), with(locked, "Keyboard light up"))
hl.bind("CTRL + XF86MonBrightnessDown", hl.dsp.exec_cmd(kbd .. "10%-"), with(locked, "Keyboard light down"))
hl.bind("XF86KbdLightOnOff", hl.dsp.exec_cmd([[d='*::kbd_backlight'; if [ "$(brightnessctl -d "$d" get)" -gt 0 ]; then brightnessctl -q -d "$d" set 0; else brightnessctl -q -d "$d" set 100%; fi]]), { locked = true, description = "Keyboard light on or off" })

-- Media keys act on the playing player (Fabric OS shell, no playerctl needed).
local media = "qs -c fabric ipc call media "
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd(media .. "playPause"), { locked = true, description = "Play or pause" })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd(media .. "playPause"), { locked = true, description = "Play or pause" })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd(media .. "next"),      { locked = true, description = "Next track" })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd(media .. "previous"),  { locked = true, description = "Previous track" })
hl.bind("ALT + XF86AudioPlay", hl.dsp.exec_cmd(media .. "next"),      { locked = true, description = "Next track" })
hl.bind("ALT + SHIFT + XF86AudioPlay", hl.dsp.exec_cmd(media .. "previous"), { locked = true, description = "Previous track" })

-- Notifications (as on helios): SUPER+COMMA runs or dismisses the newest,
-- +ALT dismisses it, +SHIFT dismisses all, +SHIFT+ALT opens the history,
-- +CTRL+ALT switches do-not-disturb.
local notify = "qs -c fabric ipc call notifications "
hl.bind(mainMod .. " + COMMA", hl.dsp.exec_cmd(notify .. "act"), { description = "Act on newest notification" })
hl.bind(mainMod .. " + ALT + COMMA", hl.dsp.exec_cmd(notify .. "dismissOne"), { description = "Dismiss notification" })
hl.bind(mainMod .. " + SHIFT + COMMA", hl.dsp.exec_cmd(notify .. "dismissAll"), { description = "Dismiss all notifications" })
hl.bind(mainMod .. " + SHIFT + ALT + COMMA", hl.dsp.exec_cmd(notify .. "history"), { description = "Notification history" })
hl.bind(mainMod .. " + CTRL + ALT + COMMA", hl.dsp.exec_cmd(notify .. "toggleDnd"), { description = "Do not disturb" })

-- Screenshots (as on helios): PRINT or SUPER+SHIFT+S picks a region, copies it
-- and saves it; the notification offers Edit (Satty). SUPER+PRINT: colour picker.
hl.bind("PRINT", hl.dsp.exec_cmd("fabric-screenshot region"), { description = "Screenshot of a region" })
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("fabric-screenshot region"), { description = "Screenshot of a region" })
hl.bind(mainMod .. " + CTRL + ALT + C", hl.dsp.exec_cmd("fabric-screenshot region"), { description = "Screenshot of a region" })
hl.bind("SHIFT + PRINT", hl.dsp.exec_cmd("fabric-screenshot window"), { description = "Screenshot of the window" })
hl.bind("CTRL + PRINT", hl.dsp.exec_cmd("fabric-screenshot screen"), { description = "Screenshot of the screen" })
hl.bind(mainMod .. " + PRINT", hl.dsp.exec_cmd("pkill hyprpicker || hyprpicker -a"), { description = "Colour picker" })

-- Clipboard history (as on helios, both keys): Enter pastes the entry.
hl.bind(mainMod .. " + SHIFT + V", hl.dsp.exec_cmd(menu .. " clipboard"), { description = "Clipboard history" })
hl.bind(mainMod .. " + CTRL + V", hl.dsp.exec_cmd(menu .. " clipboard"), { description = "Clipboard history" })

-- Emoji picker (as on helios): Enter types the emoji, recent ones first.
hl.bind(mainMod .. " + PERIOD", hl.dsp.exec_cmd(menu .. " emoji"), { description = "Emoji" })
hl.bind(mainMod .. " + CTRL + E", hl.dsp.exec_cmd(menu .. " emoji"), { description = "Emoji" })

-- Keybinding viewer: every binding above, searchable.
hl.bind(mainMod .. " + K", hl.dsp.exec_cmd(menu .. " keybindings"), { description = "Keybindings" })

-- Reminders (as on helios): set one in the menu, show the pending ones, clear.
hl.bind(mainMod .. " + CTRL + R",         hl.dsp.exec_cmd(menu .. " reminder.set"),        { description = "Set a reminder" })
hl.bind(mainMod .. " + CTRL + ALT + R",   hl.dsp.exec_cmd("fabric-reminder notify"),       { description = "Show reminders" })
hl.bind(mainMod .. " + SHIFT + CTRL + R", hl.dsp.exec_cmd("fabric-reminder clear"),        { description = "Clear reminders" })

-- Claude Code in its own terminal window, as Omarchy's agent key on helios.
hl.bind(mainMod .. " + SHIFT + CTRL + A", hl.dsp.exec_cmd("fabric-claude"), { description = "Claude Code" })

-- Wallpaper picker (as on helios, both keys): the pictures in ~/Pictures/Wallpaper.
hl.bind(mainMod .. " + CTRL + SPACE", hl.dsp.exec_cmd("qs -c fabric ipc call wallpaper pick"), { description = "Wallpaper" })
hl.bind(mainMod .. " + CTRL + W",     hl.dsp.exec_cmd("qs -c fabric ipc call wallpaper pick"), { description = "Wallpaper" })


--------------------------------
---- WINDOWS AND WORKSPACES ----
--------------------------------

-- See https://wiki.hypr.land/configuring/core/rules/

-- Example window rules that are useful

local suppressMaximizeRule = hl.window_rule({
    -- Ignore maximize requests from all apps. You'll probably like this.
    name  = "suppress-maximize-events",
    match = { class = ".*" },

    suppress_event = "maximize",
})
-- suppressMaximizeRule:set_enabled(false)

hl.window_rule({
    -- Fabric OS dialogs (installs, updates) float in the middle of the screen.
    name   = "fabric-dialog",
    match  = { class = "^fabric\\.dialog$" },
    float  = true,
    center = true,
    size   = "monitor_w*0.6 monitor_h*0.65",
})

-- Steam games start in fullscreen instead of as a tile beside Steam, and
-- keep the idle lock and the screensaver off while their window is open
-- (Jonas, 2026-12-08). A game's window class is its own (Brotato, Godot;
-- steam_app_<id> only under Proton), so a game is told by the SteamGameId
-- that Steam puts into its environment; Steam's own windows have none.
local function steam_game(pid)
  local f = pid and io.open("/proc/" .. pid .. "/environ", "rb")
  if not f then return false end
  local env = f:read("a"); f:close()
  local id = env:match("%zSteamGameId=(%d+)%z") or env:match("^SteamGameId=(%d+)%z")
  return id ~= nil and id ~= "0"
end
hl.on("window.open", function(w)
  if not (w and steam_game(w.pid)) then return end
  local target = "address:" .. w.address
  hl.dispatch(hl.dsp.focus({ window = target }))
  hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen" }))
  -- idle_inhibit 1: as long as the window exists. 3 ("while fullscreen")
  -- stayed on after leaving fullscreen in a test, so it is not claimed.
  hl.dispatch(hl.dsp.window.set_prop({ prop = "idle_inhibit", value = 1 }))
end)

hl.window_rule({
    -- Fix some dragging issues with XWayland
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },

    no_focus = true,
})

-- Layer rules also return a handle.
-- local overlayLayerRule = hl.layer_rule({
--     name  = "no-anim-overlay",
--     match = { namespace = "^my-overlay$" },
--     no_anim = true,
-- })
-- overlayLayerRule:set_enabled(false)

-- Hyprland-run windowrule
hl.window_rule({
    name  = "move-hyprland-run",
    match = { class = "hyprland-run" },

    move  = "20 monitor_h-120",
    float = true,
})


---------------------------
---- SET FROM THE MENU ----
---------------------------

-- Menu › Setup writes its choices (keyboard layout) to
-- ~/.config/fabric/hypr/<name>.lua; they come after the defaults above and
-- before user.lua, so the user's own file still has the last word.
do
  local dir = os.getenv("HOME") .. "/.config/fabric/hypr/"
  for _, name in ipairs({ "keyboard" }) do
    local f = io.open(dir .. name .. ".lua")
    if f then
      f:close()
      dofile(dir .. name .. ".lua")
    end
  end
end


-------------------------
---- YOUR OWN CONFIG ----
-------------------------

-- Personal additions live in ~/.config/hypr/user.lua, loaded last so they can
-- change anything above (hl.unbind, then hl.bind). Fabric OS never writes it.
-- require("hypr.x.y") finds ~/.config/hypr/x/y.lua.
do
  local config = os.getenv("HOME") .. "/.config"
  package.path = config .. "/?.lua;" .. config .. "/?/init.lua;" .. package.path
  local path = config .. "/hypr/user.lua"
  local f = io.open(path)
  if f then
    f:close()
    dofile(path)
  end
end

-- The display mode chosen in the Displays panel (fabric-display-mode: mirror
-- or external screen only), then saved panel scales for outputs no rule named
-- (see MONITORS). In this order, so a saved scale never undoes a mirror.
do
  local path = os.getenv("HOME") .. "/.config/fabric/hypr/display-mode.lua"
  local f = io.open(path)
  if f then
    f:close()
    dofile(path)
  end
end
apply_saved_scales()
