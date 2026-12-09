-- /usr/share/fabric/hypr/hyprland.lua :: Fabric OS's Hyprland defaults.
-- Package updates change this file and nothing else: the user's
-- ~/.config/hypr/hyprland.lua is a stub (from /etc/skel) that loads it, and
-- the user's own settings live in ~/.config/hypr/user.lua, loaded at the end.
-- Based on Hyprland's own example config (/usr/share/hypr/hyprland.lua),
-- changed only where Fabric OS differs: foot, Nautilus, German layout with
-- only ´ as a dead key, META+Return for the terminal and META+Q to close.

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

-- Fabric OS shell: the bar, menu, notifications and lock screen, from
-- /usr/share/fabric/shell (`qs -c fabric` finds it through
-- /etc/xdg/quickshell/fabric; a copy in ~/.config/quickshell/fabric is the
-- user's own fork and wins). uwsm app runs it as its own unit. Before it,
-- fabric-user-init gives a new user Fabric's per-user defaults once (it
-- returns at once when they are there).
hl.on("hyprland.start", function ()
  hl.exec_cmd("fabric-user-init --login")
  hl.exec_cmd("uwsm app -- qs -c fabric")
  -- Lock the screen before every sleep and on `loginctl lock-session`.
  hl.exec_cmd("uwsm app -- fabric-lock-on-sleep")
  -- Clipboard history: every copied text and image goes to cliphist.
  hl.exec_cmd("uwsm app -- wl-paste --watch cliphist store")
  -- The MIME types of the current clipboard, one per line, for META+V in a
  -- terminal (see "Universal clipboard"). Lua cannot ask wl-paste itself:
  -- wl-paste needs the compositor, which waits for the Lua bind to return.
  hl.exec_cmd([[uwsm app -- wl-paste --watch sh -c 'cat >/dev/null; wl-paste --list-types >"$XDG_RUNTIME_DIR/fabric-clipboard-types" 2>/dev/null || : >"$XDG_RUNTIME_DIR/fabric-clipboard-types"']])
end)


-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

-- See https://wiki.hypr.land/configuring/core/environment-variables/

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
-- Qt apps take their colours and icons from qt6ct, which fabric-theme and
-- Menu › Setup › Cosmetics › Icons write.
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")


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
    -- No system sounds (Jonas, 2026-12-09): the Wayland system bell, e.g.
    -- cursor-left in an empty terminal prompt, stays silent.
    bell_sound                 = "none",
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
        disable_hyprland_logo   = true,  -- no Hyprland logo behind the wallpaper
        -- Boot shows only Lenovo, Plymouth, the disk password and the desktop
        -- (Jonas, 2026-12-09): no splash text at the bottom before the shell
        -- draws the wallpaper, and the empty background in Plymouth's colour.
        disable_splash_rendering = true,
        background_color        = 0xff0f0d0d,  -- Plymouth's background (fabric.script)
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

local mainMod = "SUPER" -- the Windows key, called META in Fabric OS's docs

-- The rule (Jonas, 2026-12-08): every system shortcut is META + key, and the
-- only extension is META + SHIFT + key. No CTRL, no ALT, no AltGr, so no app
-- shortcut ever collides with one. The single exception is ALT+TAB, back and
-- forth between the last two workspaces. Keys without a modifier are only the
-- dedicated ones (volume, brightness, media, PRINT, lid); SHIFT refines them.
-- Everything else is a launcher command, not a key.
--
-- Every binding carries a description: the keybinding viewer (META+K) lists
-- them. with() adds one to a shared options table.
local function with(opts, description)
  local t = { description = description }
  for k, v in pairs(opts) do t[k] = v end
  return t
end

-- META+Q closes the window (jh-desktop-kit swaps in its own). META+W is
-- deliberately free (Jonas, 2026-12-08).
hl.bind(mainMod .. " + Q", hl.dsp.window.close(), { description = "Close window" })

