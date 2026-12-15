-- editor plugin: KWrite on META+SHIFT+W (META+SHIFT+N, the default editor, is core).
hl.bind(fabric.mainMod .. " + SHIFT + W", hl.dsp.exec_cmd("uwsm app -- kwrite"), { description = "Text editor (KWrite)" })
