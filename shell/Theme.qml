pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The desktop's colours and sizes. Colours come from the Base16 palette file
// (~/.config/fabric/palette.yaml, written by fabric-theme), so a
// reskin is a different palette file and nothing in the shell changes.
// The values below are only the fallback until the file is read.
Singleton {
  id: theme

  // --- Base16 slots
  property color base00: "#1b1818"
  property color base01: "#292424"
  property color base02: "#585050"
  property color base03: "#655d5d"
  property color base04: "#7e7777"
  property color base05: "#8a8585"
  property color base06: "#e7dfdf"
  property color base07: "#f4ecec"
  property color base08: "#ca4949"
  property color base09: "#b45a3c"
  property color base0A: "#a06e3b"
  property color base0B: "#4b8b8b"
  property color base0C: "#5485b6"
  property color base0D: "#7272ca"
  property color base0E: "#8464c4"
  property color base0F: "#bd5187"

  // --- Roles the shell uses
  readonly property color background: base00
  readonly property color surface: base01
  readonly property color foreground: base06
  readonly property color muted: base04
  readonly property color accent: base09
  // The frame of the shell's own cards (panels, menu, notifications, OSD,
  // password dialog), apart from the blue frame of app windows (base0C,
  // written to Hyprland by fabric-theme).
  readonly property color panelBorder: base0B
  // What is chosen in a panel (the connected network, the current output):
  // violet text on the bar's pressed grey.
  readonly property color selected: base0E
  // The frame of key hints at the bottom left of the screen (the capture
  // modes; every hint of that kind looks the same): thin and violet.
  readonly property color hintBorder: base0E
  readonly property int hintBorderWidth: 1
  readonly property color hover: Qt.rgba(base06.r, base06.g, base06.b, 0.10)
  readonly property color pressed: Qt.rgba(base06.r, base06.g, base06.b, 0.18)
  // Panel rows in three steps: hover (the key cursor or the pointer), pressed
  // (what is chosen), and this, the chosen row under the cursor.
  readonly property color pressedHover: Qt.rgba(base06.r, base06.g, base06.b, 0.26)

  // --- Sizes (logical pixels)
  readonly property int barHeight: 26
  readonly property int iconSize: 14
  readonly property int gap: 6
  readonly property int radius: 6
  readonly property string fontFamily: "JetBrainsMono Nerd Font"
  readonly property int fontSize: 12

  // Nerd Font glyph by code point. Material Design glyphs sit above U+FFFF,
  // which a "\uXXXX" escape cannot reach.
  function glyph(cp) { return String.fromCodePoint(cp) }

  FileView {
    path: Quickshell.env("HOME") + "/.config/fabric/palette.yaml"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: theme.applyPalette(text())
  }

  // Reads `baseXX: "rrggbb"` lines; anything else in the file is ignored.
  function applyPalette(yaml) {
    const re = /^\s*(base0[0-9A-Fa-f])\s*:\s*"?#?([0-9A-Fa-f]{6})"?/
    for (const line of yaml.split("\n")) {
      const m = line.match(re)
      if (!m) continue
      const slot = "base0" + m[1].slice(5).toUpperCase()
      if (slot in theme) theme[slot] = "#" + m[2]
    }
  }
}