-- Apps
hl.bind(mainMod .. " + RETURN", hl.dsp.exec_cmd(terminal), { description = "Terminal" })
hl.bind(mainMod .. " + SHIFT + RETURN", hl.dsp.exec_cmd("fabric-browser"), { description = "Browser" })
-- The editors: the default one (Menu › Setup › Defaults) and KWrite.
hl.bind(mainMod .. " + SHIFT + N", hl.dsp.exec_cmd([[uwsm app -- "$(xdg-mime query default text/plain)"]]), { description = "Editor" })
hl.bind(mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("uwsm app -- kwrite"), { description = "Text editor (KWrite)" })
-- The calculator on META+R: Qalculate! (Jonas, 2026-12-09). Launcher math
-- (typing "= 19% of 240") may follow in the launcher project.
local calculator = "fabric-launch-or-focus io.github.Qalculate.qalculate-qt qalculate-qt"
hl.bind(mainMod .. " + R", hl.dsp.exec_cmd(calculator), { description = "Calculator" })
hl.bind("XF86Calculator", hl.dsp.exec_cmd(calculator), { description = "Calculator" })
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager), { description = "File manager" })

-- Fabric OS menu: META+SPACE the menu (tapping META alone opens the apps:
-- jh-desktop-kit), META+ESCAPE and the power key the system menu.
hl.bind(mainMod .. " + SPACE", hl.dsp.exec_cmd(menu .. " root"), { description = "Menu" })
hl.bind(mainMod .. " + ESCAPE", hl.dsp.exec_cmd(menu .. " system"), { description = "System menu" })
-- The power key opens the same menu (logind ignores the key: defaults/logind),
-- also while the screen is locked.
hl.bind("XF86PowerOff", hl.dsp.exec_cmd(menu .. " system"), { locked = true, description = "Power menu" })

-- Lock now (shell/lock/Lock.qml).
hl.bind(mainMod .. " + SHIFT + L", hl.dsp.exec_cmd("qs -c fabric ipc call lock lock"), { description = "Lock" })

-- META+SHIFT+SPACE hides and shows the bar.
hl.bind(mainMod .. " + SHIFT + SPACE", hl.dsp.exec_cmd("qs -c fabric ipc call bar toggleVisible"), { description = "Hide or show the bar" })

-- Keyboard layouts set in Menu › Setup › Keyboard: next and previous.
hl.bind(mainMod .. " + I", hl.dsp.exec_cmd("hyprctl switchxkblayout all next"), { description = "Next keyboard layout" })
hl.bind(mainMod .. " + SHIFT + I", hl.dsp.exec_cmd("hyprctl switchxkblayout all prev"), { description = "Previous keyboard layout" })

-- Universal clipboard: META+C/V/X/A send the app's own shortcut,
-- CTRL+SHIFT+C/V in a terminal. Down and up are sent apart, which keeps
-- Hyprland from leaving the synthetic key held.
-- A window is a terminal by its class or by its process: foot also runs
-- under its own app-ids (fabric.claude, fabric.dialog, jh-todo), where a
-- plain CTRL+C would interrupt instead of copy.
local terminals = { foot = true, footclient = true, kitty = true, Alacritty = true, ["com.mitchellh.ghostty"] = true }
local terminalProcs = { foot = true, kitty = true, alacritty = true, ghostty = true }
local function is_terminal(w)
  if not w then return false end
  if terminals[w.class] then return true end
  local f = w.pid and io.open("/proc/" .. w.pid .. "/comm")
  if not f then return false end
  local comm = f:read("l"); f:close()
  return terminalProcs[comm] == true
