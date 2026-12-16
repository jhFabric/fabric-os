# Editor

The plugin brings **Text** (`fabric-text`), Fabric's own plain text editor,
and binds META+SHIFT+W to an empty page. Text is the default editor for
plain text and Markdown (`hyprland-mimeapps.list`) until Menu › Setup ›
Defaults › Editor chooses another.

- A Markdown file opens **rendered**: headings, lists and tasks, tables,
  quotes and callouts (`> [!note]`), code with syntax colours, front
  matter. **Ctrl+E** switches between the rendered page and its text; any
  other file opens as text.
- **Ctrl+S** saves. A changed file is also saved when the rendered page is
  shown again and when the window closes; a new page asks for a name then.
  Saving writes into the file itself, so a linked file stays a link.
- **Read only**: `fabric-text --view FILE` (Menu › Knowledge opens its pages
  this way), and every file the user may not write. A read-only page cannot
  be switched to its text.
- The window has no title bar, menu or status bar. Its colours come from
  the palette `fabric-theme` writes (`~/.config/fabric/palette.yaml`) and
  follow a theme change while it is open; code is coloured with the same
  slots as the editor themes `fabric-theme` writes for other editors.
- Links on a rendered page open in the browser; a link to another Markdown
  file opens it in the same window.

`fabric-text` stays running until its window closes, so `fabric-edit --root`
(sudoedit) can use it. Without the plugin, `fabric-edit` (used by every
"edit this file" row of the menu) opens the default editor, or a terminal
editor such as Neovim or nano, and Menu › Knowledge opens its pages there.
