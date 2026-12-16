-- editor plugin: Pad on META+SHIFT+W, an empty page (META+SHIFT+N, the default editor, is core).
hl.bind(fabric.mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("uwsm app -- fabric-pad"), { description = "Text editor" })

-- Pad opens floating in the middle of the screen, about as wide as its text
-- column and 85 % of the screen high, instead of tiling with wide empty
-- sides (Jonas, 2026-12-16). Its legend docks at the window's bottom edge.
hl.window_rule({
    name   = "fabric-pad",
    match  = { class = "^fabric\\.pad$" },
    float  = true,
    center = true,
    size   = "900 monitor_h*0.85",
})
