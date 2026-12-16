# Editor

The plugin brings **Text** (`fabric-text`), Fabric's own plain text editor,
and binds META+SHIFT+W to an empty page. Text is the default editor for
plain text and Markdown (`hyprland-mimeapps.list`) until Menu › Setup ›
Defaults › Editor chooses another.

- `fabric-text FILE` opens the file as **text to edit**; Markdown has its
  syntax marked (headings, emphasis, code, links). **Ctrl+S** saves; a
  changed file is also saved when the window closes, and a new page asks
  for a name then. Saving writes into the file itself, so a linked file
  stays a link. A file the user may not write opens as text that cannot be
  changed.
- `fabric-text --view FILE` **shows an info file**, read only: Markdown
  rendered (headings, lists and tasks, tables, quotes and callouts
  `> [!note]`, code with syntax colours, front matter), any other file as
  text. Nothing can be changed or saved, and there is no way to switch to
  editing. Menu › Knowledge opens its pages this way.
- The window has no title bar, menu or status bar. Its colours come from
  the palette `fabric-theme` writes (`~/.config/fabric/palette.yaml`) and
  follow a theme change while it is open; code is coloured with the same
  slots as the editor themes `fabric-theme` writes for other editors.
- Links on a rendered page open in the browser; a link to another Markdown
  file opens it in the same window, also read only.

`fabric-text` stays running until its window closes, so `fabric-edit --root`
(sudoedit) can use it. Without the plugin, `fabric-edit` (used by every
"edit this file" row of the menu) opens the default editor, or a terminal
editor such as Neovim or nano, and Menu › Knowledge opens its pages there.