end
-- An image with no text on the clipboard (a screenshot, "Copy image"): a
-- terminal can only paste text, so META+V sends CTRL+V and the program in
-- the terminal (Claude Code) reads the image itself.
local function clipboard_image_only()
  local f = io.open((os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/fabric-clipboard-types")
  if not f then return false end
  local types = "\n" .. f:read("a"); f:close()
  return types:find("\nimage/") ~= nil and types:find("\ntext/plain") == nil
end
-- The ssh process running somewhere below a terminal window, if any.
local function ssh_below(pid, depth)
  depth = depth or 0
  if not pid or depth > 6 then return nil end
  local f = io.open("/proc/" .. pid .. "/task/" .. pid .. "/children")
  if not f then return nil end
  local kids = f:read("a"); f:close()
  for kid in kids:gmatch("%d+") do
    local c = io.open("/proc/" .. kid .. "/comm")
    local comm = c and c:read("l")
    if c then c:close() end
    if comm == "ssh" then return kid end
    local found = ssh_below(kid, depth + 1)
    if found then return found end
  end
  return nil
end
local function shortcut(mods, key, termMods)
  return function()
    local w = hl.get_active_window()
    local m = mods
    if termMods and is_terminal(w) then
      if not (key == "V" and clipboard_image_only()) then
        m = termMods
      else
        -- In an SSH session the image cannot be read on the far side: upload
        -- it to that host and paste the remote path instead.
        local ssh = ssh_below(w.pid)
        if ssh then
          hl.exec_cmd("fabric-clipboard ssh-paste " .. ssh .. " " .. w.pid)
          return
        end
      end
    end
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
hl.bind(mainMod .. " + SHIFT + V", hl.dsp.exec_cmd(menu .. " clipboard"), { description = "Clipboard history" })

-- Windows. Tiling only (requirement 2026-11-09): META+T still floats one
-- window, but no key changes a workspace's layout.
hl.bind(mainMod .. " + J", hl.dsp.layout("togglesplit"), { description = "Toggle window split" })
hl.bind(mainMod .. " + T", hl.dsp.window.float({ action = "toggle" }), { description = "Float or tile window" })
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }), { description = "Full screen" })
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

-- Focus with META+arrows; META+SHIFT+arrows moves the window that way, and
-- past the edge of a monitor onto the next one (helios's two screens).
local dirs = { left = "l", right = "r", up = "u", down = "d" }
for name, d in pairs(dirs) do
  hl.bind(mainMod .. " + " .. name, hl.dsp.focus({ direction = d }), { description = "Focus " .. name })
  hl.bind(mainMod .. " + SHIFT + " .. name, hl.dsp.window.move({ direction = d }), { description = "Move window " .. name })
end

-- Resize with the two keys left of BACKSPACE (key codes 20 and 21, ß and ´ on
-- a German layout): they move the split line by 100 px, left/right, with
-- SHIFT up/down.
hl.bind(mainMod .. " + code:20", hl.dsp.window.resize({ x = -100, y = 0, relative = true }), { description = "Split left" })
hl.bind(mainMod .. " + code:21", hl.dsp.window.resize({ x = 100, y = 0, relative = true }), { description = "Split right" })
hl.bind(mainMod .. " + SHIFT + code:20", hl.dsp.window.resize({ x = 0, y = -100, relative = true }), { description = "Split up" })
hl.bind(mainMod .. " + SHIFT + code:21", hl.dsp.window.resize({ x = 0, y = 100, relative = true }), { description = "Split down" })

-- Groups (tabbed windows): META+G groups; the tabs are clicked.
hl.bind(mainMod .. " + G", hl.dsp.group.toggle(), { description = "Group or ungroup" })

-- Workspaces per monitor: every monitor owns ten workspaces, monitor N
-- (Hyprland's id) the ids 10N+1 … 10N+10, and the bar shows them as 1-10
-- (shell/widgets/Workspaces.qml). Keys 1-0 by key code, so they are the same
-- keys on any layout.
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
end
-- META+TAB opens a new, empty workspace on this monitor (the first empty one
-- of its ten), META+SHIFT+TAB takes the window along (Jonas, 2026-12-08).
local function empty_slot()
  local m = hl.get_active_monitor()
  local base = ((m and m.id) or 0) * 10
  local busy = {}
  for _, w in ipairs(hl.get_workspaces() or {}) do
    if w.id and w.windows > 0 then busy[w.id] = true end
  end
  for n = 1, 10 do
    if not busy[base + n] then return base + n end
  end
end
hl.bind(mainMod .. " + TAB", function()
  local id = empty_slot()
  if id then hl.dispatch(hl.dsp.focus({ workspace = tostring(id) })) end
end, { description = "New empty workspace" })
hl.bind(mainMod .. " + SHIFT + TAB", function()
  local id = empty_slot()
  if id then hl.dispatch(hl.dsp.window.move({ workspace = tostring(id) })) end
end, { description = "Window to a new empty workspace" })
-- The one exception to the META rule: ALT+TAB goes back and forth between
-- the last two workspaces of the monitor.
hl.bind("ALT + TAB", hl.dsp.focus({ workspace = "previous_per_monitor" }), { description = "Last workspace (back and forth)" })
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "m+1" }), { description = "Next workspace" })
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "m-1" }), { description = "Previous workspace" })

