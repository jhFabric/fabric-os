-- dictation plugin: hold META+SHIFT+D or META+D to talk (Voxtype records
-- while it is held and types the text on release). The release half ignores
-- modifiers, so letting go of META first still stops it, and acts only after
-- its own press, so a "d" typed elsewhere never starts a process. The press
-- is a file, not a variable: an update or a setting reloads this config, and a
-- key held meanwhile must still stop the recording. Without
-- Voxtype a press says how to set it up (checked on every press: no Hyprland
-- reload after the setup).
local function voxtype()
  local f = io.open("/usr/bin/voxtype")
  if f then f:close() return true end
  hl.dispatch(hl.dsp.exec_cmd('notify-send -a Dictation "Dictation is not set up" "Menu › Toolbox › Local AI › Dictation › Set up"'))
  return false
end
local held = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/fabric-dictation-held"
for _, keys in ipairs({ " + SHIFT + D", " + D" }) do
  hl.bind(fabric.mainMod .. keys, function()
    if not voxtype() then return end
    local f = io.open(held, "w")
    if f then f:close() end
    hl.dispatch(hl.dsp.exec_cmd("voxtype record start"))
  end, { description = "Dictation: hold to talk" })
  hl.bind(fabric.mainMod .. keys, function()
    if not os.remove(held) then return end
    hl.dispatch(hl.dsp.exec_cmd("voxtype record stop"))
  end, { release = true, ignore_mods = true, non_consuming = true })
end
