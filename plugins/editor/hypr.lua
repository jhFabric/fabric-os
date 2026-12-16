-- editor plugin: Text on META+SHIFT+W, an empty page (META+SHIFT+N, the default editor, is core).
hl.bind(fabric.mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("uwsm app -- fabric-text"), { description = "Text editor" })
