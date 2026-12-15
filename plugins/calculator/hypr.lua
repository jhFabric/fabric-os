-- calculator plugin: Qalculate! on META+R and the calculator key.
local calculator = "fabric-launch-or-focus io.github.Qalculate.qalculate-qt qalculate-qt"
hl.bind(fabric.mainMod .. " + R", hl.dsp.exec_cmd(calculator), { description = "Calculator" })
hl.bind("XF86Calculator", hl.dsp.exec_cmd(calculator), { description = "Calculator" })
