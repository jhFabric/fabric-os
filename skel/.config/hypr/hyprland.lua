-- ~/.config/hypr/hyprland.lua :: your Hyprland config.
--
-- Fabric OS keeps its defaults in /usr/share/fabric/hypr/hyprland.lua; a
-- package update changes that file, never this one. It loads, in order:
-- Fabric's defaults, what Menu › Setup chose (~/.config/fabric/hypr/), and
-- ~/.config/hypr/user.lua, the place for your own settings
-- (hl.unbind, then hl.bind, to change a key). `hyprctl reload` applies them.
dofile("/usr/share/fabric/hypr/hyprland.lua")
