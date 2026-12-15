-- files plugin: Nautilus on META+E.
hl.bind(fabric.mainMod .. " + E", hl.dsp.exec_cmd("nautilus --new-window"), { description = "File manager" })
