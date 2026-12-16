"""Fabric OS :: the message for GTK apps (Pad, plugins written in Python).

The same message as the shell's components/MessageBox.qml: a short text and
the choices that answer it, always centred over the app as an overlay, with
a violet frame. Its look is message.json next to the shell
(/usr/share/fabric/shell/message.json), the one source for both. An app sets
the text, the choices, their orientation and what a choice does:

    sys.path.insert(0, "/usr/share/fabric/python")
    from fabric_message import Message

    message = Message()                     # a Gtk.Box, hidden
    overlay.add_overlay(message)            # the app's Gtk.Overlay
    css = Message.css(palette)              # palette["base00"] -> "#rrggbb"
    message.ask("Unsaved changes", ["Save", "Discard"],
                on_choice=lambda i: ..., on_cancel=lambda: ...,
                orientation="horizontal", current=0)

orientation "horizontal": the choices side by side, Left and Right move;
"vertical": one above the other, Up and Down move. Tab and Shift+Tab move
in either. Enter takes the chosen one (a click too), Esc cancels; either
hides the message and gives the focus back. The chosen one has the
legend's highlight, a light grey. Message.KEYS["horizontal"] are the
legend entries for its keys, for an app that shows them in its legend.
"""
import json
import os

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Gdk", "4.0")
from gi.repository import Gdk, Gtk  # noqa: E402

_HERE = os.path.dirname(os.path.realpath(__file__))
_SPEC_PATHS = [
    os.environ.get("FABRIC_MESSAGE_SPEC", ""),
    os.path.join(_HERE, "..", "shell", "message.json"),          # /usr/share/fabric
    os.path.join(_HERE, "..", "..", "shell", "message.json"),    # the repository
]


def _load_spec():
    for path in _SPEC_PATHS:
        if path and os.path.isfile(path):
            with open(path, encoding="utf-8") as f:
                return json.load(f)
    raise FileNotFoundError("message.json not found: " + ", ".join(p for p in _SPEC_PATHS if p))


SPEC = _load_spec()

_NEXT = {"horizontal": (Gdk.KEY_Right, Gdk.KEY_KP_Right), "vertical": (Gdk.KEY_Down, Gdk.KEY_KP_Down)}
_BACK = {"horizontal": (Gdk.KEY_Left, Gdk.KEY_KP_Left), "vertical": (Gdk.KEY_Up, Gdk.KEY_KP_Up)}


class Message(Gtk.Box):
    """The message as a Gtk.Box (CSS node `.fabric-message`), centred."""

    ORIENTATIONS = ("horizontal", "vertical")
    KEYS = {"horizontal": ["←→ Choose", "⏎ Confirm", "Esc Cancel"],
            "vertical": ["↑↓ Choose", "⏎ Confirm", "Esc Cancel"]}

    def __init__(self, **props):
        props.setdefault("halign", Gtk.Align.CENTER)
        props.setdefault("valign", Gtk.Align.CENTER)
        super().__init__(orientation=Gtk.Orientation.VERTICAL, spacing=SPEC["gap"],
                         css_classes=["fabric-message"], visible=False, focusable=True, **props)
        self.label = Gtk.Label(wrap=True, max_width_chars=48, justify=Gtk.Justification.CENTER)
        self.append(self.label)
        self.choice_box = Gtk.Box(spacing=SPEC["gap"] // 2, halign=Gtk.Align.CENTER)
        self.append(self.choice_box)
        self.choices = []
        self.current = 0
        self.orientation = "horizontal"
        self.on_choice = None
        self.on_cancel = None
        self.focus_before = None
        keys = Gtk.EventControllerKey(propagation_phase=Gtk.PropagationPhase.CAPTURE)
        keys.connect("key-pressed", self._on_key)
        self.add_controller(keys)

    @property
    def shown(self):
        return self.get_visible()

    def ask(self, text, choices, on_choice, on_cancel=None, orientation="horizontal", current=0):
        if orientation not in self.ORIENTATIONS:
            raise ValueError(f"orientation {orientation!r}: one of {', '.join(self.ORIENTATIONS)}")
        self.orientation = orientation
        self.choices = list(choices)
        self.current = max(0, min(current, len(self.choices) - 1))
        self.on_choice, self.on_cancel = on_choice, on_cancel
        self.label.set_text(text or "")
        self.label.set_visible(bool(text))
        self.choice_box.set_orientation(Gtk.Orientation.HORIZONTAL if orientation == "horizontal"
                                        else Gtk.Orientation.VERTICAL)
        while (child := self.choice_box.get_first_child()):
            self.choice_box.remove(child)
        for i, name in enumerate(self.choices):
            label = Gtk.Label(label=name, css_classes=["choice"])
            click = Gtk.GestureClick()
            click.connect("released", lambda *_a, i=i: self._take(i))
            label.add_controller(click)
            self.choice_box.append(label)
        self._mark()
        root = self.get_root()
        self.focus_before = root.get_focus() if root else None
        self.set_visible(True)
        self.grab_focus()

    def _mark(self):
        for i, child in enumerate(self._labels()):
            if i == self.current:
                child.add_css_class("current")
            else:
                child.remove_css_class("current")

    def _labels(self):
        child = self.choice_box.get_first_child()
        while child:
            yield child
            child = child.get_next_sibling()

    def _hide(self):
        self.set_visible(False)
        if self.focus_before is not None:
            self.focus_before.grab_focus()
            self.focus_before = None

    def _take(self, i):
        callback = self.on_choice
        self._hide()
        if callback:
            callback(i)

    def cancel(self):
        callback = self.on_cancel
        self._hide()
        if callback:
            callback()

    def _on_key(self, _controller, keyval, _code, state):
        n = len(self.choices)
        shift = bool(state & Gdk.ModifierType.SHIFT_MASK)
        if keyval in _NEXT[self.orientation] or (keyval == Gdk.KEY_Tab and not shift):
            self.current = (self.current + 1) % n
        elif keyval in _BACK[self.orientation] or keyval == Gdk.KEY_ISO_Left_Tab or (keyval == Gdk.KEY_Tab and shift):
            self.current = (self.current - 1) % n
        elif keyval in (Gdk.KEY_Return, Gdk.KEY_KP_Enter, Gdk.KEY_ISO_Enter):
            self._take(self.current)
            return True
        elif keyval == Gdk.KEY_Escape:
            self.cancel()
            return True
        else:
            return True     # the message holds the keys while it is shown
        self._mark()
        return True

    @staticmethod
    def css(palette):
        """The message's CSS from the app's palette (slot name -> colour)."""
        c = SPEC["colors"]
        h = palette[c["highlight"]].lstrip("#")
        r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
        return (f".fabric-message {{ background-color: {palette[c['background']]};"
                f" border: {SPEC['borderWidth']}px solid {palette[c['border']]};"
                f" padding: {SPEC['paddingY']}px {SPEC['paddingX']}px; }}\n"
                f".fabric-message label {{ color: {palette[c['text']]};"
                f" font-family: \"{SPEC['fontFamily']}\", monospace; font-size: {SPEC['fontSize']}px; }}\n"
                f".fabric-message label.choice {{ color: {palette[c['option']]};"
                f" padding: {SPEC['optionPaddingY']}px {SPEC['optionPaddingX']}px; }}\n"
                f".fabric-message label.choice.current {{ background-color: rgba({r}, {g}, {b}, {SPEC['highlightOpacity']});"
                f" color: {palette[c['highlightText']]}; }}\n")
