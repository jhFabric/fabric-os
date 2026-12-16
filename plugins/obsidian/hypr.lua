-- obsidian plugin: the vault picker on META+SHIFT+O (Jonas, 2026-12-16: the
-- key belongs to the plugin, not to a userspace). Loaded while the plugin is on.
hl.bind(fabric.mainMod .. " + SHIFT + O", hl.dsp.exec_cmd("fabric-obsidian pick"), { description = "Obsidian vaults" })
