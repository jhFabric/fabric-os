-- /usr/share/fabric/hypr/hyprland.lua :: Fabric OS's Hyprland defaults.
-- Package updates change this file and nothing else. The Fabric session
-- (/usr/lib/fabric/fabric-session) starts Hyprland with it; the user's own
-- settings live in ~/.config/fabric/hypr/user.lua, loaded at the end.
-- Based on Hyprland's own example config (/usr/share/hypr/hyprland.lua),
-- changed only where Fabric OS differs: foot, Nautilus, German layout with
-- only ´ as a dead key, META+Return for the terminal and META+Q to close.

-- Reference: https://wiki.hypr.land/configuring/

-- Optional layers are trusted Lua. Keep failures local and leave arbitrary
-- error payloads (which may contain private data) out of the journal.
local issues = {}
local function issue(kind, ...)
  issues[#issues + 1] = table.concat({ kind, ... }, "\t")
end
local function layer(path, expects_table)
  local file, _, code = io.open(path)
  if file then
    file:close()
    local chunk = loadfile(path)
    if chunk then
      local ok, value = pcall(chunk)
      if ok and (not expects_table or type(value) == "table") then return value end
      print("Fabric: runtime or structure error in " .. path)
      issue("layer", path)
    else
      print("Fabric: syntax or read error in " .. path)
      issue("layer", path)
    end
  elseif code ~= 2 then
    print("Fabric: cannot open " .. path)
    issue("layer", path)
  end
  if expects_table then return {} end
end

------------------
---- MONITORS ----
------------------

-- See https://wiki.hypr.land/configuring/core/monitors/

-- Scales and refresh rates chosen in the bar's Displays panel survive
-- reloads: fabric-scale saves them per output in
-- ~/.config/fabric/hypr/scales.lua, with the monitor's description. Every
-- monitor rule from here on, user.lua's too, passes through hl.monitor below
-- and gets the saved scale and mode of the screen it names, by connector
-- ("DP-1") or by description ("desc:<start of it>"); the position stays as
-- written. A saved screen that no rule names, only
-- the catch-all (output = ""), gets a rule of its own after user.lua, copied
-- from the catch-all.
local apply_saved_scales = function() end
do
  local entries = {}
  local t = layer(os.getenv("HOME") .. "/.config/fabric/hypr/scales.lua", true)
  for output, v in pairs(t) do
    if type(v) == "number" then v = { scale = v } end
    if type(output) == "string" and type(v) == "table" then
      local e = { output = output,
                  scale = type(v.scale) == "number" and v.scale or nil,
                  mode = type(v.mode) == "string" and v.mode or nil,
                  desc = type(v.desc) == "string" and v.desc ~= "" and v.desc or nil }
      if e.scale or e.mode then entries[#entries + 1] = e end
    end
  end
  -- Does a rule's output name this saved screen?
  local names = function(output, e)
    if output == e.output then return true end
    if e.desc and output:sub(1, 5) == "desc:" then
      local d = output:sub(6):match("^%s*(.-)%s*$")
      return d ~= "" and e.desc:sub(1, #d) == d
    end
    return false
  end
  local monitor, catchall = hl.monitor, nil
  hl.monitor = function(rule)
    if type(rule) == "table" and type(rule.output) == "string" then
      if rule.output == "" then
        catchall = rule
      else
        for _, e in ipairs(entries) do
          if names(rule.output, e) then
            rule.scale, rule.mode, e.named = e.scale or rule.scale, e.mode or rule.mode, true
          end
        end
      end
    end
    return monitor(rule)
  end
  apply_saved_scales = function()
    for _, e in ipairs(entries) do
      if not e.named then
        local rule = { mode = "preferred", position = "auto" }
        for k, v in pairs(catchall or {}) do rule[k] = v end
        rule.output, rule.scale, rule.mode = e.output, e.scale or rule.scale, e.mode or rule.mode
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
local menu        = "fabric-ipc menu toggle"   -- for scripts
-- Keys open the menu through Hyprland's global shortcuts, which the shell
-- registers as fabric:menu-<path> (shell/menu/Menu.qml): no qs process per
-- key press, the card shows about 30 ms sooner.
local function menu_key(path) return hl.dsp.global("fabric:menu-" .. path) end

-------------------
---- AUTOSTART ----
-------------------

-- See https://wiki.hypr.land/configuring/core/autostart/

-- Fabric OS shell: the bar, menu, notifications and lock screen, from
-- /usr/share/fabric/shell (`qs -c fabric` finds it through
-- /etc/xdg/quickshell/fabric; a copy in ~/.config/quickshell/fabric is the
-- user's own fork and wins). UWSM supplies the service environment. Before it,
-- fabric-user-init gives a new user Fabric's per-user defaults once (it
-- returns at once when they are there).
hl.on("hyprland.start", function ()
  hl.exec_cmd("fabric-user-init --login")
  hl.exec_cmd("fabric-config check --notify")
  hl.exec_cmd("systemctl --user start --no-block fabric-session.target fabric-shell.service")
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
-- Menu › Setup › Appearance › Icons write.
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")

-- No update-news or donation window after a Hyprland update.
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
    -- The session is named Fabric:Hyprland on purpose (ADR 0017).
    disable_xdg_env_checks = true,
    key_press_enables_dpms     = true,
    -- A window that asks to be activated gets the focus, on its workspace:
    -- a link from a web app shows the browser it opened in.
    focus_on_activate          = true,
    mouse_move_enables_dpms    = true,
    allow_session_lock_restore = true,
    -- After a lock request without a picture yet Hyprland goes on drawing the
    -- desktop for this many ms (default 1000), even if the session was locked
    -- before: a restarted shell or fabric-lock-hold would uncover it. With 0
    -- its own black page shows instead, for a moment at every lock.
    lockdead_screen_delay      = 0,
    -- No system bell (e.g. cursor-left in an empty terminal prompt).
    bell_sound                 = "none",
  },
})

-- X11 apps (Steam, games) draw at the screen's own pixels instead of being
-- stretched by the monitor scale; they size themselves through GDK_SCALE
-- (set per host). Without it an X11 app is scaled twice (monitor scale
-- times GDK_SCALE).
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
            active_border   = "rgba(5485b6ff)",  -- palette base0C
            inactive_border = "rgba(595959aa)",
        },

        -- Set to true to enable resizing windows by clicking and dragging on borders and gaps
        resize_on_border = false,

        -- Please see https://wiki.hypr.land/configuring/extra/tearing/ before you turn this on
        allow_tearing = false,

        layout = "dwindle",
    },

    decoration = {
        rounding       = 0,  -- square corners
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
        -- From Plymouth straight to the desktop: no splash text before the
        -- shell draws the wallpaper, the empty background in Plymouth's colour.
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

-- Num lock on at login on a desktop chassis, whose keyboard usually has a
-- number pad; off on a laptop and anything else. Menu › Setup › Control ›
-- Keyboard › Num lock overrides it (fabric-numlock writes
-- ~/.config/fabric/hypr/numlock.lua). The boot's password prompt follows the
-- same rule (initcpio hook fabric-numlock).
local numlock_desktop = false
do
  local f = io.open("/sys/class/dmi/id/chassis_type")
  if f then
    local t = tonumber(f:read("l") or "")
    f:close()
    for _, d in ipairs({ 3, 4, 5, 6, 7, 13, 15, 16, 17, 23, 24, 35, 36 }) do
      if t == d then numlock_desktop = true end
    end
  end
end

-- The machine's keyboard layout (localectl, /etc/vconsole.conf). German without
-- a variant gets the one with a single dead key. "us" without any setting. The
-- login screen reads the same file (share/greetd/hyprland.lua).
local kb_layout, kb_variant = "us", ""
do
  local f = io.open("/etc/vconsole.conf")
  if f then
    local text = "\n" .. (f:read("a") or "")
    f:close()
    local l = text:match("\nXKBLAYOUT=\"?([%w,_-]+)")
    if l then
      kb_layout, kb_variant = l, text:match("\nXKBVARIANT=\"?([%w,_-]*)") or ""
    else
      -- Only the console's keymap: "de-latin1" is the layout "de".
      l = text:match("\nKEYMAP=\"?(%l%l)%f[^%w]")
      local known = l and io.open("/usr/share/X11/xkb/symbols/" .. l)
      if known then known:close() kb_layout = l end
    end
  end
  if kb_layout == "de" and kb_variant == "" then kb_variant = "deadacute" end
end

hl.config({
    input = {
        numlock_by_default = numlock_desktop,
        kb_layout  = kb_layout,
        kb_variant = kb_variant,
        kb_model   = "",
        kb_options = "",
        kb_rules   = "",

        -- Key repeat 40/s after 250 ms (Hyprland's 25 after 600 ms is slow
        -- for cursoring with the arrow keys).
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

---------------------
---- KEYBINDINGS ----
---------------------

local mainMod = "SUPER" -- the Windows key, called META in Fabric OS's docs
-- Plugins' hypr files (ADR 0010) and user.lua read these.
-- menu_key(path) is the dispatcher for a menu key: root, apps, onoff,
-- clipboard, displays, emoji, keybindings.
fabric = { mainMod = mainMod, terminal = terminal, menu = menu, menu_key = menu_key }

-- While the message records a chord, pass even occupied keys to Qt.
hl.define_submap("fabric-keybind", function()
  hl.bind("ESCAPE", function() end, { non_consuming = true })
end)

-- Apply META+K choices to the exact described binding as it is registered.
-- The same chord can mean different things in the screenshot submap and
-- the desktop. Keep the original callbacks and their options on re-enable.
local finish_bindings = function() end
do
  local overrides = {}
  local path = os.getenv("HOME") .. "/.config/fabric/hypr/keybindings.lua"
  for i, row in ipairs(layer(path, true)) do
    if type(row) == "table" and type(row.description) == "string" and type(row.combo) == "string"
       and (not row.run or type(row.run) == "string") then
      overrides[#overrides + 1] = row
    else
      print("Fabric: invalid keybindings.lua row " .. i)
    end
  end
  -- A binding is known by its description. One that Fabric reworded keeps the
  -- choices made under the old one (share/config/renames.json, "bindings").
  local reworded = {}
  do
    local f = io.open(os.getenv("FABRIC_RENAMES") or "/usr/share/fabric/config/renames.json")
    if f then
      local part = (f:read("a") or ""):match('"bindings"%s*:%s*(%b{})') or ""
      f:close()
      for old, new in part:gmatch('"([^"]+)"%s*:%s*"([^"]+)"') do reworded[old] = new end
    end
  end
  local bind = hl.bind
  local paired, universal, paused = {}, {}, {}
  local function register(keys, action, opts)
    local binding = bind(keys, action, opts)
    if binding and opts and opts.submap_universal then
      universal[#universal + 1] = binding
    end
    return binding
  end

  -- Universal bindings bypass a submap. Pause only the ones that were
  -- enabled, including plugin/profile bindings. A profile may unbind one.
  hl.on("keybinds.submap", function(name)
    if name == "fabric-keybind" then
      for _, binding in ipairs(universal) do
        pcall(function()
          if binding:is_enabled() then
            binding:set_enabled(false)
            paused[#paused + 1] = binding
          end
        end)
      end
    else
      for _, binding in ipairs(paused) do
        pcall(function() binding:set_enabled(true) end)
      end
      paused = {}
    end
  end)

  local function reserved(combo)
    local key = combo:lower():match("([^%s+]+)$")
    return key == "escape" or key == "esc" or key == "code:9"
  end
  hl.bind = function(keys, action, opts)
    -- A press and its release helper (push-to-talk) move together.
    if opts and opts.release and not opts.description and paired[keys] then
      return register(paired[keys], action, opts)
    end
    local binding = register(keys, action, opts)
    if binding and opts and opts.description and not (binding.modmask == 0 and reserved(keys)) then
      for _, row in ipairs(overrides) do
        if not row.run and row.submap == binding.submap
            and (row.description == opts.description or reworded[row.description] == opts.description)
            and row.mask == binding.modmask and row.key == (binding.keycode > 0
              and "code:" .. binding.keycode or binding.key) then
          if row.rebind and reserved(row.combo) then break end
          row.found = true
          if fabric.personal then issue("menu-wins", keys, opts.description, row.mask, row.key) end
          binding:unbind()
          if row.rebind then
            paired[keys] = row.combo
            return register(row.combo, action, opts)
          end
          break
        end
      end
    end
    return binding
  end
  finish_bindings = function()
    hl.bind = bind
    for _, row in ipairs(overrides) do
      if not row.run and not row.found then issue("binding", row.combo, row.description) end
      if row.run and not reserved(row.combo) then
        bind(row.combo, hl.dsp.exec_cmd(row.run), { description = row.description })
      end
    end
  end
end

-- The rule: every system shortcut is META + key, and the
-- only extension is META + SHIFT + key. No CTRL, no ALT, no AltGr, so no app
-- shortcut ever collides with one. The two exceptions are ALT+TAB, back and
-- forth between the last two workspaces, and META+CTRL+arrow, which focuses
-- the next monitor. Keys without a modifier are only the dedicated ones
-- (volume, brightness, media, PRINT, lid); SHIFT refines them.
-- Everything else is a launcher command, not a key.
--
-- Every binding carries a description: the keybinding viewer (META+K) lists
-- them. with() adds one to a shared options table.
local function with(opts, description)
  local t = { description = description }
  for k, v in pairs(opts) do t[k] = v end
  return t
end

-- META+Q closes from the top down: first what lies over the windows, one
-- press each, and only then the focused window. META+W is left free.
-- fabric.dismiss() puts away the topmost of these and says whether it did:
--   1. a region or colour picker (slurp, hyprpicker): it ends as on Escape;
--   2. what the shell shows over the windows and gives the keyboard to (the
--      menu, a bar panel, a plugin's card, the notifications, the wallpaper
--      picker, the pipette, a password prompt): the shell closes its topmost
--      one (global shortcut fabric:dismiss, shell/shell.qml);
--   3. a special workspace (scratchpad, console, an overlay) shown over the
--      workspace while the focused window is not on it, such as an empty one.
-- A profile that binds its own META+Q calls fabric.dismiss() first.
--
-- Hyprland (0.57) calls a bind's Lua function a second time when the key is
-- released, if the press moved the keyboard focus, as closing a layer that
-- held it does. That second call would find nothing on top any more and close
-- the window under it. A real press always comes right after the key's press
-- event, the echo right after a release event (input.keyboard.key comes
-- before the binds), so dismiss() takes a call after a release as handled
-- and does nothing; that guards whatever the binding does after it too
-- (verified on helios 2026-12-16 with a uinput keyboard). dismiss() is meant
-- for key bindings: from `hyprctl eval` the last key event is a release.
local pickers = { selection = true, hyprpicker = true }   -- slurp, hyprpicker
local key_down = false
hl.on("input.keyboard.key", function(_, _, state) key_down = state ~= 0 end)
local function dismiss()
  if not key_down then return true end   -- the release echo, see above
  local shell = false
  for _, l in ipairs(hl.get_layers() or {}) do
    if l.mapped then
      if pickers[l.namespace] and (l.pid or 0) > 0 then
        hl.dispatch(hl.dsp.exec_cmd("kill " .. l.pid))
        return true
      end
      if l.namespace:find("^fabric%-") and (l.keyboard_interactivity or 0) ~= 0 then shell = true end
    end
  end
  if shell then
    hl.dispatch(hl.dsp.global("fabric:dismiss"))
    return true
  end
  local m = hl.get_active_monitor()
  local s = m and m.active_special_workspace
  if s and s.name then
    local w = hl.get_active_window()
    if not (w and w.workspace and w.workspace.name == s.name) then
      hl.dispatch(hl.dsp.workspace.toggle_special((s.name:gsub("^special:", ""))))
      return true
    end
  end
  return false
end
fabric.dismiss = dismiss
hl.bind(mainMod .. " + Q", function()
  if not fabric.dismiss() then hl.dispatch(hl.dsp.window.close()) end
end, { description = "Close: what lies on top, else the window" })

-- Apps
hl.bind(mainMod .. " + RETURN", hl.dsp.exec_cmd(terminal), { description = "Terminal" })
hl.bind(mainMod .. " + SHIFT + RETURN", hl.dsp.exec_cmd("fabric-browser"), { description = "Browser" })
-- The default editor (Menu › Setup › Defaults).
hl.bind(mainMod .. " + SHIFT + N", hl.dsp.exec_cmd([[uwsm app -- "$(xdg-mime query default text/plain)"]]), { description = "Editor" })
-- File manager (META+E), Pad (META+SHIFT+W), calculator (META+R) and the
-- other app keys come with their plugins' hypr files (ADR 0010).

-- Fabric OS menu: META+SPACE the menu (tapping META alone opens the apps:
-- Fabric-Userspace-Jonas), META+ESCAPE and the power key On/Off.
hl.bind(mainMod .. " + SPACE", menu_key("root"), { description = "Menu" })
hl.bind(mainMod .. " + ESCAPE", menu_key("onoff"), { description = "On/Off menu" })
-- The power key opens the same menu (logind ignores the key: defaults/logind),
-- also while the screen is locked.
hl.bind("XF86PowerOff", menu_key("onoff"), { locked = true, description = "Power menu" })

-- Lock now (shell/lock/Lock.qml).
hl.bind(mainMod .. " + SHIFT + L", hl.dsp.exec_cmd("fabric-ipc lock lock"), { description = "Lock" })

-- META+SHIFT+SPACE hides and shows the bar.
hl.bind(mainMod .. " + SHIFT + SPACE", hl.dsp.exec_cmd("fabric-ipc bar toggleVisible"), { description = "Hide or show the bar" })

-- Keyboard layouts set in Menu › Setup › Control Center › Keyboard: next and previous.
hl.bind(mainMod .. " + I", hl.dsp.exec_cmd("fabric-hyprctl switchxkblayout all next"), { description = "Next keyboard layout" })
hl.bind(mainMod .. " + SHIFT + I", hl.dsp.exec_cmd("fabric-hyprctl switchxkblayout all prev"), { description = "Previous keyboard layout" })

-- Universal clipboard: META+C/V/X/A send the app's own shortcut,
-- CTRL+SHIFT+C/V in a terminal. Down and up are sent apart, which keeps
-- Hyprland from leaving the synthetic key held.
-- A window is a terminal by its class or by its process: foot also runs
-- under its own app-ids (e.g. fabric.claude, fabric.dialog), where a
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
hl.bind(mainMod .. " + SHIFT + V", menu_key("clipboard"), { description = "Clipboard history" })
hl.bind(mainMod .. " + P", menu_key("displays"), { description = "Display layout: extend, mirror, one screen" })

-- Windows. Tiling only: META+T still floats one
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
-- past the edge of a monitor onto the next one. META+CTRL+arrows focus the
-- monitor that way, also an empty one; without one there, nothing happens.
local dirs = { left = "l", right = "r", up = "u", down = "d" }
for name, d in pairs(dirs) do
  hl.bind(mainMod .. " + " .. name, hl.dsp.focus({ direction = d }), { description = "Focus " .. name })
  hl.bind(mainMod .. " + SHIFT + " .. name, hl.dsp.window.move({ direction = d }), { description = "Move window " .. name })
  hl.bind(mainMod .. " + CTRL + " .. name, function()
    local m = hl.get_monitor(d)
    if m then hl.dispatch(hl.dsp.focus({ monitor = m.name })) end
  end, { description = "Focus monitor " .. name })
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

-- Workspaces per monitor: every physical monitor owns a block of ten
-- workspaces, block B the ids 10B+1 … 10B+10, shown in its bar as 1-10
-- (shell/widgets/Workspaces.qml). A monitor is known by make, model and
-- serial, not by connector or Hyprland's id, so it keeps its block across
-- replugs and reboots; the blocks are remembered in
-- ~/.local/state/fabric/monitor-blocks. The connected outputs and their
-- blocks go to $XDG_RUNTIME_DIR/fabric-workspace-blocks for the bar.
-- Keys 1-0 by key code, so they are the same keys on any layout.
local state_dir = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/fabric"
local blocks_file = state_dir .. "/monitor-blocks"
local runtime_file = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/fabric-workspace-blocks"
local blocks = {}   -- monitor key -> block
local function load_blocks()
  local f = io.open(blocks_file, "r")
  if not f then return end
  for line in f:lines() do
    local b, key = line:match("^(%d+)\t(.+)$")
    if b then blocks[key] = tonumber(b) end
  end
  f:close()
end
local function save_blocks()
  os.execute("mkdir -p '" .. state_dir .. "'")
  local f = io.open(blocks_file, "w")
  if not f then return end
  for key, b in pairs(blocks) do f:write(b, "\t", key, "\n") end
  f:close()
end
local function monitor_key(m)
  local key = (m.description ~= nil and m.description ~= "") and m.description or m.name
  if m.serial and m.serial ~= "" and not key:find(m.serial, 1, true) then key = key .. " " .. m.serial end
  return key
end
-- The block of a monitor; a monitor seen for the first time gets the lowest
-- block no remembered monitor has. Past ten remembered monitors, the block of
-- one that is not connected is reused.
local function block_of(m)
  if not m then return 0 end
  local key = monitor_key(m)
  if blocks[key] then return blocks[key] end
  local taken, connected = {}, {}
  for _, b in pairs(blocks) do taken[b] = true end
  for _, c in ipairs(hl.get_monitors() or {}) do
    local k = monitor_key(c)
    if blocks[k] then connected[blocks[k]] = true end
  end
  local b = 0
  while taken[b] and b < 10 do b = b + 1 end
  if b >= 10 then
    b = 0
    while connected[b] do b = b + 1 end
    for k, v in pairs(blocks) do if v == b then blocks[k] = nil end end
  end
  blocks[key] = b
  save_blocks()
  return b
end
local function publish_blocks()
  local f = io.open(runtime_file, "w")
  if not f then return end
  for _, m in ipairs(hl.get_monitors() or {}) do f:write(m.name, "\t", block_of(m), "\n") end
  f:close()
end
load_blocks()
local function slot(n)
  return block_of(hl.get_active_monitor()) * 10 + n
end
-- Hyprland gives a monitor that turns up the next free workspace number;
-- this puts it on the first of its own ten instead, then gives the focus
-- back. Workspaces of an unplugged monitor move to another monitor, whose
-- bar lists them after its own, and come back when it returns.
local function home(m)
  if not m or not m.name then return end
  local base = block_of(m) * 10
  local ws = m.active_workspace
  if ws and ws.id > base and ws.id <= base + 10 then return end
  local back = hl.get_active_monitor()
  hl.dispatch(hl.dsp.focus({ monitor = m.name }))
  hl.dispatch(hl.dsp.focus({ workspace = tostring(base + 1) }))
  if back and back.name ~= m.name then hl.dispatch(hl.dsp.focus({ monitor = back.name })) end
end
hl.on("monitor.added", function(m)
  hl.timer(function()
    publish_blocks()
    home(hl.get_monitor(m and m.name))
  end, { timeout = 200, type = "oneshot" })
end)
hl.on("monitor.removed", function()
  hl.timer(publish_blocks, { timeout = 200, type = "oneshot" })
end)
publish_blocks()
for _, m in ipairs(hl.get_monitors() or {}) do home(m) end
-- Choosing a workspace puts away a special workspace shown on its monitor
-- (scratchpad, console, a notebook overlay), which would otherwise stay over
-- the workspace that was asked for. META+number, META+TAB and the bar's
-- workspace buttons (hyprctl eval 'fabric.focus_workspace(N)') go through it.
local function focus_workspace(id)
  hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
  local m = hl.get_active_monitor()
  local s = m and m.active_special_workspace
  if s and s.name then
    hl.dispatch(hl.dsp.workspace.toggle_special((s.name:gsub("^special:", ""))))
  end
end
fabric.focus_workspace = focus_workspace
for i = 1, 10 do
  local key = "code:" .. (i + 9)
  hl.bind(mainMod .. " + " .. key, function()
    focus_workspace(slot(i))
  end, { description = "Workspace " .. i })
  hl.bind(mainMod .. " + SHIFT + " .. key, function()
    hl.dispatch(hl.dsp.window.move({ workspace = tostring(slot(i)) }))
  end, { description = "Move window to workspace " .. i })
end
-- META+TAB opens a new, empty workspace on this monitor (the first empty one
-- of its ten), META+SHIFT+TAB takes the window along.
local function empty_slot()
  local base = block_of(hl.get_active_monitor()) * 10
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
  if id then focus_workspace(id) end
end, { description = "New empty workspace" })
hl.bind(mainMod .. " + SHIFT + TAB", function()
  local id = empty_slot()
  if id then hl.dispatch(hl.dsp.window.move({ workspace = tostring(id) })) end
end, { description = "Window to a new empty workspace" })
-- An exception to the META rule: ALT+TAB goes back and forth between
-- the last two workspaces of the monitor.
hl.bind("ALT + TAB", hl.dsp.focus({ workspace = "previous_per_monitor" }), { description = "Last workspace (back and forth)" })
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "m+1" }), { description = "Next workspace" })
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "m-1" }), { description = "Previous workspace" })