-- Close every window and go to workspace 1 of this monitor.
hl.bind(mainMod .. " + SHIFT + DELETE", function()
  for _, w in ipairs(hl.get_windows() or {}) do
    hl.dispatch(hl.dsp.window.close({ window = "address:" .. w.address }))
  end
  hl.dispatch(hl.dsp.focus({ workspace = tostring(slot(1)) }))
end, { description = "Close all windows" })

-- Scratchpad and Quake console (special workspaces); the console's key is
-- the one left of 1 (^ on a German layout).
hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special("scratchpad"), { description = "Scratchpad" })
hl.bind(mainMod .. " + code:49", hl.dsp.workspace.toggle_special("qconsole"), { description = "Quake console" })
hl.bind(mainMod .. " + SHIFT + code:49", hl.dsp.window.move({ workspace = "special:qconsole", follow = false }), { description = "Move window to the Quake console" })

-- Look of the focused window or of all windows.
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

-- Screen zoom around the pointer: META+Z one step further, META+SHIFT+Z back.
hl.bind(mainMod .. " + Z", function()
  hl.config({ cursor = { zoom_factor = (hl.get_config("cursor.zoom_factor") or 1) + 1 } })
end, { description = "Zoom in" })
hl.bind(mainMod .. " + SHIFT + Z", function()
  hl.config({ cursor = { zoom_factor = 1 } })
end, { description = "Reset zoom" })

-- Move and resize windows with META + left or right mouse button.
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true, description = "Move window" })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Resize window" })

-- Display scale of the focused monitor one step up or down (code 61 is the
-- key right of the full stop, - on a German layout).
hl.bind(mainMod .. " + code:61", hl.dsp.exec_cmd("fabric-scale up"), { description = "Display scale up" })
hl.bind(mainMod .. " + SHIFT + code:61", hl.dsp.exec_cmd("fabric-scale down"), { description = "Display scale down" })

-- Volume and brightness keys show the Fabric OS on-screen display; SHIFT
-- takes 1 % steps.
local locked = { locked = true, repeating = true }
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("fabric-volume up"), with(locked, "Volume up"))
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("fabric-volume down"), with(locked, "Volume down"))
hl.bind("SHIFT + XF86AudioRaiseVolume", hl.dsp.exec_cmd("fabric-volume up 1"), with(locked, "Volume up 1 %"))
hl.bind("SHIFT + XF86AudioLowerVolume", hl.dsp.exec_cmd("fabric-volume down 1"), with(locked, "Volume down 1 %"))
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("fabric-volume mute"),      { locked = true, description = "Mute" })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("fabric-volume mic-mute"),  { locked = true, description = "Mute microphone" })
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("fabric-brightness up"), with(locked, "Brightness up"))
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("fabric-brightness down"), with(locked, "Brightness down"))
hl.bind("SHIFT + XF86MonBrightnessUp", hl.dsp.exec_cmd("fabric-brightness up 1"), with(locked, "Brightness up 1 %"))
hl.bind("SHIFT + XF86MonBrightnessDown", hl.dsp.exec_cmd("fabric-brightness down 1"), with(locked, "Brightness down 1 %"))

