# Obsidian

The notebook button lists every vault Obsidian knows, newest first;
choosing one opens it, or goes to its window (Obsidian keeps one window per
vault). A profile can name an overlay command in `bar.json`
(`{"id": "obsidian", "overlay": "<command>"}`) for a vault kept in a
special workspace; Menu › Setup › Plugins › Fabric-Core › Obsidian decides which click
does what. `fabric-obsidian pick` shows the picker; META+SHIFT+O runs it
(the plugin's `hypr.lua`).

The plugin brings Obsidian itself (the `obsidian` package): its widget,
vault picker and notebook overlay need it; the core never does. Removing the
plugin removes Obsidian with it, unless Obsidian was installed on its own
or another package needs it.
