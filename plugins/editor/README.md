# Editor

The plugin brings the `kate` package, which contains KWrite, and binds
META+SHIFT+W to KWrite. KWrite is the default editor for plain text and
Markdown (`hyprland-mimeapps.list`) until Menu › Setup › Defaults chooses
another. `fabric-theme` writes the editor colour theme "Fabric" for KWrite
and Kate from the current palette, so both follow theme changes.

Without it, `fabric-edit` (used by every "edit this file" row of the menu)
opens the default editor, or a terminal editor such as Neovim or nano.