-- Close every window and go to workspace 1 of this monitor. A call after the
-- key's release is the echo described at dismiss(); it would close the
-- "save?" questions the first call brought up.
hl.bind(mainMod .. " + SHIFT + Q", function()
  if not key_down then return end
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
local media = "fabric-ipc media "
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd(media .. "playPause"), { locked = true, description = "Play or pause" })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd(media .. "playPause"), { locked = true, description = "Play or pause" })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd(media .. "next"),      { locked = true, description = "Next track" })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd(media .. "previous"),  { locked = true, description = "Previous track" })

-- Notifications: META+COMMA runs or dismisses the newest, META+SHIFT+COMMA
-- dismisses all. History and do-not-disturb are in the bar.
local notify = "fabric-ipc notifications "
hl.bind(mainMod .. " + COMMA", hl.dsp.exec_cmd(notify .. "act"), { description = "Act on newest notification" })
hl.bind(mainMod .. " + SHIFT + COMMA", hl.dsp.exec_cmd(notify .. "dismissAll"), { description = "Dismiss all notifications" })

-- Screenshots: PRINT or META+SHIFT+S picks a region (drag) or a window
-- (click), SHIFT+PRINT takes the focused window, META+PRINT the screen; each
-- is copied and saved, and the notification offers Edit (Satty). While a
-- region is picked, Tab and Shift+Tab switch the capture mode (screenshot,
-- and what plugins add: text, QR code, barcode); fabric-screenshot enters
-- the submap below and leaves it when the pick ends. Escape is bound in it,
-- so no key can be lost in the submap: it ends the pick and the submap;
-- META+Q does the same, as it ends any picker (fabric.dismiss).
hl.define_submap("fabric-capture", function()
  hl.bind("TAB", hl.dsp.exec_cmd("fabric-screenshot mode next"), { description = "Next capture mode" })
  hl.bind("SHIFT + TAB", hl.dsp.exec_cmd("fabric-screenshot mode prev"), { description = "Previous capture mode" })
  hl.bind("ESCAPE", hl.dsp.exec_cmd("fabric-screenshot mode cancel"), { description = "Cancel the capture" })
  hl.bind(mainMod .. " + Q", hl.dsp.exec_cmd("fabric-screenshot mode cancel"), { description = "Cancel the capture" })
end)
hl.bind("PRINT", hl.dsp.exec_cmd("fabric-screenshot region"), { description = "Screenshot of a region" })
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("fabric-screenshot region"), { description = "Screenshot of a region" })
hl.bind("SHIFT + PRINT", hl.dsp.exec_cmd("fabric-screenshot window"), { description = "Screenshot of the window" })
hl.bind(mainMod .. " + PRINT", hl.dsp.exec_cmd("fabric-screenshot screen"), { description = "Screenshot of the screen" })
-- Screen recording (META+SHIFT+B) comes with the screenrecord plugin.
-- Pipette: the colour under the pointer; click copies, Tab hex ↔ rgb.
hl.bind(mainMod .. " + SHIFT + C", hl.dsp.exec_cmd("fabric-pipette"), { description = "Pipette (colour picker)" })

