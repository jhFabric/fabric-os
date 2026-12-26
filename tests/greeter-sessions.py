#!/usr/bin/env python3
"""The login screen's sessions: Fabric first, others only when there are any."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


class Sessions(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.a, self.b = Path(tmp.name, "a"), Path(tmp.name, "b")
        self.a.mkdir()
        self.b.mkdir()
        self.add("fabric", "Name=Fabric\nExec=/usr/lib/fabric/fabric-session")
        self.add("hyprland", "Name=Hyprland\nExec=/usr/bin/start-hyprland\nDesktopNames=Hyprland")
        self.add("hyprland-uwsm", "Name=Hyprland (uwsm-managed)\nExec=uwsm start hyprland.desktop")

    def add(self, name, text, folder=None):
        (folder or self.b).joinpath(name + ".desktop").write_text("[Desktop Entry]\n" + text + "\n")

    def read(self):
        out = subprocess.run(["libexec/fabric-greeter-sessions"], check=True, text=True, capture_output=True,
                             env=dict(os.environ, FABRIC_SESSION_DIRS=f"{self.a}:{self.b}:/nonexistent")).stdout
        return json.loads(out)

    def test_only_fabric(self):
        self.assertEqual([s["name"] for s in self.read()], ["Fabric"])

    def test_others(self):
        self.add("plasma", 'Name=Plasma (Wayland)\nName[de]=Plasma\nExec="/usr/bin/start plasma" --x %U 100%%\nDesktopNames=KDE;')
        self.add("hidden", "Name=Hidden\nExec=x\nHidden=true")
        self.add("gone", "Name=Gone\nExec=x\nTryExec=/nonexistent/x")
        self.add("empty", "Name=Empty")
        self.b.joinpath("broken.desktop").write_bytes(b"\xff\xfe no entry")
        found = self.read()
        self.assertEqual([s["name"] for s in found],
                         ["Fabric", "Hyprland", "Hyprland (uwsm-managed)", "Plasma (Wayland)"])
        self.assertEqual(found[-1]["command"], '"/usr/bin/start plasma" --x  100%')
        self.assertEqual(found[-1]["env"], ["XDG_SESSION_TYPE=wayland", "XDG_SESSION_DESKTOP=plasma",
                                            "DESKTOP_SESSION=plasma", "XDG_CURRENT_DESKTOP=KDE"])

    def test_first_folder_wins(self):
        self.add("sway", "Name=Sway\nExec=sway")
        self.add("sway", "Name=My Sway\nExec=sway", self.a)
        self.assertIn("My Sway", [s["name"] for s in self.read()])
        self.assertNotIn("Sway", [s["name"] for s in self.read()])
        self.add("sway", "Name=Sway\nExec=sway\nHidden=true", self.a)    # the administrator hides it
        self.assertEqual([s["name"] for s in self.read()], ["Fabric"])


if __name__ == "__main__":
    unittest.main()
