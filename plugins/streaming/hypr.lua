-- streaming plugin: META+SHIFT+M shows or hides the streaming service.
hl.bind(fabric.mainMod .. " + SHIFT + M", hl.dsp.exec_cmd("fabric-streaming toggle"), { description = "Streaming service (show or hide)" })
