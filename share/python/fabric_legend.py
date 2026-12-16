"""Fabric OS :: the legend for GTK apps (Pad, plugins written in Python).

The same legend as the shell's components/LegendBox.qml: key hints at the
bottom left, one key and one word each ("Ctrl+S Save"). Its look is
legend.json next to the shell (/usr/share/fabric/shell/legend.json), the one
source for both, read here at import. An app sets only the keys and the
position:

    sys.path.insert(0, "/usr/share/fabric/python")
    from fabric_legend import Legend

    legend = Legend(position="window")      # a Gtk.Box
    legend.set_keys(["Ctrl+N New", "Ctrl+S Save"])
    legend.fit(width)                       # the room it has; it breaks
                                            # between entries, never inside one
    css = Legend.css(palette)               # palette["base00"] -> "#rrggbb"
    legend.set_options(["Text", "Code"], 0) # options a key cycles through

Options stand before the keys; the current one has the highlight, by
default a light grey like the key cursor in a shell panel (legend.json:
colors.highlight at highlightOpacity, text colors.highlightText).
legend.set_highlight("#rrggbb", "#rrggbb") gives this legend other colours.

position "free" (the default): a box for the bottom left corner of an
overlay, floating over the content, for small windows and widgets; the app
puts it in a Gtk.Overlay with Legend.margin from the corner. "window": a bar
docked along the bottom edge of a screen-filling app; the app appends it
below its content (a vertical Gtk.Box), so it never covers the text. Only
the bottom edge so far.

Legend.margin is the distance from the window's corner the shell uses,
Legend.padding_x the inner space left and right (for a bar beside it).
"""
import json
import os

import gi

gi.require_version("Gtk", "4.0")
from gi.repository import Gtk  # noqa: E402

_HERE = os.path.dirname(os.path.realpath(__file__))
_SPEC_PATHS = [
    os.environ.get("FABRIC_LEGEND_SPEC", ""),
    os.path.join(_HERE, "..", "shell", "legend.json"),          # /usr/share/fabric
    os.path.join(_HERE, "..", "..", "shell", "legend.json"),    # the repository
]


def _load_spec():
    for path in _SPEC_PATHS:
        if path and os.path.isfile(path):
            with open(path, encoding="utf-8") as f:
                return json.load(f)
    raise FileNotFoundError("legend.json not found: " + ", ".join(p for p in _SPEC_PATHS if p))


SPEC = _load_spec()


class Legend(Gtk.Box):
    """The legend as a Gtk.Box (CSS node `.fabric-legend`)."""

    margin = SPEC["margin"]
    padding_x = SPEC["paddingX"]

    POSITIONS = ("free", "window")

    def __init__(self, position="free", **props):
        if position not in self.POSITIONS:
            raise ValueError(f"position {position!r}: one of {', '.join(self.POSITIONS)}")
        self.position = position
        docked = position == "window"
        props.setdefault("halign", Gtk.Align.FILL if docked else Gtk.Align.START)
        props.setdefault("hexpand", docked)
        props.setdefault("valign", Gtk.Align.END)
        props.setdefault("visible", False)     # shown once it has keys
        super().__init__(css_classes=["fabric-legend", position], can_target=False, **props)
        self.option_box = Gtk.Box(spacing=0, visible=False)
        self.append(self.option_box)
        self.label = Gtk.Label(xalign=0)
        self.append(self.label)
        self.keys = []
        self.options = []
        self.current = -1
        self.width = 0
        self.highlight_css = None

    def set_options(self, options, current=-1):
        """Options a key cycles through: strings, or (icon, name) pairs."""
        self.options = list(options)
        self.current = current
        while (child := self.option_box.get_first_child()):
            self.option_box.remove(child)
        for i, option in enumerate(self.options):
            text = option if isinstance(option, str) else (f"{option[0]}  {option[1]}" if option[0] else option[1])
            classes = ["option", "current"] if i == current else ["option"]
            self.option_box.append(Gtk.Label(label=text, css_classes=classes))
        self.option_box.set_visible(bool(self.options))
        self.label.set_margin_start(SPEC["paddingX"] if self.options else 0)
        self._layout()

    def set_current(self, current):
        self.set_options(self.options, current)

    def set_highlight(self, background, text):
        """Other colours for the current option than legend.json's."""
        name = f"fabric-legend-{id(self):x}"
        self.add_css_class(name)
        if self.highlight_css:
            Gtk.StyleContext.remove_provider_for_display(self.get_display(), self.highlight_css)
        self.highlight_css = Gtk.CssProvider()
        self.highlight_css.load_from_string(
            f".{name} label.option.current {{ background-color: {background}; color: {text}; }}")
        # Above the app's and the user's style sheets: this legend's own choice.
        Gtk.StyleContext.add_provider_for_display(self.get_display(), self.highlight_css,
                                                  Gtk.STYLE_PROVIDER_PRIORITY_USER + 1)

    def set_keys(self, keys):
        self.keys = list(keys)
        self._layout()

    def fit(self, width):
        """The width the legend may take, its padding included."""
        self.width = width
        self._layout()

    def _layout(self):
        gap = " " * SPEC["gap"]
        room = self.width - 2 * (SPEC["paddingX"] + SPEC["borderWidth"])
        lines, line = [], ""
        for key in self.keys:
            candidate = key if not line else line + gap + key
            if line and room > 0 and self.label.create_pango_layout(candidate).get_pixel_size()[0] > room:
                lines.append(line)
                candidate = key
            line = candidate
        if line:
            lines.append(line)
        self.label.set_text("\n".join(lines))
        self.label.set_visible(bool(lines))
        self.set_visible(bool(lines) or bool(self.options))

    @staticmethod
    def css(palette):
        """The legend's CSS from the app's palette (slot name -> colour)."""
        c = SPEC["colors"]
        border = (f"border: {SPEC['borderWidth']}px solid {palette[c['border']]};"
                  if SPEC["borderWidth"] else "border: none;")
        return (f".fabric-legend {{ background-color: {palette[c['background']]}; {border}"
                f" padding: {SPEC['paddingY']}px {SPEC['paddingX']}px; }}\n"
                f".fabric-legend label {{ color: {palette[c['text']]};"
                f" font-family: \"{SPEC['fontFamily']}\", monospace; font-size: {SPEC['fontSize']}px; }}\n"
                f".fabric-legend label.option {{ padding: {SPEC['optionPaddingY']}px {SPEC['optionPaddingX']}px; }}\n"
                f".fabric-legend label.option.current {{ background-color: {Legend._rgba(palette[c['highlight']], SPEC['highlightOpacity'])};"
                f" color: {palette[c['highlightText']]}; }}\n")

    @staticmethod
    def _rgba(colour, alpha):
        h = colour.lstrip("#")
        r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
        return f"rgba({r}, {g}, {b}, {alpha})"
