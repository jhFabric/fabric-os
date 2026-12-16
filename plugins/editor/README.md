# Pad

The plugin brings **Pad** (`fabric-pad`), Fabric's own plain text editor,
and binds META+SHIFT+W to an empty page. Pad is the default editor for
plain text and Markdown (`hyprland-mimeapps.list`) until Menu › Setup ›
Defaults › Editor chooses another.

- `fabric-pad FILE` opens the file as **text to edit**; Markdown has its
  syntax marked (headings, emphasis, code, links). A file the user may not
  write opens as text that cannot be changed.
- The **legend** at the bottom left names the keys, one key and one word,
  in the frame of the shell's legend:

  | Key | Legend | What it does |
  |---|---|---|
  | Ctrl+E | Render / Edit | a Markdown file: its rendered page as the text is now, and back |
  | Ctrl+S | Save | saves; a new page asks for a name |
  | Ctrl+Shift+S | Copy | saves the text as a copy under another name; the window stays on its file |

  A changed file is also saved when the window closes. Saving writes into
  the file itself, so a linked file stays a link.
- `fabric-pad --view FILE` **shows an info file**, read only: Markdown
  rendered (headings, lists and tasks, tables, quotes and callouts
  `> [!note]`, code with syntax colours, front matter), any other file as
  text. Nothing can be changed or saved, there is no switching to the text
  and no legend. Menu › Knowledge opens its pages this way.
- The window has no title bar, menu or status bar. Its colours come from
  the palette `fabric-theme` writes (`~/.config/fabric/palette.yaml`) and
  follow a theme change while it is open; code is coloured with the same
  slots as the editor themes `fabric-theme` writes for other editors.
- Links on a rendered page open in the browser. A link to another Markdown
  file opens in the same window in a `--view` window, otherwise in a new
  window.

`fabric-pad` stays running until its window closes, so `fabric-edit --root`
(sudoedit) can use it. Without the plugin, `fabric-edit` (used by every
"edit this file" row of the menu) opens the default editor, or a terminal
editor such as Neovim or nano, and Menu › Knowledge opens its pages there.
