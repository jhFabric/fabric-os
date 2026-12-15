# Fabric OS :: Nautilus extension of the files plugin (plugins/files).
#
# Right-click additions, so Nautilus needs no fork:
#   Folder colour  ›  a Yaru accent folder icon (metadata::custom-icon)
#   Emblem         ›  a small badge on files and folders (metadata::emblems)
#   Open in terminal   the default terminal (xdg-terminal-exec) in the folder
#   Open as administrator   the folder through GVfs's admin:// (polkit)
#
# Nautilus keeps both attributes in its GVfs metadata store, so they stay
# with the file on this machine (not on a share, not in a backup).

import os
import shutil
import subprocess
from urllib.parse import quote

from gi import require_version

require_version("Nautilus", "4.1")

from gi.repository import GObject, Gio, Nautilus  # noqa: E402

ICONS = "/usr/share/icons"
COLOURS = [
    ("blue", "Blue"),
    ("prussiangreen", "Prussian green"),
    ("sage", "Sage"),
    ("olive", "Olive"),
    ("yellow", "Yellow"),
    ("wartybrown", "Brown"),
    ("red", "Red"),
    ("magenta", "Magenta"),
    ("purple", "Purple"),
]
EMBLEMS = [
    ("emblem-important", "Important"),
    ("emblem-favorite", "Favourite"),
    ("emblem-default", "Done"),
    ("emblem-new", "New"),
    ("emblem-people", "Shared with people"),
    ("emblem-readonly", "Read only"),
]


def colour_icon(accent):
    path = f"{ICONS}/Yaru-{accent}/256x256/places/folder.png"
    return path if os.path.exists(path) else None


def set_metadata(items, key, value):
    for item in items:
        location = item.get_location()
        try:
            if value is None:
                location.set_attribute(key, Gio.FileAttributeType.INVALID, None,
                                       Gio.FileQueryInfoFlags.NONE, None)
            elif isinstance(value, list):
                info = Gio.FileInfo()
                info.set_attribute_stringv(key, value)
                location.set_attributes_from_info(info, Gio.FileQueryInfoFlags.NONE, None)
            else:
                location.set_attribute_string(key, value, Gio.FileQueryInfoFlags.NONE, None)
        except Exception:  # noqa: BLE001 — a read-only place: leave it as it is
            continue
        item.invalidate_extension_info()
        touch(location.get_path())


def touch(path):
    """Nautilus reads metadata again only on a change event: setting the
    same times makes one (inotify IN_ATTRIB) without changing them."""
    try:
        st = os.stat(path, follow_symlinks=False)
        os.utime(path, ns=(st.st_atime_ns, st.st_mtime_ns), follow_symlinks=False)
    except OSError:
        pass


def emblems_of(item):
    try:
        info = item.get_location().query_info("metadata::emblems", Gio.FileQueryInfoFlags.NONE, None)
        return list(info.get_attribute_stringv("metadata::emblems") or [])
    except Exception:  # noqa: BLE001
        return []


def spawn(argv):
    subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                     stderr=subprocess.DEVNULL, start_new_session=True)


class FabricFiles(GObject.GObject, Nautilus.MenuProvider, Nautilus.InfoProvider):

    # Nautilus draws metadata::emblems itself only for some views; adding them
    # here as extension emblems shows them everywhere.
    def update_file_info(self, item):
        if item.get_uri_scheme() != "file":
            return
        for name in emblems_of(item):
            item.add_emblem(name)

    def _item(self, name, label, callback, *args):
        entry = Nautilus.MenuItem(name=f"FabricFiles::{name}", label=label)
        entry.connect("activate", lambda _m: callback(*args))
        return entry

    def _submenu(self, name, label, entries):
        top = Nautilus.MenuItem(name=f"FabricFiles::{name}", label=label)
        menu = Nautilus.Menu()
        for entry in entries:
            menu.append_item(entry)
        top.set_submenu(menu)
        return top

    def _colour_menu(self, folders):
        entries = []
        for accent, label in COLOURS:
            icon = colour_icon(accent)
            if icon:
                entries.append(self._item(f"colour-{accent}", label, set_metadata, folders,
                                          "metadata::custom-icon", Gio.File.new_for_path(icon).get_uri()))
        if not entries:
            return None
        entries.append(self._item("colour-none", "Default", set_metadata, folders, "metadata::custom-icon", None))
        return self._submenu("colour", "Folder colour", entries)

    def _emblem_menu(self, items):
        current = set()
        for item in items:
            current.update(emblems_of(item))

        def toggle(name):
            on = name not in current
            for item in items:
                names = [n for n in emblems_of(item) if n != name] + ([name] if on else [])
                set_metadata([item], "metadata::emblems", names or None)

        entries = [self._item(f"emblem-{n}", ("✓ " if n in current else "") + label, toggle, n)
                   for n, label in EMBLEMS]
        entries.append(self._item("emblem-none", "None", set_metadata, items, "metadata::emblems", None))
        return self._submenu("emblem", "Emblem", entries)

    def _folder_items(self, paths):
        out = []
        if shutil.which("xdg-terminal-exec") and len(paths) == 1:
            out.append(self._item("terminal", "Open in terminal", spawn,
                                  ["xdg-terminal-exec", f"--dir={paths[0]}"]))
        if os.geteuid() != 0 and len(paths) == 1:
            out.append(self._item("admin", "Open as administrator", spawn,
                                  ["nautilus", "--new-window", "admin://" + quote(paths[0])]))
        return out

    def get_file_items(self, *args):
        files = args[-1]
        items = [f for f in files if f.get_uri_scheme() == "file"]
        if not items:
            return []
        out = []
        folders = [f for f in items if f.is_directory()]
        if folders and len(folders) == len(items):
            menu = self._colour_menu(folders)
            if menu:
                out.append(menu)
            out += self._folder_items([f.get_location().get_path() for f in folders])
        out.append(self._emblem_menu(items))
        return out

    def get_background_items(self, *args):
        current = args[-1]
        if current.get_uri_scheme() != "file":
            return []
        return self._folder_items([current.get_location().get_path()])
