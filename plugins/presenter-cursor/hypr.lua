-- Only a mapped legend enables the shader. The screenshot tool, a disabled
-- plugin and a shell exit all unmap it through the same path.
local dir = debug.getinfo(1, "S").source:match("^@(.*/)")
local source = assert(io.open(dir .. "presenter.frag"))
local template = source:read("*a")
source:close()
local runtime = os.getenv("XDG_RUNTIME_DIR") .. "/hypr/" .. os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
local radii = { 90, 150, 220, 0 }
local current, previous, shader
local close = hl.dsp.global("fabric:presenter-close")

hl.layer_rule({ name = "fabric-presenter", match = { namespace = "^fabric-presenter-.*$" },
                no_anim = true, order = 100 })
hl.bind(fabric.mainMod .. " + SHIFT + P", hl.dsp.exec_cmd("qs -c fabric ipc call presenter open"),
        { description = "Pointermouse" })

local escape = hl.bind("ESCAPE", close)
local controls = {
  hl.bind("TAB", hl.dsp.global("fabric:presenter-cycle")),
  hl.bind("L", hl.dsp.global("fabric:presenter-lock")),
}
-- BTN_LEFT through BTN_TASK. Wheel events remain entirely unbound.
for button = 272, 279 do
  controls[#controls + 1] = hl.bind("mouse:" .. button, close, { ignore_mods = true, non_consuming = true })
end
local function bindings(active, free)
  escape:set_enabled(active)
  for _, bind in ipairs(controls) do bind:set_enabled(free) end
end
bindings(false, false)

local function stop()
  if not current then return end
  current = nil
  bindings(false, false)
  hl.config(previous)
  os.remove(shader)
end

local function opened(layer)
  local mode, state, rgb = layer.namespace:match("^fabric%-presenter%-([0-3])%-(%a+)%-(%x%x%x%x%x%x)$")
  if not mode then return end
  if not current then
    previous = {
      decoration = { screen_shader = hl.get_config("decoration.screen_shader") or "" },
      debug = { damage_tracking = hl.get_config("debug.damage_tracking") },
    }
  end
  local path = runtime .. "/presenter-" .. mode .. ".frag"
  local file = assert(io.open(path, "w"))
  local function channel(i) return tonumber(rgb:sub(i, i + 1), 16) / 255 end
  local ink = string.format("%.6f, %.6f, %.6f", channel(1), channel(3), channel(5))
  file:write((template:gsub("RADIUS", radii[tonumber(mode) + 1] .. ".0"):gsub("INK", ink)))
  file:close()
  if shader and shader ~= path then os.remove(shader) end
  shader = path
  current = { address = layer.address, free = state == "free" }
  bindings(true, current.free)
  -- Hyprland supplies pointer_position only with damage tracking off.
  hl.config({ debug = { damage_tracking = 0 }, decoration = { screen_shader = path } })
end
hl.on("layer.opened", opened)
hl.on("layer.closed", function(layer)
  if current and current.address == layer.address then stop() end
end)
hl.on("config.unload", stop)
hl.on("config.reloaded", function()
  for _, layer in ipairs(hl.get_layers() or {}) do
    if layer.mapped then opened(layer) end
  end
end)

-- Give the profile's close-or-hide binding the same answer as the default.
local dismiss = fabric.dismiss
fabric.dismiss = function()
  if not current then return dismiss() end
  hl.dispatch(close)
  return true
end

-- input.keyboard.key uses XKB codes. Defer a lone Super until release so
-- META+Q cannot reach the window below the presenter.
local super
hl.on("input.keyboard.key", function(code, _, state)
  if not current or not current.free then super = nil; return end
  if code == 133 or code == 134 then
    if state ~= 0 then super = code
    elseif super == code then super = nil; hl.dispatch(close) end
  elseif state ~= 0 and code ~= 9 and code ~= 23 and code ~= 46 then
    super = nil
    hl.dispatch(close)
  end
end)
