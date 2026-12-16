# Pad

The plugin brings **Pad** (`fabric-pad`), Fabric's own plain text editor,
and binds META+SHIFT+W to an empty page. Pad is the default editor for
plain text and Markdown (`hyprland-mimeapps.list`) until Menu › Setup ›
Defaults › Editor chooses another. A window rule (`hypr.lua`) opens Pad
floating in the middle of the screen, 900 px wide and 85 % of the screen
high, instead of tiling with wide empty sides.

- `fabric-pad FILE` opens the file as **text to edit**; Markdown has its
  syntax marked (headings, emphasis, code, links). A file the user may not
  write opens as text that cannot be changed.
- The **legend**, a bar docked along the window's bottom edge (position
  `window`; the text ends above it), names the keys in this order; it is
  the shell's legend for GTK apps (`fabric_legend.Legend`, see the shell
  README, *Legend*):

  | Key | Legend | What it does |
  |---|---|---|
  | Ctrl+N | New | an empty page in a new window |
  | Ctrl+O | Open | a file in a new window (an empty new page gives way to it) |
  | Ctrl+S | Save | saves; a new page asks for a name |
  | Ctrl+Shift+S | Save As | saves the text under another name as a copy; the window stays on its file |
  | Ctrl+F | Find | a find bar above the legend: Enter next, Shift+Enter back, Esc close (the legend shows these keys while the bar has the focus) |
  | Ctrl+H | Replace | the find bar with a replace field: Enter replaces one, Ctrl+Enter all |
  | Ctrl+L | Lines | line numbers on and off |
  | Ctrl+E | Read / Edit | a Markdown file: its rendered page as the text is now, and back |
  | Ctrl+P | — | prints the text, black on white |
  | Ctrl+Plus, Ctrl+Minus | — | zoom, in `--view` windows too |

  Find, Replace and Lines belong to the text; on the rendered page the
  legend leaves them out, and Ctrl+F or Ctrl+H switches to the text first.
  The usual editing keys of every text field (undo, copy and paste, word
  moves) work and are not listed. A narrow window breaks the legend into
  lines between its entries.

  A changed file is also saved when the window closes. Saving writes into
  the file itself, so a linked file stays a link.
- `fabric-pad --view FILE` **shows an info file**, read only: Markdown
  rendered (headings, lists and tasks, tables, quotes and callouts
  `> [!note]`, code with syntax colours, front matter), any other file as
  text. Nothing can be changed or saved, there is no switching to the text
  and no legend; only the zoom keys work. Menu › Knowledge opens its pages this way.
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
