-- dictation plugin: hold META+SHIFT+D or META+D to talk (Voxtype records
-- while it is held and types the text on release). The stop watches the key
-- itself, not a release binding: Hyprland (0.57) runs none when META is let go
-- first, and a reload of this config (an update, a setting) forgets that the key
-- was down. So the key's code is also kept in a file until it is let go. A "d"
-- typed elsewhere starts nothing. Without Voxtype a press says how to set it
-- up (checked on every press: no Hyprland reload after the setup).
local function voxtype()
  local f = io.open("/usr/bin/voxtype")
  if f then f:close() return true end
  hl.dispatch(hl.dsp.exec_cmd('notify-send -a Dictation "Dictation is not set up" "Menu › Toolbox › Local AI › Dictation › Set up"'))
  return false
end
local file = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/fabric-dictation-held"
local last, held   -- key codes: pressed last, and the one that talks
local f = io.open(file)
if f then held = tonumber(f:read("a")) f:close() end

-- Comes before the bindings of the same key press.
hl.on("input.keyboard.key", function(code, time, state)
  if time == 0 then return end   -- typed by wtype: the text of the dictation before
  if state == 1 then last = code end
  if state ~= 0 or not held or code ~= held then return end
  held = nil
  os.remove(file)
  hl.dispatch(hl.dsp.exec_cmd("voxtype record stop"))
end)
for _, keys in ipairs({ " + SHIFT + D", " + D" }) do
  hl.bind(fabric.mainMod .. keys, function()
    if not voxtype() then return end
    held = last   -- also when an earlier letting go was never seen (suspend)
    local f = io.open(file, "w")
    if f then f:write(tostring(held)) f:close() end
    hl.dispatch(hl.dsp.exec_cmd("voxtype record start"))
  end, { description = "Dictation: hold to talk" })
end