-- Laptop lid: closing locks and switches the built-in panel off, opening
-- switches it on again (fabric-lid). Sleep is logind's part: on battery it
-- suspends, on mains power or with lid awake the machine keeps running.
hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd("fabric-lid close"), { locked = true, description = "Lid closed" })
hl.bind("switch:off:Lid Switch", hl.dsp.exec_cmd("fabric-lid open"), { locked = true, description = "Lid opened" })
-- Keyboard backlight on laptops that have keys for it.
local kbd = "brightnessctl -q -d '*::kbd_backlight' set "
hl.bind("XF86KbdBrightnessUp", hl.dsp.exec_cmd(kbd .. "10%+"), with(locked, "Keyboard light up"))
hl.bind("XF86KbdBrightnessDown", hl.dsp.exec_cmd(kbd .. "10%-"), with(locked, "Keyboard light down"))
hl.bind("XF86KbdLightOnOff", hl.dsp.exec_cmd([[d='*::kbd_backlight'; if [ "$(brightnessctl -d "$d" get)" -gt 0 ]; then brightnessctl -q -d "$d" set 0; else brightnessctl -q -d "$d" set 100%; fi]]), { locked = true, description = "Keyboard light on or off" })

-- Media keys act on the player that last started playing (shell/Players.qml,
-- the same one as the bar's media buttons).
local media = "qs -c fabric ipc call media "
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd(media .. "playPause"), { locked = true, description = "Play or pause" })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd(media .. "playPause"), { locked = true, description = "Play or pause" })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd(media .. "next"),      { locked = true, description = "Next track" })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd(media .. "previous"),  { locked = true, description = "Previous track" })

-- Notifications: META+COMMA runs or dismisses the newest, META+SHIFT+COMMA
-- dismisses all. History and do-not-disturb are in the bar.
local notify = "qs -c fabric ipc call notifications "
hl.bind(mainMod .. " + COMMA", hl.dsp.exec_cmd(notify .. "act"), { description = "Act on newest notification" })
hl.bind(mainMod .. " + SHIFT + COMMA", hl.dsp.exec_cmd(notify .. "dismissAll"), { description = "Dismiss all notifications" })

-- Screenshots: PRINT or META+SHIFT+S picks a region, SHIFT+PRINT takes the
-- window, META+PRINT the screen; each is copied and saved, and the
-- notification offers Edit (Satty).
hl.bind("PRINT", hl.dsp.exec_cmd("fabric-screenshot region"), { description = "Screenshot of a region" })
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("fabric-screenshot region"), { description = "Screenshot of a region" })
hl.bind("SHIFT + PRINT", hl.dsp.exec_cmd("fabric-screenshot window"), { description = "Screenshot of the window" })
hl.bind(mainMod .. " + PRINT", hl.dsp.exec_cmd("fabric-screenshot screen"), { description = "Screenshot of the screen" })
-- Screen recording: the same key starts (pick a monitor or a region) and
-- stops it; the bar's red dot stops it too.
hl.bind(mainMod .. " + SHIFT + B", hl.dsp.exec_cmd("fabric-screenrecord"), { description = "Screen recording start or stop" })
-- Pipette: the colour under the pointer; click copies, Tab hex ↔ rgb.
hl.bind(mainMod .. " + SHIFT + C", hl.dsp.exec_cmd("fabric-pipette"), { description = "Pipette (colour picker)" })

-- Emoji picker: Enter types the emoji, recent ones first.
hl.bind(mainMod .. " + PERIOD", hl.dsp.exec_cmd(menu .. " emoji"), { description = "Emoji" })

-- Keybinding viewer: every binding above, searchable.
hl.bind(mainMod .. " + K", hl.dsp.exec_cmd(menu .. " keybindings"), { description = "Keybindings" })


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

-- Menu › Setup writes its choices (keyboard layout, colour theme, cursor) to
-- ~/.config/fabric/hypr/<name>.lua; they come after the defaults above and
-- before user.lua, so the user's own file still has the last word.
do
  local dir = os.getenv("HOME") .. "/.config/fabric/hypr/"
  for _, name in ipairs({ "keyboard", "theme", "cursor" }) do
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
