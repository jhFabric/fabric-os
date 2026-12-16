-- crash plugin: watch for crashes from the start of the session on
-- (fabric-crash-watch; one watcher per session). Switched on later, it
-- starts at the next login.
hl.on("hyprland.start", function ()
  hl.exec_cmd("uwsm app -- fabric-crash-watch")
end)
