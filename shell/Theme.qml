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
  readonly property int panelBorderWidth: 2
  // What is chosen in a panel (the connected network, the current output):
  // violet text on the bar's pressed grey.
  readonly property color selected: base0E
  // The legend (components/LegendBox.qml): its look is legend.json, the
  // one source for the shell and for GTK apps (share/python/fabric_legend.py).
  // The values after ?? apply only while legend.json cannot be read.
  property var legendSpec: ({})
  readonly property string legendFontFamily: legendSpec.fontFamily ?? fontFamily
  readonly property int legendFontSize: legendSpec.fontSize ?? 9
  readonly property int legendPaddingX: legendSpec.paddingX ?? 12
  readonly property int legendPaddingY: legendSpec.paddingY ?? 8
  readonly property int legendMargin: legendSpec.margin ?? 20
  readonly property int legendGap: legendSpec.gap ?? 5
  readonly property int legendBorderWidth: legendSpec.borderWidth ?? 0
  readonly property color legendBackground: slot(legendSpec.colors?.background, base00)
  readonly property color legendText: slot(legendSpec.colors?.text, base04)
  readonly property color legendBorder: slot(legendSpec.colors?.border, base0E)
  readonly property int legendOptionPaddingX: legendSpec.optionPaddingX ?? 8
  readonly property int legendOptionPaddingY: legendSpec.optionPaddingY ?? 3
  // The current option: by default a light grey like the key cursor in a
  // panel (the vault picker's preselected row, Theme.hover).
  readonly property color legendHighlight: {
    const c = slot(legendSpec.colors?.highlight, base06)
    return Qt.rgba(c.r, c.g, c.b, legendSpec.highlightOpacity ?? 0.10)
  }
  readonly property color legendHighlightText: slot(legendSpec.colors?.highlightText, base06)

  // The message (components/MessageBox.qml): its look is message.json, the
  // one source for the shell and for GTK apps (share/python/fabric_message.py).
  // The values after ?? apply only while message.json cannot be read.
  property var messageSpec: ({})
  readonly property string messageFontFamily: messageSpec.fontFamily ?? fontFamily
  readonly property int messageFontSize: messageSpec.fontSize ?? 13
  readonly property int messagePaddingX: messageSpec.paddingX ?? 24
  readonly property int messagePaddingY: messageSpec.paddingY ?? 18
  readonly property int messageGap: messageSpec.gap ?? 14
  readonly property int messageBorderWidth: messageSpec.borderWidth ?? 1
  readonly property int messageOptionPaddingX: messageSpec.optionPaddingX ?? 14
  readonly property int messageOptionPaddingY: messageSpec.optionPaddingY ?? 5
  readonly property color messageBackground: slot(messageSpec.colors?.background, base00)
  readonly property color messageText: slot(messageSpec.colors?.text, base05)
  readonly property color messageOption: slot(messageSpec.colors?.option, base04)
  readonly property color messageBorder: slot(messageSpec.colors?.border, base0E)
  readonly property color messageHighlight: {
    const c = slot(messageSpec.colors?.highlight, base06)
    return Qt.rgba(c.r, c.g, c.b, messageSpec.highlightOpacity ?? 0.10)
  }
  readonly property color messageHighlightText: slot(messageSpec.colors?.highlightText, base06)
  // An error, a critical state or a deletion.
  readonly property color danger: base08
  // Switched on, or the current one of several.
  readonly property color active: base0B
  readonly property color border: base02      // thin frames, rules, tracks
  readonly property color selection: base02   // behind selected text
  readonly property color dim: base03         // quieter than muted
  readonly property color link: base0D
  // Over the wallpaper or the windows, behind a card.
  readonly property color scrim: Qt.rgba(0, 0, 0, 0.55)
  readonly property color scrimSoft: Qt.rgba(0, 0, 0, 0.35)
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
  readonly property int textXs: 11   // details beside or under a label
  readonly property int textMd: 13   // a card's heading or message
  // Typed text in a card's field (the menu's search, the translator).
  readonly property int textSize: 15

  // Nerd Font glyph by code point. Material Design glyphs sit above U+FFFF,
  // which a "\uXXXX" escape cannot reach.
  function glyph(cp) { return String.fromCodePoint(cp) }

  // A palette slot by name ("base0E"), or the fallback.
  function slot(name, fallback) { return name && (name in theme) ? theme[name] : fallback }

  FileView {
    path: Quickshell.shellDir + "/legend.json"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      try { theme.legendSpec = JSON.parse(text()) } catch (e) { theme.legendSpec = ({}) }
    }
  }

  FileView {
    path: Quickshell.shellDir + "/message.json"
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      try { theme.messageSpec = JSON.parse(text()) } catch (e) { theme.messageSpec = ({}) }
    }
  }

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
