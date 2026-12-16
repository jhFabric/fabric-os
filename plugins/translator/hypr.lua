-- translator plugin: the translator card on META+SHIFT+T (Jonas, 2026-12-16:
-- a command and a hotkey, no menu rows). Loaded while the plugin is on.
hl.bind(fabric.mainMod .. " + SHIFT + T", hl.dsp.exec_cmd("fabric-translator"), { description = "Translator" })
