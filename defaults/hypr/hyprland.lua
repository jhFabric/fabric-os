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


-----------------------
---- LOOK AND FEEL ----
-----------------------

-- Refer to https://wiki.hypr.land/configuring/core/config-options/
hl.config({
    general = {
        gaps_in  = 5,
        gaps_out = 20,

        border_size = 2,

        col = {
            active_border   = { colors = {"rgba(33ccffee)", "rgba(00ff99ee)"}, angle = 45 },
            inactive_border = "rgba(595959aa)",
        },

        -- Set to true to enable resizing windows by clicking and dragging on borders and gaps
        resize_on_border = false,

        -- Please see https://wiki.hypr.land/configuring/extra/tearing/ before you turn this on
        allow_tearing = false,

        layout = "dwindle",
    },

    decoration = {
        rounding       = 10,
        rounding_power = 2,

        -- Change transparency of focused and unfocused windows
        active_opacity   = 1.0,
        inactive_opacity = 1.0,

        shadow = {
            enabled      = true,
            range        = 4,
            render_power = 3,
            color        = 0xee1a1a1a,
        },

        blur = {
            enabled   = true,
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

-- Example binds, see https://wiki.hypr.land/configuring/core/binds/ for more
hl.bind(mainMod .. " + RETURN", hl.dsp.exec_cmd(terminal), { description = "Terminal" })
local closeWindowBind = hl.bind(mainMod .. " + Q", hl.dsp.window.close(), { description = "Close window" })
-- closeWindowBind:set_enabled(false)
hl.bind(mainMod .. " + M", hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"), { description = "Log out" })
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager), { description = "File manager" })
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }), { description = "Float or tile window" })
-- Fabric OS menu (as on helios): SUPER+SPACE the menu, SUPER+ALT+SPACE the
-- apps, SUPER+ESCAPE and the power key the system menu, SUPER+CTRL+O the toggles.
hl.bind(mainMod .. " + SPACE", hl.dsp.exec_cmd(menu .. " root"), { description = "Menu" })
hl.bind(mainMod .. " + ALT + SPACE", hl.dsp.exec_cmd(menu .. " apps"), { description = "Apps" })
hl.bind(mainMod .. " + ESCAPE", hl.dsp.exec_cmd(menu .. " system"), { description = "System menu" })
-- The power key opens the same menu (logind ignores the key: defaults/logind),
-- also while the screen is locked, as on helios.
hl.bind("XF86PowerOff", hl.dsp.exec_cmd(menu .. " system"), { locked = true, description = "Power menu" })
hl.bind(mainMod .. " + CTRL + O", hl.dsp.exec_cmd(menu .. " toggle"), { description = "Toggles" })
hl.bind(mainMod .. " + P", hl.dsp.window.pseudo(), { description = "Pseudo-tile window" })
hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"), { description = "Swap split direction" }) -- dwindle only

-- Move focus with mainMod + arrow keys
hl.bind(mainMod .. " + left", hl.dsp.focus({ direction = "left" }), { description = "Focus left" })
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }), { description = "Focus right" })
hl.bind(mainMod .. " + up", hl.dsp.focus({ direction = "up" }), { description = "Focus up" })
hl.bind(mainMod .. " + down", hl.dsp.focus({ direction = "down" }), { description = "Focus down" })

-- Switch workspaces with mainMod + [0-9]
-- Move active window to a workspace with mainMod + SHIFT + [0-9]
for i = 1, 10 do
    local key = i % 10 -- 10 maps to key 0
    hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i}), { description = "Go to workspace " .. i })
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }), { description = "Move window to workspace " .. i })
end

-- Example special workspace (scratchpad)
hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special("magic"), { description = "Scratchpad" })
-- SUPER+SHIFT+S is the screenshot (as on helios), not "move to scratchpad".

-- Scroll through existing workspaces with mainMod + scroll
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }), { description = "Next workspace" })
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }), { description = "Previous workspace" })

-- Move/resize windows with mainMod + LMB/RMB and dragging
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true, description = "Move window" })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Resize window" })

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
