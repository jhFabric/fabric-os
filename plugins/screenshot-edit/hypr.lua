-- Satty opens over the current workspace instead of tiling into it: it
-- floats, centred, pinned on top of every workspace, at most 80 % of the
-- screen. Loaded while the screenshot-edit plugin is on (fabric-plugin hypr).
hl.window_rule({
    name   = "fabric-satty",
    match  = { class = "^com\\.gabm\\.satty$" },
    float  = true,
    pin    = true,
    center = true,
    size   = "monitor_w*0.8 monitor_h*0.8",
})