-- Emoji picker: Enter types the emoji, recent ones first.
hl.bind(mainMod .. " + PERIOD", menu_key("emoji"), { description = "Emoji" })

-- Keybinding viewer: every binding above, searchable.
hl.bind(mainMod .. " + K", menu_key("keybindings"), { description = "Keybindings" })

--------------------------------
---- WINDOWS AND WORKSPACES ----
--------------------------------

-- See https://wiki.hypr.land/configuring/core/rules/

hl.window_rule({
    -- Apps do not maximize themselves; tiling decides the size.
    name  = "suppress-maximize-events",
    match = { class = ".*" },
    suppress_event = "maximize",
})

hl.window_rule({
    -- Fabric OS dialogs (installs, updates) float in the middle of the screen.
    name   = "fabric-dialog",
    match  = { class = "^fabric\\.dialog$" },
    float  = true,
    center = true,
    size   = "monitor_w*0.6 monitor_h*0.65",
})

hl.window_rule({
    -- File choosers float in the middle. zenity --file-selection (Flash's
    -- image, a Docker compose file) asks the desktop portal, so the chooser
    -- is a window of xdg-desktop-portal-gtk, not of zenity; so are the Open
    -- and Save dialogs of other apps. Tiled, it filled the screen under the
    -- floating fabric.dialog window it was opened from. GTK reopens it at
    -- the size it last had (the whole screen, once tiled), so the size is
    -- set: a little smaller than the dialog's, so it lies on top of it.
    name   = "file-chooser",
    match  = { class = "^xdg-desktop-portal-gtk$" },
    float  = true,
    center = true,
    size   = "monitor_w*0.55 monitor_h*0.6",
})

