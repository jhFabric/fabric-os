-- dictation plugin: hold META+D to talk (Voxtype records while it is held
-- and types the text on release); META+SHIFT+D starts and stops a longer
-- recording. The release half ignores modifiers, so letting go of META
-- first still stops it, and acts only after its own press, so a "d" typed
-- elsewhere never starts a process. Without Voxtype a press says how to set
-- it up (checked on every press: no Hyprland reload after the setup).
local function voxtype()
  local f = io.open("/usr/bin/voxtype")
  if f then f:close() return true end
  hl.dispatch(hl.dsp.exec_cmd('notify-send -a Dictation "Dictation is not set up" "Menu › Toolbox › Local AI › Dictation › Set up"'))
  return false
end
local talking = false
hl.bind(fabric.mainMod .. " + D", function()
  if not voxtype() then return end
  talking = true
  hl.dispatch(hl.dsp.exec_cmd("voxtype record start"))
end, { description = "Dictation: hold to talk" })
hl.bind(fabric.mainMod .. " + D", function()
  if not talking then return end
  talking = false
  hl.dispatch(hl.dsp.exec_cmd("voxtype record stop"))
end, { release = true, ignore_mods = true, non_consuming = true })
hl.bind(fabric.mainMod .. " + SHIFT + D", function()
  if voxtype() then hl.dispatch(hl.dsp.exec_cmd("voxtype record toggle")) end
end, { description = "Dictation: longer recording on/off" })
