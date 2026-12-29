# Colour themes

`fabric-theme` colours everything from one Base16 scheme (*Menu › Setup ›
Appearance*).

## A theme

A theme is a folder with two Base16 schemes, `dark.yaml` and `light.yaml`.
Shipped themes live in `/usr/share/fabric/themes/` (source: `share/themes/` in
the repository); own themes live in `~/.config/fabric/themes/<name>/` and win
over a shipped one of the same name. `plateau` is the shipped default: Atelier
Plateau dark, and Atelier Plateau Light with the eight greys in reverse order
and the accents unchanged. A `theme.conf` that still names the old `jhplateau`
resolves to `plateau`. Also shipped: the other Atelier schemes by Bram de Haan
(Cave, Dune, Estuary, Forest, Heath, Lakeside, Savanna, Seaside, Sulphurpool;
values checked against atelierbram.github.io), Catppuccin (Mocha and Latte) and
Nord (Nord and Nord Light). There is no download of further schemes; new ones
are made with *Color Theme › New* or as files.

Fabric OS uses `base06` as the text colour, because Plateau's `base05` is too
dim for bar chrome. A scheme whose text is `base05` says so with `foreground:
"base05"` (Catppuccin, where `base06` is Rosewater); the generated files then
use that slot, while the scheme file keeps the original Base16 values. The
choice of theme and mode is kept in `~/.config/fabric/theme.conf`.

The shell gives the palette slots fixed jobs:

- `base09` is the accent: the highlighted row, today in the calendar, and the
  focused field.
- `base0B` (teal) has two jobs:
  - It frames the shell's own cards, through the `panelBorder` role in
    `shell/Theme.qml`: bar panels, the menu, notifications, the volume OSD and
    the password dialog.
  - It marks on-states: switches, active buttons, ticks, and WireGuard when it
    is up.
- `base0E` (violet, the `selected` role) is the text of what is chosen in a
  panel: the connected network, the current audio output, a connected device,
  an active tunnel. These rows also lie on the grey of a pressed bar button
  (the `pressed` role).
- `base0C` (blue) frames app windows. `fabric-theme` writes it as Hyprland's
  active border to `~/.config/fabric/hypr/theme.lua`, so a new frame colour
  takes effect only after `fabric-theme apply`.
- `base08` frames critical notifications.

## What applying writes

- `~/.config/fabric/palette.yaml` — the chosen variant; the Quickshell shell
  reads it live.
- `~/.config/fabric/hypr/theme.lua` — window borders, loaded by Fabric OS's
  `hyprland.lua` with the other menu-written files.
- `~/.local/state/fabric/theme/foot.ini` — both variants as `[colors-dark]` and
  `[colors-light]`; foot 1.28 follows the desktop's light/dark preference live.
  `~/.config/foot/foot.ini` includes it.
- Fastfetch reads logo and display colours from
  `~/.config/fastfetch/config.jsonc`, eza reads `~/.config/eza/theme.yml` and
  bat reads `~/.config/bat/config` and `~/.config/bat/themes/Fabric.tmTheme`.
  Fastfetch needs an explicit module list when a config file exists. The
  generator takes it from the installed Fastfetch using `fastfetch --config
  none --gen-config -`. Run plain `fastfetch` to check the summary. Passing
  `--structure` masks a missing module list. The generator uses Base16 slots
  directly for TextMate scopes and rebuilds bat's cache when the colours
  change. A checksum for each generated file under
  `~/.local/state/fabric/theme/defaults/` protects personal edits. Existing
  personal files and symlinks keep priority.
- Bash and Fabric dialogs use `~/.local/state/fabric/theme/fzf` through
  `FZF_DEFAULT_OPTS_FILE`, unless that variable is already set. fzf reads the
  colours on every invocation.
- btop (`~/.config/btop/themes/fabric.theme`), Neovim (a LazyVim spec with
  base16-nvim, linked as `~/.config/nvim/lua/plugins/theme.lua`; base16-nvim
  draws text in `base05`, so the spec puts Fabric's text colour `base06` there
  and the editor matches the terminal). Nothing else themes Neovim; a theme
  change shows in Neovim at its next start.
- GTK 3 and 4: `gtk.css` imports a generated file with libadwaita's named
  colours; `color-scheme` and `gtk-theme` follow the mode.
- Qt: qt6ct and qt5ct colour schemes with the Fusion style, and KDE's
  `kdeglobals` colour groups for KDE apps. Qt reads qt6ct only through
  `QT_QPA_PLATFORMTHEME=qt6ct`, set in `hyprland.lua`; that needs a new login.
- KWrite and Kate: the editor area has its own KSyntaxHighlighting colour
  themes, which `kdeglobals` does not reach. `fabric-theme` writes the theme
  "Fabric" to `~/.local/share/org.kde.syntax-highlighting/themes/fabric.theme`
  and sets `Color Theme=Fabric` and `Auto Color Theme Selection=false` in the
  `[KTextEditor Renderer]` group of `kwriterc` and `katerc`. The slots follow
  the hand-made Plateau theme for VS Code (keywords `base0F`, functions and
  operators `base0D`, types `base0A`, numbers `base09`, strings `base0B`,
  built-ins `base0C`, comments `base03`), so both editors colour code alike.
  The apps show a new theme at their next start. This is for
  machines that have `kate` installed; the default editor is Pad.
- Pad (`fabric-pad`, the default editor) needs no generated file: it reads
  `palette.yaml` itself and restyles open windows when the file changes, with
  the same syntax slots as the KWrite theme.

When an update changes `fabric-theme` itself (for example when it learns a new
app, as KWrite's theme did), `fabric-user-init` applies the user's chosen theme
once more at the next login, after `fabric-update` or after `./install.sh
--update`. It compares a fingerprint of `/usr/bin/fabric-theme` with
`~/.local/state/fabric/theme-generator`.

## Boot splash

The Plymouth theme always uses the dark variant. `fabric-theme` calls `sudo -n
/usr/lib/fabric/fabric-plymouth-theme` with five colours in the background. A
sudoers rule (`/etc/sudoers.d/21-fabric-plymouth-theme`, from the package)
allows exactly that root-owned helper without a password. The helper accepts
nothing but five `rrggbb` values, redraws the images from the root-owned
sources in `/usr/share/fabric/plymouth/`, and runs `mkinitcpio -P`. A stamp in
`~/.local/state/fabric/theme/plymouth` skips the rebuild when the colours did
not change.