-- Steam games start in fullscreen instead of as a tile beside Steam, and
-- keep the idle lock and the screensaver off while their window is open.
-- A game's window class is its own (Brotato, Godot;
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

-- Menu › Setup writes its choices (keyboard layout, num lock, colour theme,
-- cursor) to
-- ~/.config/fabric/hypr/<name>.lua; they come after the defaults above and
-- before user.lua, so the user's own file still has the last word.
do
  local dir = os.getenv("HOME") .. "/.config/fabric/hypr/"
  for _, name in ipairs({ "keyboard", "numlock", "theme", "cursor" }) do
    layer(dir .. name .. ".lua")
  end
end

-----------------
---- PLUGINS ----
-----------------

-- Key bindings and window rules of the plugins that are installed and on
-- (ADR 0010): fabric-plugin writes ~/.config/fabric/hypr/plugins.lua, which
-- loads each plugin's own hypr file. After the menu's choices, before
-- user.lua, so the user's own file still has the last word.
do
  local path = os.getenv("HOME") .. "/.config/fabric/hypr/plugins.lua"
  layer(path)
end

-------------------------
---- YOUR OWN CONFIG ----
-------------------------

-- Personal additions live in ~/.config/fabric/hypr/user.lua, loaded last so
-- they can change anything above (hl.unbind, then hl.bind). Fabric OS never
-- writes it. Without that file, ~/.config/hypr/user.lua is read, its place
-- before Fabric had a session of its own.
-- require("hypr.x.y") finds ~/.config/hypr/x/y.lua.
do
  local config = os.getenv("HOME") .. "/.config"
  package.path = config .. "/?.lua;" .. config .. "/?/init.lua;" .. package.path
  local path = config .. "/fabric/hypr/user.lua"
  local file, _, code = io.open(path)
  if file then file:close() elseif code == 2 then path = config .. "/hypr/user.lua" end
  fabric.personal = true
  layer(path)
  fabric.personal = nil
end

if not pcall(finish_bindings) then print("Fabric: keybindings.lua apply failed") end

-- The display mode chosen in the Displays panel (fabric-display-mode: mirror
-- or external screen only), then saved panel scales for outputs no rule named
-- (see MONITORS). In this order, so a saved scale never undoes a mirror.
do
  local path = os.getenv("HOME") .. "/.config/fabric/hypr/display-mode.lua"
  layer(path)
end
if not pcall(apply_saved_scales) then print("Fabric: scales.lua apply failed") end

-- What did not fit, for fabric-config check: a file that failed, a choice from
-- META+K whose binding is gone. Written anew on every load.
do
  local f = io.open((os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/fabric-hypr-issues", "w")
  if f then
    f:write(table.concat(issues, "\n"))
    f:close()
  end
end
