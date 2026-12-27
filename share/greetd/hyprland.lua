-- /usr/share/fabric/greetd/hyprland.lua :: the compositor of Fabric OS's
-- login screen. greetd runs it as its own user "greeter" after a logout
-- (libexec/fabric-greeter); it shows the greeter (shell/greeter.qml) on every
-- screen and nothing else: no keys, no windows, no animations. The
-- greeter quits once a session is chosen, and this Hyprland with it.

-- Every screen at its preferred mode, side by side.
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})

-- The machine's keyboard layout (localectl, /etc/vconsole.conf), so a
-- password is typed as on the console; "us" without one.
local layout, variant = "us", ""
do
  local f = io.open("/etc/vconsole.conf")
  if f then
    local text = f:read("a") or ""
    f:close()
    local l = text:match("\nXKBLAYOUT=\"?([%w,_-]+)") or text:match("^XKBLAYOUT=\"?([%w,_-]+)")
    if l then
      layout = l
      variant = text:match("\nXKBVARIANT=\"?([%w,_-]*)") or text:match("^XKBVARIANT=\"?([%w,_-]*)") or ""
    else
      -- Only the console's keymap: "de-latin1" is the layout "de".
      l = ("\n" .. text):match("\nKEYMAP=\"?(%l%l)%f[^%w]")
      local known = l and io.open("/usr/share/X11/xkb/symbols/" .. l)
      if known then known:close() layout = l end
    end
  end
end

-- Num lock on a desktop chassis, as in the session (share/hypr/hyprland.lua).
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

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

hl.config({
  ecosystem = {
    no_update_news  = true,
    no_donation_nag = true,
  },
  input = {
    kb_layout          = layout,
    kb_variant         = variant,
    numlock_by_default = numlock_desktop,
  },
  animations = {
    enabled = false,
  },
  misc = {
    force_default_wallpaper  = 0,
    disable_hyprland_logo    = true,
    disable_splash_rendering = true,
    background_color         = 0xff0f0d0d,  -- the boot splash's background
    key_press_enables_dpms   = true,
    mouse_move_enables_dpms  = true,
  },
})

-- The greeter; when it ends (a session chosen, or it failed), so does this
-- compositor, and fabric-greeter tells greetd what comes next.
hl.on("hyprland.start", function ()
  hl.exec_cmd((os.getenv("FABRIC_GREETER") or "/usr/lib/fabric/fabric-greeter") .. " --shell")
end)
